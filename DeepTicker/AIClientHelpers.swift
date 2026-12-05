import Foundation

// MARK: - Shared JSON Parsing Utilities

enum AIClientHelpers {
    
    // MARK: - JSON Decoding
    
    static func decodeJSON<T: Decodable>(_ type: T.Type, from text: String) -> T? {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        
        // Try direct decoding
        if let data = text.data(using: .utf8),
           let decoded = try? decoder.decode(T.self, from: data) {
            return decoded
        }
        
        // Try stripped version
        let stripped = stripCodeFences(text)
        if let data = stripped.data(using: .utf8),
           let decoded = try? decoder.decode(T.self, from: data) {
            return decoded
        }
        
        // Try extracting largest JSON object
        if let json = largestJSONObject(in: text),
           let data = json.data(using: .utf8),
           let decoded = try? decoder.decode(T.self, from: data) {
            return decoded
        }
        
        return nil
    }
    
    // MARK: - Text Cleaning
    
    static func stripCodeFences(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        
        // Remove leading code fence
        if result.hasPrefix("```") {
            if let firstNewline = result.firstIndex(of: "\n") {
                result = String(result[result.index(after: firstNewline)...])
            } else {
                result = result.replacingOccurrences(of: "```", with: "")
            }
        }
        
        // Remove trailing code fence
        if result.hasSuffix("```"),
           let range = result.range(of: "```", options: .backwards) {
            result.removeSubrange(range)
        }
        
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    
    static func largestJSONObject(in text: String) -> String? {
        let chars = Array(text)
        var stack: [Int] = []
        var bestRange: (start: Int, end: Int)?
        
        for (index, char) in chars.enumerated() {
            if char == "{" {
                stack.append(index)
            } else if char == "}", let start = stack.popLast() {
                let currentLength = index - start
                if bestRange == nil || currentLength > (bestRange!.end - bestRange!.start) {
                    bestRange = (start, index)
                }
            }
        }
        
        guard let range = bestRange else { return nil }
        return String(chars[range.start...range.end])
    }
    
    // MARK: - Value Clamping
    
    static func clamp01to100(_ value: Double) -> Double {
        value <= 1 ? value * 100 : min(max(value, 0), 100)
    }
    
    // MARK: - Fallback Extraction
    
    static func extractConfidence(from text: String) -> Double {
        let pattern = "confidence_score\\D+(\\d{1,3})"
        if let match = text.range(of: pattern, options: .regularExpression) {
            let numStr = String(text[match])
                .components(separatedBy: CharacterSet.decimalDigits.inverted)
                .joined()
            if let value = Double(numStr) {
                return min(max(value, 0), 100)
            }
        }
        return 50.0
    }
    
    static func extractRisk(from text: String) -> String {
        for level in ["Low", "Medium", "High"] {
            if text.localizedCaseInsensitiveContains(level) {
                return level
            }
        }
        return "Medium"
    }
}

// MARK: - Shared Data Structures

extension AIClientHelpers {
    
    struct StockPredictionJSON: Codable {
        let direction: String?
        let confidence: Double
        let predictedChange: Double
        let profitLikelihood: Double?
        let gainPotential: Double?
        let upsideChance: Double?
    }
    
    struct MarketingBriefingJSON: Codable {
        let overview: String
        let keyDrivers: String
        let highlightsAndActivity: String
        let riskFactors: String
    }
    
    struct PortfolioInsightsJSON: Codable {
        let insights: Insights
        
        struct Insights: Codable {
            let confidenceScore: Double
            let riskLevel: String
        }
    }
}
