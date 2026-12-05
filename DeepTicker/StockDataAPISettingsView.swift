// StockDataAPISettingsView.swift
// Settings view for managing stock data API keys (Yahoo Finance and Alpha Vantage)

import SwiftUI

struct StockDataAPISettingsView: View {
    @ObservedObject var configManager = SecureConfigurationManager.shared
    @StateObject private var multiSourceAPI = MultiSourceFinanceAPI.shared
    
    @State private var yahooFinanceKey = ""
    @State private var alphaVantageKey = ""
    @State private var showingYahooKeyHelp = false
    @State private var showingAlphaKeyHelp = false
    @State private var isTestingServices = false
    @State private var testResults: [String: Bool] = [:]
    
    var body: some View {
        List {
            // Overview Section
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "chart.line.uptrend.xyaxis")
                            .font(.title2)
                            .foregroundColor(.blue)
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Stock Data Sources")
                                .font(.headline)
                            Text("Configure your stock price data APIs")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    if let lastSource = multiSourceAPI.lastDataSource {
                        HStack {
                            Text("Currently Using:")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(lastSource.emoji + " " + lastSource.displayName)
                                .font(.caption)
                                .fontWeight(.semibold)
                                .foregroundColor(.blue)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.vertical, 4)
            }
            
            // Yahoo Finance Section (Primary)
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    // Header
                    HStack {
                        ZStack {
                            Circle()
                                .fill(Color.purple.opacity(0.1))
                                .frame(width: 40, height: 40)
                            Text("1")
                                .font(.caption)
                                .fontWeight(.bold)
                                .foregroundColor(.purple)
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("🟣 Yahoo Finance")
                                    .font(.headline)
                                
                                if configManager.isYahooFinanceKeyValid {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                        .font(.caption)
                                }
                            }
                            
                            Text("Primary data source (via RapidAPI)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        if let health = multiSourceAPI.serviceHealth[.yahooFinance] {
                            Circle()
                                .fill(health ? Color.green : Color.red)
                                .frame(width: 8, height: 8)
                        }
                    }
                    
                    // API Key Input
                    VStack(alignment: .leading, spacing: 8) {
                        Label("RapidAPI Key", systemImage: "key.fill")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                        SecureField("Enter your RapidAPI key", text: $yahooFinanceKey)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: yahooFinanceKey) { _, newValue in
                                configManager.updateYahooFinanceAPIKey(newValue)
                            }
                        
                        if !yahooFinanceKey.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: yahooFinanceKey.count >= 30 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .foregroundColor(yahooFinanceKey.count >= 30 ? .green : .orange)
                                Text(yahooFinanceKey.count >= 30 ? "Key looks valid" : "RapidAPI keys are usually 50+ characters")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    
                    // Benefits
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Fast & reliable", systemImage: "bolt.fill")
                        Label("Batch fetching support", systemImage: "square.stack.3d.up.fill")
                        Label("Comprehensive data", systemImage: "chart.bar.fill")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                    
                    // Get API Key Button
                    Button(action: { showingYahooKeyHelp = true }) {
                        HStack {
                            Image(systemName: "questionmark.circle.fill")
                            Text("How to get RapidAPI key")
                        }
                        .font(.caption)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .background(Color.purple.opacity(0.1))
                        .foregroundColor(.purple)
                        .cornerRadius(8)
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text("Primary Source")
            }
            
            // Alpha Vantage Section (Secondary)
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    // Header
                    HStack {
                        ZStack {
                            Circle()
                                .fill(Color.green.opacity(0.1))
                                .frame(width: 40, height: 40)
                            Text("2")
                                .font(.caption)
                                .fontWeight(.bold)
                                .foregroundColor(.green)
                        }
                        
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("🟢 Alpha Vantage")
                                    .font(.headline)
                                
                                if configManager.isAlphaVantageKeyValid {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundColor(.green)
                                        .font(.caption)
                                }
                            }
                            
                            Text("Fallback data source")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        if let health = multiSourceAPI.serviceHealth[.alphaVantage] {
                            Circle()
                                .fill(health ? Color.green : Color.red)
                                .frame(width: 8, height: 8)
                        }
                    }
                    
