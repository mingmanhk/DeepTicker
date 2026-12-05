import Foundation
import Combine

/// Connects the portfolio to the history, the Taskin data and the alert rules.
///
/// After every price refresh it records today's snapshot and checks the alert
/// rules. It makes no network requests of its own.
@MainActor
final class PerformanceTracker {
    static let shared = PerformanceTracker()

    private let portfolio = UnifiedPortfolioManager.shared
    private let history = PortfolioHistoryStore.shared
    private let lab = StrategyLabStore.shared
    private let monitor = PortfolioMonitor.shared
    private var cancellables = Set<AnyCancellable>()
    private var started = false

    func start() {
        guard !started else { return }
        started = true

        // Prices changed, or Taskin data arrived: either can change the snapshot or the alerts.
        let refreshed = portfolio.$lastRefresh.map { _ in () }.eraseToAnyPublisher()
        let labUpdated = lab.$lastSync.map { _ in () }.eraseToAnyPublisher()

        refreshed.merge(with: labUpdated)
            .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
            .sink { [weak self] in self?.capture() }
            .store(in: &cancellables)
    }

    func capture() {
        let items = portfolio.items
        guard !items.isEmpty else { return }

        // Only holdings with both a cost and a price count, so the ratio compares like with like.
        var value = 0.0
        var cost = 0.0
        for item in items {
            guard let purchase = item.purchasePrice, purchase > 0,
                  let current = item.currentPrice, current > 0 else { continue }
            value += current * item.quantity
            cost += purchase * item.quantity
        }
        history.record(value: value, cost: cost, benchmarkClose: lab.benchmarkClose?.close)

        monitor.evaluate(
            holdings: items.map { HoldingQuote(symbol: $0.symbol, dailyChangePct: $0.dailyChange) },
            mentions: lab.mentions(for: items.map(\.symbol)),
            summary: history.summary
        )
    }
}
