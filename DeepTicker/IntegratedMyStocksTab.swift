import SwiftUI

// MARK: - Local AI Stock Insight Data Model
struct LocalAIStockInsight {
    let symbol: String
    let aiMarketSignalScore: Double // 0-100 (composite)
    let profitLikelihood: Double // 0-100 (35% weight)
    let gainPotential: Double // 0-100 (25% weight) 
    let confidenceScore: Double // 0-100 (25% weight)
    let upsideChance: Double // 0-100 (15% weight)
    let timestamp: Date
    
    // Computed property for compatibility with validation
    var aiInsightScore: Double {
        let score = aiMarketSignalScore / 100.0 // Convert to 0-1 range for percentage formatting
        if score.isNaN || score.isInfinite { return 0.0 }
        return max(0.0, min(1.0, score)) // Clamp to 0-1 range to prevent UI issues
    }
    
    // Validation computed properties to ensure values are in expected range
    var validatedProfitLikelihood: Double {
        if profitLikelihood.isNaN || profitLikelihood.isInfinite { return 0.0 }
        return max(0.0, min(100.0, profitLikelihood))
    }
    
    var validatedGainPotential: Double {
        if gainPotential.isNaN || gainPotential.isInfinite { return 0.0 }
        return max(0.0, min(100.0, gainPotential))
    }
    
    var validatedConfidenceScore: Double {
        if confidenceScore.isNaN || confidenceScore.isInfinite { return 0.0 }
        return max(0.0, min(100.0, confidenceScore))
    }
    
    var validatedUpsideChance: Double {
        if upsideChance.isNaN || upsideChance.isInfinite { return 0.0 }
        return max(0.0, min(100.0, upsideChance))
    }
}


@MainActor
struct IntegratedMyStocksTab: View {
    // MARK: - Portfolio Management
    @ObservedObject private var portfolioManager = UnifiedPortfolioManager.shared
    @StateObject private var dataManager = DataManager.shared
    
    // MARK: - AI Services
    @ObservedObject private var configManager = SecureConfigurationManager.shared
    @StateObject private var aiService = MultiProviderAIService()
    @StateObject private var marketingBriefingManager = MarketingBriefingManager.shared
    
    // MARK: - UI State
    @State private var showingAddStock = false
    @State private var showingStockDetail: StockItem?
    @State private var editingStock: EditingStock?
    @State private var isRefreshing = false
    @State private var refreshTask: Task<Void, Never>?
    @State private var aiRefreshTask: Task<Void, Never>? // Dedicated task for AI operations
    
    // MARK: - AI State
    @State private var selectedProvider: AIProvider?
    @State private var aiProviderLoadingStates: [AIProvider: Bool] = [:]
    @State private var todayAISummary: String?
    @State private var stockInsights: [String: LocalAIStockInsight] = [:]
    @State private var providerMarketingBriefings: [AIProvider: DeepSeekManager.MarketingBriefing] = [:]
    @State private var aiLastUpdate: Date?
    @State private var isAILoading = false
    @State private var loadingStatus: String = ""
    @State private var aiErrorMessage: String?
    
    // MARK: - Supporting Types
    struct EditingStock: Identifiable, Equatable {
        let id = UUID()
        let stock: StockItem
        let index: Int
        
        static func == (lhs: EditingStock, rhs: EditingStock) -> Bool {
            lhs.id == rhs.id
        }
    }
    
    private var availableProviders: [AIProvider] {
        // Return all available providers from configuration
        configManager.availableAIProviders
    }
    
