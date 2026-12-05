import SwiftUI
import SwiftUI
import Combine

/// Consolidated Portfolio Manager
/// Replaces: DataManager, UnifiedPortfolioManager, and PortfolioManager
/// Single source of truth for all portfolio operations, AI predictions, and data management
@MainActor
final class ConsolidatedPortfolioManager: ObservableObject {
    static let shared = ConsolidatedPortfolioManager()
    
    // MARK: - Published Properties
    
    /// Portfolio items (stocks held by user)
    @Published var items: [StockItem] = [] {
        didSet {
            persist()
            notifyPortfolioChanged()
        }
    }
    
    /// Real-time stock quotes
    @Published var quotes: [String: StockQuote] = [:]
    
    /// AI predictions for each stock
    @Published var predictions: [String: AIInsight] = [:]
    
    /// Stock predictions (for UI compatibility)
    @Published var stockPredictions: [String: StockPrediction] = [:]
    
    /// Overall portfolio analysis
    @Published var portfolioAnalysis: PortfolioAnalysis?
    
    /// Loading states
    @Published var isRefreshing: Bool = false
    @Published var lastRefresh: Date? = nil
    @Published var errorMessage: String?
    
    // MARK: - Services & Dependencies
    private let stockPriceService = StockPriceService()
    private let aiService = MultiProviderAIService()
    private let cache = SmartCacheManager.shared
    
    // MARK: - Cache Keys
    private let portfolioKey = "Portfolio.items"
    private let refreshKey = "Portfolio.lastRefresh"
    private let predictionsKey = "Portfolio.predictions"
    private let analysisKey = "Portfolio.analysis"
    
    private var cancellables = Set<AnyCancellable>()
    
    // MARK: - Computed Properties
    
    var totalCurrentValue: Double {
        items.reduce(0) { $0 + $1.totalValue }
    }
    
    var initialValue: Double {
        items.reduce(0) { partial, item in
            guard let pp = item.purchasePrice else { return partial }
            return partial + (pp * item.quantity)
        }
    }
    
    var earningsPercent: Double? {
        let initial = initialValue
        guard initial > 0 else { return nil }
        let current = totalCurrentValue
        return (current - initial) / initial * 100.0
    }
    
    var totalDailyChange: Double {
        items.reduce(0) { total, item in
            guard let current = item.currentPrice,
                  let previous = item.previousClose,
                  previous > 0 else { return total }
            return total + ((current - previous) * item.quantity)
        }
    }
    
    var totalDailyChangePercentage: Double {
        let previousTotal = items.reduce(0) { total, item in
            guard let previous = item.previousClose else { return total }
            return total + (previous * item.quantity)
        }
        guard previousTotal > 0 else { return 0 }
        return (totalDailyChange / previousTotal) * 100
    }
    
    /// Legacy compatibility for DataManager
    var portfolio: [PortfolioStock] {
        items.map { item in
            PortfolioStock(
                symbol: item.symbol,
                currentPrice: item.currentPrice ?? 0,
                previousClose: item.previousClose ?? item.currentPrice ?? 0,
                quantity: item.quantity
            )
        }
    }
    
    // MARK: - Initialization
    
    private init() {
        loadFromCache()
        setupNotificationObservers()
    }
    
    // MARK: - CRUD Operations
    
    /// Add a new stock to the portfolio
    func add(symbol: String, name: String?, quantity: Double, purchasePrice: Double?, currentPrice: Double? = nil, previousClose: Double? = nil) {
        print("📊 [Portfolio] Adding stock: \(symbol)")
        
        let item = StockItem(
            symbol: symbol,
            name: name,
            quantity: quantity,
            purchasePrice: purchasePrice,
            currentPrice: currentPrice,
            previousClose: previousClose,
            lastUpdated: (currentPrice != nil) ? Date() : nil
        )
        
        items.append(item)
        
        // Trigger async refresh for new stock
        Task {
            await refreshStock(symbol: symbol)
        }
    }
    
