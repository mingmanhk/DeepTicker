import SwiftUI

@main
struct DeepTickerApp: App {
    // Single portfolio store shared by every tab
    @StateObject private var portfolio: UnifiedPortfolioManager = UnifiedPortfolioManager.shared
    @StateObject private var settingsManager: SettingsManager = SettingsManager.shared
    @StateObject private var dataRefreshManager: DataRefreshManager = DataRefreshManager.shared
    @StateObject private var cacheManager: SmartCacheManager = SmartCacheManager.shared

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(portfolio)
                .environmentObject(settingsManager)
                .environmentObject(dataRefreshManager)
                .environmentObject(cacheManager)
                .task {
                    // Record a daily performance point and check alerts after each price refresh.
                    PerformanceTracker.shared.start()
                    // Free Taskin data; served from the saved copy unless it has expired.
                    await StrategyLabStore.shared.load()
                }
                .task {
                    // Initialize background refresh scheduling
                    dataRefreshManager.scheduleBackgroundRefresh()
                    
                    // Preload data if enabled
                    if dataRefreshManager.preloadingEnabled {
                        await dataRefreshManager.preloadData()
                    }
                }
        }
    }
}
