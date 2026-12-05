import Foundation

enum DiagnosticsBootstrapper {
    static func setGlobalInterception(enabled: Bool) {
        // Best-effort: register/unregister protocol globally. For reliable interception,
        // use DiagnosticsSessionProvider to attach DiagnosticsURLProtocol to URLSession configurations.
        if enabled {
            URLProtocol.registerClass(DiagnosticsURLProtocol.self)
        } else {
            URLProtocol.unregisterClass(DiagnosticsURLProtocol.self)
        }
    }
}