    /// Add stock from PortfolioStock (legacy compatibility)
    func addStock(_ stock: PortfolioStock) {
        add(
            symbol: stock.symbol,
            name: nil,
            quantity: stock.quantity,
            purchasePrice: stock.previousClose > 0 ? stock.previousClose : nil,
            currentPrice: stock.currentPrice > 0 ? stock.currentPrice : nil,
            previousClose: stock.previousClose > 0 ? stock.previousClose : nil
        )
    }
    
    /// Remove stock at index
    func remove(at index: Int) {
        guard index < items.count else { return }
        let symbol = items[index].symbol
        items.remove(at: index)
        
        // Clean up related data
        quotes.removeValue(forKey: symbol)
        predictions.removeValue(forKey: symbol)
        
        print("🗑️ [Portfolio] Removed stock: \(symbol)")
    }
    
    /// Remove specific stock item
    func remove(_ item: StockItem) {
        items.removeAll { $0.id == item.id }
        quotes.removeValue(forKey: item.symbol)
        predictions.removeValue(forKey: item.symbol)
    }
    
    /// Update stock quantity and purchase price
    func update(_ item: StockItem, quantity: Double, purchasePrice: Double?) {
        guard let idx = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[idx].quantity = quantity
        items[idx].purchasePrice = purchasePrice
        print("✏️ [Portfolio] Updated \(item.symbol): qty=\(quantity)")
    }
    
    /// Update stock quantity at index
    func update(at index: Int, quantity: Double) {
        guard index < items.count else { return }
        items[index].quantity = quantity
    }
    
    // MARK: - Refresh Operations
    
    /// Complete refresh: prices + AI predictions + portfolio analysis
    func refreshAll() async {
        guard !isRefreshing else {
            print("⚠️ [Portfolio] Already refreshing, skipping")
            return
        }
        
        print("🔄 [Portfolio] Starting full refresh")
        isRefreshing = true
        errorMessage = nil
        
        do {
            // Step 1: Refresh all stock prices
            await refreshAllPrices()
            
            // Step 2: Refresh AI predictions for all stocks
            try await refreshAllPredictions()
            
            // Step 3: Generate portfolio-level analysis
            try await refreshPortfolioAnalysis()
            
            // Step 4: Check for alerts
            await checkAlerts()
            
            // Step 5: Save everything to cache
            saveToCache()
            
            lastRefresh = Date()
            print("✅ [Portfolio] Full refresh completed")
            
        } catch {
            errorMessage = error.localizedDescription
            print("❌ [Portfolio] Refresh failed: \(error)")
        }
        
        isRefreshing = false
    }
    
    /// Refresh only prices (faster operation)
    func refreshAllPrices() async {
        guard !items.isEmpty else { return }
        
        print("📈 [Portfolio] Refreshing prices for \(items.count) stocks")
        
        await withTaskGroup(of: (UUID, Double?, Double?).self) { group in
            for item in items {
                group.addTask {
                    let (current, previous) = await self.fetchPriceWithCache(for: item.symbol)
                    return (item.id, current, previous)
                }
            }
            
            var updated = items
            for await result in group {
                if let idx = updated.firstIndex(where: { $0.id == result.0 }) {
                    updated[idx].currentPrice = result.1
                    updated[idx].previousClose = result.2
                    updated[idx].lastUpdated = Date()
                }
            }
            items = updated
        }
        
        print("✅ [Portfolio] Prices refreshed")
    }
    
    /// Refresh a single stock (prices + prediction)
    func refreshStock(symbol: String) async {
        print("🔄 [Portfolio] Refreshing \(symbol)")
        
        // Fetch price
        let (current, previous) = await fetchPriceWithCache(for: symbol, forceRefresh: true)
        
        // Update item
        if let idx = items.firstIndex(where: { $0.symbol == symbol }) {
            items[idx].currentPrice = current
            items[idx].previousClose = previous
            items[idx].lastUpdated = Date()
        }
        
        // Fetch AI prediction
        do {
            try await refreshPrediction(for: symbol)
        } catch {
            print("⚠️ [Portfolio] Failed to refresh prediction for \(symbol): \(error)")
        }
    }
    
