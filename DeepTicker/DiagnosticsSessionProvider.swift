import Foundation

struct DiagnosticsSessionProvider {
    static func make(configuration: URLSessionConfiguration = .default) -> URLSession {
        let config = configuration
        var classes = config.protocolClasses ?? []
        // Ensure DiagnosticsURLProtocol is first to intercept
        classes.removeAll { $0 == DiagnosticsURLProtocol.self }
        classes.insert(DiagnosticsURLProtocol.self, at: 0)
        config.protocolClasses = classes
        return URLSession(configuration: config)
    }
}
