import Foundation

public struct SemanticVersion: Comparable, Equatable, Hashable, Codable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
        let trimmed = prerelease?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.prerelease = (trimmed?.isEmpty == false) ? trimmed : nil
    }

    public init?(parsing raw: String) {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("v") || cleaned.hasPrefix("V") {
            cleaned.removeFirst()
        }
        guard !cleaned.isEmpty else { return nil }

        // Drop build metadata (+...) if present
        if let plusIndex = cleaned.firstIndex(of: "+") {
            cleaned = String(cleaned[..<plusIndex])
        }

        let corePart: String
        let prePart: String?
        if let dashIndex = cleaned.firstIndex(of: "-") {
            corePart = String(cleaned[..<dashIndex])
            prePart = String(cleaned[cleaned.index(after: dashIndex)...])
        } else {
            corePart = cleaned
            prePart = nil
        }

        let components = corePart.split(separator: ".", omittingEmptySubsequences: false)
        guard (1...3).contains(components.count) else { return nil }

        let numbers = components.compactMap { Int($0) }
        guard numbers.count == components.count, numbers.allSatisfy({ $0 >= 0 }) else {
            return nil
        }

        self.major = numbers[0]
        self.minor = numbers.count > 1 ? numbers[1] : 0
        self.patch = numbers.count > 2 ? numbers[2] : 0
        let trimmedPre = prePart?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.prerelease = (trimmedPre?.isEmpty == false) ? trimmedPre : nil
    }

    public var description: String {
        if let prerelease {
            return "\(major).\(minor).\(patch)-\(prerelease)"
        }
        return "\(major).\(minor).\(patch)"
    }

    public static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        if lhs.patch != rhs.patch { return lhs.patch < rhs.patch }

        // A pre-release has lower precedence than a normal release (1.0.0-beta < 1.0.0)
        switch (lhs.prerelease, rhs.prerelease) {
        case (nil, nil): return false
        case (nil, .some): return false
        case (.some, nil): return true
        case let (.some(lPre), .some(rPre)):
            return lPre.localizedStandardCompare(rPre) == .orderedAscending
        }
    }
}

public struct GitHubReleaseAsset: Codable, Equatable, Sendable {
    public let name: String
    public let browserDownloadURL: URL
    public let size: Int

    enum CodingKeys: String, CodingKey {
        case name
        case browserDownloadURL = "browser_download_url"
        case size
    }

    public init(name: String, browserDownloadURL: URL, size: Int) {
        self.name = name
        self.browserDownloadURL = browserDownloadURL
        self.size = size
    }
}

public struct GitHubRelease: Codable, Equatable, Sendable {
    public let tagName: String
    public let name: String?
    public let body: String?
    public let htmlURL: URL
    public let draft: Bool
    public let prerelease: Bool
    public let assets: [GitHubReleaseAsset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case draft
        case prerelease
        case assets
    }

    public init(
        tagName: String,
        name: String? = nil,
        body: String? = nil,
        htmlURL: URL,
        draft: Bool = false,
        prerelease: Bool = false,
        assets: [GitHubReleaseAsset]
    ) {
        self.tagName = tagName
        self.name = name
        self.body = body
        self.htmlURL = htmlURL
        self.draft = draft
        self.prerelease = prerelease
        self.assets = assets
    }
}

public struct AvailableUpdate: Equatable, Sendable {
    public let version: SemanticVersion
    public let releaseNotes: String
    public let downloadURL: URL
    public let checksumURL: URL?
    public let releasePageURL: URL
    public let assetSizeBytes: Int

    public init(
        version: SemanticVersion,
        releaseNotes: String,
        downloadURL: URL,
        checksumURL: URL?,
        releasePageURL: URL,
        assetSizeBytes: Int
    ) {
        self.version = version
        self.releaseNotes = releaseNotes
        self.downloadURL = downloadURL
        self.checksumURL = checksumURL
        self.releasePageURL = releasePageURL
        self.assetSizeBytes = assetSizeBytes
    }
}

public enum ReleaseUpdateEvaluator {
    public static func evaluate(
        release: GitHubRelease,
        currentVersion: SemanticVersion
    ) -> AvailableUpdate? {
        guard !release.draft, !release.prerelease else { return nil }
        guard let remoteVersion = SemanticVersion(parsing: release.tagName),
              remoteVersion > currentVersion else {
            return nil
        }

        // Prefer exact Clippy-macOS.zip, then any macOS zip asset
        let zipAsset = release.assets.first(where: {
            $0.name.lowercased() == "clippy-macos.zip"
        }) ?? release.assets.first(where: {
            let lower = $0.name.lowercased()
            return lower.hasSuffix(".zip") && (lower.contains("macos") || lower.contains("clippy")) && !lower.contains("ipad")
        })

        guard let zipAsset else { return nil }

        let expectedChecksumName = "\(zipAsset.name.lowercased()).sha256"
        let checksumAsset = release.assets.first(where: {
            $0.name.lowercased() == expectedChecksumName
        }) ?? release.assets.first(where: {
            $0.name.lowercased().hasSuffix(".sha256")
        })

        let notes = (release.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return AvailableUpdate(
            version: remoteVersion,
            releaseNotes: notes,
            downloadURL: zipAsset.browserDownloadURL,
            checksumURL: checksumAsset?.browserDownloadURL,
            releasePageURL: release.htmlURL,
            assetSizeBytes: zipAsset.size
        )
    }

    /// Extracts a valid 64-character lowercase SHA-256 hex digest from `shasum -a 256` output or bare hex.
    public static func parseSHA256Checksum(_ raw: String) -> String? {
        let token = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: { $0.isWhitespace })
            .first
            .map(String.init)?
            .lowercased()

        guard let token, token.count == 64 else { return nil }
        let hexChars = CharacterSet(charactersIn: "0123456789abcdef")
        guard token.unicodeScalars.allSatisfy({ hexChars.contains($0) }) else { return nil }
        return token
    }

    /// Normalizes `"owner/repo"` or `"https://github.com/owner/repo(.git)"` into `"owner/repo"`.
    public static func normalizeGitHubRepo(_ raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }

        for prefix in ["https://github.com/", "http://github.com/", "github.com/"] {
            if cleaned.lowercased().hasPrefix(prefix) {
                cleaned = String(cleaned.dropFirst(prefix.count))
                break
            }
        }

        cleaned = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        if cleaned.hasSuffix(".git") {
            cleaned = String(cleaned.dropLast(4))
        }
        cleaned = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: "/"))

        let parts = cleaned.split(separator: "/")
        guard parts.count == 2 else { return nil }

        let owner = String(parts[0])
        let repo = String(parts[1])
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_."))
        guard !owner.isEmpty, !repo.isEmpty,
              owner.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              repo.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        return "\(owner)/\(repo)"
    }
}
