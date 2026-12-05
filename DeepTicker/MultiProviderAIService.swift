import Foundation
import SwiftUI
import Combine

/// Multi-provider AI service that routes requests to the appropriate AI provider client
@MainActor
class MultiProviderAIService: ObservableObject {
    @Published var isLoading = false
    @Published var lastUpdateTime: Date?
    @Published var lastError: Error?
    
    // MARK: - Stock Prediction
    
    func generateStockPrediction(
        for symbol: String,
        using provider: AIProvider,
        currentPrice: Double,
        previousClose: Double,
        quantity: Double,
        customPrompt: String? = nil
    ) async throws -> Models.EnhancedAIInsight? {
        #if DEBUG
        print("🔄 [MultiProviderAIService] Generating stock prediction for \(symbol) using \(provider.displayName)")
        #endif
        
        let client = try AIProviderClientFactory.makeClient(for: provider)
        let result = try await client.generateStockPrediction(
            for: symbol,
            currentPrice: currentPrice,
            previousClose: previousClose,
            quantity: quantity,
            prompt: customPrompt
        )
        
        #if DEBUG
        if result != nil {
            print("✅ [MultiProviderAIService] Successfully generated prediction for \(symbol)")
        } else {
            print("⚠️ [MultiProviderAIService] Prediction returned nil for \(symbol)")
        }
        #endif
        
        return result
    }
    
    // MARK: - Portfolio Insights
    
    func generatePortfolioInsights(
        for portfolio: [Models.AIStock],
        using provider: AIProvider,
        customPrompt: String? = nil
    ) async throws -> Models.PortfolioInsights? {
        guard !portfolio.isEmpty else {
            #if DEBUG
            print("⚠️ [MultiProviderAIService] Empty portfolio provided")
            #endif
            return nil
        }
        
        #if DEBUG
        print("🔄 [MultiProviderAIService] Generating portfolio insights using \(provider.displayName)")
        print("📊 [MultiProviderAIService] Portfolio symbols: \(portfolio.map { $0.symbol }.joined(separator: ", "))")
        #endif
        
        let client = try AIProviderClientFactory.makeClient(for: provider)
        let result = try await client.generatePortfolioInsights(for: portfolio, prompt: customPrompt)
        
        #if DEBUG
        print("✅ [MultiProviderAIService] Successfully generated portfolio insights")
        print("   Confidence: \(result.confidenceScore)%")
        print("   Risk Level: \(result.riskLevel)")
        #endif
        
        return result
    }
    
    // MARK: - Marketing Briefing
    
    func generateMarketingBriefing(
        for symbols: [String],
        using provider: AIProvider,
        customPrompt: String? = nil
    ) async throws -> DeepSeekManager.MarketingBriefing? {
        guard !symbols.isEmpty else {
            #if DEBUG
            print("⚠️ [MultiProviderAIService] Empty symbols list provided")
            #endif
            return nil
        }
        
        #if DEBUG
        print("🔄 [MultiProviderAIService] Generating marketing briefing using \(provider.displayName)")
        print("📊 [MultiProviderAIService] Symbols: \(symbols.joined(separator: ", "))")
        #endif
        
        do {
            let client = try AIProviderClientFactory.makeClient(for: provider)
            let result = try await client.generateMarketingBriefing(for: symbols, customPrompt: customPrompt)
            
            #if DEBUG
            if let briefing = result {
                print("✅ [MultiProviderAIService] Successfully generated marketing briefing")
                print("   Overview length: \(briefing.overview.count) chars")
                print("   Key Drivers length: \(briefing.keyDrivers.count) chars")
                print("   Highlights length: \(briefing.highlightsAndActivity.count) chars")
                print("   Risk Factors length: \(briefing.riskFactors.count) chars")
            } else {
                print("⚠️ [MultiProviderAIService] Marketing briefing returned nil")
            }
            #endif
            
            return result
            
        } catch Models.AIServiceError.missingAPIKey(let provider) {
            #if DEBUG
            print("❌ [MultiProviderAIService] Missing API key for \(provider.displayName)")
            #endif
            throw Models.AIServiceError.missingAPIKey(provider)
        }
    }
    
