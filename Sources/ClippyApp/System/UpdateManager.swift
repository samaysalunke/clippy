import AppKit
import ClippyCore
import CryptoKit
import Foundation
import Observation

public enum UpdateState: Equatable, Sendable {
    case idle
    case checking
    case upToDate(checkedAt: Date)
    case available(AvailableUpdate)
    case downloading
    case verifying
    case installing
    case failed(String)
}

@MainActor
@Observable
public final class UpdateManager {
    public private(set) var state: UpdateState = .idle
    public var dismissedBannerVersion: SemanticVersion?

    public let currentVersion: SemanticVersion
    public let isBundledApp: Bool
    public let embeddedRepo: String?

    private let preferences: AppPreferences
    private var backgroundLoopTask: Task<Void, Never>?
    private var activeActionTask: Task<Void, Never>?

    public var onUpdateStateChanged: (@MainActor () -> Void)?

    public init(preferences: AppPreferences) {
        self.preferences = preferences
        self.isBundledApp = Bundle.main.bundleURL.pathExtension.lowercased() == "app"

        let versionRaw = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
        self.currentVersion = SemanticVersion(parsing: versionRaw) ?? SemanticVersion(major: 1, minor: 0, patch: 0)

        let plistRepo = (Bundle.main.infoDictionary?["ClippyGitHubRepo"] as? String) ?? ""
        self.embeddedRepo = ReleaseUpdateEvaluator.normalizeGitHubRepo(plistRepo)
    }

    public var activeRepo: String? {
        if let custom = ReleaseUpdateEvaluator.normalizeGitHubRepo(preferences.customUpdateRepo) {
            return custom
        }
        return embeddedRepo
    }

    public var availableUpdate: AvailableUpdate? {
        if case .available(let update) = state {
            return update
        }
        return nil
    }

    public var shouldShowBanner: Bool {
        switch state {
        case .available(let update):
            return dismissedBannerVersion != update.version
        case .downloading, .verifying, .installing:
            return true
        default:
            return false
        }
    }

    public func startBackgroundChecks() {
        backgroundLoopTask?.cancel()
        backgroundLoopTask = Task { @MainActor [weak self] in
            // Gentle startup delay so launch stays instant
            try? await Task.sleep(for: .seconds(6))
            while !Task.isCancelled {
                guard let self else { break }
                if self.preferences.autoCheckUpdates,
                   self.activeRepo != nil,
                   self.shouldPerformScheduledCheck() {
                    await self.performCheck(userInitiated: false)
                }
                try? await Task.sleep(for: .seconds(60 * 60 * 12)) // re-check every 12h
            }
        }
    }

    public func stopBackgroundChecks() {
        backgroundLoopTask?.cancel()
        activeActionTask?.cancel()
    }

    public func checkForUpdates(userInitiated: Bool = true) {
        if case .downloading = state { return }
        if case .verifying = state { return }
        if case .installing = state { return }

        activeActionTask?.cancel()
        activeActionTask = Task { @MainActor [weak self] in
            await self?.performCheck(userInitiated: userInitiated)
        }
    }

    public func installAvailableUpdate() {
        guard let update = availableUpdate else { return }
        activeActionTask?.cancel()
        activeActionTask = Task { @MainActor [weak self] in
            await self?.performDownloadAndInstall(update)
        }
    }

    public func dismissBannerForCurrentUpdate() {
        if let update = availableUpdate {
            dismissedBannerVersion = update.version
        }
    }

    // MARK: - Networking & Install

    private func shouldPerformScheduledCheck() -> Bool {
        guard let lastCheck = preferences.lastUpdateCheckDate else { return true }
        return Date().timeIntervalSince(lastCheck) >= 60 * 60 * 24
    }

    private func performCheck(userInitiated: Bool) async {
        guard let repo = activeRepo else {
            if userInitiated {
                setState(.failed("Add a GitHub repo (owner/repo) below to check for updates."))
            }
            return
        }

        guard let url = URL(string: "https://api.github.com/repos/\(repo)/releases/latest") else {
            if userInitiated {
                setState(.failed("Invalid GitHub repository format."))
            }
            return
        }

        if userInitiated {
            setState(.checking)
        }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Clippy-macOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                if userInitiated { setState(.failed("Unexpected network response.")) }
                return
            }

            if http.statusCode == 404 {
                if userInitiated {
                    setState(.failed("No published GitHub Releases found for \(repo)."))
                }
                return
            }

            guard (200..<300).contains(http.statusCode) else {
                if userInitiated {
                    setState(.failed("GitHub returned status \(http.statusCode). Try again later."))
                }
                return
            }

            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            let now = Date()
            preferences.lastUpdateCheckDate = now