    /// Refresh AI predictions for all stocks
    private func refreshAllPredictions() async throws {
        let symbols = items.map { $0.symbol }
        guard !symbols.isEmpty else { return }
        
        print("🤖 [Portfolio] Refreshing AI predictions for \(symbols.count) stocks")
        
        await withTaskGroup(of: (String, AIInsight?).self) { group in
            for symbol in symbols {
                group.addTask {
                    do {
                        let insight = try await self.fetchPrediction(for: symbol)
                        return (symbol, insight)
                    } catch {
                        print("❌ [Portfolio] Prediction failed for \(symbol): \(error)")
                        return (symbol, nil)
                    }
                }
            }
            
            for await (symbol, insight) in group {
                if let insight = insight {
                    predictions[symbol] = insight
                }
            }
        }
        
        print("✅ [Portfolio] AI predictions refreshed")
    }
    
    /// Refresh single stock prediction
    private func refreshPrediction(for symbol: String) async throws {
        let insight = try await fetchPrediction(for: symbol)
        predictions[symbol] = insight
    }
    
    /// Generate portfolio-level AI analysis
    private func refreshPortfolioAnalysis() async throws {
        guard !items.isEmpty else {
            portfolioAnalysis = nil
            return
        }
        
        print("📊 [Portfolio] Generating portfolio analysis")
        
        let aiStocks = items.map { item in
            let current = item.currentPrice ?? 0
            let previous = item.previousClose ?? 0
            let change = current - previous
            let changePercent = previous > 0 ? (change / previous) * 100 : 0
            
            return Models.AIStock(
                symbol: item.symbol,
                price: current,
                change: change,
                changePercent: changePercent
            )
        }
        
        // Use first available AI provider (DeepSeek as default)
        let provider: AIProvider = .deepSeek
        
        if let insights = try await aiService.generatePortfolioInsights(
            for: aiStocks,
            using: provider
        ) {
            portfolioAnalysis = PortfolioAnalysis(
                confidenceScore: insights.confidenceScore,
                riskLevel: insights.riskLevel
            )
        }
        
        print("✅ [Portfolio] Analysis generated")
    }
    
    // MARK: - Price Fetching
    
    private func fetchPriceWithCache(for symbol: String, forceRefresh: Bool = false) async -> (current: Double?, previousClose: Double?) {
        let cacheKey = "stock_price_\(symbol.uppercased())"
        let cacheExpiry: TimeInterval = 300 // 5 minutes
        
        // Check cache first
        if !forceRefresh, let cachedData: CachedStockPrice = await cache.get(cacheKey, type: CachedStockPrice.self) {
            return (cachedData.currentPrice, cachedData.previousClose)
        }
        
        // Fetch fresh data
        do {
            let service = DefaultStockPriceService()
            let quote = try await service.fetchStockPrice(symbol: symbol, timeout: 10.0)
            
            // Cache the result
            let cachedPrice = CachedStockPrice(
                symbol: symbol,
                currentPrice: quote.currentPrice,
                previousClose: quote.previousClose,
                timestamp: quote.timestamp
            )
            await cache.set(cacheKey, value: cachedPrice, expiry: cacheExpiry)
            
            return (quote.currentPrice, quote.previousClose)
            
        } catch {
            print("⚠️ [Portfolio] Failed to fetch price for \(symbol): \(error)")
            return (nil, nil)
        }
    }
    
    // MARK: - AI Prediction Fetching
    
    private func fetchPrediction(for symbol: String) async throws -> AIInsight? {
        // Find the stock item to get current price and quantity
        guard let item = items.first(where: { $0.symbol == symbol }) else {
            return nil
        }
        
        let currentPrice = item.currentPrice ?? 0
        let previousClose = item.previousClose ?? currentPrice
        
        // Use first available AI provider (DeepSeek as default)
        let provider: AIProvider = .deepSeek
        
        guard let enhancedInsight = try await aiService.generateStockPrediction(
            for: symbol,
            using: provider,
            currentPrice: currentPrice,
            previousClose: previousClose,
            quantity: item.quantity
        ) else {
            return nil
        }
        
        return enhancedInsight.toAIInsight()
    }
    
