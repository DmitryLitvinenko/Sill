import Foundation
import Testing
@testable import SillCore

@Suite("UpdateVersionComparator & GitHubReleaseParser")
struct UpdateReleaseTests {
    @Test("Compares semantic versions accurately and ignores leading v")
    func semverComparison() {
        #expect(UpdateVersionComparator.isVersion("1.3.0", newerThan: "1.2.0") == true)
        #expect(UpdateVersionComparator.isVersion("v1.10.0", newerThan: "v1.2.0") == true)
        #expect(UpdateVersionComparator.isVersion("v2.0.0", newerThan: "1.9.9") == true)
        #expect(UpdateVersionComparator.isVersion("1.3.0-beta.1", newerThan: "1.2.0") == true)

        #expect(UpdateVersionComparator.isVersion("1.2.0", newerThan: "v1.2.0") == false)
        #expect(UpdateVersionComparator.isVersion("1.1.9", newerThan: "1.2.0") == false)
        #expect(UpdateVersionComparator.isVersion("", newerThan: "1.2.0") == false)
    }

    @Test("Parses valid GitHub latest release payload and picks Sill .zip asset")
    func parsesValidGitHubRelease() {
        let json = """
        {
          "tag_name": "v1.3.0",
          "body": "In-app updates!",
          "html_url": "https://github.com/DmitryLitvinenko/Sill/releases/tag/v1.3.0",
          "assets": [
            {
              "name": "Sill-1.3.0-arm64.dmg",
              "browser_download_url": "https://github.com/DmitryLitvinenko/Sill/releases/download/v1.3.0/Sill-1.3.0-arm64.dmg"
            },
            {
              "name": "Sill-1.3.0-arm64.zip",
              "browser_download_url": "https://github.com/DmitryLitvinenko/Sill/releases/download/v1.3.0/Sill-1.3.0-arm64.zip"
            }
          ]
        }
        """

        let info = GitHubReleaseParser.parse(jsonData: Data(json.utf8))
        #expect(info != nil)
        #expect(info?.version == "1.3.0")
        #expect(info?.tagName == "v1.3.0")
        #expect(info?.notes == "In-app updates!")
        #expect(info?.downloadURL.absoluteString == "https://github.com/DmitryLitvinenko/Sill/releases/download/v1.3.0/Sill-1.3.0-arm64.zip")
        #expect(info?.releasePageURL?.absoluteString == "https://github.com/DmitryLitvinenko/Sill/releases/tag/v1.3.0")
    }

    @Test("Rejects untrusted download URLs, non-HTTPS URLs, and missing zip assets")
    func rejectsUntrustedOrMissingAssets() {
        let untrustedJSON = """
        {
          "tag_name": "v1.4.0",
          "assets": [
            {
              "name": "Sill-1.4.0-arm64.zip",
              "browser_download_url": "https://evil.example.com/Sill.zip"
            }
          ]
        }
        """
        #expect(GitHubReleaseParser.parse(jsonData: Data(untrustedJSON.utf8)) == nil)

        let httpJSON = """
        {
          "tag_name": "v1.4.0",
          "assets": [
            {
              "name": "Sill-1.4.0-arm64.zip",
              "browser_download_url": "http://github.com/DmitryLitvinenko/Sill/releases/download/v1.4.0/Sill.zip"
            }
          ]
        }
        """
        #expect(GitHubReleaseParser.parse(jsonData: Data(httpJSON.utf8)) == nil)

        let noZipJSON = """
        {
          "tag_name": "v1.4.0",
          "assets": [
            {
              "name": "Sill-1.4.0-arm64.dmg",
              "browser_download_url": "https://github.com/DmitryLitvinenko/Sill/releases/download/v1.4.0/Sill.dmg"
            }
          ]
        }
        """
        #expect(GitHubReleaseParser.parse(jsonData: Data(noZipJSON.utf8)) == nil)
    }
}
