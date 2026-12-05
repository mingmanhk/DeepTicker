// MultiSourceFinanceAPI.swift
// Unified finance API that handles multiple data sources with priority fallback
// Priority: Yahoo Finance (Primary) → Alpha Vantage (Secondary) → Cache (Fallback)

import Foundation
import SwiftUI
import Combine

// MARK: - Data Source Priority

enum FinanceAPISource: String, CaseIterable, Codable, Sendable {
    case yahooFinance = "Yahoo Finance"
    case alphaVantage = "Alpha Vantage"
    case cache = "Cached Data"
    
    var displayName: String { rawValue }
    
    var priority: Int {
        switch self {
        case .yahooFinance: return 0    // Highest priority
        case .alphaVantage: return 1    // Secondary
        case .cache: return 2           // Fallback only
        }
    }
    
    var emoji: String {
        switch self {
        case .yahooFinance: return "🟣"
        case .alphaVantage: return "🟢"
        case .cache: return "📦"
        }
    }
}

// MARK: - Unified Models

struct UnifiedStockQuote: Sendable {
    let symbol: String
    let currentPrice: Double
    let previousClose: Double
    let dataSource: FinanceAPISource
    let timestamp: Date
    let isFromCache: Bool
    
    var change: Double {
        currentPrice - previousClose
    }
    
    var changePercent: Double {
        guard previousClose > 0 else { return 0 }
        return (change / previousClose) * 100
    }
}

struct UnifiedSearchResult: Sendable, Identifiable {
    let id = UUID()
    let symbol: String
    let name: String
    let type: String?
    let region: String?
    let dataSource: FinanceAPISource
}

// MARK: - Multi-Source Finance API

@MainActor
final class MultiSourceFinanceAPI: ObservableObject {
    static let shared = MultiSourceFinanceAPI()
    
    // Service instances
    private let yahooService = YahooFinanceService()
    private let alphaService = AlphaVantageService()
    private let cache = SmartCacheManager.shared
    
    // Status tracking
    @Published private(set) var lastDataSource: FinanceAPISource?
    @Published private(set) var lastRefreshTime: Date?
    @Published private(set) var lastError: Error?
    @Published private(set) var serviceHealth: [FinanceAPISource: Bool] = [:]
    
    // Configuration
    private let maxRetries: Int = 2
    private let baseTimeout: TimeInterval = 10.0
    
    init() {
        print("✅ Multi-Source Finance API initialized")
        print("   Priority: Yahoo Finance → Alpha Vantage → Cache")
    }
    
    // MARK: - Fetch Stock Price (with fallback chain)
    
    func fetchStockPrice(symbol: String, forceRefresh: Bool = false) async throws -> UnifiedStockQuote {
        let cacheKey = "unified_stock_quote_\(symbol.uppercased())"
        
        print("📊 Multi-Source API: Fetching price for \(symbol)")
        print("   Strategy: Yahoo Finance → Alpha Vantage → Cache")
        
        // Try Yahoo Finance first (Primary)
        do {
            let yahooStock = try await retryWithExponentialBackoff(maxRetries: maxRetries) {
                try await self.yahooService.fetchStockPrice(symbol: symbol)
            }
            
            let quote = UnifiedStockQuote(
                symbol: yahooStock.symbol,
                currentPrice: yahooStock.currentPrice,
                previousClose: yahooStock.previousClose,
                dataSource: .yahooFinance,
                timestamp: Date(),
                isFromCache: false
            )
            
            // Cache successful result
            await cacheQuote(quote, key: cacheKey)
            updateStatus(source: .yahooFinance, success: true, error: nil)
            
            print("✅ Using Yahoo Finance data for \(symbol)")
            return quote
            
        } catch {
            print("⚠️ Yahoo Finance failed for \(symbol): \(error.localizedDescription)")
            updateStatus(source: .yahooFinance, success: false, error: error)
        }
        
        // Try Alpha Vantage (Secondary)
        do {
            let alphaStock = try await retryWithExponentialBackoff(maxRetries: maxRetries) {
                try await self.alphaService.fetchStockPrice(symbol: symbol)
            }
            
            let quote = UnifiedStockQuote(
                symbol: alphaStock.symbol,
                currentPrice: alphaStock.currentPrice,
                previousClose: alphaStock.previousClose,
                dataSource: .alphaVantage,
                timestamp: Date(),
                isFromCache: false
            )
            
            // Cache successful result
            await cacheQuote(quote, key: cacheKey)
            updateStatus(source: .alphaVantage, success: true, error: nil)
            
            print("✅ Using Alpha Vantage data for \(symbol)")
            return quote
            
        } catch {
            print("⚠️ Alpha Vantage failed for \(symbol): \(error.localizedDescription)")
            updateStatus(source: .alphaVantage, success: false, error: error)
        }
        
        // Final fallback: Use cached data
        if !forceRefresh, let cachedQuote: CachedUnifiedQuote = await cache.get(cacheKey, type: CachedUnifiedQuote.self) {
            print("📦 Using cached data for \(symbol)")
            
            let quote = UnifiedStockQuote(
                symbol: cachedQuote.symbol,
                currentPrice: cachedQuote.currentPrice,
                previousClose: cachedQuote.previousClose,
                dataSource: .cache,
                timestamp: cachedQuote.timestamp,
                isFromCache: true
            )
            
            updateStatus(source: .cache, success: true, error: nil)
            return quote
        }
        
        // All sources failed
        let error = NSError(
            domain: "MultiSourceFinanceAPI",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "All data sources failed for \(symbol). Yahoo Finance and Alpha Vantage are unavailable, and no cached data exists."]
        )
        