    var body: some View {
        NavigationStack {
            ZStack {
                backgroundGradient
                content
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { toolbarContent }
            .refreshable { 
                await refreshAllData()
                // Cancel any existing AI task before starting a new one
                aiRefreshTask?.cancel()
                aiRefreshTask = Task {
                    await refreshAIData()
                }
                await aiRefreshTask?.value
            }
            .task {
                // Ensure correct provider is selected on load
                if selectedProvider == nil || !availableProviders.contains(selectedProvider!) {
                    if let firstAvailable = availableProviders.first {
                        selectedProvider = firstAvailable
                    }
                }
                
                // Only fetch if we haven't recently or if it's empty
                if todayAISummary == nil && selectedProvider != nil {
                    aiRefreshTask?.cancel()
                    aiRefreshTask = Task {
                        await refreshAIData()
                    }
                }
            }
            // Auto-refresh when DeepSeek key is added/updated
            .onChange(of: configManager.deepSeekAPIKey) { _, newKey in
                Task {
                    // If key was just added (not empty) and we match provider, refresh
                    if !newKey.isEmpty {
                        // Ensure provider is selected
                        if selectedProvider == nil {
                            selectedProvider = .deepSeek
                        }
                        
                        // Only refresh if selected provider is DeepSeek
                        if selectedProvider == .deepSeek {
                            print("🔑 API Key updated, triggering refresh...")
                            aiRefreshTask?.cancel()
                            aiRefreshTask = Task {
                                await refreshAIData()
                            }
                        }
                    }
                }
            }
            // Handle general provider availability changes
            .onChange(of: availableProviders) { _, newProviders in
                Task {
                    if selectedProvider == nil, let first = newProviders.first {
                        selectedProvider = first
                        aiRefreshTask?.cancel()
                        aiRefreshTask = Task {
                            await refreshAIData()
                        }
                    } else if let selected = selectedProvider, !newProviders.contains(selected) {
                        // Current provider became unavailable/disabled
                        selectedProvider = newProviders.first
                        if selectedProvider != nil {
                            aiRefreshTask?.cancel()
                            aiRefreshTask = Task {
                                await refreshAIData()
                            }
                        }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showingAddStock) {
            AddStockView()
                .environmentObject(portfolioManager)
        }
        .sheet(item: $editingStock) { editingStock in
            EditStockView(stock: editingStock.stock, index: editingStock.index)
                .environmentObject(portfolioManager)
        }
        .sheet(item: $showingStockDetail) { stock in
            StockDetailSheet(stock: PortfolioStock(
                symbol: stock.symbol,
                currentPrice: stock.currentPrice ?? 0,
                previousClose: stock.previousClose ?? stock.currentPrice ?? 0,
                quantity: stock.quantity
            ))
                .environmentObject(dataManager)
        }
    }
    
    // MARK: - Background
    private var backgroundGradient: some View {
        LinearGradient(
            colors: [Color.blue.opacity(0.1), Color.purple.opacity(0.05)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .ignoresSafeArea()
    }
    
    // MARK: - Content
    private var content: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                headerSection
                
                // AI Provider Selection (if multiple providers available)
                if availableProviders.count > 1 {
                    aiProviderSelectionSection
                }
                
                // Today AI Summary
                if !availableProviders.isEmpty {
                    todayAISummarySection
                }
                
                portfolioSummarySection
                stocksListSection
                
                // AI Stock Insights (integrated with individual stocks)
                if !stockInsights.isEmpty {
                    aiStockInsightsSection
                }
                
                // AI Marketing Briefing
                if !availableProviders.isEmpty {
                    marketingBriefingSection
                }
            }
            .padding()
        }
    }
    
    // MARK: - Header Section
    private var headerSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("DeepTicker")
                        .font(.largeTitle)
                        .fontWeight(.bold)
                    
                    HStack(spacing: 4) {
                        if isRefreshing || isAILoading {
                            ProgressView()
                                .scaleEffect(0.7)
                        }
                        
                        if isAILoading && !loadingStatus.isEmpty {
                            Text(loadingStatus)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .transition(.opacity)
                        } else if let lastUpdate = dataManager.lastUpdateTime ?? aiLastUpdate {
                            Text("Updated \(lastUpdate, style: .relative)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                
                Spacer()
            }
        }
    }
    
    // MARK: - AI Provider Selection
    private var aiProviderSelectionSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("AI Analysis Provider")
                .font(.headline)
                .fontWeight(.semibold)
            
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(availableProviders, id: \.self) { provider in
                        Button {
                            // Only refresh if changing providers
                            if selectedProvider != provider {
                                selectedProvider = provider
                                // Cancel previous task
                                aiRefreshTask?.cancel()
                                aiRefreshTask = Task {
                                    await refreshAIData()
                                }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: provider.iconName)
                                    .foregroundStyle(provider.primaryColor)
                                
                                Text(provider.displayName)
                                    .font(.subheadline)
                                    .fontWeight(.medium)
                                
                                if aiProviderLoadingStates[provider] == true {
                                    ProgressView()
                                        .scaleEffect(0.7)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 20)
                                    .fill(selectedProvider == provider ? provider.primaryColor.opacity(0.2) : Color(.systemGray6))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 20)
                                    .stroke(selectedProvider == provider ? provider.primaryColor : Color.clear, lineWidth: 2)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 1)
            }
        }
        .padding()
        .background(.regularMaterial)
        .cornerRadius(12)
    }
    
