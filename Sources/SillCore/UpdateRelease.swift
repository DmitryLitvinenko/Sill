import Foundation

public struct UpdateReleaseInfo: Equatable, Hashable, Sendable {
    public let version: String
    public let tagName: String
    public let notes: String
    public let downloadURL: URL
    public let releasePageURL: URL?

    public init(
        version: String,
        tagName: String,
        notes: String,
        downloadURL: URL,
        releasePageURL: URL? = nil
    ) {
        self.version = version
        self.tagName = tagName
        self.notes = notes
        self.downloadURL = downloadURL
        self.releasePageURL = releasePageURL
    }
}

public enum UpdateVersionComparator {
    public static func normalize(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("v") || trimmed.hasPrefix("V") {
            trimmed.removeFirst()
        }
        return trimmed
    }

    public static func numericComponents(of version: String) -> [Int] {
        var norm = normalize(version)
        guard !norm.isEmpty else { return [] }
        if let dash = norm.firstIndex(of: "-") {
            norm = String(norm[..<dash])
        }
        return norm.split(separator: ".").map { Int($0) ?? 0 }
    }

    /// Returns true iff `candidate` is strictly newer than `current` (ignoring leading 'v').
    public static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let cand = numericComponents(of: candidate)
        let curr = numericComponents(of: current)
        guard !cand.isEmpty else { return false }

        let maxLen = max(cand.count, curr.count)
        for index in 0..<maxLen {
            let a = index < cand.count ? cand[index] : 0
            let b = index < curr.count ? curr[index] : 0
            if a > b { return true }
            if a < b { return false }
        }
        return false
    }
}

public enum GitHubReleaseParser {
    public static func isTrustedGitHubHTTPSURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased()
        else {
            return false
        }
        return host == "github.com"
            || host.hasSuffix(".github.com")
            || host.hasSuffix(".githubusercontent.com")
    }

    public static func parse(jsonData: Data) -> UpdateReleaseInfo? {
        guard !jsonData.isEmpty,
              let root = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any],
              let tag = root["tag_name"] as? String
        else {
            return nil
        }

        let normalized = UpdateVersionComparator.normalize(tag)
        guard !normalized.isEmpty else { return nil }

        let assets = root["assets"] as? [[String: Any]] ?? []
        var chosenZipURL: URL?

        for asset in assets {
            guard let name = asset["name"] as? String,
                  let urlString = asset["browser_download_url"] as? String,
                  name.lowercased().hasSuffix(".zip"),
                  let url = URL(string: urlString),
                  isTrustedGitHubHTTPSURL(url)
            else {
                continue
            }
            chosenZipURL = url
            if name.contains("Sill") {
                break
            }
        }

        guard let downloadURL = chosenZipURL else { return nil }

        let notes = root["body"] as? String ?? ""
        var releasePageURL: URL?
        if let htmlStr = root["html_url"] as? String,
           let htmlURL = URL(string: htmlStr),
           isTrustedGitHubHTTPSURL(htmlURL) {
            releasePageURL = htmlURL
        }

        return UpdateReleaseInfo(
            version: normalized,
            tagName: tag,
            notes: notes,
            downloadURL: downloadURL,
            releasePageURL: releasePageURL
        )
    }
}
