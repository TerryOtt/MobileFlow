import Foundation
import Testing
@testable import MobileFlow

struct BuildInfoTests {
    @Test func summaryNamesVersionAndBuild() {
        let info = BuildInfo(version: "0.1.0", build: "42.1")
        #expect(info.summary == "Version 0.1.0 (build 42.1)")
    }

    @Test func hostAppBundleCarriesVersionKeys() {
        let info = BuildInfo(bundle: .main)
        #expect(info.version != "Unknown")
        #expect(info.build != "Unknown")
    }
}