    // MARK: - Today AI Summary
    private var todayAISummarySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: selectedProvider?.iconName ?? "brain.head.profile")
                    .foregroundStyle(selectedProvider?.primaryColor ?? .blue)
                    .font(.title2)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("Today AI Summary")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    if let provider = selectedProvider {
                        Text("Powered by \(provider.displayName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                if isAILoading {
                    ProgressView()
                        .scaleEffect(0.8)
                }
            }
            
            // Disclaimer
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.caption)
                
                Text("Experimental AI signal. Not investment advice.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fontWeight(.medium)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.orange.opacity(0.1))
            .cornerRadius(8)
            
            if let error = aiErrorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.circle.fill")
                        .foregroundStyle(.red)
                    Text(error)
                        .font(.callout)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.leading)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.05))
                .cornerRadius(8)
            } else if let summary = todayAISummary {
                Text(summary)
                    .font(.body)
                    .foregroundStyle(.primary)
                    .padding()
                    .background(Color(.systemGray6))
                    .cornerRadius(8)
            } else if isAILoading {
                HStack {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text(loadingStatus.isEmpty ? "Generating AI summary..." : loadingStatus)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .center)
            } else if portfolioManager.items.isEmpty {
                Text("Add stocks to your portfolio to generate AI summary")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .center)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "brain.head.profile")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    
                    Text("No insights available")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    
                    Button("Retry Analysis") {
                        aiRefreshTask?.cancel()
                        aiRefreshTask = Task {
                            await refreshAIData()
                        }
                    }
                    .font(.caption)
                    .buttonStyle(.bordered)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding()
        .background(.regularMaterial)
        .cornerRadius(12)
    }
    
    // MARK: - Portfolio Summary
    private var portfolioSummarySection: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Portfolio Overview")
                .font(.headline)
                .fontWeight(.semibold)
            
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                PortfolioMetricCard(
                    title: "Total Value",
                    value: portfolioManager.totalCurrentValue.formatted(.currency(code: "USD")),
                    change: portfolioManager.totalCurrentValue - portfolioManager.initialValue,
                    changePercent: portfolioManager.earningsPercent ?? 0.0,
                    icon: "dollarsign.circle.fill",
                    color: .blue
                )
                
                PortfolioMetricCard(
                    title: "Today's Change",
                    value: portfolioManager.totalDailyChange.formatted(.currency(code: "USD")),
                    change: portfolioManager.totalDailyChange,
                    changePercent: portfolioManager.totalDailyChangePercentage,
                    icon: "chart.line.uptrend.xyaxis",
                    color: portfolioManager.totalDailyChange >= 0 ? .green : .red
                )
            }
        }
        .padding()
        .background(.regularMaterial)
        .cornerRadius(12)
    }
    
    // MARK: - Stocks List
    private var stocksListSection: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Holdings")
                    .font(.headline)
                    .fontWeight(.semibold)
                
                Spacer()
                
                Text("\(portfolioManager.items.count) stocks")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            
            if portfolioManager.items.isEmpty {
                emptyStateView
            } else {
                LazyVStack(spacing: 12) {
                    ForEach(Array(portfolioManager.items.enumerated()), id: \.element.id) { index, stock in
                        CustomStockRowView(stock: stock, aiInsight: stockInsights[stock.symbol]) {
                            showingStockDetail = stock
                        }
                        .onLongPressGesture {
                            editingStock = EditingStock(stock: stock, index: index)
                        }
                    }
                }
            }
        }
        .padding()
        .background(.regularMaterial)
        .cornerRadius(12)
    }
    
    // MARK: - AI Stock Insights Summary
    private var aiStockInsightsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "tablecells")
                    .foregroundStyle(selectedProvider?.primaryColor ?? .purple)
                    .font(.title2)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI Stock Insights Summary")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    if let provider = selectedProvider {
                        Text("Powered by \(provider.displayName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
            }
            
            // Disclaimer
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.caption)
                
                Text("Experimental AI signal. Not investment advice.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fontWeight(.medium)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.orange.opacity(0.1))
            .cornerRadius(8)
            
            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                ForEach(Array(stockInsights.keys.sorted()), id: \.self) { symbol in
                    if let insight = stockInsights[symbol] {
                        AIInsightCard(symbol: symbol, insight: insight)
                    }
                }
            }
        }
        .padding()
        .background(.regularMaterial)
        .cornerRadius(12)
    }
    
    // MARK: - Marketing Briefing
    private var marketingBriefingSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .foregroundStyle(selectedProvider?.primaryColor ?? .orange)
                    .font(.title2)
                
                VStack(alignment: .leading, spacing: 2) {
                    Text("AI Marketing Briefing")
                        .font(.headline)
                        .fontWeight(.semibold)
                    
                    if let provider = selectedProvider {
                        Text("Powered by \(provider.displayName)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                
                Spacer()
                
                if isAILoading {
                    ProgressView()
                        .scaleEffect(0.8)
                }
            }
            
            // Disclaimer
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .font(.caption)
                
                Text("Experimental AI signal. Not investment advice.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fontWeight(.medium)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.orange.opacity(0.1))
            .cornerRadius(8)
            
            if let provider = selectedProvider, let briefing = providerMarketingBriefings[provider] {
                VStack(alignment: .leading, spacing: 12) {
                    if !briefing.overview.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Market Overview")
                                .font(.subheadline)
                                .fontWeight(.medium)
                            
                            Text(briefing.overview)
                                .font(.body)
                                .foregroundStyle(.primary)
                        }
                    }
                    
                    if !briefing.keyDrivers.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Key Drivers")
                                .font(.subheadline)
                                .fontWeight(.medium)
                            
                            Text(briefing.keyDrivers)
                                .font(.body)
                                .foregroundStyle(.primary)
                        }
                    }
                    
                    if !briefing.highlightsAndActivity.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Highlights & Activity")
                                .font(.subheadline)
                                .fontWeight(.medium)
                            
                            Text(briefing.highlightsAndActivity)
                                .font(.body)
                                .foregroundStyle(.primary)
                        }
                    }
                }
                .padding()
                .background(Color(.systemGray6))
                .cornerRadius(8)
            } else if isAILoading {
                HStack {
                    ProgressView()
                        .scaleEffect(0.8)
                    Text(loadingStatus.isEmpty ? "Generating marketing briefing..." : loadingStatus)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .center)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "chart.line.uptrend.xyaxis")
                        .font(.title2)
                        .foregroundStyle(.secondary)
                    
                    Text("Marketing briefing unavailable")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    
                    if selectedProvider == nil {
                        Text("Configure an AI Provider in Settings to enable briefing")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
                .padding()
                .frame(maxWidth: .infinity, alignment: .center)
            }
        }
        .padding()
        .background(.regularMaterial)
        .cornerRadius(12)
    }
    
    // MARK: - Empty State
    private var emptyStateView: some View {
        VStack(spacing: 16) {
            Image(systemName: "chart.pie")
                .font(.system(size: 48))
                .foregroundStyle(.secondary)
            
            Text("No Stocks Yet")
                .font(.headline)
                .fontWeight(.medium)
            
            Text("Add your first stock to start tracking your portfolio and get AI-powered insights.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            
            Button {
                showingAddStock = true
            } label: {
                Label("Add Stock", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
    
    // MARK: - Toolbar
    private var toolbarContent: some ToolbarContent {
        Group {
            ToolbarItem(placement: .topBarLeading) {
                ToolbarAppIconView(showAppName: true)
            }
            
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task {
                        await refreshAllData()
                        aiRefreshTask?.cancel()
                        aiRefreshTask = Task {
                            await refreshAIData()
                        }
                    }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(isRefreshing || isAILoading)
            }
        }
    }
    
    // MARK: - Data Management
    private func refreshAllData() async {
        guard !isRefreshing else { return }
        
        isRefreshing = true
        defer { isRefreshing = false }
        
        refreshTask?.cancel()
        refreshTask = Task {
            await dataManager.refreshAll()
            await portfolioManager.refreshAllPrices()
        }
        
        await refreshTask?.value
    }
    
    private func refreshAIData() async {
        // Ensure we have a valid provider selected from the available list
        if selectedProvider == nil || !availableProviders.contains(selectedProvider!) {
            if let firstAvailable = availableProviders.first {
                selectedProvider = firstAvailable
            } else {
                // If no providers are available at all
                aiErrorMessage = "No AI providers configured. Please add an API key in Settings."
                isAILoading = false
                return
            }
        }
        
        guard let provider = selectedProvider else { return }
        
        guard !portfolioManager.items.isEmpty else {
            aiErrorMessage = "Portfolio is empty."
            return
        }
        
        // Clear previous insights if we are switching providers or starting fresh
        // but only if not just an automatic refresh
        if stockInsights.isEmpty || selectedProvider != provider {
             stockInsights = [:]
        }
        
        isAILoading = true
        aiProviderLoadingStates[provider] = true
        aiErrorMessage = nil
        loadingStatus = "Fetching insights from \(provider.displayName)..."
        
        defer { 
            isAILoading = false
            aiProviderLoadingStates[provider] = false
            loadingStatus = ""
        }
        
        // Convert portfolio items to AIStock format
        let aiStocks = portfolioManager.items.map { stock in
            Models.AIStock(
                symbol: stock.symbol,
                price: stock.currentPrice ?? 0,
                change: (stock.currentPrice ?? 0) - (stock.purchasePrice ?? 0),
                changePercent: stock.dailyChange ?? 0
            )
        }
        
        // Track if we encountered a blocking error (like invalid API key)
        var blockingError: Error? = nil
        
        // 1. Generate Portfolio Summary using Unified Prompt Strategy
        loadingStatus = "Analyzing portfolio summary..."
        do {
            // Using the prompt from configManager ensures consistency across the app
            let portfolioPrompt = configManager.getPromptTemplate(for: .portfolio)
            
            if let insights = try await aiService.generatePortfolioInsights(
                for: aiStocks, 
                using: provider, 
                customPrompt: portfolioPrompt
            ) {
                todayAISummary = insights.summary
                aiLastUpdate = insights.timestamp
            }
        } catch {
            print("Failed to generate portfolio insights: \(error)")
            // If it's an auth error, we should probably stop
            if isBlockingError(error) {
                blockingError = error
                handleAIError(error, for: provider)
            } else if isCancelledError(error) {
                // Should stop if cancelled
                return
            } else {
                // Non-blocking error (e.g. timeout on summary), try individual stocks
                print("Continuing to individual stocks despite summary failure.")
            }
        }
        
        // 2. Generate Individual Stock Insights
        // Only proceed if we didn't get a blocking error
        if blockingError == nil {
            loadingStatus = "Analyzing individual stocks..."
            var newStockInsights: [String: LocalAIStockInsight] = [:]
            let predictionPrompt = configManager.getPromptTemplate(for: .prediction)
            
            await withTaskGroup(of: (String, LocalAIStockInsight?).self) { group in
                for stock in portfolioManager.items {
                    group.addTask {
                        do {
                            if let enhancedInsight = try await aiService.generateStockPrediction(
                                for: stock.symbol,
                                using: provider,
                                currentPrice: stock.currentPrice ?? 0,
                                previousClose: stock.previousClose ?? stock.currentPrice ?? 0,
                                quantity: stock.quantity,
                                customPrompt: predictionPrompt // Pass unified prompt
                            ) {
                                
                                // Calculate composite score (weighted average)
                                // Sanitize values to avoid crashes
                                func safeDouble(_ val: Double) -> Double {
                                    if val.isNaN || val.isInfinite { return 0.0 }
                                    return val
                                }
                                
                                var pl = safeDouble(enhancedInsight.marketSignal.todaysProfitLikelihood)
                                var gp = safeDouble(enhancedInsight.marketSignal.forecastedGainPotential)
                                var cs = safeDouble(enhancedInsight.marketSignal.profitConfidenceScore)
                                var uc = safeDouble(enhancedInsight.marketSignal.projectedUpsideChance)

                                // Heuristic: If all non-zero values are <= 1.0, assume the model returned 0-1 range instead of 0-100
                                // and scale them up
                                let values = [pl, gp, cs, uc].filter { $0 > 0.001 } // filter out almost-zero
                                if !values.isEmpty && values.allSatisfy({ $0 <= 1.0 }) {
                                    pl *= 100
                                    gp *= 100
                                    cs *= 100
                                    uc *= 100
                                }
                                
                                let compositeScore = (pl * 0.35) + (gp * 0.25) + (cs * 0.25) + (uc * 0.15)
                                
                                let aiStockInsight = LocalAIStockInsight(
                                    symbol: stock.symbol,
                                    aiMarketSignalScore: compositeScore,
                                    profitLikelihood: pl,
                                    gainPotential: gp,
                                    confidenceScore: cs,
                                    upsideChance: uc,
                                    timestamp: enhancedInsight.timestamp
                                )
                                
                                return (stock.symbol, aiStockInsight)
                            }
                        } catch {
                            print("Failed to generate stock insight for \(stock.symbol): \(error)")
                        }
                        return (stock.symbol, nil)
                    }
                }
                
                for await (symbol, insight) in group {
                    if let insight = insight {
                        newStockInsights[symbol] = insight
                    }
                }
            }
            
            // If we got some insights, update state
            if !newStockInsights.isEmpty {
                stockInsights = newStockInsights
            } else if stockInsights.isEmpty && blockingError == nil {
                 if todayAISummary == nil {
                     // Check if cancellation
                     if Task.isCancelled { return }
                     aiErrorMessage = "Analysis failed. Please check your API key or connection."
                 }
            }
        }
        
        // 3. Generate Marketing Briefing
        // Only proceed if no blocking error and not cancelled
        if blockingError == nil && !Task.isCancelled {
            loadingStatus = "Drafting marketing briefing..."
            let stockSymbols = portfolioManager.items.map { $0.symbol }

            do {
                // Pass nil or empty string to use the provider's dedicated briefing prompt
                // Using .portfolio prompt here was causing the "summary" format to be used instead of "briefing" format
                if let briefing = try await aiService.generateMarketingBriefing(for: stockSymbols, using: provider, customPrompt: "") {
                    providerMarketingBriefings[provider] = briefing
                }
            } catch {
                print("❌ Failed to generate marketing briefing: \(error)")
            }
        }
        
        aiLastUpdate = Date()
    }
    
    private func isCancelledError(_ error: Error) -> Bool {
        let nsError = error as NSError
        return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
    }
    
    private func isBlockingError(_ error: Error) -> Bool {
        let nsError = error as NSError
        // Check for 401 (Unauthorized) or 429 (Too Many Requests - blocking for this session usually)
        if nsError.code == 401 || error.localizedDescription.contains("401") || error.localizedDescription.contains("Invalid API Key") {
            return true
        }
        if nsError.code == 429 || error.localizedDescription.contains("429") || error.localizedDescription.contains("quota") {
            return true
        }
        return false
    }

    private func handleAIError(_ error: Error, for provider: AIProvider) {
        if isCancelledError(error) { return }
        
        let errorString = error.localizedDescription
        if errorString.contains("401") || errorString.contains("Invalid API Key") {
             aiErrorMessage = "Authentication failed for \(provider.displayName). Please check your API key."
        } else if errorString.contains("429") || errorString.contains("quota") {
             aiErrorMessage = "Rate limit or quota exceeded for \(provider.displayName)."
        } else {
             aiErrorMessage = "Unable to fetch AI insights from \(provider.displayName). \(error.localizedDescription)"
        }
    }
}

// MARK: - Supporting Views
struct PortfolioMetricCard: View {
    let title: String
    let value: String
    let change: Double
    let changePercent: Double
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .foregroundStyle(color)
                
                Spacer()
                
                Image(systemName: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                    .font(.caption)
                    .foregroundStyle(change >= 0 ? .green : .red)
            }
            
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            
            Text(value)
                .font(.headline)
                .fontWeight(.semibold)
            
            Text("\(change >= 0 ? "+" : "")\(changePercent.formatted(.percent.precision(.fractionLength(2))))")
                .font(.caption)
                .foregroundStyle(change >= 0 ? .green : .red)
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(8)
    }
}

struct CustomStockRowView: View {
    let stock: StockItem
    let aiInsight: LocalAIStockInsight?
    let action: () -> Void
    
    private var gainLoss: Double {
        guard let currentPrice = stock.currentPrice,
              let purchasePrice = stock.purchasePrice else { return 0 }
        return (currentPrice - purchasePrice) * stock.quantity
    }
    
    private var gainLossPercentage: Double {
        guard let currentPrice = stock.currentPrice,
              let purchasePrice = stock.purchasePrice,
              purchasePrice > 0 else { return 0 }
        return ((currentPrice - purchasePrice) / purchasePrice) * 100
    }
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(stock.symbol)
                            .font(.headline)
                            .fontWeight(.semibold)
                        
                        if aiInsight != nil {
                            Image(systemName: "brain.head.profile")
                                .font(.caption)
                                .foregroundStyle(.blue)
                        }
                    }
                    
                    Text("\(stock.quantity.formatted(.number.precision(.fractionLength(0)))) shares")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    
                    if let insight = aiInsight {
                        Text("AI Score: \(insight.aiInsightScore.formatted(.percent.precision(.fractionLength(0))))")
                            .font(.caption2)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.blue.opacity(0.1))
                            .cornerRadius(4)
                    }
                }
                
                Spacer()
                
                VStack(alignment: .trailing, spacing: 4) {
                    Text((stock.currentPrice ?? 0).formatted(.currency(code: "USD")))
                        .font(.headline)
                        .fontWeight(.medium)
                    
                    Text("\(gainLoss >= 0 ? "+" : "")\(gainLoss.formatted(.currency(code: "USD")))")
                        .font(.caption)
                        .foregroundStyle(gainLoss >= 0 ? .green : .red)
                    
                    Text("\(gainLossPercentage >= 0 ? "+" : "")\(gainLossPercentage.formatted(.percent.precision(.fractionLength(2))))")
                        .font(.caption2)
                        .foregroundStyle(gainLossPercentage >= 0 ? .green : .red)
                }
            }
        }
        .buttonStyle(.plain)
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(8)
    }
}

struct AIInsightCard: View {
    let symbol: String
    let insight: LocalAIStockInsight
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(symbol)
                    .font(.headline)
                    .fontWeight(.semibold)
                
                Spacer()
                
                Image(systemName: "brain.head.profile")
                    .foregroundStyle(.blue)
            }
            
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("AI Score")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text(insight.aiInsightScore.formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2)
                        .fontWeight(.medium)
                }
                
                HStack {
                    Text("Profit Likelihood")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text((insight.validatedProfitLikelihood / 100.0).formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2)
                        .fontWeight(.medium)
                }
                
                HStack {
                    Text("Confidence")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Text((insight.validatedConfidenceScore / 100.0).formatted(.percent.precision(.fractionLength(0))))
                        .font(.caption2)
                        .fontWeight(.medium)
                }
            }
        }
        .padding()
        .background(Color(.systemGray6))
        .cornerRadius(8)
    }
}

#Preview {
    IntegratedMyStocksTab()
        .environmentObject(UnifiedPortfolioManager.shared)
}
