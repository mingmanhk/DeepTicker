import SwiftUI
import Combine

/// Diagnostic view to test all AI providers and debug issues
@MainActor
struct AIProviderDiagnosticView: View {
    @StateObject private var tester = AIProviderTester()
    @ObservedObject private var configManager = SecureConfigurationManager.shared
    @State private var selectedProvider: AIProvider = .deepSeek
    @State private var testSymbol = "AAPL"
    @State private var showResults = false
    
    var body: some View {
        NavigationStack {
            List {
                providerSelectionSection
                testConfigurationSection
                testButtonsSection
                
                if showResults {
                    resultsSection
                }
            }
            .navigationTitle("AI Provider Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    
    private var providerSelectionSection: some View {
        Section("Select Provider to Test") {
            Picker("AI Provider", selection: $selectedProvider) {
                ForEach([AIProvider.deepSeek, .openAI, .qwen, .openRouter], id: \.self) { provider in
                    HStack {
                        Text(provider.displayName)
                        Spacer()
                        if configManager.isAPIKeyValid(for: provider) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(.green)
                        } else {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.red)
                        }
                    }
                    .tag(provider)
                }
            }
            .pickerStyle(.menu)
            
            // API Key Status
            HStack {
                Text("API Key Status")
                    .foregroundStyle(.secondary)
                Spacer()
                if configManager.isAPIKeyValid(for: selectedProvider) {
                    Label("Valid", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } else {
                    Label("Missing", systemImage: "xmark.circle.fill")
                        .foregroundStyle(.red)
                }
            }
            
            if !configManager.isAPIKeyValid(for: selectedProvider) {
                Text("⚠️ Configure API key in Settings first")
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
        }
    }
    
    private var testConfigurationSection: some View {
        Section("Test Configuration") {
            HStack {
                Text("Test Symbol")
                TextField("AAPL", text: $testSymbol)
                    .textInputAutocapitalization(.characters)
                    .multilineTextAlignment(.trailing)
            }
            
            Text("Will test: Portfolio Insights, Stock Prediction, Marketing Briefing")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
    
    private var testButtonsSection: some View {
        Section {
            Button {
                Task {
                    showResults = true
                    await tester.testProvider(selectedProvider, symbol: testSymbol)
                }
            } label: {
                HStack {
                    if tester.isTesting {
                        ProgressView()
                            .scaleEffect(0.8)
                    }
                    Text(tester.isTesting ? "Testing..." : "Run Full Test")
                        .frame(maxWidth: .infinity)
                }
            }
            .disabled(tester.isTesting || !configManager.isAPIKeyValid(for: selectedProvider))
            
            Button("Print to Console") {
                tester.printDetailedDiagnostics(for: selectedProvider)
            }
            .foregroundStyle(.blue)
        }
    }
    
    private var resultsSection: some View {
        Section("Test Results") {
            // Portfolio Insights
            TestResultRow(
                title: "Portfolio Insights",
                status: tester.portfolioInsightsStatus,
                details: tester.portfolioInsightsDetails
            )
            
            // Stock Prediction
            TestResultRow(
                title: "Stock Prediction",
                status: tester.stockPredictionStatus,
                details: tester.stockPredictionDetails
            )
            
            // Marketing Briefing
            TestResultRow(
                title: "Marketing Briefing",
                status: tester.marketingBriefingStatus,
                details: tester.marketingBriefingDetails
            )
            
            // Overall Summary
            if let summary = tester.overallSummary {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Summary")
                        .font(.headline)
                    Text(summary)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
    }
}

struct TestResultRow: View {
    let title: String
    let status: TestStatus
    let details: String?
    
    @State private var isExpanded = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                statusIcon
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                Spacer()
                if details != nil {
                    Button {
                        isExpanded.toggle()
                    } label: {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.caption)
                    }
                }
            }
            
            if isExpanded, let details = details {
                Text(details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 28)
            }
        }
    }
    
    @ViewBuilder
    private var statusIcon: some View {
        switch status {
        case .notTested:
            Image(systemName: "circle")
                .foregroundStyle(.secondary)
        case .testing:
            ProgressView()
                .scaleEffect(0.7)
        case .success:
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        case .failure:
            Image(systemName: "xmark.circle.fill")
                .foregroundStyle(.red)
        case .warning:
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
        }
    }
}

enum TestStatus {
    case notTested
    case testing
    case success
    case failure
    case warning
}

@MainActor
class AIProviderTester: ObservableObject {
    @Published var isTesting = false
    @Published var portfolioInsightsStatus: TestStatus = .notTested
    @Published var stockPredictionStatus: TestStatus = .notTested
    @Published var marketingBriefingStatus: TestStatus = .notTested
    
    @Published var portfolioInsightsDetails: String?
    @Published var stockPredictionDetails: String?
    @Published var marketingBriefingDetails: String?
    @Published var overallSummary: String?
    
    private let aiService = MultiProviderAIService()
    
    func testProvider(_ provider: AIProvider, symbol: String) async {
        print("\n" + String(repeating: "=", count: 70))
        print("🧪 TESTING AI PROVIDER: \(provider.displayName)")
        print(String(repeating: "=", count: 70))
        
        isTesting = true
        
        // Reset statuses
        portfolioInsightsStatus = .testing
        stockPredictionStatus = .testing
        marketingBriefingStatus = .testing
        
        portfolioInsightsDetails = nil
        stockPredictionDetails = nil
        marketingBriefingDetails = nil
        
        var successCount = 0
        var failureCount = 0
        
        // Test 1: Portfolio Insights
        print("\n📊 TEST 1: Portfolio Insights")
        print(String(repeating: "-", count: 70))
        do {
            let testPortfolio = [
                Models.AIStock(symbol: symbol, price: 150.0, change: 2.5, changePercent: 1.7)
            ]
            
            if let insights = try await aiService.generatePortfolioInsights(
                for: testPortfolio,
                using: provider
            ) {
                portfolioInsightsStatus = .success
                portfolioInsightsDetails = "✅ Success\nConfidence: \(insights.confidenceScore)%\nRisk: \(insights.riskLevel)"
                successCount += 1
                print("✅ Portfolio Insights: SUCCESS")
            } else {
                portfolioInsightsStatus = .warning
                portfolioInsightsDetails = "⚠️ Returned nil"
                print("⚠️ Portfolio Insights: WARNING - Returned nil")
            }
        } catch {
            portfolioInsightsStatus = .failure
            portfolioInsightsDetails = "❌ Error: \(error.localizedDescription)"
            failureCount += 1
            print("❌ Portfolio Insights: FAILED - \(error.localizedDescription)")
        }
        
        // Test 2: Stock Prediction
        print("\n📈 TEST 2: Stock Prediction")
        print(String(repeating: "-", count: 70))
        do {
            if let prediction = try await aiService.generateStockPrediction(
                for: symbol,
                using: provider,
                currentPrice: 150.0,
                previousClose: 147.5,
                quantity: 10.0
            ) {
                stockPredictionStatus = .success
                stockPredictionDetails = "✅ Success\nConfidence: \(prediction.marketSignal.profitConfidenceScore)%\nProfit Likelihood: \(prediction.marketSignal.todaysProfitLikelihood)%"
                successCount += 1
                print("✅ Stock Prediction: SUCCESS")
            } else {
                stockPredictionStatus = .warning
                stockPredictionDetails = "⚠️ Returned nil"
                print("⚠️ Stock Prediction: WARNING - Returned nil")
            }
        } catch {
            stockPredictionStatus = .failure
            stockPredictionDetails = "❌ Error: \(error.localizedDescription)"
            failureCount += 1
            print("❌ Stock Prediction: FAILED - \(error.localizedDescription)")
        }
        
        // Test 3: Marketing Briefing
        print("\n📋 TEST 3: Marketing Briefing")
        print(String(repeating: "-", count: 70))
        do {
            if let briefing = try await aiService.generateMarketingBriefing(
                for: [symbol],
                using: provider
            ) {
                marketingBriefingStatus = .success
                marketingBriefingDetails = "✅ Success\nOverview: \(briefing.overview.prefix(100))..."
                successCount += 1
                print("✅ Marketing Briefing: SUCCESS")
            } else {
                marketingBriefingStatus = .warning
                marketingBriefingDetails = "⚠️ Returned nil"
                print("⚠️ Marketing Briefing: WARNING - Returned nil")
            }
        } catch {
            marketingBriefingStatus = .failure
            marketingBriefingDetails = "❌ Error: \(error.localizedDescription)"
            failureCount += 1
            print("❌ Marketing Briefing: FAILED - \(error.localizedDescription)")
        }
        
        // Summary
        print("\n" + String(repeating: "=", count: 70))
        print("📊 TEST SUMMARY FOR \(provider.displayName)")
        print(String(repeating: "=", count: 70))
        print("✅ Passed: \(successCount)/3")
        print("❌ Failed: \(failureCount)/3")
        print(String(repeating: "=", count: 70) + "\n")
        
        overallSummary = "\(successCount)/3 tests passed"
        if failureCount > 0 {
            overallSummary! += " • \(failureCount) failed"
        }
        
        isTesting = false
    }
    
    func printDetailedDiagnostics(for provider: AIProvider) {
        let configManager = SecureConfigurationManager.shared
        
        print("\n" + String(repeating: "=", count: 70))
        print("🔍 DETAILED DIAGNOSTICS: \(provider.displayName)")
        print(String(repeating: "=", count: 70))
        
        print("\n📋 CONFIGURATION:")
        print("   Provider: \(provider.displayName)")
        print("   API Key Valid: \(configManager.isAPIKeyValid(for: provider))")
        print("   API Key Exists: \(configManager.getAPIKey(for: provider) != nil)")
        
        print("\n🌐 ENDPOINTS:")
        switch provider {
        case .openAI:
            print("   URL: https://api.openai.com/v1/chat/completions")
            print("   Model: gpt-4o-mini")
        case .qwen:
            print("   URL: https://dashscope.aliyuncs.com/compatible-mode/v1/chat/completions")
            print("   Model: qwen2.5-72b-instruct")
        case .openRouter:
            print("   URL: https://openrouter.ai/api/v1/chat/completions")
            print("   Model: openai/gpt-4o-mini")
        case .deepSeek:
            print("   URL: https://api.deepseek.com/v1/chat/completions")
            print("   Model: deepseek-chat")
        }
        
        print("\n💡 TROUBLESHOOTING:")
        if !configManager.isAPIKeyValid(for: provider) {
            print("   ❌ API Key is missing or invalid")
            print("   → Go to Settings → AI Settings")
            print("   → Add valid API key for \(provider.displayName)")
        } else {
            print("   ✅ API Key is configured")
            print("   → Run 'Full Test' to check connectivity")
        }
        
        print(String(repeating: "=", count: 70) + "\n")
    }
}

#Preview {
    AIProviderDiagnosticView()
}