        updateStatus(source: nil, success: false, error: error)
        throw error
    }
    
    // MARK: - Batch Fetch (Yahoo Finance optimized)
    
    func fetchBatchQuotes(symbols: [String]) async throws -> [UnifiedStockQuote] {
        guard !symbols.isEmpty else { return [] }
        
        print("📊 Multi-Source API: Batch fetching \(symbols.count) symbols")
        
        // Try Yahoo Finance batch API first
        do {
            let yahooQuotes = try await yahooService.fetchBatchQuotes(symbols: symbols)
            
            let unifiedQuotes = yahooQuotes.compactMap { quote -> UnifiedStockQuote? in
                guard let price = quote.regularMarketPrice else { return nil }
                
                return UnifiedStockQuote(
                    symbol: quote.symbol,
                    currentPrice: price,
                    previousClose: quote.regularMarketPreviousClose ?? price,
                    dataSource: .yahooFinance,
                    timestamp: Date(),
                    isFromCache: false
                )
            }
            
            // Cache all successful results
            for quote in unifiedQuotes {
                let cacheKey = "unified_stock_quote_\(quote.symbol.uppercased())"
                await cacheQuote(quote, key: cacheKey)
            }
            
            updateStatus(source: .yahooFinance, success: true, error: nil)
            print("✅ Batch fetch successful from Yahoo Finance: \(unifiedQuotes.count)/\(symbols.count)")
            
            return unifiedQuotes
            
        } catch {
            print("⚠️ Yahoo Finance batch failed: \(error.localizedDescription)")
            updateStatus(source: .yahooFinance, success: false, error: error)
        }
        
        // Fallback: Fetch individually using fallback chain
        print("⚠️ Falling back to individual fetches")
        
        return await withTaskGroup(of: UnifiedStockQuote?.self) { group in
            for symbol in symbols {
                group.addTask {
                    try? await self.fetchStockPrice(symbol: symbol)
                }
            }
            
            var quotes: [UnifiedStockQuote] = []
            for await quote in group {
                if let quote = quote {
                    quotes.append(quote)
                }
            }
            
            return quotes
        }
    }
    
    // MARK: - Search Symbol (with fallback)
    
    func searchSymbol(_ query: String) async throws -> [UnifiedSearchResult] {
        guard !query.isEmpty else { return [] }
        
        print("🔍 Multi-Source API: Searching for '\(query)'")
        
        // Try Yahoo Finance first
        do {
            let yahooResults = try await yahooService.searchSymbol(query)
            
            let unified = yahooResults.map { result in
                UnifiedSearchResult(
                    symbol: result.symbol,
                    name: result.displayName,
                    type: result.quoteType,
                    region: result.exchange,
                    dataSource: .yahooFinance
                )
            }
            
            updateStatus(source: .yahooFinance, success: true, error: nil)
            print("✅ Search successful from Yahoo Finance: \(unified.count) results")
            
            return unified
            
        } catch {
            print("⚠️ Yahoo Finance search failed: \(error.localizedDescription)")
            updateStatus(source: .yahooFinance, success: false, error: error)
        }
        
        // Fallback to Alpha Vantage
        do {
            let alphaResults = try await alphaService.searchSymbol(query)
            
            let unified = alphaResults.map { result in
                UnifiedSearchResult(
                    symbol: result.symbol,
                    name: result.name,
                    type: result.type,
                    region: result.region,
                    dataSource: .alphaVantage
                )
            }
            
            updateStatus(source: .alphaVantage, success: true, error: nil)
            print("✅ Search successful from Alpha Vantage: \(unified.count) results")
            
            return unified
            
        } catch {
            print("⚠️ Alpha Vantage search failed: \(error.localizedDescription)")
            updateStatus(source: .alphaVantage, success: false, error: error)
            throw error
        }
    }
    
    // MARK: - Service Health Check
    
    func checkServiceHealth() async {
        print("🏥 Checking service health...")
        
        // Test Yahoo Finance
        do {
            _ = try await yahooService.fetchStockPrice(symbol: "AAPL")
            serviceHealth[.yahooFinance] = true
            print("✅ Yahoo Finance: Healthy")
        } catch {
            serviceHealth[.yahooFinance] = false
            print("❌ Yahoo Finance: Unhealthy - \(error.localizedDescription)")
        }
        
        // Test Alpha Vantage
        do {
            _ = try await alphaService.fetchStockPrice(symbol: "AAPL")
            serviceHealth[.alphaVantage] = true
            print("✅ Alpha Vantage: Healthy")
        } catch {
            serviceHealth[.alphaVantage] = false
            print("❌ Alpha Vantage: Unhealthy - \(error.localizedDescription)")
        }
    }
    
    // MARK: - Private Helpers
    
    private func retryWithExponentialBackoff<T>(
        maxRetries: Int,
        operation: @escaping () async throws -> T
    ) async throws -> T {
        var lastError: Error?
        
        for attempt in 0..<maxRetries {
            do {
                return try await operation()
            } catch {
                lastError = error
                
                // Don't retry on certain errors
                if let yahooError = error as? YahooFinanceService.YahooFinanceError {
                    switch yahooError {
                    case .noAPIKey, .symbolNotFound, .invalidURL:
                        throw error
                    default:
                        break
                    }
                }
                
                if let alphaError = error as? AlphaVantageService.AlphaVantageError {
                    switch alphaError {
                    case .noAPIKey, .invalidURL:
                        throw error
                    default:
                        break
                    }
                }
                
                // Don't retry on the last attempt
                if attempt == maxRetries - 1 {
                    break
                }
                
                // Exponential backoff: 0.5s, 1s, 2s, etc.
                let delay = 0.5 * pow(2.0, Double(attempt))
                try await Task.sleep(for: .milliseconds(Int(delay * 1000)))
            }
        }
        
        throw lastError ?? NSError(
            domain: "MultiSourceFinanceAPI",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "Max retry attempts exceeded"]
        )
    }
    
    private func updateStatus(source: FinanceAPISource?, success: Bool, error: Error?) {
        lastDataSource = source
        lastRefreshTime = Date()
        lastError = error
        
        if let source = source {
            serviceHealth[source] = success
        }
    }
    
    private func cacheQuote(_ quote: UnifiedStockQuote, key: String) async {
        let cached = CachedUnifiedQuote(
            symbol: quote.symbol,
            currentPrice: quote.currentPrice,
            previousClose: quote.previousClose,
            dataSource: quote.dataSource,
            timestamp: quote.timestamp
        )
        
        // Cache for 5 minutes for live data, 1 hour for cached data
        let cacheExpiry: TimeInterval = quote.isFromCache ? 3600 : 300
        await cache.set(key, value: cached, expiry: cacheExpiry)
    }
}