                    // API Key Input
                    VStack(alignment: .leading, spacing: 8) {
                        Label("API Key", systemImage: "key.fill")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                        
                        SecureField("Enter your Alpha Vantage API key", text: $alphaVantageKey)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .onChange(of: alphaVantageKey) { _, newValue in
                                configManager.updateAlphaVantageAPIKey(newValue)
                            }
                        
                        if !alphaVantageKey.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: alphaVantageKey.count >= 16 ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .foregroundColor(alphaVantageKey.count >= 16 ? .green : .orange)
                                Text(alphaVantageKey.count >= 16 ? "Key looks valid" : "Alpha Vantage keys are usually 16+ characters")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                        }
                    }
                    
                    // Get API Key Button
                    Button(action: { showingAlphaKeyHelp = true }) {
                        HStack {
                            Image(systemName: "questionmark.circle.fill")
                            Text("How to get Alpha Vantage key")
                        }
                        .font(.caption)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 12)
                        .background(Color.green.opacity(0.1))
                        .foregroundColor(.green)
                        .cornerRadius(8)
                    }
                }
                .padding(.vertical, 8)
            } header: {
                Text("Secondary Source (Fallback)")
            } footer: {
                Text("Alpha Vantage is used automatically when Yahoo Finance is unavailable")
            }
            
            // Test Services Section
            Section {
                Button(action: testServices) {
                    HStack {
                        if isTestingServices {
                            ProgressView()
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "checkmark.shield.fill")
                        }
                        Text(isTestingServices ? "Testing..." : "Test All Services")
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(isTestingServices ? Color.gray.opacity(0.1) : Color.blue.opacity(0.1))
                    .foregroundColor(isTestingServices ? .gray : .blue)
                    .cornerRadius(10)
                }
                .disabled(isTestingServices)
                .buttonStyle(.plain)
                
                if !testResults.isEmpty {
                    ForEach(testResults.keys.sorted(), id: \.self) { key in
                        HStack {
                            Image(systemName: testResults[key] == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(testResults[key] == true ? .green : .red)
                            Text(key)
                                .font(.subheadline)
                            Spacer()
                            Text(testResults[key] == true ? "Healthy" : "Failed")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            } footer: {
                Text("Tests connectivity to both APIs using a test symbol (AAPL)")
            }
            
            // How It Works Section
            Section("How It Works") {
                VStack(alignment: .leading, spacing: 12) {
                    PriorityRow(
                        number: 1,
                        emoji: "🟣",
                        title: "Yahoo Finance",
                        description: "Tried first for all stock data requests"
                    )
                    
                    Divider()
                    
                    PriorityRow(
                        number: 2,
                        emoji: "🟢",
                        title: "Alpha Vantage",
                        description: "Used if Yahoo Finance fails or is unavailable"
                    )
                    
                    Divider()
                    
                    PriorityRow(
                        number: 3,
                        emoji: "📦",
                        title: "Cache",
                        description: "Used as final fallback if both APIs fail"
                    )
                }
                .padding(.vertical, 4)
            }
            
            if let lastError = multiSourceAPI.lastError {
                Section("Recent Error") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lastError.localizedDescription)
                            .font(.caption)
                            .foregroundColor(.red)
                        
                        if let timestamp = multiSourceAPI.lastRefreshTime {
                            Text("At: \(timestamp.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("Stock Data APIs")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            loadAPIKeys()
        }
        .sheet(isPresented: $showingYahooKeyHelp) {
            YahooFinanceHelpView()
        }
        .sheet(isPresented: $showingAlphaKeyHelp) {
            AlphaVantageHelpView()
        }
    }
    
    // MARK: - Helper Methods
    
    private func loadAPIKeys() {
        yahooFinanceKey = configManager.yahooFinanceAPIKey
        alphaVantageKey = configManager.alphaVantageAPIKey
    }
    
    private func testServices() {
        isTestingServices = true
        testResults = [:]
        
        Task {
            await multiSourceAPI.checkServiceHealth()
            
            await MainActor.run {
                testResults["🟣 Yahoo Finance"] = multiSourceAPI.serviceHealth[.yahooFinance]
                testResults["🟢 Alpha Vantage"] = multiSourceAPI.serviceHealth[.alphaVantage]
                isTestingServices = false
            }
        }
    }
}

// MARK: - Priority Row

struct PriorityRow: View {
    let number: Int
    let emoji: String
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(priorityColor.opacity(0.2))
                    .frame(width: 32, height: 32)
                Text("\(number)")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(priorityColor)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                Text("\(emoji) \(title)")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
    
    private var priorityColor: Color {
        switch number {
        case 1: return .purple
        case 2: return .green
        case 3: return .gray
        default: return .secondary
        }
    }
}

// MARK: - Yahoo Finance Help View

struct YahooFinanceHelpView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "chart.line.uptrend.xyaxis")
                                .font(.system(size: 40))
                                .foregroundColor(.purple)
                            
                            VStack(alignment: .leading) {
                                Text("Yahoo Finance API")
                                    .font(.title2)
                                    .fontWeight(.bold)
                                Text("via RapidAPI")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Text("Get real-time stock prices and data from Yahoo Finance through RapidAPI")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Instructions
                    VStack(alignment: .leading, spacing: 16) {
                        Text("How to Get Your API Key")
                            .font(.headline)
                        
                        InstructionStep(
                            number: 1,
                            text: "Go to RapidAPI and create a free account"
                        )
                        
                        InstructionStep(
                            number: 2,
                            text: "Subscribe to the Yahoo Finance API (free tier available)"
                        )
                        
                        InstructionStep(
                            number: 3,
                            text: "Copy your RapidAPI key from the API dashboard"
                        )
                        
                        InstructionStep(
                            number: 4,
                            text: "Paste it into the Yahoo Finance API key field in settings"
                        )
                        
                        Link(destination: URL(string: "https://rapidapi.com/sparior/api/yahoo-finance15/playground/apiendpoint_11894f90-48a6-47cc-9404-0053a5838485")!) {
                            HStack {
                                Image(systemName: "link.circle.fill")
                                Text("Open RapidAPI Yahoo Finance")
                                Spacer()
                                Image(systemName: "arrow.up.right")
                            }
                            .font(.subheadline)
                            .padding()
                            .background(Color.purple.opacity(0.1))
                            .foregroundColor(.purple)
                            .cornerRadius(10)
                        }
                    }
                    
                    Divider()
                    
                    // Benefits
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Why Yahoo Finance?")
                            .font(.headline)
                        
                        FeatureBullet(
                            icon: "bolt.fill",
                            color: .orange,
                            title: "Fast Response",
                            description: "Quick API responses for real-time data"
                        )
                        
                        FeatureBullet(
                            icon: "square.stack.3d.up.fill",
                            color: .blue,
                            title: "Batch Support",
                            description: "Fetch multiple stocks in a single request"
                        )
                        
                        FeatureBullet(
                            icon: "chart.bar.fill",
                            color: .green,
                            title: "Rich Data",
                            description: "Comprehensive stock information and market data"
                        )
                        
                        FeatureBullet(
                            icon: "magnifyingglass",
                            color: .purple,
                            title: "Better Search",
                            description: "More accurate symbol search results"
                        )
                    }
                    
                    Divider()
                    
                    // API Details
                    VStack(alignment: .leading, spacing: 12) {
                        Text("API Details")
                            .font(.headline)
                        
                        DetailRow(label: "Provider", value: "RapidAPI")
                        DetailRow(label: "Host", value: "yahoo-finance15.p.rapidapi.com")
                        DetailRow(label: "Free Tier", value: "Available")
                        DetailRow(label: "Rate Limit", value: "Check RapidAPI plan")
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                }
                .padding()
            }
            .navigationTitle("Yahoo Finance Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Alpha Vantage Help View

struct AlphaVantageHelpView: View {
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    // Header
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "chart.xyaxis.line")
                                .font(.system(size: 40))
                                .foregroundColor(.green)
                            
                            VStack(alignment: .leading) {
                                Text("Alpha Vantage API")
                                    .font(.title2)
                                    .fontWeight(.bold)
                                Text("Fallback data source")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        
                        Text("Free stock market data and financial information")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    
                    Divider()
                    
                    // Instructions
                    VStack(alignment: .leading, spacing: 16) {
                        Text("How to Get Your API Key")
                            .font(.headline)
                        
                        InstructionStep(
                            number: 1,
                            text: "Visit alphavantage.co"
                        )
                        
                        InstructionStep(
                            number: 2,
                            text: "Click 'Get Free API Key'"
                        )
                        
                        InstructionStep(
                            number: 3,
                            text: "Fill out the form with your email"
                        )
                        
                        InstructionStep(
                            number: 4,
                            text: "Copy your API key and paste it into settings"
                        )
                        
                        Link(destination: URL(string: "https://www.alphavantage.co/support/#api-key")!) {
                            HStack {
                                Image(systemName: "link.circle.fill")
                                Text("Get Alpha Vantage API Key")
                                Spacer()
                                Image(systemName: "arrow.up.right")
                            }
                            .font(.subheadline)
                            .padding()
                            .background(Color.green.opacity(0.1))
                            .foregroundColor(.green)
                            .cornerRadius(10)
                        }
                    }
                    
                    Divider()
                    
                    // API Details
                    VStack(alignment: .leading, spacing: 12) {
                        Text("API Details")
                            .font(.headline)
                        
                        DetailRow(label: "Provider", value: "Alpha Vantage")
                        DetailRow(label: "Free Tier", value: "25 requests/day")
                        DetailRow(label: "Usage", value: "Fallback only")
                        DetailRow(label: "Key Length", value: "16 characters")
                    }
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(10)
                    
                    InfoBox(
                        icon: "info.circle.fill",
                        message: "Alpha Vantage is used automatically when Yahoo Finance is unavailable or rate-limited",
                        color: .blue
                    )
                }
                .padding()
            }
            .navigationTitle("Alpha Vantage Setup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Supporting Views

struct InstructionStep: View {
    let number: Int
    let text: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.caption)
                .fontWeight(.bold)
                .foregroundColor(.white)
                .frame(width: 24, height: 24)
                .background(Color.blue)
                .clipShape(Circle())
            
            Text(text)
                .font(.subheadline)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct FeatureBullet: View {
    let icon: String
    let color: Color
    let title: String
    let description: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.title3)
                .frame(width: 30)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                Text(description)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }
}

struct DetailRow: View {
    let label: String
    let value: String
    
    var body: some View {
        HStack {
            Text(label)
                .font(.subheadline)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.subheadline)
                .fontWeight(.medium)
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        StockDataAPISettingsView()
    }
}

#Preview("Yahoo Help") {
    YahooFinanceHelpView()
}

#Preview("Alpha Help") {
    AlphaVantageHelpView()
}
