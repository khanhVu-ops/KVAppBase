import Foundation

/// The half of `AppEnvironment` that only exists because the app talks to a
/// backend. It sits in `Data/` so that deleting the layer deletes it too: an app
/// with no network has no `API_BASE_URL` in its build settings or `Info.plist`, and
/// nothing asserting that it is there.
///
/// Reading it here rather than at each call site means a missing key fails once,
/// loudly, at launch — instead of producing a request to `https://` at runtime.
extension AppEnvironment {
    var apiBaseURL: String { Self.api.baseURL }

    /// Serve the app from in-memory fixtures instead of the network.
    ///
    /// A base project nobody can run is a base project nobody reads. Without
    /// this the sign-in screen is a dead end — there is no backend behind
    /// `api-dev.example.com` — and every screen after it is unreachable.
    /// Switch it off in the target's build settings the moment a real API exists.
    var usesStubBackend: Bool { Self.api.usesStubBackend }

    private static let api: (baseURL: String, usesStubBackend: Bool) = {
        let bundle = Bundle.main
        let baseURL = bundle.object(forInfoDictionaryKey: "API_BASE_URL") as? String

        // A missing key is a broken build configuration and should stop the app
        // at launch. But a unit-test bundle has no app Info.plist by design, and
        // asserting there turns every test that touches an endpoint into a crash
        // — which is exactly what happened the first time this ran.
        #if DEBUG
        assert(
            baseURL?.isEmpty == false || isRunningTests,
            "API_BASE_URL missing from Info.plist — check the target build settings for this configuration"
        )
        #endif

        return (
            baseURL ?? "https://api.test.local",
            bundle.object(forInfoDictionaryKey: "USES_STUB_BACKEND") as? String == "YES"
        )
    }()
}
