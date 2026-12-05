import SwiftUI
import UIKit

struct ComprehensiveSettingsView: View {
    @ObservedObject private var configManager = SecureConfigurationManager.shared
    @StateObject private var aiSettings = AISettingsViewModel.shared
    @State private var expandedSections: Set<SettingsSection> = [.apiKeys]
    @State private var selectedPrompt: PromptType?
    
    enum SettingsSection: String, CaseIterable, Identifiable {
        case upgrade = "Upgrade to Pro"
        case apiKeys = "Data & API Settings"
        case aiPrompts = "AI Prompt Templates"  
        case tracking = "Tracking & Alerts"
        case taskin = "Taskin"
        case supportFeedback = "Support & Feedback"
        
        var id: String { rawValue }
        
        var icon: String {
            switch self {
            case .upgrade: return "star.circle.fill"
            case .apiKeys: return "key"
            case .aiPrompts: return "brain.head.profile"
            case .tracking: return "bell.badge"
            case .taskin: return "flask"
            case .supportFeedback: return "envelope"
            }
        }
        
        var color: Color {
            switch self {
            case .upgrade: return .yellow
            case .apiKeys: return TaskinTheme.primary
            case .aiPrompts: return .purple
            case .tracking: return TaskinTheme.success
            case .taskin: return .teal
            case .supportFeedback: return .orange
            }
        }
    }
    
