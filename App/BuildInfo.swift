import Foundation

/// The version and build number shown on screen, so Terry can match what is
/// running on the iPad to a TestFlight build and a workflow run.
struct BuildInfo: Equatable {
    let version: String
    let build: String

    init(version: String, build: String) {
        self.version = version
        self.build = build
    }

    init(bundle: Bundle) {
        let info = bundle.infoDictionary ?? [:]
        self.init(
            version: info["CFBundleShortVersionString"] as? String ?? "Unknown",
            build: info["CFBundleVersion"] as? String ?? "Unknown"
        )
    }

    var summary: String {
        "Version \(version) (build \(build))"
    }
}