// MARK: - Cached Model

struct CachedUnifiedQuote: Codable, Sendable {
    let symbol: String
    let currentPrice: Double
    let previousClose: Double
    let dataSource: FinanceAPISource
    let timestamp: Date
    
    init(symbol: String, currentPrice: Double, previousClose: Double, dataSource: FinanceAPISource, timestamp: Date) {
        self.symbol = symbol
        self.currentPrice = currentPrice
        self.previousClose = previousClose
        self.dataSource = dataSource
        self.timestamp = timestamp
    }
    
    enum CodingKeys: String, CodingKey {
        case symbol, currentPrice, previousClose, dataSource, timestamp
    }
    
    nonisolated init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        symbol = try container.decode(String.self, forKey: .symbol)
        currentPrice = try container.decode(Double.self, forKey: .currentPrice)
        previousClose = try container.decode(Double.self, forKey: .previousClose)
        dataSource = try container.decode(FinanceAPISource.self, forKey: .dataSource)
        timestamp = try container.decode(Date.self, forKey: .timestamp)
    }
    
    nonisolated func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(symbol, forKey: .symbol)
        try container.encode(currentPrice, forKey: .currentPrice)
        try container.encode(previousClose, forKey: .previousClose)
        try container.encode(dataSource, forKey: .dataSource)
        try container.encode(timestamp, forKey: .timestamp)
    }
}

// MARK: - Compatibility Extension for StockQuote

extension UnifiedStockQuote {
    func toStockQuote() -> StockQuote {
        StockQuote(
            currentPrice: currentPrice,
            previousClose: previousClose,
            dataSource: dataSource.toStockQuoteDataSource(),
            timestamp: timestamp,
            isFromCache: isFromCache
        )
    }
}

extension FinanceAPISource {
    func toStockQuoteDataSource() -> StockQuote.DataSource {
        switch self {
        case .yahooFinance, .alphaVantage:
            return .alphaVantage  // Map to existing enum value
        case .cache:
            return .cache
        }
    }
}
