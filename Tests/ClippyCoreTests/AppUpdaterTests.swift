import ClippyCore
import Foundation
import Testing

@Suite("AppUpdaterModels")
struct AppUpdaterTests {
    @Test("Parses and compares semantic versions accurately")
    func semanticVersionComparison() {
        let v100 = SemanticVersion(parsing: "1.0.0")!
        let v101 = SemanticVersion(parsing: "v1.0.1")!
        let v120 = SemanticVersion(parsing: "V1.2")!
        let v100Beta = SemanticVersion(parsing: "1.0.0-beta.1")!

        #expect(v100Beta < v100)
        #expect(v100 < v101)
        #expect(v101 < v120)
        #expect(v120.description == "1.2.0")
        #expect(SemanticVersion(parsing: "not-a-version") == nil)
    }

    @Test("Evaluates newer GitHub release with macOS zip and SHA-256 asset")
    func evaluatesNewerRelease() {
        let zipURL = URL(string: "https://github.com/samay/clippy/releases/download/v1.1.0/Clippy-macOS.zip")!
        let shaURL = URL(string: "https://github.com/samay/clippy/releases/download/v1.1.0/Clippy-macOS.zip.sha256")!
        let ipadURL = URL(string: "https://github.com/samay/clippy/releases/download/v1.1.0/Clippy-iPad.swiftpm.zip")!
        let pageURL = URL(string: "https://github.com/samay/clippy/releases/tag/v1.1.0")!

        let release = GitHubRelease(
            tagName: "v1.1.0",
            name: "Clippy 1.1.0",
            body: "Added new avatars and color themes.",
            htmlURL: pageURL,
            draft: false,
            prerelease: false,
            assets: [
                GitHubReleaseAsset(name: "Clippy-iPad.swiftpm.zip", browserDownloadURL: ipadURL, size: 220_000),
                GitHubReleaseAsset(name: "Clippy-macOS.zip", browserDownloadURL: zipURL, size: 600_000),
                GitHubReleaseAsset(name: "Clippy-macOS.zip.sha256", browserDownloadURL: shaURL, size: 84)
            ]
        )

        let update = ReleaseUpdateEvaluator.evaluate(
            release: release,
            currentVersion: SemanticVersion(major: 1, minor: 0, patch: 0)
        )
        #expect(update != nil)
        #expect(update?.version == SemanticVersion(major: 1, minor: 1, patch: 0))
        #expect(update?.downloadURL == zipURL)
        #expect(update?.checksumURL == shaURL)
        #expect(update?.releaseNotes == "Added new avatars and color themes.")

        // Same version must not trigger an update
        let sameVersion = ReleaseUpdateEvaluator.evaluate(
            release: release,
            currentVersion: SemanticVersion(major: 1, minor: 1, patch: 0)
        )
        #expect(sameVersion == nil)
    }

    @Test("Ignores draft, prerelease, and releases without macOS zip asset")
    func ignoresDraftPrereleaseOrMissingAsset() {
        let zipURL = URL(string: "https://github.com/samay/clippy/releases/download/v2.0.0/Clippy-macOS.zip")!
        let pageURL = URL(string: "https://github.com/samay/clippy/releases/tag/v2.0.0")!
        let current = SemanticVersion(major: 1, minor: 0, patch: 0)

        let draft = GitHubRelease(
            tagName: "v2.0.0",
            htmlURL: pageURL,
            draft: true,
            prerelease: false,
            assets: [GitHubReleaseAsset(name: "Clippy-macOS.zip", browserDownloadURL: zipURL, size: 500_000)]
        )
        #expect(ReleaseUpdateEvaluator.evaluate(release: draft, currentVersion: current) == nil)

        let pre = GitHubRelease(
            tagName: "v2.0.0",
            htmlURL: pageURL,
            draft: false,
            prerelease: true,
            assets: [GitHubReleaseAsset(name: "Clippy-macOS.zip", browserDownloadURL: zipURL, size: 500_000)]
        )
        #expect(ReleaseUpdateEvaluator.evaluate(release: pre, currentVersion: current) == nil)

        let ipadOnly = GitHubRelease(
            tagName: "v2.0.0",
            htmlURL: pageURL,
            assets: [GitHubReleaseAsset(name: "Clippy-iPad.swiftpm.zip", browserDownloadURL: zipURL, size: 220_000)]
        )
        #expect(ReleaseUpdateEvaluator.evaluate(release: ipadOnly, currentVersion: current) == nil)
    }

    @Test("Parses SHA-256 checksums and normalizes GitHub repo slugs")
    func checksumAndRepoNormalization() {
        let validHex = "a3f5c8e12b4d9f00112233445566778899aabbccddeeff001122334455667788"
        #expect(ReleaseUpdateEvaluator.parseSHA256Checksum("\(validHex)  Clippy-macOS.zip\n") == validHex)
        #expect(ReleaseUpdateEvaluator.parseSHA256Checksum(validHex.uppercased()) == validHex)
        #expect(ReleaseUpdateEvaluator.parseSHA256Checksum("too-short") == nil)

        #expect(ReleaseUpdateEvaluator.normalizeGitHubRepo("samay/clippy") == "samay/clippy")
        #expect(ReleaseUpdateEvaluator.normalizeGitHubRepo("https://github.com/samay/clippy.git/") == "samay/clippy")
        #expect(ReleaseUpdateEvaluator.normalizeGitHubRepo("not a repo") == nil)
    }
}