    // MARK: - Alert System
    
    private func checkAlerts() async {
        // TODO: Implement alert checking logic
        // Currently NotificationService.checkForAlerts does not exist
        // Use NotificationManager.shared for notifications when implementing
    }
    
    // MARK: - Notifications
    
    private func setupNotificationObservers() {
        // Listen for external portfolio change events
        NotificationCenter.default.publisher(for: .portfolioDidChange)
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.saveToCache()
            }
            .store(in: &cancellables)
    }
    
    private func notifyPortfolioChanged() {
        NotificationCenter.default.post(
            name: .portfolioDidChange,
            object: self,
            userInfo: ["items": items]
        )
    }
    
    // MARK: - Persistence
    
    private func persist() {
        saveToCache()
    }
    
    private func loadFromCache() {
        if let data = UserDefaults.standard.data(forKey: portfolioKey),
           let decoded = try? JSONDecoder().decode([StockItem].self, from: data) {
            items = decoded
        }
        
        lastRefresh = UserDefaults.standard.object(forKey: refreshKey) as? Date
        
        if let data = UserDefaults.standard.data(forKey: predictionsKey),
           let decoded = try? JSONDecoder().decode([String: AIInsight].self, from: data) {
            predictions = decoded
        }
        
        if let data = UserDefaults.standard.data(forKey: analysisKey),
           let decoded = try? JSONDecoder().decode(PortfolioAnalysis.self, from: data) {
            portfolioAnalysis = decoded
        }
        
        print("📦 [Portfolio] Loaded \(items.count) stocks from cache")
    }
    
    private func saveToCache() {
        if let encoded = try? JSONEncoder().encode(items) {
            UserDefaults.standard.set(encoded, forKey: portfolioKey)
        }
        
        UserDefaults.standard.set(lastRefresh, forKey: refreshKey)
        
        if let encoded = try? JSONEncoder().encode(predictions) {
            UserDefaults.standard.set(encoded, forKey: predictionsKey)
        }
        
        if let analysis = portfolioAnalysis,
           let encoded = try? JSONEncoder().encode(analysis) {
            UserDefaults.standard.set(encoded, forKey: analysisKey)
        }
    }
    
    /// Clear all cached data
    func clearCache() {
        UserDefaults.standard.removeObject(forKey: portfolioKey)
        UserDefaults.standard.removeObject(forKey: refreshKey)
        UserDefaults.standard.removeObject(forKey: predictionsKey)
        UserDefaults.standard.removeObject(forKey: analysisKey)
        
        items = []
        predictions = [:]
        portfolioAnalysis = nil
        lastRefresh = nil
        
        print("🗑️ [Portfolio] Cache cleared")
    }
}

// MARK: - Notification Names
// Note: Notification names are defined in UnifiedPortfolioManager.swift to avoid redeclaration during consolidation.
// Once UnifiedPortfolioManager is removed, uncomment the extension below:
/*
extension Notification.Name {
    static let portfolioDidChange = Notification.Name("portfolioDidChange")
    static let stockPricesUpdated = Notification.Name("stockPricesUpdated")
}
*/

// MARK: - Supporting Types

// Note: CachedStockPrice is defined in UnifiedPortfolioManager.swift
// Once UnifiedPortfolioManager is removed, uncomment the struct below:
/*
struct CachedStockPrice: Codable {
    let symbol: String
    let currentPrice: Double?
    let previousClose: Double?
    let timestamp: Date
}
*/

// Note: StockPrediction and PredictionDirection are defined in AIModels.swift
// Note: AIInsight is now defined in PortfolioAnalysis.swift (shared models)

// MARK: - Type Conversion Extensions
// Note: The toAIInsight() extension for Models.EnhancedAIInsight is defined in DataManager.swift
// to avoid redeclaration during the consolidation phase.
