// YahooFinanceService.swift
// Yahoo Finance API implementation using RapidAPI

import Foundation

final class YahooFinanceService: Sendable {
    private let apiHost = "apidojo-yahoo-finance-v1.p.rapidapi.com"
    private let baseURL = "https://apidojo-yahoo-finance-v1.p.rapidapi.com"
    
    private var apiKey: String {
        // Check if API key is in Info.plist
        if let key = Bundle.main.object(forInfoDictionaryKey: "YahooFinanceAPIKey") as? String, !key.isEmpty {
            let masked = key.count >= 4 ? "***" + key.suffix(4) : "***" + key
            print("🔑 YahooFinanceService using API key from Info.plist: \(masked)")
            return key
        }
        
        // Fallback to SecureConfigurationManager
        let configManager = SecureConfigurationManager.shared
        let settingsKey = configManager.yahooFinanceAPIKey
        
        if !settingsKey.isEmpty {
            let masked = settingsKey.count >= 4 ? "***" + settingsKey.suffix(4) : "***" + settingsKey
            print("🔑 YahooFinanceService using API key from SecureConfigurationManager: \(masked)")
            return settingsKey
        }
        
        print("🔑 YahooFinanceService: No API key configured")
        return ""
    }
    
    enum YahooFinanceError: Error, LocalizedError {
        case invalidURL
        case noAPIKey
        case noData
        case invalidResponse
        case rateLimitExceeded
        case symbolNotFound
        
        var errorDescription: String? {
            switch self {
            case .invalidURL:
                return "Invalid URL"
            case .noAPIKey:
                return "No Yahoo Finance API key provided. Please set your RapidAPI key in settings."
            case .noData:
                return "No data received from Yahoo Finance"
            case .invalidResponse:
                return "Invalid response format from Yahoo Finance"
            case .rateLimitExceeded:
                return "Yahoo Finance API rate limit exceeded. Please try again later."
            case .symbolNotFound:
                return "Stock symbol not found"
            }
        }
    }
    
    // MARK: - Fetch Stock Price
    
    func fetchStockPrice(symbol: String) async throws -> YahooStock {
        guard !apiKey.isEmpty else {
            throw YahooFinanceError.noAPIKey
        }
        
        // URL encode the symbol
        let encodedSymbol = symbol.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? symbol
        
        guard let url = URL(string: "\(baseURL)/market/v2/get-quotes?symbols=\(encodedSymbol)&region=US") else {
            throw YahooFinanceError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(apiHost, forHTTPHeaderField: "X-RapidAPI-Host")
        request.setValue(apiKey, forHTTPHeaderField: "X-RapidAPI-Key")
        request.timeoutInterval = 10.0
        
        print("📊 Yahoo Finance: Fetching price for \(symbol)...")
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            // Check HTTP response
            if let httpResponse = response as? HTTPURLResponse {
                print("📊 Yahoo Finance HTTP status: \(httpResponse.statusCode)")
                
                if httpResponse.statusCode == 429 {
                    throw YahooFinanceError.rateLimitExceeded
                }
                
                if httpResponse.statusCode == 404 {
                    throw YahooFinanceError.symbolNotFound
                }
                
                if httpResponse.statusCode >= 400 {
                    throw YahooFinanceError.invalidResponse
                }
            }
            
            // Debug: print raw response
            if let jsonString = String(data: data, encoding: .utf8) {
                print("📊 Yahoo Finance raw response: \(String(jsonString.prefix(300)))...")
            }
            
            let decoder = JSONDecoder()
            let batchResponse = try decoder.decode(YahooBatchQuoteResponse.self, from: data)
            
            guard let quote = batchResponse.quoteResponse.result.first else {
                throw YahooFinanceError.symbolNotFound
            }
            
            guard let price = quote.regularMarketPrice else {
                throw YahooFinanceError.invalidResponse
            }
            
            print("✅ Yahoo Finance: Success! Price: $\(String(format: "%.2f", price))")
            
            return YahooStock(
                symbol: quote.symbol,
                currentPrice: price,
                previousClose: quote.regularMarketPreviousClose ?? price
            )
            
        } catch let decodingError as DecodingError {
            print("🔴 Yahoo Finance decoding error: \(decodingError)")
            throw YahooFinanceError.invalidResponse
        } catch let error as YahooFinanceError {
            throw error
        } catch {
            print("🔴 Yahoo Finance network error: \(error)")
            throw error
        }
    }
    
    // MARK: - Batch Fetch Quotes
    
