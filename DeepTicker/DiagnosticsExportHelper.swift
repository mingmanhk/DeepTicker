import Foundation

struct DiagnosticsExportHelper {
    /// Processes headers and body for export, redacting sensitive data as needed.
    ///
    /// - Parameters:
    ///   - headers: Optional dictionary of headers.
    ///   - body: Optional body data.
    ///   - redacted: Whether redaction is requested.
    ///   - redactSensitiveData: Whether to redact sensitive data.
    ///   - includeBodies: Whether to include the body in output.
    /// - Returns: Tuple of sanitized headers and possibly redacted body.
    static func process(
        headers: [String: String]?,
        body: Data?,
        redacted: Bool,
        redactSensitiveData: Bool,
        includeBodies: Bool
    ) -> ([String: String], Data?) {
        // Start with headers or empty dictionary
        var sanitizedHeaders: [String: String] = headers ?? [:]
        
        if redacted && redactSensitiveData {
            // Keys to redact (normalized)
            let keysToRedact: Set<String> = [
                "authorization", "cookie", "setcookie", "xapikey", "apikey",
                "authentication", "proxyauthorization", "email", "phone",
                "ssn", "token", "session", "password"
            ]
            
            // Redact sensitive header values
            for (key, _) in sanitizedHeaders {
                let normalized = normalizeKey(key)
                if keysToRedact.contains(normalized) {
                    sanitizedHeaders[key] = "[REDACTED]"
                }
            }
        }
        
        // If bodies are not included, return sanitized headers and nil body
        guard includeBodies else {
            return (sanitizedHeaders, nil)
        }
        
        // If no body, return sanitized headers and nil
        guard let body = body else {
            return (sanitizedHeaders, nil)
        }
        
        // If redaction is requested for body
        if redacted && redactSensitiveData {
            // Try redacting JSON body if applicable
            if isJSONBody(body) {
                if let redactedBody = redactJSONBody(body) {
                    return (sanitizedHeaders, redactedBody)
                }
                // Fallthrough to text redaction if JSON redaction fails
            }
            
            // If body is small enough (<= 2MB) try text redaction
            if body.count <= 2_000_000 {
                if let redactedBody = redactTextBody(body) {
                    return (sanitizedHeaders, redactedBody)
                }
            }
            
            // If redaction failed, return original body
            return (sanitizedHeaders, body)
        }
        
        // Otherwise include original body without changes
        return (sanitizedHeaders, body)
    }
    
    /// Checks if the data looks like JSON by inspecting the first non-whitespace byte.
    private static func isJSONBody(_ data: Data) -> Bool {
        // Find first non-whitespace byte
        for byte in data {
            if byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\n") || byte == UInt8(ascii: "\r") || byte == UInt8(ascii: "\t") {
                continue
            }
            return byte == UInt8(ascii: "{") || byte == UInt8(ascii: "[")
        }
        return false
    }
    
    /// Normalizes a key by lowercasing, removing hyphens and underscores, and trimming whitespace.
    private static func normalizeKey(_ key: String) -> String {
        key.lowercased()
           .replacingOccurrences(of: "-", with: "")
           .replacingOccurrences(of: "_", with: "")
           .trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    /// Attempts to redact sensitive keys in a JSON body.
    private static func redactJSONBody(_ data: Data) -> Data? {
        // Deserialize JSON
        guard let jsonObj = try? JSONSerialization.jsonObject(with: data, options: []),
              let redactedObj = redactJSONValue(jsonObj) else {
            return nil
        }
        
        // Re-serialize JSON without pretty printing
        return try? JSONSerialization.data(withJSONObject: redactedObj, options: [])
    }
    
    /// Recursively redacts sensitive keys in JSON dictionary or arrays.
    private static func redactJSONValue(_ value: Any) -> Any? {
        // Keys to redact (normalized)
        let keysToRedact: Set<String> = [
            "authorization", "cookie", "setcookie", "xapikey", "apikey",
            "authentication", "proxyauthorization", "email", "phone",
            "ssn", "token", "session", "password"
        ]
        
        if let dict = value as? [String: Any] {
            var redactedDict = dict
            for (key, val) in dict {
                let normalized = normalizeKey(key)
                if keysToRedact.contains(normalized) {
                    redactedDict[key] = "[REDACTED]"
                } else if let recursed = redactJSONValue(val) {
                    redactedDict[key] = recursed
                }
            }
            return redactedDict
        } else if let array = value as? [Any] {
            return array.map { redactJSONValue($0) ?? $0 }
        } else {
            // Not a dictionary or array - return as is
            return value
        }
    }
    
    /// Attempts to redact sensitive data in UTF-8 text body using regex replacements.
    private static func redactTextBody(_ data: Data) -> Data? {
        guard let text = String(data: data, encoding: .utf8) else {
            return nil
        }
        
        // Define regex patterns and replacement
        let patterns = [
            // Bearer tokens (case-insensitive)
            #"(?i)bearer\s+[A-Za-z0-9._\-~+/]+=*"#,
            // API keys (case-insensitive)
            #"(?i)(x-api-key|api[-_]?key)\s*[:=]\s*[A-Za-z0-9._\-]{8,}"#,
            // Email addresses (case-insensitive, simple pattern)
            #"(?i)[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}"#
        ]
        
        var redactedText = text
        
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: []) {
                let range = NSRange(redactedText.startIndex..<redactedText.endIndex, in: redactedText)
                redactedText = regex.stringByReplacingMatches(in: redactedText, options: [], range: range, withTemplate: "[REDACTED]")
            }
        }
        
        return redactedText.data(using: .utf8)
    }
}
