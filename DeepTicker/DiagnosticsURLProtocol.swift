import Foundation

// MARK: - Internal Constants
private enum DiagnosticsConstants {
    static let handledKey = "DiagnosticsURLProtocolHandledKey"
    static let responseCapBytes = 10 * 1024 * 1024 // 10 MB
    static let skippedImageExtensions: Set<String> = ["png", "jpg", "jpeg", "gif", "webp", "svg"]
}

// MARK: - DiagnosticsURLProtocol
final class DiagnosticsURLProtocol: URLProtocol, URLSessionDataDelegate {
    // MARK: State
    private var session: URLSession?
    private var dataTask: URLSessionDataTask?
    private var receivedData = Data()
    private var didReachCap = false
    private var startDate: Date?
    private var logID: UUID?
    private var finished = false

    private let maxAccumulatedBytes: Int = DiagnosticsConstants.responseCapBytes

    // MARK: Debug Logging
    #if DEBUG
    private func debugLog(_ message: String) { print("🧪 [DiagnosticsURLProtocol] \(message)") }
    private func reportCompletion(url: URL?, code: Int, duration: TimeInterval, bytes: Int, error: Error?) {
        let path = url?.absoluteString ?? "<nil>"
        if let error = error {
            debugLog("⛔️ \(code) \(String(format: "%.2fs", duration)) \(bytes)B \(path) error=\(error.localizedDescription)")
        } else {
            debugLog("✅ \(code) \(String(format: "%.2fs", duration)) \(bytes)B \(path)")
        }
    }
    #endif