    func fetchBatchQuotes(symbols: [String]) async throws -> [YahooQuote] {
        guard !apiKey.isEmpty else {
            throw YahooFinanceError.noAPIKey
        }
        
        guard !symbols.isEmpty else {
            return []
        }
        
        let symbolList = symbols.joined(separator: ",")
        let encodedSymbols = symbolList.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? symbolList
        
        guard let url = URL(string: "\(baseURL)/market/v2/get-quotes?symbols=\(encodedSymbols)&region=US") else {
            throw YahooFinanceError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(apiHost, forHTTPHeaderField: "X-RapidAPI-Host")
        request.setValue(apiKey, forHTTPHeaderField: "X-RapidAPI-Key")
        request.timeoutInterval = 15.0
        
        print("📊 Yahoo Finance: Fetching batch quotes for \(symbols.count) symbols...")
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse {
                print("📊 Yahoo Finance HTTP status: \(httpResponse.statusCode)")
                
                if httpResponse.statusCode == 429 {
                    throw YahooFinanceError.rateLimitExceeded
                }
                
                if httpResponse.statusCode >= 400 {
                    throw YahooFinanceError.invalidResponse
                }
            }
            
            let decoder = JSONDecoder()
            let batchResponse = try decoder.decode(YahooBatchQuoteResponse.self, from: data)
            
            print("✅ Yahoo Finance: Batch fetch successful, got \(batchResponse.quoteResponse.result.count) quotes")
            
            return batchResponse.quoteResponse.result
            
        } catch let decodingError as DecodingError {
            print("🔴 Yahoo Finance batch decoding error: \(decodingError)")
            throw YahooFinanceError.invalidResponse
        } catch let error as YahooFinanceError {
            throw error
        } catch {
            print("🔴 Yahoo Finance batch network error: \(error)")
            throw error
        }
    }
    
    // MARK: - Search Symbol
    
    func searchSymbol(_ query: String) async throws -> [YahooSearchResult] {
        guard !apiKey.isEmpty else {
            throw YahooFinanceError.noAPIKey
        }
        
        let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? query
        
        guard let url = URL(string: "\(baseURL)/auto-complete?q=\(encodedQuery)&region=US") else {
            throw YahooFinanceError.invalidURL
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue(apiHost, forHTTPHeaderField: "X-RapidAPI-Host")
        request.setValue(apiKey, forHTTPHeaderField: "X-RapidAPI-Key")
        request.timeoutInterval = 10.0
        
        print("🔍 Yahoo Finance: Searching for '\(query)'...")
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            if let httpResponse = response as? HTTPURLResponse {
                print("🔍 Yahoo Finance HTTP status: \(httpResponse.statusCode)")
                
                if httpResponse.statusCode == 429 {
                    throw YahooFinanceError.rateLimitExceeded
                }
                
                if httpResponse.statusCode >= 400 {
                    throw YahooFinanceError.invalidResponse
                }
            }
            
            // Debug: print raw response
            if let jsonString = String(data: data, encoding: .utf8) {
                print("🔍 Yahoo Finance raw response: \(String(jsonString.prefix(300)))...")
            }
            
            let decoder = JSONDecoder()
            let searchResponse = try decoder.decode(YahooSearchResponse.self, from: data)
            
            // Filter to only include equity quotes (stocks)
            let stockResults = searchResponse.quotes.filter { quote in
                quote.quoteType?.lowercased() == "equity" || quote.isYahooFinance == true
            }
            
            print("✅ Yahoo Finance: Found \(stockResults.count) stock results")
            
            return stockResults
            
        } catch let decodingError as DecodingError {
            print("🔴 Yahoo Finance search decoding error: \(decodingError)")
            throw YahooFinanceError.invalidResponse
        } catch let error as YahooFinanceError {
            throw error
        } catch {
            print("🔴 Yahoo Finance search network error: \(error)")
            throw error
        }
    }
}

// MARK: - Response Models

struct YahooStock: Sendable {
    let symbol: String
    let currentPrice: Double
    let previousClose: Double
}

struct YahooBatchQuoteResponse: Codable, Sendable {
    let quoteResponse: YahooQuoteResponse
}

struct YahooQuoteResponse: Codable, Sendable {
    let result: [YahooQuote]
    let error: String?
}

struct YahooQuote: Codable, Sendable {
    let symbol: String
    let regularMarketPrice: Double?
    let regularMarketChange: Double?
    let regularMarketChangePercent: Double?
    let regularMarketPreviousClose: Double?
    let shortName: String?
    let longName: String?
}

struct YahooSearchResponse: Codable, Sendable {
    let quotes: [YahooSearchResult]
}

struct YahooSearchResult: Codable, Sendable, Identifiable {
    let id = UUID()
    let symbol: String
    let shortname: String?
    let longname: String?
    let quoteType: String?
    let exchange: String?
    let isYahooFinance: Bool?
    
    enum CodingKeys: String, CodingKey {
        case symbol
        case shortname
        case longname
        case quoteType
        case exchange
        case isYahooFinance
    }
    
    var displayName: String {
        longname ?? shortname ?? symbol
    }
}
