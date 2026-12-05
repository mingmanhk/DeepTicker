import Foundation

struct OpenAIClient: AIProviderClient {
    // MARK: - Configuration
    private var apiKey: String? { 
        SecureConfigurationManager.shared.getAPIKey(for: .openAI) 
    }
    private let endpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
    private let defaultModel = "gpt-4o-mini"

    func generatePortfolioInsights(for portfolio: [Models.AIStock], prompt: String?) async throws -> Models.PortfolioInsights {
        guard let key = apiKey else { 
            throw Models.AIServiceError.missingAPIKey(.openAI) 
        }
        
        let systemPrompt = SecureConfigurationManager.shared.getPromptTemplate(for: .portfolio)
        let symbols = portfolio.map { $0.symbol }.joined(separator: ", ")
        
        // Improved prompt to ensure valid JSON response matching our decoding expectation
        let userContent = """
        Analyze portfolio: [\(symbols)]. 
        Return ONLY a JSON object with this structure:
        {
          "insights": {
            "confidence_score": 75.0,
            "risk_level": "Medium"
          }
        }
        """
        
        let content = try await HTTPModelAPI.postChat(
            url: endpoint,
            apiKey: key,
            model: defaultModel,
            systemPrompt: systemPrompt,
            userContent: userContent
        )
        
        // Define exact structure matching the prompt requirement
        struct PortfolioResponse: Codable {
            struct Insights: Codable {
                let confidenceScore: Double
                let riskLevel: String
                
                // Handle snake_case manually or via decoder strategy, but here we use manual keys for safety
                enum CodingKeys: String, CodingKey {
                    case confidenceScore = "confidence_score"
                    case riskLevel = "risk_level"
                }
            }
            let insights: Insights
        }
        
        // Try to parse structured response
        if let parsed = AIClientHelpers.decodeJSON(PortfolioResponse.self, from: content) {
            let confidence = min(max(parsed.insights.confidenceScore, 0), 100)
            let risk = parsed.insights.riskLevel
            return Models.PortfolioInsights(
                provider: .openAI,
                confidenceScore: confidence,
                riskLevel: risk,
                summary: "OpenAI portfolio analysis for \(portfolio.count) stocks.",
                keyInsights: ["AI Analysis Confidence: \(Int(confidence))%", "Risk Assessment: \(risk)"],
                timestamp: Date()
            )
        }
        
        // Fallback to text extraction if JSON parsing fails
        #if DEBUG
        print("[OpenAI] Failed to parse insights JSON. Raw content:\n\(content)")
        #endif
        
        let confidence = extractConfidence(from: content)
        let risk = extractRisk(from: content)
        
        return Models.PortfolioInsights(
            provider: .openAI,
            confidenceScore: confidence,
            riskLevel: risk,
            summary: "OpenAI portfolio analysis (fallback parsing)",
            keyInsights: ["Estimated Confidence: \(Int(confidence))%"],
            timestamp: Date()
        )
    }

    func generateStockPrediction(for symbol: String, currentPrice: Double, previousClose: Double, quantity: Double, prompt: String?) async throws -> Models.EnhancedAIInsight? {
        guard let key = apiKey else { throw Models.AIServiceError.missingAPIKey(.openAI) }
        let systemPrompt = SecureConfigurationManager.shared.getPromptTemplate(for: .prediction)
        
        // Updated prompt to be more explicit about field names and types
        let userContent = """
        Analyze \(symbol) stock (Current: $\(currentPrice), Prev Close: $\(previousClose)).
        
        Return ONLY a JSON object with these exact fields:
        {
          "direction": "up",
          "confidence": 75.0,
          "predicted_change": 2.5,
          "profit_likelihood": 70.0,
          "gain_potential": 65.0,
          "upside_chance": 68.0
        }
        Ensure all percentage values are numbers between 0 and 100.
        """
        
        print("📤 [OpenAI] Requesting prediction for \(symbol)")
        let content = try await HTTPModelAPI.postChat(url: endpoint, apiKey: key, model: defaultModel, systemPrompt: systemPrompt, userContent: userContent)
        print("📥 [OpenAI] Raw response for \(symbol):\n\(content)")
        
        let parsed = parseStockJSON(from: content)
        guard let p = parsed else {
            print("❌ [OpenAI] Failed to parse JSON for \(symbol)")
            return nil
        }
        
        print("✅ [OpenAI] Successfully parsed prediction for \(symbol): confidence=\(p.confidence)")
        
        let signal = Models.AIMarketSignalData(
            todaysProfitLikelihood: clamp01to100(p.profitLikelihood ?? p.confidence),
            forecastedGainPotential: clamp01to100(p.gainPotential ?? abs(p.predictedChange) * 10),
            profitConfidenceScore: clamp01to100(p.confidence),
            projectedUpsideChance: clamp01to100(p.upsideChance ?? p.confidence)
        )
        return Models.EnhancedAIInsight(symbol: symbol, marketSignal: signal, technicalIndicators: nil, volumeAnalysis: nil, sentimentAnalysis: nil, riskFactors: ["OpenAI reasoning"], timestamp: Date(), provider: .openAI)
    }

