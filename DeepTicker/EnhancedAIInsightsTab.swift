import SwiftUI

// MARK: - Stock Insight Sort Column

enum StockInsightSortColumn: CaseIterable {
    case symbol
    case aiInsightScore
    case profitLikelihood
    case gainPotential
    case confidenceScore
    case upsideChance
    
    var displayName: String {
        switch self {
        case .symbol: return "Stock"
        case .aiInsightScore: return "AI Insight"
        case .profitLikelihood: return "Profit %"
        case .gainPotential: return "Gain %"
        case .confidenceScore: return "Confidence"
        case .upsideChance: return "Upside %"
        }
    }
}

@MainActor
struct EnhancedAIInsightsTab: View {
    @ObservedObject private var configManager = SecureConfigurationManager.shared
    @StateObject private var aiService = MultiProviderAIService()
    @StateObject private var marketingBriefingManager = MarketingBriefingManager.shared
    // FIXED: Use UnifiedPortfolioManager to match My Investment tab
    @ObservedObject private var portfolioManager = UnifiedPortfolioManager.shared
    @EnvironmentObject var settingsManager: SettingsManager
    
    @State private var selectedMetricInfo: MetricInfo?
    
    // State to track if initial load has completed
    @State private var hasInitiallyLoaded = false
    @State private var isViewVisible = false
    @State private var lastAvoidedCount: Date?
    
    // AI Provider Selection States
    @State private var selectedProvider: AIProvider?
    @State private var providerLoadingStates: [AIProvider: Bool] = [:]
    @State private var providerSummaries: [AIProvider: String] = [:]
    @State private var providerTodaySummaries: [AIProvider: TodayAISummary] = [:]
    @State private var providerStockInsights: [AIProvider: [String: AIStockInsight]] = [:]
    @State private var providerMarketingBriefings: [AIProvider: DeepSeekManager.MarketingBriefing] = [:]
    @State private var providerLastRefreshTimes: [AIProvider: Date] = [:]
    
    // Today AI Summary States
    @State private var isSummaryLoading = false
    @State private var summaryLastUpdate: Date?
    
    // AI Stock Insight States
    @State private var isStockInsightsLoading = false
    @State private var stockInsightsLastUpdate: Date?
    @State private var isMarketingBriefingCollapsed = false
    
    // Sortable Table States
    @State private var sortColumn: StockInsightSortColumn = .aiInsightScore
    @State private var sortAscending: Bool = false
    
    private var availableProviders: [AIProvider] {
        configManager.availableAIProviders as [AIProvider]
    }
    
    // Direct check for DeepSeek without relying on availableProviders array timing
    private var deepSeekProvider: AIProvider? {
        guard settingsManager.isDeepSeekKeyValid || configManager.isAPIKeyValid(for: .deepSeek) else {
            return nil
        }
        return .deepSeek
    }
    
