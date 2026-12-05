import Foundation

enum DiagnosticsRedactor {
    static let sensitiveHeaderKeys: Set<String> = [
        "authorization", "api-key", "x-api-key", "x-openai-api-key", "x-rapidapi-key", "x-access-token"
    ]

    static let sensitiveJsonKeys: Set<String> = [
        "apiKey", "apikey", "access_token", "token", "key", "secret", "password", "bearer"
    ]

    static func redact(headers: [String: String]) -> [String: String] {
        var redacted = headers
        for (k, v) in headers {
            if sensitiveHeaderKeys.contains(k.lowercased()) {
                redacted[k] = redactedValue(for: v)
            }
        }
        return redacted
    }

    static func redactJSONData(_ data: Data?) -> Data? {
        guard let data else { return nil }
        do {
            let obj = try JSONSerialization.jsonObject(with: data, options: [])
            let redacted = redactJSONObject(obj)
            return try JSONSerialization.data(withJSONObject: redacted, options: [.prettyPrinted])
        } catch {
            // If it's not JSON, return original data
            return data
        }
    }

    private static func redactJSONObject(_ obj: Any) -> Any {
        if let dict = obj as? [String: Any] {
            var redacted: [String: Any] = [:]
            for (k, v) in dict {
                if sensitiveJsonKeys.contains(k.lowercased()) {
                    redacted[k] = redactedValue(for: String(describing: v))
                } else {
                    redacted[k] = redactJSONObject(v)
                }
            }
            return redacted
        } else if let arr = obj as? [Any] {
            return arr.map { redactJSONObject($0) }
        } else {
            return obj
        }
    }

    private static func redactedValue(for original: String) -> String {
        guard !original.isEmpty else { return original }
        // Keep only last 4 characters
        let last4 = original.suffix(4)
        return "••••••••••••••••" + last4
    }
}
