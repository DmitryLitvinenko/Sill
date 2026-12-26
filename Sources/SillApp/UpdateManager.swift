import AppKit
import Foundation
import SillCore

public enum UpdateCheckResult: Equatable, Sendable {
    case available(UpdateReleaseInfo)
    case upToDate(currentVersion: String)
    case failed(String)
}

public enum UpdateInstallResult: Equatable, Sendable {
    case relaunching
    case revealedInFinder
    case failed(String)
}

@MainActor
public final class UpdateManager {
    private static let latestReleaseAPI = URL(string: "https://api.github.com/repos/DmitryLitvinenko/Sill/releases/latest")!

    public init() {}

    public var currentAppVersion: String {
        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           !version.isEmpty {
            return version
        }
        return "1.3.0"
    }

    public func checkForUpdates() async -> UpdateCheckResult {
        var request = URLRequest(
            url: Self.latestReleaseAPI,
            cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: 12.0
        )
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Sill/\(currentAppVersion)", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return .failed("GitHub returned HTTP \(http.statusCode)")
            }

            guard let release = GitHubReleaseParser.parse(jsonData: data) else {
                return .failed("Could not parse GitHub release metadata")
            }

            if UpdateVersionComparator.isVersion(release.version, newerThan: currentAppVersion) {
                return .available(release)
            }
            return .upToDate(currentVersion: currentAppVersion)
        } catch {
            return .failed(error.localizedDescription)
        }
    }

    public func downloadAndInstall(_ release: UpdateReleaseInfo) async -> UpdateInstallResult {
        guard GitHubReleaseParser.isTrustedGitHubHTTPSURL(release.downloadURL) else {
            return .failed("Untrusted release download URL")
        }

        let downloadedTempURL: URL
        do {
            let (tempURL, response) = try await URLSession.shared.download(from: release.downloadURL)
            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                return .failed("Download failed (HTTP \(http.statusCode))")
            }
            downloadedTempURL = tempURL
        } catch {
            return .failed("Download failed: \(error.localizedDescription)")
        }

        let fm = FileManager.default
        let stageDir = fm.temporaryDirectory.appendingPathComponent("SillUpdate_\(UUID().uuidString)", isDirectory: true)
        let zipURL = stageDir.appendingPathComponent("Sill-update.zip")

        do {
            try fm.createDirectory(at: stageDir, withIntermediateDirectories: true)
            try fm.moveItem(at: downloadedTempURL, to: zipURL)
        } catch {
            return .failed("Could not stage update archive")
        }

        // Extract using system ditto to preserve macOS bundle metadata & code signatures
        guard runProcess("/usr/bin/ditto", arguments: ["-xk", zipURL.path, stageDir.path]) else {
            return .failed("Failed to extract downloaded archive")
        }

        let extractedApp = stageDir.appendingPathComponent("Sill.app")
        let extractedBinary = extractedApp.appendingPathComponent("Contents/MacOS/Sill")
        guard fm.isExecutableFile(atPath: extractedBinary.path) else {
            return .failed("Archive did not contain a valid Sill.app")
        }

        // Clear quarantine attribute so Gatekeeper does not block self-update
        _ = runProcess("/usr/bin/xattr", arguments: ["-cr", extractedApp.path])

        let targetAppPath = Bundle.main.bundlePath
        let parentDir = (targetAppPath as NSString).deletingLastPathComponent
        let canReplaceInPlace = targetAppPath.hasSuffix(".app") && fm.isWritableFile(atPath: parentDir)

        if !canReplaceInPlace {
            NSWorkspace.shared.activateFileViewerSelecting([extractedApp])
            return .revealedInFinder
        }

        let pid = ProcessInfo.processInfo.processIdentifier
        let script = """
        pid="$1"; src="$2"; dst="$3"; stage="$4"
        for i in $(seq 1 40); do kill -0 "$pid" 2>/dev/null || break; sleep 0.15; done
        rm -rf "$dst" && mv "$src" "$dst" && open -n "$dst"
        rm -rf "$stage"
        """

        let updater = Process()
        updater.executableURL = URL(fileURLWithPath: "/bin/sh")
        updater.arguments = ["-c", script, "sill-updater", "\(pid)", extractedApp.path, targetAppPath, stageDir.path]

        do {
            try updater.run()
        } catch {
            return .failed("Could not launch updater script: \(error.localizedDescription)")
        }

        return .relaunching
    }

    private func runProcess(_ executablePath: String, arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executablePath)
        process.arguments = arguments
        do {
            try process.run()
            process.waitUntilExit()
            return process.terminationStatus == 0
        } catch {
            return false
        }
    }
}