    var body: some View {
        NavigationStack {
            List {
                ForEach(SettingsSection.allCases) { section in
                    settingsSectionView(for: section)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Settings")
            .sheet(item: $selectedPrompt) { promptType in
                PromptEditorSheet(promptType: promptType)
                    .environmentObject(configManager)
            }
        }
    }
    
    // MARK: - Settings Sections
    
    @ViewBuilder
    private func settingsSectionView(for section: SettingsSection) -> some View {
        let isExpanded = expandedSections.contains(section)
        
        Section {
            // Section Header with Expand/Collapse
            Button {
                withAnimation(.easeInOut(duration: 0.3)) {
                    if isExpanded {
                        expandedSections.remove(section)
                    } else {
                        expandedSections.insert(section)
                    }
                }
            } label: {
                HStack {
                    Image(systemName: section.icon)
                        .foregroundStyle(section.color)
                        .frame(width: 24)
                    
                    VStack(alignment: .leading, spacing: 2) {
                        Text(section.rawValue)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        
                        Text(sectionSubtitle(for: section))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    
                    Spacer()
                    
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(.easeInOut(duration: 0.2), value: isExpanded)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
            
            // Section Content
            if isExpanded {
                sectionContent(for: section)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
    
    private func sectionSubtitle(for section: SettingsSection) -> String {
        switch section {
        case .upgrade:
            return aiSettings.isPremium ? "Premium Active" : "Unlock advanced features"
        case .apiKeys:
            if aiSettings.isPremium {
                let validAICount = AIProvider.allCases.filter { configManager.isAPIKeyValid(for: $0) }.count
                let totalProviders = AIProvider.allCases.count + 2 // +2 for Alpha Vantage and Yahoo Finance
                let validAV = configManager.isAlphaVantageKeyValid ? 1 : 0
                let validYahoo = configManager.isYahooFinanceKeyValid ? 1 : 0
                return "\(validAICount + validAV + validYahoo)/\(totalProviders) providers configured"
            } else {
                // Free: Only DeepSeek + Alpha Vantage + Yahoo Finance
                let validDeepSeek = configManager.isAPIKeyValid(for: .deepSeek) ? 1 : 0
                let validAV = configManager.isAlphaVantageKeyValid ? 1 : 0
                let validYahoo = configManager.isYahooFinanceKeyValid ? 1 : 0
                return "\(validDeepSeek + validAV + validYahoo)/3 free providers configured"
            }
        case .aiPrompts:
            return aiSettings.isPremium ? "Customize AI analysis prompts" : "Pro required for custom prompts"
        case .tracking:
            return "Alerts, AI spending and saved history"
        case .taskin:
            return "Free Strategy Lab data and more tools"
        case .supportFeedback:
            return "Get help and share your feedback"
        }
    }
    
    @ViewBuilder
    private func sectionContent(for section: SettingsSection) -> some View {
        switch section {
        case .upgrade:
            upgradeSection
        case .apiKeys:
            apiKeysSection
        case .aiPrompts:
            aiPromptsSection
        case .tracking:
            NavigationLink(destination: MonitoringSettingsView()) {
                Label("Alerts, AI spending and history", systemImage: "slider.horizontal.3")
            }
        case .taskin:
            TaskinInfoView()
        case .supportFeedback:
            supportFeedbackSection
        }
    }
    
    // MARK: - Upgrade Section
    
    @ViewBuilder
    private var upgradeSection: some View {
        NavigationLink(destination: UpgradeToProView()) {
            HStack(spacing: 12) {
                Image(systemName: aiSettings.isPremium ? "checkmark.circle.fill" : "star.circle.fill")
                    .foregroundStyle(aiSettings.isPremium ? TaskinTheme.success : .yellow)
                    .font(.title2)
                
                VStack(alignment: .leading, spacing: 4) {
                    if aiSettings.isPremium {
                        Text("Premium Active")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        
                        Text("You have full access to all Pro features")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("Unlock Pro Features")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                        
                        Text("Get advanced AI providers, custom prompts, and more")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(.plain)
    }
    
    // MARK: - API Keys Section
    
    @ViewBuilder
    private var apiKeysSection: some View {
        // Free users: Only Alpha Vantage, Yahoo Finance, and DeepSeek
        // Pro users: All AI providers + Alpha Vantage + Yahoo Finance
        
        // Alpha Vantage API Key (always available - free + pro)
        apiKeyInputRow(
            title: "Alpha Vantage",
            icon: "chart.line.uptrend.xyaxis",
            iconColor: .cyan,
            apiKey: $configManager.alphaVantageAPIKey,
            isValid: configManager.isAlphaVantageKeyValid,
            getKeyURL: URL(string: "https://www.alphavantage.co/support/#api-key")!,
            isLocked: false
        )
        
        // Yahoo Finance API Key (always available - free + pro)
        apiKeyInputRow(
            title: "Yahoo Finance (RapidAPI)",
            icon: "chart.bar.doc.horizontal",
            iconColor: .purple,
            apiKey: $configManager.yahooFinanceAPIKey,
            isValid: configManager.isYahooFinanceKeyValid,
            getKeyURL: URL(string: "https://rapidapi.com/apidojo/api/yahoo-finance1")!,
            isLocked: false
        )
        
        ForEach(AIProvider.allCases) { provider in
            // DeepSeek is always available (free + pro)
            if provider == .deepSeek {
                apiKeyInputRow(
                    title: provider.displayName,
                    icon: provider.iconName,
                    iconColor: provider.primaryColor,
                    apiKey: binding(for: provider),
                    isValid: configManager.isAPIKeyValid(for: provider),
                    getKeyURL: provider.apiKeyURL,
                    isLocked: false
                )
            } else if aiSettings.isPremium {
                // Pro users can access all other providers
                apiKeyInputRow(
                    title: provider.displayName,
                    icon: provider.iconName,
                    iconColor: provider.primaryColor,
                    apiKey: binding(for: provider),
                    isValid: configManager.isAPIKeyValid(for: provider),
                    getKeyURL: provider.apiKeyURL,
                    isLocked: false
                )
            } else {
                // Free users see locked providers
                lockedAPIKeyRow(
                    title: provider.displayName,
                    icon: provider.iconName,
                    iconColor: provider.primaryColor
                )
            }
        }
        
        // Show upgrade hint for free users
        if !aiSettings.isPremium {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.orange)
                        .font(.caption)
                    Text("Additional AI providers require Pro")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                
                Button {
                    // Collapse this section and expand upgrade section
                    withAnimation {
                        expandedSections.remove(.apiKeys)
                        expandedSections.insert(.upgrade)
                    }
                } label: {
                    HStack {
                        Image(systemName: "crown.fill")
                            .foregroundStyle(.yellow)
                        Text("Upgrade to Pro")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.accentColor.opacity(0.1))
                    .foregroundStyle(Color.accentColor)
                    .cornerRadius(8)
                }
            }
            .padding(.top, 8)
        }
    }
    
    @ViewBuilder
    private func apiKeyInputRow(
        title: String,
        icon: String,
        iconColor: Color,
        apiKey: Binding<String>,
        isValid: Bool,
        getKeyURL: URL?,
        isLocked: Bool
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(iconColor)
                    .frame(width: 20)
                
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Spacer()
                
                if isLocked {
                    Image(systemName: "lock.fill")
                        .foregroundStyle(.orange)
                        .font(.caption)
                } else if isValid {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(TaskinTheme.success)
                } else {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }
            
            HStack {
                SecureField("Enter \(title) API key...", text: apiKey)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .disabled(isLocked)
                
                if let url = getKeyURL {
                    Link(destination: url) {
                        Text("Get Key")
                            .font(.caption)
                            .fontWeight(.medium)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(isLocked ? Color.gray.opacity(0.1) : Color.accentColor.opacity(0.1))
                            .foregroundStyle(isLocked ? .gray : Color.accentColor)
                            .cornerRadius(6)
                    }
                    .disabled(isLocked)
                }
            }
        }
    }
    
    @ViewBuilder
    private func lockedAPIKeyRow(
        title: String,
        icon: String,
        iconColor: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(iconColor.opacity(0.5))
                    .frame(width: 20)
                
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.medium)
                    .foregroundStyle(.secondary)
                
                Spacer()
                
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .font(.caption)
                    Text("Pro")
                        .font(.caption2)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    LinearGradient(
                        colors: [.orange, .pink],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .cornerRadius(6)
            }
            
            HStack {
                Text("Requires Pro subscription")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.gray.opacity(0.1))
                    .cornerRadius(6)
            }
        }
    }
    
    private func binding(for provider: AIProvider) -> Binding<String> {
        switch provider {
        case .deepSeek:
            return $configManager.deepSeekAPIKey
        case .openRouter:
            return $configManager.openRouterAPIKey
        case .openAI:
            return $configManager.openAIAPIKey
        case .qwen:
            return $configManager.qwenAPIKey
        }
    }
    
    // MARK: - AI Prompts Section
    
    @ViewBuilder
    private var aiPromptsSection: some View {
        if aiSettings.isPremium {
            // Pro users: Full access to edit prompts
            ForEach([PromptType.profitConfidence, .risk, .prediction, .portfolio], id: \.key) { promptType in
                Button {
                    selectedPrompt = promptType
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(promptType.displayName)
                                .font(.subheadline)
                                .fontWeight(.medium)
                                .foregroundStyle(.primary)
                            
                            Text(configManager.getPromptTemplate(for: promptType))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        
                        Spacer()
                        
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
            
            Button("Reset All to Defaults") {
                resetAllPrompts()
            }
            .foregroundStyle(TaskinTheme.error)
        } else {
            // Free users: Show locked prompt templates
            ForEach([PromptType.profitConfidence, .risk, .prediction, .portfolio], id: \.key) { promptType in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Image(systemName: "doc.text.fill")
                            .foregroundStyle(.purple.opacity(0.5))
                            .frame(width: 20)
                        
                        Text(promptType.displayName)
                            .font(.subheadline)
                            .fontWeight(.medium)
                            .foregroundStyle(.secondary)
                        
                        Spacer()
                        
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.caption)
                            Text("Pro")
                                .font(.caption2)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            LinearGradient(
                                colors: [.purple, .pink],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .cornerRadius(6)
                    }
                    
                    Text("Custom prompt editing requires Pro")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(6)
                }
                .padding(.vertical, 4)
            }
            
            // Upgrade prompt for free users
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(.yellow)
                        .font(.caption)
                    Text("Unlock AI Prompt Templates with Pro")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                
                Button {
                    // Collapse this section and expand upgrade section
                    withAnimation {
                        expandedSections.remove(.aiPrompts)
                        expandedSections.insert(.upgrade)
                    }
                } label: {
                    HStack {
                        Image(systemName: "crown.fill")
                            .foregroundStyle(.yellow)
                        Text("Upgrade to Pro")
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(Color.accentColor.opacity(0.1))
                    .foregroundStyle(Color.accentColor)
                    .cornerRadius(8)
                }
            }
            .padding(.top, 8)
        }
    }
    
    // MARK: - Support & Feedback Section
    
    @ViewBuilder
    private var supportFeedbackSection: some View {
        // Send Feedback via Email
        Button(action: {
            sendFeedbackEmail()
        }) {
            HStack {
                Image(systemName: "envelope.fill")
                    .foregroundStyle(TaskinTheme.primary)
                    .frame(width: 20)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Send Feedback")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(.primary)
                    
                    Text("Share your ideas and suggestions")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                
                Spacer()
                
                Image(systemName: "arrow.up.right")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
        }
        .buttonStyle(.plain)
        
        // App Version Info
        HStack {
            Image(systemName: "info.circle")
                .foregroundStyle(.gray)
                .frame(width: 20)
            
            VStack(alignment: .leading, spacing: 2) {
                Text("App Version")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Text(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            
            Spacer()
        }
        .padding(.vertical, 4)
        
        // Contact Information
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "person.circle")
                    .foregroundStyle(TaskinTheme.success)
                    .frame(width: 20)
                
                Text("Developer Contact")
                    .font(.subheadline)
                    .fontWeight(.medium)
                
                Spacer()
            }
            
            Text("support@taskin.app")
                .font(.caption)
                .foregroundStyle(TaskinTheme.primary)
                .padding(.leading, 28) // Align with text above
        }
        .padding(.vertical, 4)
    }
    
    // MARK: - Actions
    
    private func sendFeedbackEmail() {
        let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
        let systemVersion = UIDevice.current.systemVersion
        let deviceModel = UIDevice.current.model
        
        let subject = "Feedback for Investment Portfolio App"
        let body = """
        Hi,
        
        I'd like to share some feedback about your Investment Portfolio app:
        
        [Please share your thoughts, suggestions, or report any issues here]
        
        
        ---
        App Version: \(appVersion)
        iOS Version: \(systemVersion)
        Device: \(deviceModel)
        """
        
        let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let encodedBody = body.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        
        let mailtoString = "mailto:support@taskin.app?subject=\(encodedSubject)&body=\(encodedBody)"
        
        if let mailtoURL = URL(string: mailtoString) {
            if UIApplication.shared.canOpenURL(mailtoURL) {
                UIApplication.shared.open(mailtoURL, options: [:], completionHandler: nil)
            } else {
                // Fallback: copy email to clipboard and show alert
                UIPasteboard.general.string = "support@taskin.app"
                // You could show an alert here saying "Email address copied to clipboard"
                print("Email app not available. Email address copied to clipboard.")
            }
        }
    }
    
    private func resetAllPrompts() {
        configManager.updatePromptTemplate(DefaultPromptTemplates.profitConfidence, for: .profitConfidence)
        configManager.updatePromptTemplate(DefaultPromptTemplates.summaryRisk, for: .risk)
        configManager.updatePromptTemplate(DefaultPromptTemplates.stockInsight, for: .prediction)
        configManager.updatePromptTemplate(DefaultPromptTemplates.marketBriefing, for: .portfolio)
    }
}

// MARK: - Prompt Editor Sheet

struct PromptEditorSheet: View {
    let promptType: PromptType
    @EnvironmentObject var configManager: SecureConfigurationManager
    @Environment(\.dismiss) private var dismiss
    
    @State private var editedPrompt: String = ""
    
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(promptType.displayName)
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    Text("Customize the prompt template used for \(promptType.displayName.lowercased()). This affects how the AI analyzes your portfolio.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                
                TextEditor(text: $editedPrompt)
                    .font(.system(.body, design: .monospaced))
                    .padding(8)
                    .background(TaskinTheme.surface)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(.separator, lineWidth: 1)
                    )
                
                HStack {
                    Button("Reset to Default") {
                        editedPrompt = defaultPrompt(for: promptType)
                    }
                    .foregroundStyle(TaskinTheme.error)
                    
                    Spacer()
                    
                    Button("Preview") {
                        // Could show a preview of how this prompt would look
                    }
                    .foregroundStyle(TaskinTheme.primary)
                }
                
                Spacer()
            }
            .padding()
            .navigationTitle("Edit Prompt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        configManager.updatePromptTemplate(editedPrompt, for: promptType)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(editedPrompt.isEmpty)
                }
            }
            .onAppear {
                editedPrompt = configManager.getPromptTemplate(for: promptType)
            }
        }
    }
    
    private func defaultPrompt(for type: PromptType) -> String {
        switch type {
        case .profitConfidence: return DefaultPromptTemplates.profitConfidence
        case .risk: return DefaultPromptTemplates.summaryRisk
        case .prediction: return DefaultPromptTemplates.stockInsight
        case .portfolio: return DefaultPromptTemplates.marketBriefing
        }
    }
}

#Preview {
    ComprehensiveSettingsView()
        .environmentObject(SecureConfigurationManager.shared)
}