    // MARK: Helpers
    private func makeMutable(_ request: URLRequest) -> NSMutableURLRequest? {
        (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest
    }

    private static func headers(from response: HTTPURLResponse) -> [String: String] {
        var headers: [String: String] = [:]
        for (k, v) in response.allHeaderFields { headers[String(describing: k)] = String(describing: v) }
        return headers
    }

    private static func shouldLog(url: URL?) -> Bool {
        guard let url = url, let host = url.host?.lowercased() else { return false }
        if host.contains("apple.com") { return false }
        let ext = url.pathExtension.lowercased()
        if DiagnosticsConstants.skippedImageExtensions.contains(ext) { return false }
        return true
    }

    private static func mapProvider(for url: URL?) -> DiagnosticsProvider {
        guard let host = url?.host?.lowercased() else { return .other }
        if host.contains("openai") { return .openAI }
        if host.contains("deepseek") { return .deepSeek }
        if host.contains("qwen") || host.contains("dashscope") || host.contains("alibaba") { return .qwen }
        if host.contains("openrouter") { return .openRouter }
        if host.contains("yahoo") { return .yahoo }
        if host.contains("alpha") || host.contains("alphavantage") { return .alpha }
        return .other
    }

    private static func isLLM(_ provider: DiagnosticsProvider) -> Bool {
        switch provider {
        case .openAI, .deepSeek, .qwen, .openRouter: return true
        default: return false
        }
    }

    @MainActor
    private func beginLoggingIfNeeded(for url: URL?, request: URLRequest, headers: [String: String]?, body: Data?) {
        guard DiagnosticsURLProtocol.shouldLog(url: url) else { return }
        guard DiagnosticsCenter.shared.diagnosticsEnabled else { return }
        let provider = DiagnosticsURLProtocol.mapProvider(for: url)
        let category: DiagnosticsCategory = DiagnosticsURLProtocol.isLLM(provider) ? .llm : .marketData
        let payload = DiagnosticsPayload(
            url: url?.absoluteString,
            method: request.httpMethod,
            headers: headers ?? [:],
            body: body
        )
        let title = url?.lastPathComponent ?? "Request"
        self.logID = DiagnosticsCenter.shared.logRequest(provider: provider, category: category, title: title, request: payload)
        self.startDate = Date()
    }

    // MARK: URLProtocol overrides
    override class func canInit(with request: URLRequest) -> Bool {
        guard let scheme = request.url?.scheme?.lowercased(), scheme == "http" || scheme == "https" else { return false }
        if URLProtocol.property(forKey: DiagnosticsConstants.handledKey, in: request) as? Bool == true { return false }
        return true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let mutable = makeMutable(request) else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        // Mark handled to avoid recursion
        URLProtocol.setProperty(true, forKey: DiagnosticsConstants.handledKey, in: mutable)

        #if DEBUG
        debugLog("startLoading: \(request.url?.absoluteString ?? "<nil>")")
        #endif

        let targetURL = mutable.url
        let headersCopy = mutable.allHTTPHeaderFields
        let bodyCopy = mutable.httpBody
        let requestCopy = (mutable as URLRequest)
        Task { @MainActor in
            self.beginLoggingIfNeeded(for: targetURL, request: requestCopy, headers: headersCopy, body: bodyCopy)
        }

        // Create a session without this protocol to avoid recursion; use ephemeral to avoid disk overhead
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = (config.protocolClasses ?? []).filter { $0 != DiagnosticsURLProtocol.self }
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        self.session = session

        let task = session.dataTask(with: mutable as URLRequest)
        self.dataTask = task
        task.resume()
    }

    override func stopLoading() {
        #if DEBUG
        debugLog("stopLoading")
        #endif

        dataTask?.cancel()
        dataTask = nil
        session?.invalidateAndCancel()
        session = nil
        if !finished {
            finished = true
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    // MARK: URLSessionDataDelegate
    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        // Directly forward response (HTTP or otherwise)
        if let http = response as? HTTPURLResponse {
            client?.urlProtocol(self, didReceive: http, cacheStoragePolicy: .allowed)
        } else {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .allowed)
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        // Accumulate until cap is reached; afterwards, short-circuit
        if !didReachCap {
            let newSize = receivedData.count + data.count
            if newSize <= self.maxAccumulatedBytes {
                receivedData.append(data)
            } else {
                didReachCap = true
                #if DEBUG
                debugLog("response cap reached at \(receivedData.count) bytes; skipping accumulation of \(data.count) bytes")
                #endif
            }
        }
        client?.urlProtocol(self, didLoad: data)
    }

    func urlSession(_ session: URLSession, task urlSessionTask: URLSessionTask, didCompleteWithError error: Error?) {
        #if DEBUG
        debugLog("didCompleteWithError: \(error?.localizedDescription ?? "<none>")")
        #endif

        defer {
            if !finished {
                finished = true
                client?.urlProtocolDidFinishLoading(self)
            }
        }

        // Hop to main actor for DiagnosticsCenter interactions
        Task { @MainActor in
            guard DiagnosticsCenter.shared.diagnosticsEnabled, let id = self.logID else { return }
            let duration = self.startDate.map { Date().timeIntervalSince($0) } ?? 0

            if let error = error {
                DiagnosticsCenter.shared.logError(id: id, error: error)
            } else {
                let code = (urlSessionTask.response as? HTTPURLResponse)?.statusCode ?? 0
                #if DEBUG
                reportCompletion(url: self.request.url, code: code, duration: duration, bytes: self.receivedData.count, error: error)
                debugLog("completed with code: \(code), bytes: \(self.receivedData.count), provider: \(DiagnosticsURLProtocol.mapProvider(for: self.request.url).rawValue)")
                #endif
                let headers: [String: String] = (urlSessionTask.response as? HTTPURLResponse).map(Self.headers(from:)) ?? [:]
                let payload = DiagnosticsPayload(
                    url: self.request.url?.absoluteString,
                    method: self.request.httpMethod,
                    headers: headers,
                    body: self.receivedData
                )
                DiagnosticsCenter.shared.logResponse(id: id, statusCode: code, duration: duration, response: payload)
            }
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        client?.urlProtocol(self, wasRedirectedTo: request, redirectResponse: response)
        completionHandler(request)
    }
}