    var body: some View {
        NavigationStack {
            content
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        ToolbarAppIconView(showAppName: true)
                    }
                    
                    ToolbarItem(placement: .principal) {
                        VStack(spacing: 2) {
                            Text("AI Insights")
                                .font(.title2)
                                .fontWeight(.bold)
                                .foregroundStyle(.primary)
                            
                            if let provider = selectedProvider, let lastRefresh = providerLastRefreshTimes[provider] {
                                Text("Updated \(lastRefresh, style: .relative)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    
                    ToolbarItem(placement: .topBarTrailing) {
                        masterRefreshButton
                    }
                }
                .sheet(item: $selectedMetricInfo) { metricInfo in
                    MetricExplanationSheet(metricInfo: metricInfo)
                }
                .task {
                    // Auto-select provider on first launch
                    await autoSelectProviderIfNeeded()
                }
                .task(id: selectedProvider) {
                    // Smart auto-refresh when provider changes
                    await handleProviderChange()
                }
                .task(id: portfolioManager.items.count) {
                    // Refresh when portfolio changes (only if view is visible and initialized)
                    if hasInitiallyLoaded && isViewVisible {
                        print("🔄 [Portfolio Changed] Triggering refresh")
                        await refreshCurrentProvider()
                    }
                }
                .refreshable {
                    await refreshCurrentProvider(force: true)
                }
                .onAppear {
                    print("👁️ [OnAppear] View appeared")
                    print("📊 [OnAppear] Portfolio items count: \(portfolioManager.items.count)")
                    print("📊 [OnAppear] Portfolio symbols: \(portfolioManager.items.map { $0.symbol })")
                    print("📊 [OnAppear] Available providers: \(availableProviders.map { $0.displayName })")
                    print("📊 [OnAppear] Selected provider: \(selectedProvider?.displayName ?? "None")")
                    isViewVisible = true
                    
                    // Auto-select provider if needed
                    if selectedProvider == nil, let deepSeek = deepSeekProvider {
                        print("🔵 [OnAppear] Auto-selecting DeepSeek: \(deepSeek.displayName)")
                        selectedProvider = deepSeek
                    }
                }
                .onDisappear {
                    print("👁️ [OnDisappear] View disappeared")
                    isViewVisible = false
                }
        }
    }
    
    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: AppDesignSystem.Spacing.xl) {
                headerSection
                disclaimerView
                todayAISummaryPanel
                aiStockInsightPanel
                marketingBriefingPanel
            }
            .padding(AppDesignSystem.Spacing.lg)
        }
        .background(TaskinTheme.background)
    }
    
    private var headerSection: some View {
        ModernPanel {
            VStack(alignment: .leading, spacing: AppDesignSystem.Spacing.lg) {
                HStack {
                    VStack(alignment: .leading, spacing: AppDesignSystem.Spacing.xs) {
                        Text("AI Market Intelligence")
                            .font(AppDesignSystem.Typography.title2)
                        
                        Text("Real-time portfolio analysis powered by AI")
                            .font(AppDesignSystem.Typography.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    
                    Spacer()
                    
                    if aiService.isLoading {
                        ProgressView().scaleEffect(0.9)
                    }
                }
                
                if let lastUpdate = aiService.lastUpdateTime {
                    StatusIndicator(
                        icon: "clock.fill",
                        text: "Updated \(lastUpdate.formatted(.relative(presentation: .named)))"
                    )
                } else if let provider = selectedProvider, let lastRefresh = providerLastRefreshTimes[provider] {
                    StatusIndicator(
                        icon: "clock.fill",
                        text: "\(provider.displayName) updated \(lastRefresh.formatted(.relative(presentation: .named)))"
                    )
                }
                
                if !availableProviders.isEmpty {
                    VStack(alignment: .leading, spacing: AppDesignSystem.Spacing.sm) {
                        Text("Select AI Model")
                            .font(AppDesignSystem.Typography.headline)
                        
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AppDesignSystem.Spacing.sm) {
                            ForEach(availableProviders, id: \.self) { provider in
                                EnhancedAIProviderCard(
                                    provider: provider,
                                    isSelected: selectedProvider == provider,
                                    isLoading: providerLoadingStates[provider] ?? false
                                ) {
                                    handleProviderSelection(provider)
                                }
                            }
                        }
                    }
                } else {
                    noProvidersView
                }
            }
        }
    }
    
    private var noProvidersView: some View {
        VStack(spacing: AppDesignSystem.Spacing.lg) {
            Image(systemName: "brain.head.profile")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            
            Text("No AI Providers Available")
                .font(AppDesignSystem.Typography.headline)
            
            Text("Configure your API keys in Settings to enable AI-powered market analysis.")
                .font(AppDesignSystem.Typography.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            
            NavigationLink("Open Settings") {
                ComprehensiveSettingsView()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(AppDesignSystem.Spacing.md)
        .background(TaskinTheme.surface)
        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: AppDesignSystem.CornerRadius.md))
        .frame(maxWidth: .infinity)
    }
    
    // MARK: - Today AI Summary Panel
    
    private var todayAISummaryPanel: some View {
        ModernPanel {
            PanelHeader(
                title: "Today AI Summary",
                subtitle: (selectedProvider != nil && providerTodaySummaries[selectedProvider!] != nil) ? "Powered by \(selectedProvider!.displayName)" : nil,
                icon: selectedProvider?.iconName ?? "brain.head.profile",
                iconColor: selectedProvider?.primaryColor ?? TaskinTheme.primary,
                lastUpdate: summaryLastUpdate,
                isLoading: isSummaryLoading || (selectedProvider.map { providerLoadingStates[$0] ?? false } ?? false)
            )
            
            if isSummaryLoading || (selectedProvider.map { providerLoadingStates[$0] ?? false } ?? false) {
                LoadingView(message: "Analyzing portfolio...")
                    .padding(AppDesignSystem.Spacing.md)
                    .background(TaskinTheme.surface)
                    .cornerRadius(AppDesignSystem.CornerRadius.md)
            } else if let selectedProvider = selectedProvider, let providerSummary = providerTodaySummaries[selectedProvider] {
                VStack(alignment: .leading, spacing: AppDesignSystem.Spacing.md) {
                    todaySummaryContent(summary: providerSummary)
                    if let text = providerSummaries[selectedProvider] {
                        Text(.init(text))
                            .font(AppDesignSystem.Typography.callout)
                            .foregroundStyle(.secondary)
                    }
                }
            } else {
                EmptyStateView(
                    icon: "chart.bar.doc.horizontal",
                    title: "Portfolio AI Summary",
                    message: portfolioManager.items.isEmpty ?
                             "Add stocks to your portfolio to generate an AI summary." :
                             "Tap the refresh button to generate today's AI summary."
                )
                .padding(AppDesignSystem.Spacing.md)
                .background(TaskinTheme.surface)
                .cornerRadius(AppDesignSystem.CornerRadius.md)
            }
        }
    }
    
    private func todaySummaryContent(summary: TodayAISummary) -> some View {
        HStack(spacing: AppDesignSystem.Spacing.xl) {
            enhancedSummaryMetric(
                title: "Confidence Profit Score",
                value: summary.confidenceProfitScore,
                trend: summary.confidenceTrend,
                color: confidenceColor(summary.confidenceProfitScore),
                metricInfo: .profitLikelihood
            )
            
            Divider().frame(height: 80)
            
            enhancedSummaryMetric(
                title: "Market Risk",
                value: summary.marketRisk,
                trend: summary.riskTrend,
                color: riskColorForPercentage(summary.marketRisk),
                metricInfo: .risk
            )
        }
        .frame(maxWidth: .infinity, alignment: .center)
    }
    
    private func enhancedSummaryMetric(title: String, value: Double, trend: TrendDirection, color: Color, metricInfo: MetricInfo) -> some View {
        VStack(spacing: AppDesignSystem.Spacing.sm) {
            HStack(spacing: AppDesignSystem.Spacing.xs) {
                Text(title)
                    .font(AppDesignSystem.Typography.subheadline)
                    .fontWeight(.medium)
                Button {
                    selectedMetricInfo = metricInfo
                } label: {
                    Image(systemName: "info.circle")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            
            Gauge(value: value, in: 0...100) {
                Image(systemName: trend.icon)
            } currentValueLabel: {
                Text("\(Int(value))")
                    .font(.caption)
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .tint(color)
            .scaleEffect(1.2)
        }
    }
    
    // MARK: - AI Stock Insight Panel
    
    private var sortedInsights: [AIStockInsight] {
        guard let provider = selectedProvider,
              let insights = providerStockInsights[provider] else {
            return []
        }
        
        let insightsArray = Array(insights.values)
        
        return insightsArray.sorted { lhs, rhs in
            let comparison: Bool
            switch sortColumn {
            case .symbol: comparison = lhs.symbol < rhs.symbol
            case .aiInsightScore: comparison = lhs.aiMarketSignalScore < rhs.aiMarketSignalScore
            case .profitLikelihood: comparison = lhs.profitLikelihood < rhs.profitLikelihood
            case .gainPotential: comparison = lhs.gainPotential < rhs.gainPotential
            case .confidenceScore: comparison = lhs.confidenceScore < rhs.confidenceScore
            case .upsideChance: comparison = lhs.upsideChance < rhs.upsideChance
            }
            return sortAscending ? comparison : !comparison
        }
    }
    
    private var aiStockInsightPanel: some View {
        ModernPanel {
            VStack(alignment: .leading, spacing: AppDesignSystem.Spacing.lg) {
                PanelHeader(
                    title: "AI Stock Insights",
                    subtitle: (selectedProvider != nil && providerStockInsights[selectedProvider!] != nil) ? "Powered by \(selectedProvider!.displayName)" : nil,
                    icon: "tablecells",
                    iconColor: selectedProvider?.primaryColor ?? .purple,
                    lastUpdate: stockInsightsLastUpdate,
                    isLoading: isStockInsightsLoading || (selectedProvider.map { providerLoadingStates[$0] ?? false } ?? false)
                )
                
                let insights = selectedProvider.flatMap { providerStockInsights[$0] } ?? [:]
                
                if !insights.isEmpty {
                    VStack(spacing: AppDesignSystem.Spacing.md) {
                        sortingControlsView
                        ForEach(sortedInsights, id: \.symbol) { insight in
                            AIStockInsightCardView(
                                insight: insight,
                                signalScoreColor: { score in signalScoreColor(score) },
                                profitLikelihoodColor: { value in profitLikelihoodColor(value) },
                                gainPotentialColor: { value in gainPotentialColor(value) },
                                confidenceColor: { value in confidenceColor(value) },
                                upsideChanceColor: { value in upsideChanceColor(value) }
                            )
                        }
                    }
                } else if isStockInsightsLoading || (selectedProvider.map { providerLoadingStates[$0] ?? false } ?? false) {
                    LoadingView(message: "Analyzing individual stocks...")
                        .padding(AppDesignSystem.Spacing.md)
                        .background(TaskinTheme.surface)
                        .cornerRadius(AppDesignSystem.CornerRadius.md)
                } else {
                    EmptyStateView(
                        icon: "tablecells",
                        title: "Stock Insights Table",
                        message: portfolioManager.items.isEmpty ?
                                 "Add stocks to your portfolio for individual AI insights." :
                                 "Tap the refresh button to generate AI insights for each stock."
                    )
                    .padding(AppDesignSystem.Spacing.md)
                    .background(TaskinTheme.surface)
                    .cornerRadius(AppDesignSystem.CornerRadius.md)
                }
            }
        }
    }
    
    private var disclaimerView: some View {
        Label {
            Text("Experimental AI signals. Not investment advice.")
        } icon: {
            Image(systemName: "info.circle.fill")
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .padding(.vertical, AppDesignSystem.Spacing.sm)
        .padding(.horizontal, AppDesignSystem.Spacing.md)
        .background(TaskinTheme.surface)
        .cornerRadius(AppDesignSystem.CornerRadius.sm)
        .glassEffect(.regular, in: .rect(cornerRadius: AppDesignSystem.CornerRadius.sm))
    }
    
    private var sortingControlsView: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(StockInsightSortColumn.allCases, id: \.self) { column in
                    Button {
                        withAnimation(.spring()) {
                            if sortColumn == column {
                                sortAscending.toggle()
                            } else {
                                sortColumn = column
                                sortAscending = column != .symbol
                            }
                        }
                    } label: {
                        HStack(spacing: AppDesignSystem.Spacing.xs) {
                            Text(column.displayName)
                            if sortColumn == column {
                                Image(systemName: sortAscending ? "arrow.up" : "arrow.down")
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, AppDesignSystem.Spacing.md)
                        .padding(.vertical, AppDesignSystem.Spacing.sm)
                        .background(sortColumn == column ? Color.accentColor.opacity(0.15) : .clear)
                        .overlay(RoundedRectangle(cornerRadius: AppDesignSystem.CornerRadius.sm).stroke(sortColumn == column ? Color.accentColor.opacity(0.35) : .secondary.opacity(0.15), lineWidth: 1))
                        .contentShape(Rectangle())
                        .cornerRadius(AppDesignSystem.CornerRadius.sm)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(sortColumn == column ? TaskinTheme.primary : .secondary)
                }
            }
        }
    }
    
    private struct AIStockInsightCardView: View {
        let insight: AIStockInsight
        
        // Accessing outer view's methods requires passing them or making them static.
        // For simplicity, re-defining them here or passing closures.
        let signalScoreColor: (Double) -> Color
        let profitLikelihoodColor: (Double) -> Color
        let gainPotentialColor: (Double) -> Color
        let confidenceColor: (Double) -> Color
        let upsideChanceColor: (Double) -> Color
        
        var body: some View {
            VStack(alignment: .leading, spacing: AppDesignSystem.Spacing.md) {
                HStack(alignment: .top) {
                    Text(insight.symbol)
                        .font(AppDesignSystem.Typography.headline)
                    
                    Spacer()
                    
                    VStack(alignment: .trailing, spacing: AppDesignSystem.Spacing.xs) {
                        Text("AI Insight Score")
                            .font(AppDesignSystem.Typography.caption1)
                            .foregroundStyle(.secondary)
                        Text("\(Int(insight.aiMarketSignalScore))")
                            .font(AppDesignSystem.Typography.title2)
                            .fontWeight(.bold)
                            .foregroundStyle(signalScoreColor(insight.aiMarketSignalScore))
                    }
                }
                
                Divider()
                
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: AppDesignSystem.Spacing.lg) {
                    metricDetailView(title: "Profit Likelihood", value: "\(Int(insight.profitLikelihood))%", color: profitLikelihoodColor(insight.profitLikelihood))
                    metricDetailView(title: "Gain Potential", value: String(format: "%.1f%%", insight.gainPotential), color: gainPotentialColor(insight.gainPotential))
                    metricDetailView(title: "Confidence Score", value: "\(Int(insight.confidenceScore))%", color: confidenceColor(insight.confidenceScore))
                    metricDetailView(title: "Upside Chance", value: "\(Int(insight.upsideChance))%", color: upsideChanceColor(insight.upsideChance))
                }
            }
            .padding(AppDesignSystem.Spacing.md)
            .glassEffect(.regular, in: .rect(cornerRadius: AppDesignSystem.CornerRadius.md))
        }
        
        private func metricDetailView(title: String, value: String, color: Color) -> some View {
            VStack(alignment: .leading) {
                Text(title)
                    .font(AppDesignSystem.Typography.caption1)
                    .foregroundStyle(.secondary)
                Text(value)
                    .font(AppDesignSystem.Typography.subheadline.weight(.semibold))
                    .foregroundStyle(color)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    
    // MARK: - Marketing Briefing Panel
    
    private var marketingBriefingPanel: some View {
        ModernPanel {
            CollapsiblePanelHeader(
                title: "AI Marketing Briefing",
                subtitle: (selectedProvider != nil && providerMarketingBriefings[selectedProvider!] != nil) ? "Powered by \(selectedProvider!.displayName)" : nil,
                icon: "chart.line.uptrend.xyaxis",
                iconColor: selectedProvider?.primaryColor ?? .purple,
                lastUpdate: marketingBriefingManager.currentBriefing?.timestamp,
                isLoading: marketingBriefingManager.isLoading || (selectedProvider.map { providerLoadingStates[$0] ?? false } ?? false),
                isCollapsed: $isMarketingBriefingCollapsed
            )
            
            if !isMarketingBriefingCollapsed {
                let briefing = selectedProvider.flatMap { providerMarketingBriefings[$0] } ?? marketingBriefingManager.currentBriefing
                
                if let briefing = briefing {
                    marketingBriefingContent(briefing: briefing)
                } else if marketingBriefingManager.isLoading || (selectedProvider.map { providerLoadingStates[$0] ?? false } ?? false) {
                    LoadingView(message: "Generating market briefing...")
                        .padding(AppDesignSystem.Spacing.md)
                        .background(TaskinTheme.surface)
                        .cornerRadius(AppDesignSystem.CornerRadius.md)
                } else if let error = marketingBriefingManager.lastError {
                    ErrorStateView(error: error)
                } else {
                    EmptyStateView(
                        icon: "doc.text",
                        title: "AI Marketing Briefing",
                        message: marketingBriefingEmptyMessage
                    )
                    .padding(AppDesignSystem.Spacing.md)
                    .background(TaskinTheme.surface)
                    .cornerRadius(AppDesignSystem.CornerRadius.md)
                }
            }
        }
    }
    
    private func marketingBriefingContent(briefing: DeepSeekManager.MarketingBriefing) -> some View {
        VStack(alignment: .leading, spacing: AppDesignSystem.Spacing.sm) {
            briefingDisclosureGroup(title: "Market Overview", content: briefing.overview, icon: "chart.bar")
            briefingDisclosureGroup(title: "Key Drivers", content: briefing.keyDrivers, icon: "arrow.up.circle")
            briefingDisclosureGroup(title: "Activity & Highlights", content: briefing.highlightsAndActivity, icon: "star.circle")
            briefingDisclosureGroup(title: "Risk Factors", content: briefing.riskFactors, icon: "exclamationmark.triangle")
        }
    }
    
    private func briefingDisclosureGroup(title: String, content: String, icon: String) -> some View {
        DisclosureGroup {
            Text(content)
                .font(AppDesignSystem.Typography.callout)
                .foregroundStyle(.secondary)
                .padding(.top, AppDesignSystem.Spacing.sm)
        } label: {
            HStack(spacing: AppDesignSystem.Spacing.sm) {
                Image(systemName: icon)
                    .font(.callout)
                    .foregroundStyle(selectedProvider?.primaryColor ?? .purple)
                    .frame(width: 20)
                Text(title)
                    .font(AppDesignSystem.Typography.subheadline)
                    .fontWeight(.medium)
            }
            .contentShape(Rectangle())
        }
        .tint(.primary)
    }
    
    // MARK: - Refresh & Data Logic
    
    // MARK: - Smart Auto-Refresh Logic
    
    /// Auto-select default provider (DeepSeek) if none is selected
    private func autoSelectProviderIfNeeded() async {
        guard selectedProvider == nil else { return }
        
        // Try to select DeepSeek first (default)
        if let deepSeek = availableProviders.first(where: { $0 == .deepSeek }) {
            print("🤖 [Auto-Select] Selecting default provider: \(deepSeek.displayName)")
            selectedProvider = deepSeek
        } else if let deepSeek = deepSeekProvider {
            // Fallback to deepSeekProvider check if not in availableProviders yet
            print("🤖 [Auto-Select] Selecting default provider: \(deepSeek.displayName)")
            selectedProvider = deepSeek
        } else if let firstProvider = availableProviders.first {
            // Final fallback to first available provider
            print("🤖 [Auto-Select] Selecting first available provider: \(firstProvider.displayName)")
            selectedProvider = firstProvider
        }
    }
    
    /// Handle provider changes and trigger smart refresh
    private func handleProviderChange() async {
        guard let provider = selectedProvider else {
            print("⚠️ [Provider Change] No provider selected")
            return
        }
        
        print("🔄 [Provider Change] Provider changed to: \(provider.displayName)")
        print("🔄 [Provider Change] Current portfolio items: \(portfolioManager.items.count)")
        print("🔄 [Provider Change] Portfolio symbols: \(getPortfolioSymbols())")
        
        // Check if we need to refresh data for this provider
        let needsRefresh = shouldRefreshProvider(provider)
        
        if needsRefresh {
            print("✅ [Provider Change] Data is stale or missing, triggering refresh")
            await generateAIInsights(for: provider)
            hasInitiallyLoaded = true
        } else {
            print("✅ [Provider Change] Using cached data (still fresh)")
            print("✅ [Provider Change] Cached summary exists: \(providerTodaySummaries[provider] != nil)")
            print("✅ [Provider Change] Cached insights count: \(providerStockInsights[provider]?.count ?? 0)")
            hasInitiallyLoaded = true
        }
    }
    
    /// Manual provider selection handler
    private func handleProviderSelection(_ provider: AIProvider) {
        withAnimation(.spring()) {
            // Only allow selection, not deselection
            // A provider must always be selected
            if selectedProvider != provider {
                selectedProvider = provider
                // The .task(id: selectedProvider) will handle the refresh automatically
            }
        }
    }
    
    /// Refresh the currently selected provider
    private func refreshCurrentProvider(force: Bool = false) async {
        guard let provider = selectedProvider else {
            print("⚠️ [Refresh] No provider selected")
            return
        }
        
        if force {
            print("🔄 [Refresh] Force refreshing provider: \(provider.displayName)")
            // Clear cached data for this provider
            providerSummaries.removeValue(forKey: provider)
            providerTodaySummaries.removeValue(forKey: provider)
            providerStockInsights.removeValue(forKey: provider)
            providerMarketingBriefings.removeValue(forKey: provider)
            providerLastRefreshTimes.removeValue(forKey: provider)
            AIInsightSnapshotStore.clear(provider: provider)
        } else if !shouldRefreshProvider(provider) {
            // Automatic refreshes follow the AI cost policy; only a manual refresh always runs.
            return
        }
        
        await generateAIInsights(for: provider)
    }

    // MARK: - AI cost control

    /// Policy key for "this provider's analysis of these holdings".
    private func insightKey(for provider: AIProvider) -> String {
        "aitab.\(provider.rawValue)." + AICostPolicy.signature(symbols: getPortfolioSymbols())
    }

    /// After a relaunch the tab starts empty; bring back the saved result for the same holdings.
    private func restoreSavedInsights(for provider: AIProvider) {
        guard providerTodaySummaries[provider] == nil,
              providerStockInsights[provider]?.isEmpty ?? true,
              let snapshot = AIInsightSnapshotStore.load(
                provider: provider,
                signature: AICostPolicy.signature(symbols: getPortfolioSymbols())
              ) else { return }
        providerSummaries[provider] = snapshot.summaryText
        providerTodaySummaries[provider] = snapshot.todaySummary
        providerStockInsights[provider] = snapshot.stockInsights
        providerMarketingBriefings[provider] = snapshot.briefing
        providerLastRefreshTimes[provider] = snapshot.refreshedAt
    }

    private func saveInsights(for provider: AIProvider, symbols: [String]) {
        let insights = providerStockInsights[provider] ?? [:]
        guard providerTodaySummaries[provider] != nil || !insights.isEmpty else { return }
        AIInsightSnapshotStore.save(
            AIInsightSnapshot(
                signature: AICostPolicy.signature(symbols: symbols),
                refreshedAt: Date(),
                summaryText: providerSummaries[provider],
                todaySummary: providerTodaySummaries[provider],
                stockInsights: insights,
                briefing: providerMarketingBriefings[provider]
            ),
            provider: provider
        )
        // One request per holding, plus the portfolio summary and the briefing.
        AICostPolicy.shared.recordRun(insightKey(for: provider), calls: symbols.count + 2)
    }
    
    /// Check if provider data should be refreshed
    private func shouldRefreshProvider(_ provider: AIProvider) -> Bool {
        restoreSavedInsights(for: provider)
        let policy = AICostPolicy.shared
        let hasData = providerTodaySummaries[provider] != nil
            || !(providerStockInsights[provider]?.isEmpty ?? true)

        // Nothing to show yet: run once, unless the user chose manual-only.
        guard hasData else { return policy.interval != .manual }

        if policy.isDue(insightKey(for: provider)) { return true }

        // The old rule re-ran the analysis whenever the data was over five minutes old.
        // Count what that would have cost, at most once per five minutes.
        if let lastRefresh = providerLastRefreshTimes[provider],
           Date().timeIntervalSince(lastRefresh) > 300,
           Date().timeIntervalSince(lastAvoidedCount ?? .distantPast) > 300 {
            lastAvoidedCount = Date()
            policy.recordAvoided(calls: getPortfolioSymbols().count + 2)
        }
        return false
    }
    
    private var masterRefreshButton: some View {
        Menu {
            Button {
                Task { await refreshCurrentProvider(force: true) }
            } label: {
                Label("Refresh Data", systemImage: "arrow.clockwise")
            }
            .disabled(isAnyRefreshing)
            
            Divider()
            
            Button {
                printDiagnostics()
            } label: {
                Label("Print Diagnostics", systemImage: "ladybug")
            }
            
            Button {
                Task { await testProviderDirectly() }
            } label: {
                Label("Test Provider", systemImage: "testtube.2")
            }
        } label: {
            Group {
                if isAnyRefreshing {
                    ProgressView().scaleEffect(0.8)
                } else {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                }
            }
            .background(TaskinTheme.surface)
            .clipShape(Circle())
            .foregroundStyle(.primary)
            .frame(width: 32, height: 32)
            .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("AI Data Actions")
    }
    
    // MARK: - Diagnostic Functions
    
    private func printDiagnostics() {
        print("\n" + String(repeating: "=", count: 60))
        print("🔍 AI INSIGHTS TAB DIAGNOSTICS")
        print(String(repeating: "=", count: 60))
        
        // Portfolio State
        print("\n📊 PORTFOLIO STATE:")
        print("   Items count: \(portfolioManager.items.count)")
        print("   Symbols: \(portfolioManager.items.map { $0.symbol })")
        print("   Total value: $\(String(format: "%.2f", portfolioManager.totalCurrentValue))")
        
        // Provider State
        print("\n🤖 PROVIDER STATE:")
        print("   Available providers: \(availableProviders.map { $0.displayName })")
        print("   Selected provider: \(selectedProvider?.displayName ?? "None")")
        print("   DeepSeek key valid: \(settingsManager.isDeepSeekKeyValid)")
        
        // Data State
        print("\n💾 DATA STATE:")
        if let provider = selectedProvider {
            print("   Summary exists: \(providerTodaySummaries[provider] != nil)")
            print("   Stock insights count: \(providerStockInsights[provider]?.count ?? 0)")
            print("   Marketing briefing exists: \(providerMarketingBriefings[provider] != nil)")
            print("   Last refresh: \(providerLastRefreshTimes[provider]?.formatted() ?? "Never")")
            
            if let summary = providerTodaySummaries[provider] {
                print("   Summary confidence: \(Int(summary.confidenceProfitScore))")
                print("   Summary risk: \(Int(summary.marketRisk))")
            }
            
            if let insights = providerStockInsights[provider] {
                for (symbol, insight) in insights {
                    print("   \(symbol): AI Score=\(Int(insight.aiMarketSignalScore))")
                }
            }
        } else {
            print("   No provider selected - no data available")
        }
        
        // Loading State
        print("\n⏳ LOADING STATE:")
        print("   View visible: \(isViewVisible)")
        print("   Has initially loaded: \(hasInitiallyLoaded)")
        print("   AI service loading: \(aiService.isLoading)")
        print("   Is any refreshing: \(isAnyRefreshing)")
        
        print("\n" + String(repeating: "=", count: 60) + "\n")
    }
    
    private func testProviderDirectly() async {
        guard let provider = selectedProvider else {
            print("❌ No provider selected")
            return
        }
        
        print("\n🧪 TESTING PROVIDER: \(provider.displayName)")
        print(String(repeating: "-", count: 60))
        
        let symbols = getPortfolioSymbols()
        guard !symbols.isEmpty else {
            print("❌ No symbols in portfolio")
            return
        }
        
        print("📊 Testing with symbols: \(symbols)")
        
        // Test AI summary generation
        print("\n1️⃣ Testing AI Summary...")
        await generateAISummary(for: provider, symbols: symbols)
        
        if providerTodaySummaries[provider] != nil {
            print("   ✅ Summary generated successfully")
        } else {
            print("   ❌ Summary generation failed")
        }
        
        // Test stock insights
        print("\n2️⃣ Testing Stock Insights...")
        await generateStockInsights(for: provider, symbols: symbols)
        
        let insightCount = providerStockInsights[provider]?.count ?? 0
        if insightCount > 0 {
            print("   ✅ Generated \(insightCount) insights")
        } else {
            print("   ❌ Stock insights generation failed")
        }
        
        print("\n" + String(repeating: "-", count: 60) + "\n")
    }
    
    private var isAnyRefreshing: Bool {
        let selectedProviderLoading = selectedProvider.map { providerLoadingStates[$0] ?? false } ?? false
        return aiService.isLoading || isSummaryLoading || isStockInsightsLoading || marketingBriefingManager.isLoading || selectedProviderLoading
    }
    
    // MARK: - AI Insight Generation
    
    private func generateAIInsights(for provider: AIProvider) async {
        let symbols = getPortfolioSymbols()
        print("🚀 [Generating Insights] Portfolio symbols: \(symbols)")
        guard !symbols.isEmpty else {
            print("⚠️ [Generating Insights] No symbols found in portfolio")
            providerSummaries[provider] = "Add stocks to your portfolio to generate AI insights."
            providerTodaySummaries[provider] = nil
            providerStockInsights[provider] = [:]
            providerMarketingBriefings[provider] = nil
            return
        }
        
        print("🚀 [Generating Insights] Starting for \(provider.displayName) with \(symbols.count) stocks")
        providerLoadingStates[provider] = true
        
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.generateAISummary(for: provider, symbols: symbols) }
            group.addTask { await self.generateStockInsights(for: provider, symbols: symbols) }
            group.addTask { await self.generateMarketingBriefing(for: provider, symbols: symbols) }
        }
        
        providerLoadingStates[provider] = false
        providerLastRefreshTimes[provider] = Date()
        saveInsights(for: provider, symbols: symbols)
        summaryLastUpdate = Date()
        stockInsightsLastUpdate = Date()
        
        print("✅ [Generating Insights] Completed for \(provider.displayName)")
        print("✅ [Generating Insights] Summary stored: \(providerTodaySummaries[provider] != nil)")
        print("✅ [Generating Insights] Stock insights count: \(providerStockInsights[provider]?.count ?? 0)")
        print("✅ [Generating Insights] Marketing briefing stored: \(providerMarketingBriefings[provider] != nil)")
    }
    
    private func generateAISummary(for provider: AIProvider, symbols: [String]) async {
        print("🔵 [Generate Summary] Starting for \(provider.displayName) with symbols: \(symbols)")
        do {
            switch provider {
            case .deepSeek:
                print("🔵 [Generate Summary] Using DeepSeek path")
                let stocks = symbols.map { DeepSeekManager.Stock(symbol: $0, currentPrice: 150, previousClose: 148, quantity: 1) }
                let analysis = try await DeepSeekManager.shared.generatePortfolioAnalysis(for: stocks)
                print("✅ [Generate Summary] DeepSeek analysis received: confidence=\(analysis.confidenceScore), risk=\(analysis.riskLevel)")
                let confidencePercent = analysis.confidenceScore * 100
                let riskPercent: Double
                switch analysis.riskLevel.lowercased() {
                case "low": riskPercent = 20
                case "medium": riskPercent = 50
                case "high": riskPercent = 80
                default: riskPercent = 50
                }
                let providerSummary = TodayAISummary(
                    confidenceProfitScore: confidencePercent,
                    marketRisk: riskPercent,
                    timestamp: Date()
                )
                providerTodaySummaries[provider] = providerSummary
                let summaryText = """
                **AI Analysis considers current market conditions, diversification, and risk factors.
                """
                providerSummaries[provider] = summaryText
                print("✅ [Generate Summary] DeepSeek summary stored successfully")
            default:
                print("🔵 [Generate Summary] Using MultiProviderAIService path")
                // For non-DeepSeek providers, fall back to MultiProviderAIService portfolio insights so the result changes per provider
                let aiStocks = symbols.map { symbol in
                    Models.AIStock(symbol: symbol, price: 150, change: 2, changePercent: 1.3)
                }
                let portfolioInsights = try await aiService.generatePortfolioInsights(for: aiStocks, using: provider)
                print("🔵 [Generate Summary] Received insights from MultiProviderAIService")
                if let portfolioInsights = portfolioInsights {
                    print("✅ [Generate Summary] Found insights for \(provider.displayName)")
                    // Map generic portfolio insights into TodayAISummary heuristically
                    let confidencePercent = max(0, min(100, portfolioInsights.confidenceScore))
                    let riskPercent: Double
                    switch portfolioInsights.riskLevel.lowercased() {
                    case "low": riskPercent = 20
                    case "medium": riskPercent = 50
                    case "high": riskPercent = 80
                    default: riskPercent = 50
                    }
                    providerTodaySummaries[provider] = TodayAISummary(
                        confidenceProfitScore: confidencePercent,
                        marketRisk: riskPercent,
                        timestamp: portfolioInsights.timestamp
                    )
                    providerSummaries[provider] = portfolioInsights.summary
                    print("✅ [Generate Summary] Stored insights for \(provider.displayName)")
                } else {
                    print("⚠️ [Generate Summary] No insights found for \(provider.displayName)")
                    providerTodaySummaries[provider] = nil
                    providerSummaries[provider] = "**Analysis Unavailable** for this provider."
                }
            }
        } catch {
            print("❌ [Generate Summary] Error for \(provider.displayName): \(error.localizedDescription)")
            providerTodaySummaries[provider] = nil
            providerSummaries[provider] = "**Analysis Failed:**\n\(error.localizedDescription)"
        }
    }
    
    private func generateStockInsights(for provider: AIProvider, symbols: [String]) async {
        // Build a quick lookup for real per-stock data so each symbol uses its own context
        let stockContext: [String: (current: Double, previous: Double)] = portfolioManager.items.reduce(into: [:]) { dict, item in
            if let cur = item.currentPrice, let prev = item.previousClose { dict[item.symbol] = (cur, prev) }
        }
        
        print("📊 [Stock Insights] Generating for \(symbols.count) symbols via \(provider.displayName)")
        print("📊 [Stock Insights] Stock context available for: \(stockContext.keys.sorted())")
        
        var insights: [String: AIStockInsight] = [:]
        await withTaskGroup(of: (String, AIStockInsight?).self) { group in
            for symbol in symbols {
                group.addTask {
                    do {
                        // Get price context or use fallback values
                        let (currentPrice, previousClose): (Double, Double)
                        if let context = stockContext[symbol] {
                            currentPrice = context.current
                            previousClose = context.previous
                            print("🔄 [Stock Insights] Requesting prediction for \(symbol) with real prices: $\(currentPrice)")
                        } else {
                            // Fallback to default values if no context available
                            currentPrice = 100.0
                            previousClose = 99.0
                            print("⚠️ [Stock Insights] Using fallback prices for \(symbol)")
                        }
                        
                        // Call the version with price context
                        if let enhanced = try await aiService.generateStockPrediction(
                            for: symbol, 
                            using: provider, 
                            currentPrice: currentPrice, 
                            previousClose: previousClose, 
                            quantity: 1.0
                        ) {
                            print("✅ [Stock Insights] Received prediction for \(symbol)")
                            // Normalize to 0-100 range
                            func normalize(_ value: Double) -> Double {
                                if value >= 0 && value <= 1 { return value * 100 }
                                return min(max(value, 0), 100)
                            }
                            let confidenceScore = normalize(enhanced.marketSignal.profitConfidenceScore)
                            let profitLikelihood = normalize(enhanced.marketSignal.todaysProfitLikelihood)
                            let gainPotential = normalize(enhanced.marketSignal.forecastedGainPotential)
                            let upsideChance = normalize(enhanced.marketSignal.projectedUpsideChance)
                            let aiMarketSignalScore = (profitLikelihood * 0.35) + (gainPotential * 0.25) + (confidenceScore * 0.25) + (upsideChance * 0.15)
                            let finalInsight = AIStockInsight(
                                symbol: symbol,
                                aiMarketSignalScore: aiMarketSignalScore,
                                profitLikelihood: profitLikelihood,
                                gainPotential: gainPotential,
                                confidenceScore: confidenceScore,
                                upsideChance: upsideChance,
                                timestamp: enhanced.timestamp
                            )
                            return (symbol, finalInsight)
                        } else {
                            return (symbol, nil)
                        }
                    } catch {
                        print("❌ Failed to generate insight for \(symbol) via \(await provider.displayName): \(error)")
                        return (symbol, nil)
                    }
                }
            }
            for await (symbol, insight) in group {
                if let insight { 
                    insights[symbol] = insight
                    print("✅ [Stock Insights] Added insight for \(symbol)")
                } else {
                    print("⚠️ [Stock Insights] No insight generated for \(symbol)")
                }
            }
        }
        print("📊 [Stock Insights] Completed: \(insights.count) insights generated out of \(symbols.count) symbols")
        providerStockInsights[provider] = insights
    }
    
    private func generateMarketingBriefing(for provider: AIProvider, symbols: [String]) async {
        do {
            let customPrompt = settingsManager.analyzeMyInvestmentPrompt
            if let briefing = try await aiService.generateMarketingBriefing(for: symbols, using: provider, customPrompt: customPrompt) {
                providerMarketingBriefings[provider] = briefing
            } else {
                providerMarketingBriefings[provider] = nil
            }
        } catch {
            print("❌ Failed to generate marketing briefing for \(provider.displayName): \(error)")
            providerMarketingBriefings[provider] = nil
        }
    }
    
    // MARK: - Helpers & Color Logic
    
    private var marketingBriefingEmptyMessage: String {
        if !settingsManager.isDeepSeekKeyValid {
            return "DeepSeek API key required. Please configure your API key in Settings."
        } else {
            return "Add stocks to your portfolio to generate an AI marketing briefing."
        }
    }
    
    private func getPortfolioSymbols() -> [String] {
        return portfolioManager.items.map(\.symbol).filter { !$0.isEmpty }
    }
    
    private func confidenceColor(_ score: Double) -> Color {
        switch score {
        case 71...: TaskinTheme.success
        case 41...70: .orange
        default: TaskinTheme.error
        }
    }
    
    private func riskColorForPercentage(_ risk: Double) -> Color {
        switch risk {
        case 0...40: TaskinTheme.success
        case 41...70: .orange
        default: TaskinTheme.error
        }
    }
    
    private func signalScoreColor(_ score: Double) -> Color {
        confidenceColor(score)
    }
    
    private func profitLikelihoodColor(_ likelihood: Double) -> Color {
        confidenceColor(likelihood)
    }
    
    private func gainPotentialColor(_ gain: Double) -> Color {
        switch gain {
        case 3.1...: TaskinTheme.success
        case 1.1...3: .orange
        default: .gray
        }
    }
    
    private func upsideChanceColor(_ chance: Double) -> Color {
        confidenceColor(chance)
    }
}

// MARK: - Metric Info & Sheet

enum MetricInfo: Identifiable {
    case confidence, risk, profitLikelihood, gainPotential
    var id: Self { self }
    
    var title: String {
        switch self {
        case .confidence: return "AI Confidence Score"
        case .risk: return "Risk Level"
        case .profitLikelihood: return "Profit Likelihood"
        case .gainPotential: return "Gain Potential"
        }
    }
    
    var description: String {
        switch self {
        case .confidence: "Measures the AI's conviction in its analysis. Higher scores indicate stronger conviction."
        case .risk: "Assesses overall portfolio risk based on volatility, concentration, and historical performance."
        case .profitLikelihood: "The probability of positive returns in the next trading session."
        case .gainPotential: "Estimated maximum upside potential based on current market conditions."
        }
    }
}

struct MetricExplanationSheet: View {
    let metricInfo: MetricInfo
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                Text(metricInfo.title).font(.largeTitle).fontWeight(.bold)
                Text(metricInfo.description).foregroundStyle(.secondary)
                Spacer()
            }
            .padding()
            .navigationTitle("Metric Info")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: - Data Models

struct TodayAISummary: Codable {
    let confidenceProfitScore: Double
    let marketRisk: Double
    let timestamp: Date
    var confidenceTrend: TrendDirection = .neutral
    var riskTrend: TrendDirection = .neutral
}

struct AIStockInsight: Codable {
    let symbol: String
    let aiMarketSignalScore: Double
    let profitLikelihood: Double
    let gainPotential: Double
    let confidenceScore: Double
    let upsideChance: Double
    let timestamp: Date
}

enum TrendDirection: String, CaseIterable, Codable {
    case up, neutral, down
    var icon: String {
        switch self {
        case .up: "arrow.up"
        case .neutral: "arrow.right"
        case .down: "arrow.down"
        }
    }
    var color: Color {
        switch self {
        case .up: TaskinTheme.success
        case .neutral: .gray
        case .down: TaskinTheme.error
        }
    }
}

