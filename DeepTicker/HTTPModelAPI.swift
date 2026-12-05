import Foundation

struct ChatMessage: Codable {
    let role: String
    let content: String
}

struct ChatRequest: Codable {
    let model: String
    let messages: [ChatMessage]
    let temperature: Double?
}

struct ChatChoice: Codable {
    struct Message: Codable {
        let role: String
        let content: String
    }
    let message: Message
}

struct ChatResponse: Codable {
    let choices: [ChatChoice]
}

enum HTTPModelAPI {
    static func postChat(
        url: URL,
        apiKey: String,
        model: String,
        systemPrompt: String,
        userContent: String,
        temperature: Double = 0.3
    ) async throws -> String {
        // Validate API key
        guard !apiKey.isEmpty, !apiKey.contains("YOUR_API_KEY"), !apiKey.contains("sk-proj-") else {
            print("❌ [HTTPModelAPI] Invalid or placeholder API key detected")
            throw NSError(domain: "HTTPModelAPI", code: 401, userInfo: [
                NSLocalizedDescriptionKey: "Invalid API key. Please configure a valid API key in Settings."
            ])
        }
        
        let reqBody = ChatRequest(
            model: model,
            messages: [
                .init(role: "system", content: systemPrompt),
                .init(role: "user", content: userContent)
            ],
            temperature: temperature
        )
        
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 30 // 30 second timeout
        
        do {
            request.httpBody = try JSONEncoder().encode(reqBody)
        } catch {
            print("❌ [HTTPModelAPI] Failed to encode request: \(error)")
            throw error
        }
        
        print("🚀 [HTTPModelAPI] Sending request to \(url.host ?? "unknown") with model \(model)")
        
        let (data, response) = try await URLSession.shared.data(for: request)
        
        // Check HTTP status code
        guard let httpResponse = response as? HTTPURLResponse else {
            print("❌ [HTTPModelAPI] Invalid response type")
            throw NSError(domain: "HTTPModelAPI", code: -1, userInfo: [
                NSLocalizedDescriptionKey: "Invalid response from server"
            ])
        }
        
        print("📡 [HTTPModelAPI] Response status: \(httpResponse.statusCode) for \(url.host ?? "unknown")")
        
        // Handle different status codes
        switch httpResponse.statusCode {
        case 200...299:
            // Success - continue processing
            break
            
        case 401:
            if let errorString = String(data: data, encoding: .utf8) {
                print("❌ [HTTPModelAPI] Authentication error: \(errorString)")
            }
            throw NSError(domain: "HTTPModelAPI", code: 401, userInfo: [
                NSLocalizedDescriptionKey: "Invalid API key. Please check your API key in Settings."
            ])
            
        case 429:
            if let errorString = String(data: data, encoding: .utf8) {
                print("❌ [HTTPModelAPI] Rate limit error: \(errorString)")
            }
            throw NSError(domain: "HTTPModelAPI", code: 429, userInfo: [
                NSLocalizedDescriptionKey: "Rate limit exceeded. Please try again later."
            ])
            
        case 500...599:
            if let errorString = String(data: data, encoding: .utf8) {
                print("❌ [HTTPModelAPI] Server error: \(errorString)")
            }
            throw NSError(domain: "HTTPModelAPI", code: httpResponse.statusCode, userInfo: [
                NSLocalizedDescriptionKey: "Server error. Please try again later."
            ])
            
        default:
            if let errorString = String(data: data, encoding: .utf8) {
                print("❌ [HTTPModelAPI] Error response (\(httpResponse.statusCode)): \(errorString)")
            }
            throw NSError(domain: "HTTPModelAPI", code: httpResponse.statusCode, userInfo: [
                NSLocalizedDescriptionKey: "API request failed with status \(httpResponse.statusCode)"
            ])
        }
        
        // Log response data for debugging
        if let responseString = String(data: data, encoding: .utf8) {
            print("📥 [HTTPModelAPI] Response data length: \(responseString.count) characters")
            #if DEBUG
            if responseString.count < 2000 {
                print("📥 [HTTPModelAPI] Response: \(responseString)")
            }
            #endif
        }
        
        // Decode response
        do {
            let decoded = try JSONDecoder().decode(ChatResponse.self, from: data)
            let content = decoded.choices.first?.message.content ?? ""
            
            if content.isEmpty {
                print("⚠️ [HTTPModelAPI] Empty response content from API")
                throw NSError(domain: "HTTPModelAPI", code: -2, userInfo: [
                    NSLocalizedDescriptionKey: "API returned empty response"
                ])
            }
            
            print("✅ [HTTPModelAPI] Successfully received \(content.count) characters")
            return content
            
        } catch {
            print("❌ [HTTPModelAPI] Failed to decode response: \(error)")
            if let responseString = String(data: data, encoding: .utf8) {
                print("📄 [HTTPModelAPI] Raw response: \(responseString)")
            }
            throw NSError(domain: "HTTPModelAPI", code: -3, userInfo: [
                NSLocalizedDescriptionKey: "Failed to parse API response: \(error.localizedDescription)"
            ])
        }
    }
}