    // MARK: - Batch Operations
    
    func generateAllInsights(
        for portfolio: [Models.AIStock],
        symbols: [String],
        using provider: AIProvider,
        customPrompt: String? = nil
    ) async throws -> (
        portfolioInsights: Models.PortfolioInsights?,
        stockInsights: [String: Models.EnhancedAIInsight],
        marketingBriefing: DeepSeekManager.MarketingBriefing?
    ) {
        #if DEBUG
        print("🚀 [MultiProviderAIService] Generating all insights for \(symbols.count) symbols using \(provider.displayName)")
        #endif
        
        isLoading = true
        lastError = nil
        
        // Use actor-isolated storage for thread-safe access
        actor InsightsCollector {
            var portfolioInsights: Models.PortfolioInsights?
            var stockInsights: [String: Models.EnhancedAIInsight] = [:]
            var marketingBriefing: DeepSeekManager.MarketingBriefing?
            
            func setPortfolioInsights(_ insights: Models.PortfolioInsights) {
                portfolioInsights = insights
            }
            
            func addStockInsight(symbol: String, insight: Models.EnhancedAIInsight) {
                stockInsights[symbol] = insight
            }
            
            func setMarketingBriefing(_ briefing: DeepSeekManager.MarketingBriefing) {
                marketingBriefing = briefing
            }
            
            func getResults() -> (
                portfolioInsights: Models.PortfolioInsights?,
                stockInsights: [String: Models.EnhancedAIInsight],
                marketingBriefing: DeepSeekManager.MarketingBriefing?
            ) {
                (portfolioInsights, stockInsights, marketingBriefing)
            }
        }
        
        let collector = InsightsCollector()
        
        // Generate all insights in parallel
        await withTaskGroup(of: Void.self) { group in
            // Portfolio insights
            group.addTask {
                do {
                    if let insights = try await self.generatePortfolioInsights(
                        for: portfolio,
                        using: provider,
                        customPrompt: customPrompt
                    ) {
                        await collector.setPortfolioInsights(insights)
                    }
                } catch {
                    #if DEBUG
                    print("❌ [Batch] Portfolio insights failed: \(error)")
                    #endif
                }
            }
            
            // Stock insights
            for stock in portfolio {
                group.addTask {
                    do {
                        if let insight = try await self.generateStockPrediction(
                            for: stock.symbol,
                            using: provider,
                            currentPrice: stock.price,
                            previousClose: stock.price - stock.change,
                            quantity: 1.0,
                            customPrompt: customPrompt
                        ) {
                            await collector.addStockInsight(symbol: stock.symbol, insight: insight)
                        }
                    } catch {
                        #if DEBUG
                        print("❌ [Batch] Stock insight failed for \(stock.symbol): \(error)")
                        #endif
                    }
                }
            }
            
            // Marketing briefing
            group.addTask {
                do {
                    if let briefing = try await self.generateMarketingBriefing(
                        for: symbols,
                        using: provider,
                        customPrompt: customPrompt
                    ) {
                        await collector.setMarketingBriefing(briefing)
                    }
                } catch {
                    #if DEBUG
                    print("❌ [Batch] Marketing briefing failed: \(error)")
                    #endif
                }
            }
        }
        
        isLoading = false
        lastUpdateTime = Date()
        
        let results = await collector.getResults()
        
        #if DEBUG
        print("✅ [MultiProviderAIService] Batch generation complete:")
        print("   Portfolio Insights: \(results.portfolioInsights != nil ? "✓" : "✗")")
        print("   Stock Insights: \(results.stockInsights.count)/\(portfolio.count)")
        print("   Marketing Briefing: \(results.marketingBriefing != nil ? "✓" : "✗")")
        #endif
        
        return results
    }
}
