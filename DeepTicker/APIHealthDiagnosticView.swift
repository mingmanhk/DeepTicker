import SwiftUI

/// Diagnostic view to check API configuration and health
@MainActor
struct APIHealthDiagnosticView: View {
    @StateObject private var configManager = SecureConfigurationManager.shared
    @StateObject private var multiSourceAPI = MultiSourceFinanceAPI.shared
    @State private var testResults: [String: TestResult] = [:]
    @State private var isTesting = false
    
    enum TestResult {
        case notTested
        case testing
        case success(String)
        case failure(String)
        
        var color: Color {
            switch self {
            case .notTested: return .gray
            case .testing: return .blue
            case .success: return .green
            case .failure: return .red
            }
        }
        
        var icon: String {
            switch self {
            case .notTested: return "circle"
            case .testing: return "clock"
            case .success: return "checkmark.circle.fill"
            case .failure: return "xmark.circle.fill"
            }
        }
        
        var message: String {
            switch self {
            case .notTested: return "Not tested yet"
            case .testing: return "Testing..."
            case .success(let msg): return msg
            case .failure(let msg): return msg
            }
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                Section("API Configuration") {
                    apiKeyStatus(
                        title: "Yahoo Finance API Key",
                        key: configManager.yahooFinanceAPIKey,
                        service: "RapidAPI"
                    )
                    
                    apiKeyStatus(
                        title: "Alpha Vantage API Key",
                        key: configManager.alphaVantageAPIKey,
                        service: "Alpha Vantage"
                    )
                    
                    apiKeyStatus(
                        title: "DeepSeek API Key",
                        key: configManager.deepSeekAPIKey,
                        service: "DeepSeek"
                    )
                }
                
                Section("Service Health Tests") {
                    testResultRow(
                        title: "Yahoo Finance (AAPL)",
                        testKey: "yahoo",
                        result: testResults["yahoo"] ?? .notTested
                    )
                    
                    testResultRow(
                        title: "Alpha Vantage (AAPL)",
                        testKey: "alpha",
                        result: testResults["alpha"] ?? .notTested
                    )
                    
                    testResultRow(
                        title: "Multi-Source API (AAPL)",
                        testKey: "multi",
                        result: testResults["multi"] ?? .notTested
                    )
                }
                
                Section("Actions") {
                    Button {
                        Task { await runAllTests() }
                    } label: {
                        HStack {
                            if isTesting {
                                ProgressView()
                                    .scaleEffect(0.8)
                            } else {
                                Image(systemName: "play.circle.fill")
                            }
                            Text("Run All Tests")
                        }
                    }
                    .disabled(isTesting)
                    
                    Button("Open Settings") {
                        // Navigation to settings would go here
                    }
                    .foregroundStyle(.blue)
                }
                
                Section("Recommendations") {
                    recommendationsView
                }
            }
            .navigationTitle("API Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
    
    private func apiKeyStatus(title: String, key: String, service: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.headline)
                Spacer()
                if key.isEmpty {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.red)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                }
            }
            
            HStack {
                Text("Service:")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(service)
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
            
            if key.isEmpty {
                Text("⚠️ No API key configured")
                    .font(.caption)
                    .foregroundStyle(.red)
            } else {
                let masked = key.count >= 4 ? "***" + key.suffix(4) : "***" + key
                Text("Key: \(masked)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
    
    private func testResultRow(title: String, testKey: String, result: TestResult) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: result.icon)
                    .foregroundStyle(result.color)
                Text(title)
                    .font(.headline)
                Spacer()
            }
            
            Text(result.message)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }
    
    private var recommendationsView: some View {
        Group {
            if configManager.yahooFinanceAPIKey.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text("Yahoo Finance API Key Missing")
                            .font(.headline)
                    }
                    
                    Text("Yahoo Finance is the primary data source. Without it, the app will fall back to Alpha Vantage (slower) or cached data.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    Link("Get RapidAPI Key →", destination: URL(string: "https://rapidapi.com/apidojo/api/yahoo-finance1")!)
                        .font(.caption)
                        .foregroundStyle(.blue)
                }
            }
            
            if !configManager.yahooFinanceAPIKey.isEmpty && !configManager.deepSeekAPIKey.isEmpty {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text("All critical APIs configured!")
                        .font(.headline)
                        .foregroundStyle(.green)
                }
            }
        }
    }
    
    private func runAllTests() async {
        isTesting = true
        
        // Test Yahoo Finance
        testResults["yahoo"] = .testing
        do {
            let yahoo = YahooFinanceService()
            let result = try await yahoo.fetchStockPrice(symbol: "AAPL")
            testResults["yahoo"] = .success("✅ Price: $\(String(format: "%.2f", result.currentPrice))")
        } catch {
            testResults["yahoo"] = .failure("❌ \(error.localizedDescription)")
        }
        
        // Test Alpha Vantage
        testResults["alpha"] = .testing
        do {
            let alpha = AlphaVantageService()
            let result = try await alpha.fetchStockPrice(symbol: "AAPL")
            testResults["alpha"] = .success("✅ Price: $\(String(format: "%.2f", result.currentPrice))")
        } catch {
            testResults["alpha"] = .failure("❌ \(error.localizedDescription)")
        }
        
        // Test Multi-Source API
        testResults["multi"] = .testing
        do {
            let result = try await multiSourceAPI.fetchStockPrice(symbol: "AAPL")
            testResults["multi"] = .success("✅ Price: $\(String(format: "%.2f", result.currentPrice)) from \(result.dataSource.displayName)")
        } catch {
            testResults["multi"] = .failure("❌ \(error.localizedDescription)")
        }
        
        isTesting = false
    }
}

#Preview {
    APIHealthDiagnosticView()
}
