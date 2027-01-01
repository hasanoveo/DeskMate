import Testing
@testable import Core

@Suite struct AppVersionTests {
    @Test func readsMarketingVersion() {
        #expect(AppVersion.marketing(from: ["CFBundleShortVersionString": "0.1", "CFBundleVersion": "1"]) == "0.1")
    }

    @Test func trimsWhitespace() {
        #expect(AppVersion.marketing(from: ["CFBundleShortVersionString": " 1.2 \n"]) == "1.2")
    }

    @Test func missingOrBlankVersionIsNil() {
        #expect(AppVersion.marketing(from: nil) == nil)
        #expect(AppVersion.marketing(from: [:]) == nil)
        #expect(AppVersion.marketing(from: ["CFBundleShortVersionString": "  "]) == nil)
        #expect(AppVersion.marketing(from: ["CFBundleShortVersionString": 1]) == nil)
    }

    @Test func ignoresBuildNumber() {
        // Plan 007, Q4: only the marketing version is shown.
        #expect(AppVersion.marketing(from: ["CFBundleVersion": "42"]) == nil)
    }
}
