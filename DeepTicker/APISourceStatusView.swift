// APISourceStatusView.swift
// SwiftUI view to display API source health and configuration

import SwiftUI

struct APISourceStatusView: View {
    @StateObject private var multiSourceAPI = MultiSourceFinanceAPI.shared
    @ObservedObject var configManager = SecureConfigurationManager.shared
    
    @State private var isCheckingHealth = false
    @State private var showingAPIKeyInput = false
    
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .foregroundColor(.blue)
                        Text("Multi-Source Finance API")
                            .font(.headline)
                    }
                    
                    Text("Your app uses multiple data sources with automatic fallback")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if let lastSource = multiSourceAPI.lastDataSource {
                        HStack {
                            Text("Last Used:")
                                .font(.caption)
                                .foregroundColor(.secondary)
                            Text(lastSource.emoji + " " + lastSource.displayName)
                                .font(.caption)
                                .fontWeight(.semibold)
                        }
                        .padding(.top, 4)
                    }
                }
                .padding(.vertical, 4)
            }
            
            Section("API Sources (Priority Order)") {
                // Yahoo Finance
                APISourceRow(
                    source: .yahooFinance,
                    isConfigured: configManager.isYahooFinanceKeyValid,
                    health: multiSourceAPI.serviceHealth[.yahooFinance],
                    priority: 1,
                    onConfigure: {
                        showingAPIKeyInput = true
                    }
                )
                
                // Alpha Vantage
                APISourceRow(
                    source: .alphaVantage,
                    isConfigured: configManager.isAlphaVantageKeyValid,
                    health: multiSourceAPI.serviceHealth[.alphaVantage],
                    priority: 2,
                    onConfigure: nil
                )
                
                // Cache
                APISourceRow(
                    source: .cache,
                    isConfigured: true,
                    health: true,
                    priority: 3,
                    onConfigure: nil
                )
            }
            
            Section {
                Button(action: {
                    Task {
                        isCheckingHealth = true
                        await multiSourceAPI.checkServiceHealth()
                        isCheckingHealth = false
                    }
                }) {
                    HStack {
                        if isCheckingHealth {
                            ProgressView()
                                .scaleEffect(0.8)
                        } else {
                            Image(systemName: "checkmark.shield")
                        }
                        Text(isCheckingHealth ? "Checking..." : "Test All Services")
                    }
                }
                .disabled(isCheckingHealth)
            } footer: {
                Text("Tests connectivity to Yahoo Finance and Alpha Vantage APIs")
            }
            
            if let lastError = multiSourceAPI.lastError {
                Section("Last Error") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lastError.localizedDescription)
                            .font(.caption)
                            .foregroundColor(.red)
                        
                        if let timestamp = multiSourceAPI.lastRefreshTime {
                            Text("At: \(timestamp.formatted())")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle("API Sources")
        .sheet(isPresented: $showingAPIKeyInput) {
            YahooFinanceAPIKeyInputView()
        }
    }
}

// MARK: - API Source Row

struct APISourceRow: View {
    let source: FinanceAPISource
    let isConfigured: Bool
    let health: Bool?
    let priority: Int
    let onConfigure: (() -> Void)?
    
    var body: some View {
        HStack {
            // Priority badge
            ZStack {
                Circle()
                    .fill(priorityColor.opacity(0.2))
                    .frame(width: 32, height: 32)
                Text("\(priority)")
                    .font(.caption)
                    .fontWeight(.bold)
                    .foregroundColor(priorityColor)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(source.emoji)
                    Text(source.displayName)
                        .font(.subheadline)
                        .fontWeight(.medium)
                }
                
                HStack(spacing: 12) {
                    // Configuration status
                    HStack(spacing: 4) {
                        Image(systemName: isConfigured ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .font(.caption)
                            .foregroundColor(isConfigured ? .green : .orange)
                        Text(isConfigured ? "Configured" : "Not Configured")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    
                    // Health status
                    if let health = health {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(health ? Color.green : Color.red)
                                .frame(width: 6, height: 6)
                            Text(health ? "Healthy" : "Unhealthy")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }
            
            Spacer()
            
            if let onConfigure = onConfigure, !isConfigured {
                Button("Configure") {
                    onConfigure()
                }
                .font(.caption)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 4)
    }
    
    private var priorityColor: Color {
        switch priority {
        case 1: return .blue
        case 2: return .purple
        case 3: return .gray
        default: return .secondary
        }
    }
}

// MARK: - Yahoo Finance API Key Input View

struct YahooFinanceAPIKeyInputView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var configManager = SecureConfigurationManager.shared
    
    @State private var apiKey: String = ""
    @State private var showSuccess = false
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Image(systemName: "key.fill")
                                .foregroundColor(.purple)
                            Text("Yahoo Finance API Key")
                                .font(.headline)
                        }
                        
                        Text("Get your free RapidAPI key for Yahoo Finance")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                
                Section {
                    SecureField("Enter your RapidAPI key", text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    
                    if !apiKey.isEmpty {
                        HStack(spacing: 4) {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundColor(.green)
                            Text("Key entered")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Text("API Key")
                } footer: {
                    Text("Your API key is stored securely in the Keychain")
                }
                
                Section {
                    Link(destination: URL(string: "https://rapidapi.com/apidojo/api/yahoo-finance1")!) {
                        HStack {
                            Image(systemName: "link")
                            Text("Get RapidAPI Key")
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.caption)
                        }
                    }
                }
                
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Fast & Reliable", systemImage: "bolt.fill")
                        Label("Real-time Data", systemImage: "clock.fill")
                        Label("Batch Fetching", systemImage: "square.stack.3d.up.fill")
                        Label("Comprehensive Search", systemImage: "magnifyingglass")
                    }
                    .font(.caption)
                    .foregroundColor(.secondary)
                } header: {
                    Text("Yahoo Finance Benefits")
                }
            }
            .navigationTitle("Configure Yahoo Finance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveAPIKey()
                    }
                    .disabled(apiKey.isEmpty)
                }
            }
            .alert("API Key Saved", isPresented: $showSuccess) {
                Button("OK") {
                    dismiss()
                }
            } message: {
                Text("Your Yahoo Finance API key has been saved securely.")
            }
        }
        .onAppear {
            apiKey = configManager.yahooFinanceAPIKey
        }
    }
    
    private func saveAPIKey() {
        configManager.updateYahooFinanceAPIKey(apiKey)
        showSuccess = true
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        APISourceStatusView()
    }
}

#Preview("API Key Input") {
    YahooFinanceAPIKeyInputView()
}