            if let update = ReleaseUpdateEvaluator.evaluate(release: release, currentVersion: currentVersion) {
                if userInitiated {
                    dismissedBannerVersion = nil
                }
                setState(.available(update))
            } else {
                setState(.upToDate(checkedAt: now))
            }
        } catch is CancellationError {
            return
        } catch {
            if userInitiated {
                setState(.failed("Could not reach GitHub: \(error.localizedDescription)"))
            }
        }
    }

    private func performDownloadAndInstall(_ update: AvailableUpdate) async {
        guard isBundledApp else {
            setState(.failed("Self-update works when running from Clippy.app."))
            return
        }

        let targetAppURL = Bundle.main.bundleURL
        let parentDir = targetAppURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: parentDir.path) else {
            setState(.failed("Move Clippy.app to /Applications first so it can update itself."))
            return
        }

        let stagingRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("clippy-update-\(UUID().uuidString)", isDirectory: true)
        let zipURL = stagingRoot.appendingPathComponent("Clippy-macOS.zip")
        let extractDir = stagingRoot.appendingPathComponent("extracted", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
            setState(.downloading)

            var downloadRequest = URLRequest(url: update.downloadURL)
            downloadRequest.timeoutInterval = 120
            downloadRequest.setValue("Clippy-macOS/\(currentVersion)", forHTTPHeaderField: "User-Agent")

            let (zipData, zipResponse) = try await URLSession.shared.data(for: downloadRequest)
            guard let http = zipResponse as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw UpdateInstallError.downloadFailed
            }
            try zipData.write(to: zipURL, options: .atomic)

            setState(.verifying)

            // Verify SHA-256 checksum if published alongside the release
            if let checksumURL = update.checksumURL {
                let (checksumData, checksumResp) = try await URLSession.shared.data(from: checksumURL)
                if let cHttp = checksumResp as? HTTPURLResponse, (200..<300).contains(cHttp.statusCode),
                   let rawChecksum = String(data: checksumData, encoding: .utf8),
                   let expectedHash = ReleaseUpdateEvaluator.parseSHA256Checksum(rawChecksum) {
                    let digest = SHA256.hash(data: zipData)
                    let actualHash = digest.map { String(format: "%02x", $0) }.joined()
                    guard actualHash == expectedHash else {
                        throw UpdateInstallError.checksumMismatch
                    }
                }
            }

            // Extract via macOS ditto (preserves bundle metadata & signature)
            try await runTool("/usr/bin/ditto", arguments: ["-x", "-k", zipURL.path, extractDir.path])

            let extractedAppURL = try locateAppBundle(in: extractDir)
            let binaryURL = extractedAppURL.appendingPathComponent("Contents/MacOS/Clippy")
            guard FileManager.default.isExecutableFile(atPath: binaryURL.path) else {
                throw UpdateInstallError.invalidBundle
            }

            try await runTool("/usr/bin/codesign", arguments: ["--verify", "--deep", "--strict", extractedAppURL.path])

            setState(.installing)
            try launchDetachedSwapper(
                newAppURL: extractedAppURL,
                targetAppURL: targetAppURL,
                stagingRoot: stagingRoot,
                currentPID: ProcessInfo.processInfo.processIdentifier
            )

            NSApp.terminate(nil)
        } catch is CancellationError {
            try? FileManager.default.removeItem(at: stagingRoot)
            setState(.available(update))
        } catch {
            try? FileManager.default.removeItem(at: stagingRoot)
            setState(.failed(error.localizedDescription))
        }
    }

    private func locateAppBundle(in extractDir: URL) throws -> URL {
        let direct = extractDir.appendingPathComponent("Clippy.app")
        if FileManager.default.fileExists(atPath: direct.path) {
            return direct
        }
        let entries = try FileManager.default.contentsOfDirectory(
            at: extractDir,
            includingPropertiesForKeys: nil
        )
        if let match = entries.first(where: { $0.pathExtension.lowercased() == "app" }) {
            return match
        }
        throw UpdateInstallError.invalidBundle
    }

    private func launchDetachedSwapper(
        newAppURL: URL,
        targetAppURL: URL,
        stagingRoot: URL,
        currentPID: Int32
    ) throws {
        let scriptURL = stagingRoot.appendingPathComponent("apply-update.sh")
        let backupURL = targetAppURL
            .deletingLastPathComponent()
            .appendingPathComponent("\(targetAppURL.lastPathComponent).prev")

        let script = """
        #!/bin/sh
        PID="$1"
        NEW_APP="$2"
        TARGET_APP="$3"
        BACKUP_APP="$4"
        STAGING="$5"

        # Wait up to 15s for the current Clippy process to exit cleanly
        i=0
        while kill -0 "$PID" 2>/dev/null && [ "$i" -lt 75 ]; do
            sleep 0.2
            i=$((i + 1))
        done

        rm -rf "$BACKUP_APP"
        if mv "$TARGET_APP" "$BACKUP_APP"; then
            if mv "$NEW_APP" "$TARGET_APP"; then
                xattr -dr com.apple.quarantine "$TARGET_APP" 2>/dev/null || true
                rm -rf "$BACKUP_APP"
            else
                mv "$BACKUP_APP" "$TARGET_APP" 2>/dev/null || true
            fi
        fi

        rm -rf "$STAGING"
        open "$TARGET_APP"
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            scriptURL.path,
            String(currentPID),
            newAppURL.path,
            targetAppURL.path,
            backupURL.path,
            stagingRoot.path
        ]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private func runTool(_ path: String, arguments: [String]) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                process.executableURL = URL(fileURLWithPath: path)
                process.arguments = arguments
                let stderrPipe = Pipe()
                process.standardError = stderrPipe
                process.standardOutput = FileHandle.nullDevice

                do {
                    try process.run()
                    process.waitUntilExit()
                    if process.terminationStatus == 0 {
                        continuation.resume()
                    } else {
                        let msg = String(
                            data: stderrPipe.fileHandleForReading.readDataToEndOfFile(),
                            encoding: .utf8
                        )?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "Command failed"
                        continuation.resume(throwing: UpdateInstallError.toolFailed(msg))
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func setState(_ newState: UpdateState) {
        state = newState
        onUpdateStateChanged?()
    }
}

private enum UpdateInstallError: LocalizedError {
    case downloadFailed
    case checksumMismatch
    case invalidBundle
    case toolFailed(String)

    var errorDescription: String? {
        switch self {
        case .downloadFailed:
            return "Download failed. Please try again."
        case .checksumMismatch:
            return "Update failed SHA-256 verification and was aborted for safety."
        case .invalidBundle:
            return "Downloaded archive did not contain a valid Clippy.app bundle."
        case .toolFailed(let msg):
            return "Update verification failed: \(msg)"
        }
    }
}