    func generateMarketingBriefing(for symbols: [String], customPrompt: String?) async throws -> DeepSeekManager.MarketingBriefing? {
        guard let key = apiKey else {
            print("❌ [OpenAI] Missing API key for marketing briefing")
            throw Models.AIServiceError.missingAPIKey(.openAI)
        }
        
        print("📤 [OpenAI] Generating marketing briefing for: \(symbols.joined(separator: ", "))")
        
        let systemPrompt = customPrompt ?? SecureConfigurationManager.shared.getPromptTemplate(for: .portfolio)
        let userContent = """
        Create a comprehensive marketing briefing for these stocks: \(symbols.joined(separator: ", ")).
        
        Return ONLY a JSON object with these exact fields:
        {
          "overview": "Overall market situation and portfolio outlook",
          "keyDrivers": "Main factors driving performance",
          "highlightsAndActivity": "Notable highlights and recent activity",
          "riskFactors": "Key risks to be aware of"
        }
        """
        
        let content = try await HTTPModelAPI.postChat(url: endpoint, apiKey: key, model: defaultModel, systemPrompt: systemPrompt, userContent: userContent)
        
        print("📥 [OpenAI] Received marketing briefing response: \(content.count) characters")
        
        guard let briefing = parseBriefing(from: content) else {
            print("❌ [OpenAI] Failed to parse marketing briefing JSON")
            #if DEBUG
            print("📄 [OpenAI] Raw response:\n\(content)")
            #endif
            return nil
        }
        
        print("✅ [OpenAI] Successfully parsed marketing briefing")
        return briefing
    }

    // MARK: - Parsing Helpers

    private func extractConfidence(from text: String) -> Double {
        AIClientHelpers.extractConfidence(from: text)
    }

    private func extractRisk(from text: String) -> String {
        AIClientHelpers.extractRisk(from: text)
    }

    private struct StockJSON: Codable {
        let direction: String?
        let confidence: Double
        let predictedChange: Double
        let profitLikelihood: Double?
        let gainPotential: Double?
        let upsideChance: Double?
        
        enum CodingKeys: String, CodingKey {
            case direction
            case confidence
            case predictedChange = "predicted_change"
            case profitLikelihood = "profit_likelihood"
            case gainPotential = "gain_potential"
            case upsideChance = "upside_chance"
        }
    }

    private func parseStockJSON(from text: String) -> StockJSON? {
        return AIClientHelpers.decodeJSON(StockJSON.self, from: text)
    }

    private func parseBriefing(from text: String) -> DeepSeekManager.MarketingBriefing? {
        struct BriefingJSON: Codable {
            let overview: String
            let keyDrivers: String
            let highlightsAndActivity: String
            let riskFactors: String
            
            // Allow for alternate keys just in case
            enum CodingKeys: String, CodingKey {
                case overview
                case keyDrivers = "key_drivers" 
                case highlightsAndActivity = "highlights_and_activity"
                case riskFactors = "risk_factors"
            }
            
            // Also handle camelCase keys if provided
            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                overview = try container.decode(String.self, forKey: .overview)
                
                // Try snake_case first, then manual fallback if needed (though decoder helper usually handles this)
                if let val = try? container.decode(String.self, forKey: .keyDrivers) { keyDrivers = val }
                else { 
                    // Manual key check for camelCase if standard decoding failed
                    let c = try decoder.container(keyedBy: CamelKeys.self)
                    keyDrivers = try c.decodeIfPresent(String.self, forKey: .keyDrivers) ?? ""
                }
                
                if let val = try? container.decode(String.self, forKey: .highlightsAndActivity) { highlightsAndActivity = val }
                else {
                    let c = try decoder.container(keyedBy: CamelKeys.self)
                    highlightsAndActivity = try c.decodeIfPresent(String.self, forKey: .highlightsAndActivity) ?? ""
                }
                
                if let val = try? container.decode(String.self, forKey: .riskFactors) { riskFactors = val }
                else {
                    let c = try decoder.container(keyedBy: CamelKeys.self)
                    riskFactors = try c.decodeIfPresent(String.self, forKey: .riskFactors) ?? ""
                }
            }
            
            enum CamelKeys: String, CodingKey {
                case keyDrivers, highlightsAndActivity, riskFactors
            }
        }
        
        guard let brief = AIClientHelpers.decodeJSON(BriefingJSON.self, from: text) else {
            return nil
        }
        
        return DeepSeekManager.MarketingBriefing(
            overview: brief.overview,
            keyDrivers: brief.keyDrivers,
            highlightsAndActivity: brief.highlightsAndActivity,
            riskFactors: brief.riskFactors,
            timestamp: Date()
        )
    }
    
    private func clamp01to100(_ value: Double) -> Double {
        AIClientHelpers.clamp01to100(value)
    }
}
