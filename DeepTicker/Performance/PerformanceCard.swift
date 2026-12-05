import SwiftUI
import Charts

/// Performance over time and today's alerts, shown on the My Investment tab.
struct PerformanceCard: View {
    @ObservedObject private var history = PortfolioHistoryStore.shared
    @ObservedObject private var monitor = PortfolioMonitor.shared
    @State private var showingSettings = false

    private struct ChartPoint: Identifiable {
        let date: Date
        let series: String
        let value: Double
        var id: String { "\(series)-\(date.timeIntervalSince1970)" }
    }

    /// Both lines start at 0% on the first tracked day.
    private var chartPoints: [ChartPoint] {
        let snapshots = history.snapshots
        guard let firstIndex = snapshots.first?.returnIndex, firstIndex > 0 else { return [] }
        var points: [ChartPoint] = []
        for snapshot in snapshots {
            guard let date = PerformanceMath.dayFormatter.date(from: snapshot.day),
                  let index = snapshot.returnIndex else { continue }
            points.append(ChartPoint(date: date, series: "Portfolio", value: (index / firstIndex - 1) * 100))
        }
        let withBenchmark = snapshots.filter { ($0.benchmarkClose ?? 0) > 0 }
        if withBenchmark.count >= 2, let base = withBenchmark.first?.benchmarkClose {
            for snapshot in withBenchmark {
                guard let date = PerformanceMath.dayFormatter.date(from: snapshot.day),
                      let close = snapshot.benchmarkClose else { continue }
                points.append(ChartPoint(date: date, series: "SPY", value: (close / base - 1) * 100))
            }
        }
        return points
    }

    var body: some View {
        let summary = history.summary
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Performance over time")
                    .font(AppDesignSystem.Typography.headline)
                Spacer()
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: monitor.settings.notificationsEnabled ? "bell.badge.fill" : "bell")
                }
                .accessibilityLabel("Tracking and alert settings")
            }

            if history.snapshots.count >= 2 {
                Chart(chartPoints) { point in
                    LineMark(x: .value("Day", point.date), y: .value("Return", point.value))
                        .foregroundStyle(by: .value("Series", point.series))
                        .interpolationMethod(.monotone)
                }
                .chartForegroundStyleScale(["Portfolio": Color.accentColor, "SPY": Color.gray])
                .chartYAxis {
                    AxisMarks { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let number = value.as(Double.self) {
                                Text(number == 0 ? "0%" : String(format: "%+.0f%%", number))
                            }
                        }
                    }
                }
                .frame(height: 150)
            } else {
                Text("Tracking started. The app saves one point a day after prices refresh, and the chart appears from the second day.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], alignment: .leading, spacing: 8) {
                LabChip(label: "Tracked", value: LabFormat.percent(summary.returnSinceStart), tint: LabFormat.color(for: summary.returnSinceStart))
                LabChip(label: "vs SPY", value: LabFormat.percent(summary.excessReturn, digits: 1), tint: LabFormat.color(for: summary.excessReturn))
                LabChip(label: "From peak", value: LabFormat.percent(summary.currentDrawdown, digits: 1), tint: LabFormat.color(for: summary.currentDrawdown))
                LabChip(label: "7 days", value: LabFormat.percent(summary.change7d), tint: LabFormat.color(for: summary.change7d))
                LabChip(label: "30 days", value: LabFormat.percent(summary.change30d), tint: LabFormat.color(for: summary.change30d))
                LabChip(label: "Max drawdown", value: LabFormat.percent(summary.maxDrawdown, digits: 1), tint: LabFormat.color(for: summary.maxDrawdown))
            }

            if !monitor.todaysAlerts.isEmpty {
                Divider()
                Text("Alerts today")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                ForEach(monitor.todaysAlerts) { alert in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: Self.icon(for: alert.kind))
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(alert.title)
                                .font(.subheadline.weight(.medium))
                            Text(alert.message)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .sheet(isPresented: $showingSettings) {
            NavigationStack {
                MonitoringSettingsView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showingSettings = false }
                        }
                    }
            }
        }
    }

    static func icon(for kind: MonitorAlert.Kind) -> String {
        switch kind {
        case .priceMove: return "chart.line.uptrend.xyaxis"
        case .strategyLab: return "flask"
        case .drawdown: return "arrow.down.right.circle"
        }
    }
}

/// Alert rules, system notifications, AI spending and the saved history.
struct MonitoringSettingsView: View {
    @ObservedObject private var monitor = PortfolioMonitor.shared
    @ObservedObject private var history = PortfolioHistoryStore.shared
    @ObservedObject private var aiPolicy = AICostPolicy.shared
    @State private var confirmingReset = false
    @State private var permissionDenied = false

    var body: some View {
        Form {
            Section {
                Toggle("Large daily moves", isOn: $monitor.settings.priceMoveEnabled)
                if monitor.settings.priceMoveEnabled {
                    Stepper("Alert at ±\(String(format: "%g", monitor.settings.priceMoveThreshold))%",
                            value: $monitor.settings.priceMoveThreshold, in: 1...25, step: 1)
                }
                Toggle("Fall from portfolio peak", isOn: $monitor.settings.drawdownEnabled)
                if monitor.settings.drawdownEnabled {
                    Stepper("Alert at −\(String(format: "%g", monitor.settings.drawdownThreshold))%",
                            value: $monitor.settings.drawdownThreshold, in: 2...50, step: 1)
                }
                Toggle("Holdings in Strategy Lab plans or the market brief", isOn: $monitor.settings.strategyLabEnabled)
            } header: {
                Text("Alert me about")
            } footer: {
                Text("Checked on this device each time prices refresh. Each alert appears at most once a day.")
            }

            Section {
                Toggle("Send as notifications", isOn: Binding(
                    get: { monitor.settings.notificationsEnabled },
                    set: { wantsOn in
                        if wantsOn {
                            Task { permissionDenied = !(await monitor.enableNotifications()) }
                        } else {
                            monitor.settings.notificationsEnabled = false
                        }
                    }
                ))
                if permissionDenied {
                    Text("Notifications are turned off for DeepTicker in iOS Settings.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } footer: {
                Text("Alerts always show on the My Investment tab. Notifications are sent while the app is refreshing prices.")
            }

            Section {
                Picker("Automatic AI refresh", selection: $aiPolicy.interval) {
                    ForEach(AIRefreshInterval.allCases) { interval in
                        Text(interval.label).tag(interval)
                    }
                }
                LabeledContent("AI requests today", value: "\(aiPolicy.callsToday)")
                LabeledContent("Requests saved today", value: "\(aiPolicy.callsAvoidedToday)")
            } header: {
                Text("AI spending")
            } footer: {
                Text("AI requests are billed to your own API key. Results are reused until this interval passes or your holdings change. Tapping refresh on the AI Insights tab always runs a new analysis. The Strategy Lab tab and its market brief are free and use no key.")
            }

            Section {
                LabeledContent("Days tracked", value: "\(history.snapshots.count)")
                Button("Clear today's alerts") { monitor.clearAlerts() }
                    .disabled(monitor.alerts.isEmpty)
                Button("Reset performance history", role: .destructive) { confirmingReset = true }
                    .disabled(history.snapshots.isEmpty)
            } header: {
                Text("Saved on this device")
            }
        }
        .navigationTitle("Tracking & Alerts")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete all saved performance history?", isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Delete history", role: .destructive) { history.reset() }
        } message: {
            Text("The chart starts again from today. This cannot be undone.")
        }
    }
}
