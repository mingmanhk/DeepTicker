import Foundation
import SwiftUI
import UniformTypeIdentifiers
#if canImport(MessageUI)
import MessageUI
#endif

@MainActor
struct DebugSettingsView: View {
    @EnvironmentObject private var center: DiagnosticsCenter
    @Environment(\.openURL) private var openURL

    // MARK: - Filters
    @State private var filter = DiagnosticsFilter()

    // MARK: - Unlock taps
    @State private var tapCount: Int = 0

    // MARK: - Mail
    #if canImport(MessageUI)
    @State private var showMailComposer = false
    #endif
    @State private var logsDataForMail: Data? = nil
    @State private var showExportClearAlert: Bool = false
    @State private var showShareClearAlert: Bool = false
    @State private var showPostClearConfirmation: Bool = false

    // MARK: - Derived values
    private var filteredEntries: [DiagnosticsEntry] {
        filter.filter(center.entries)
    }

    var body: some View {
        NavigationStack {
            List {
                headerSection
                summarySection
                controlsSection
                retentionSection
                actionsSection
                logsSection
            }
            .navigationTitle("Debug")
            .navigationBarTitleDisplayMode(.inline)
            #if canImport(MessageUI)
            .sheet(isPresented: Binding(
                get: { showMailComposer && logsDataForMail != nil },
                set: { newValue in showMailComposer = newValue }
            )) {
                if let data = logsDataForMail {
                    MailComposer(
                        subject: "Diagnostics Logs",
                        recipients: ["support@taskin.app"],
                        body: "Please find the attached diagnostics logs.",
                        attachments: [(data: data, mimeType: "application/json", fileName: "DiagnosticsLogs.json")]
                    )
                } else {
                    Text("No logs available")
                }
            }
            #endif
            .onChange(of: center.diagnosticsEnabled) { _, newValue in
                center.saveSettings()
                DiagnosticsBootstrapper.setGlobalInterception(enabled: newValue)
            }
            .onChange(of: center.redactSensitiveData) { _, _ in center.saveSettings() }
            .onChange(of: center.persistLogs) { _, _ in center.saveSettings() }
            .onChange(of: center.maxEntries) { _, _ in center.saveSettings() }
            .onChange(of: center.maxAgeDays) { _, _ in center.saveSettings() }
            .onChange(of: center.maxSizeMB) { _, _ in center.saveSettings() }
            .onAppear {
                DiagnosticsBootstrapper.setGlobalInterception(enabled: center.diagnosticsEnabled)
            }
        }
    }

    // MARK: - Sections
    private var headerSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "app.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 44, height: 44)
                    .foregroundStyle(Color.accentColor)
                    .onTapGesture { handleUnlockTap() }
                    .accessibilityLabel("App icon. Tap 7 times to unlock developer mode.")
                VStack(alignment: .leading, spacing: 4) {
                    Text("Diagnostics")
                        .font(.headline)
                    Text(center.developerUnlocked ? "Developer mode unlocked" : "Tap the icon 7 times to unlock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityLabel(center.developerUnlocked ? "Developer mode unlocked" : "Developer mode locked")
                }
                Spacer()
            }
        }
    }

    private var summarySection: some View {
        Section("Summary") {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(summaryProviders, id: \.self) { provider in
                        ProviderChip(providerName: provider.rawValue, available: providerAvailable(provider))
                    }
                }
                .padding(.vertical, 4)
            }
            HStack {
                LabeledContent("Total Logs", value: String(center.entries.count))
                LabeledContent("Errors", value: String(center.entries.filter { $0.status == .error }.count))
            }
        }
    }

    private var summaryProviders: [DiagnosticsProvider] { [.openAI, .deepSeek, .qwen, .openRouter, .yahoo, .alpha] }

    private func providerAvailable(_ provider: DiagnosticsProvider) -> Bool {
        DiagnosticsProviderAvailability.isAvailable(provider)
    }

    private var controlsSection: some View {
        Section("Controls") {
            Toggle(isOn: Binding(
                get: { center.developerUnlocked && center.diagnosticsEnabled },
                set: { if center.developerUnlocked { center.diagnosticsEnabled = $0 } }
            )) {
                Text("Enable Diagnostics")
            }
            .disabled(!center.developerUnlocked)

            Toggle("Redact Sensitive Data", isOn: $center.redactSensitiveData)
            Toggle("Persist Logs", isOn: $center.persistLogs)
            Toggle("Include Bodies", isOn: $center.includeBodies)

            providerPicker
            categoryPicker
            statusPicker

            Button {
                filter.provider = nil
                filter.category = nil
                filter.status = nil
                filter.searchText = ""
                filter.timeRange = 0
            } label: {
                Label("Reset Filters", systemImage: "arrow.uturn.backward")
            }
            .foregroundStyle(TaskinTheme.primary)
        }
    }

    private var providerPicker: some View {
        Picker("Provider", selection: Binding<String>(
            get: { filter.provider?.id ?? "All" },
            set: { newId in filter.provider = DiagnosticsProvider.allCases.first { $0.id == newId } }
        )) {
            Text("All").tag("All")
            ForEach(DiagnosticsProvider.allCases) { p in
                Text(p.rawValue).tag(p.id)
            }
        }
        .disabled(!center.diagnosticsEnabled)
    }

    private var categoryPicker: some View {
        Picker("Category", selection: Binding<String>(
            get: { filter.category?.id ?? "All" },
            set: { newId in filter.category = DiagnosticsCategory.allCases.first { $0.id == newId } }
        )) {
            Text("All").tag("All")
            ForEach(DiagnosticsCategory.allCases) { c in
                Text(c.rawValue).tag(c.id)
            }
        }
        .disabled(!center.diagnosticsEnabled)
    }

    private var statusPicker: some View {
        Picker("Status", selection: Binding<String>(
            get: { filter.status?.id ?? "All" },
            set: { newId in filter.status = DiagnosticsStatus.allCases.first { $0.id == newId } }
        )) {
            Text("All").tag("All")
            ForEach(DiagnosticsStatus.allCases) { s in
                Text(s.rawValue).tag(s.id)
            }
        }
        .disabled(!center.diagnosticsEnabled)
    }

    private var retentionSection: some View {
        Section("Retention") {
            Stepper(value: $center.maxEntries, in: 100...10000, step: 100) {
                Text("Max Entries: \(center.maxEntries)")
            }
            Stepper(value: $center.maxAgeDays, in: 1...90, step: 1) {
                Text("Max Age: \(center.maxAgeDays) days")
            }
            Stepper(value: $center.maxSizeMB, in: 1...100, step: 1) {
                Text("Max Size: \(center.maxSizeMB) MB")
            }
            Button {
                center.maxEntries = 2000
                center.maxAgeDays = 7
                center.maxSizeMB = 5
                center.saveSettings()
            } label: {
                Label("Reset Retention", systemImage: "arrow.counterclockwise")
            }
            .foregroundStyle(TaskinTheme.primary)
        }
    }

    private var actionsSection: some View {
        Section("Actions") {
            Button("Clear Logs", role: .destructive) { center.clear() }

            if let data = center.exportJSON(redacted: true) {
                ShareLink(
                    item: TemporaryFile(data: data),
                    preview: .init("Diagnostics Logs", image: Image(systemName: "doc.text"))
                ) {
                    Label("Export Logs (JSON)", systemImage: "square.and.arrow.up")
                }

                Button { emailLogs(data: data) } label: {
                    Label("Email to support@taskin.app", systemImage: "envelope")
                }

                Button {
                    showExportClearAlert = true
                } label: {
                    Label("Export + Clear", systemImage: "square.and.arrow.up.on.square")
                }
                .tint(TaskinTheme.primary)
                .alert("Export logs and clear?", isPresented: $showExportClearAlert) {
                    Button("Cancel", role: .cancel) {}
                    Button("Export & Clear", role: .destructive) {
                        if let data = center.exportJSON(redacted: true) {
                            // Reuse existing email flow
                            emailLogs(data: data)
                            // Clear logs after triggering export flow
                            center.clear()
                            showPostClearConfirmation = true
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 2_000_000_000)
                                showPostClearConfirmation = false
                            }
                        }
                    }
                } message: {
                    Text("This will export the current logs and then clear them from the device.")
                }

                Button {
                    showShareClearAlert = true
                } label: {
                    Label("Share + Clear", systemImage: "square.and.arrow.up.circle")
                }
                .tint(TaskinTheme.primary)
                .alert("Share logs and clear?", isPresented: $showShareClearAlert) {
                    Button("Cancel", role: .cancel) {}
                    Button("Share & Clear", role: .destructive) {
                        if let data = center.exportJSON(redacted: true) {
                            // Present a share view using the helper (fallback inline)
                            // Since we're inside a List row, push a temporary sheet via email flow for consistency
                            emailLogs(data: data)
                            center.clear()
                            showPostClearConfirmation = true
                            Task { @MainActor in
                                try? await Task.sleep(nanoseconds: 2_000_000_000)
                                showPostClearConfirmation = false
                            }
                        }
                    }
                } message: {
                    Text("This will share the current logs and then clear them from the device.")
                }

                if showPostClearConfirmation {
                    Text("Logs exported/shared and cleared.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 0.25), value: showPostClearConfirmation)
                }
            } else {
                Text("No logs to export yet").foregroundStyle(.secondary)
            }
        }
    }

    private var logsSection: some View {
        Section("Logs") {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Search title or URL", text: $filter.searchText)
                    .textFieldStyle(.roundedBorder)
                Picker("Time Range", selection: $filter.timeRange) {
                    Text("All").tag(0.0)
                    Text("Last 5m").tag(300.0)
                    Text("Last 1h").tag(3600.0)
                    Text("Last 24h").tag(86400.0)
                }
                .pickerStyle(.segmented)
            }

            if !center.diagnosticsEnabled {
                Button {
                    center.diagnosticsEnabled = true
                    center.saveSettings()
                    DiagnosticsBootstrapper.setGlobalInterception(enabled: true)
                } label: {
                    Label("Enable Diagnostics", systemImage: "bolt.fill")
                }
                .buttonStyle(.borderedProminent)
            }

            if !center.diagnosticsEnabled {
                Text("Diagnostics are disabled. No logs will be collected.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            if filteredEntries.isEmpty {
                Text("No logs yet")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(filteredEntries) { entry in
                    NavigationLink(value: entry.id) { logRow(entry) }
                }
            }
        }
        .navigationDestination(for: UUID.self) { id in
            if let entry = center.entries.first(where: { $0.id == id }) {
                DiagnosticsLogDetailView(entry: entry)
                    .environmentObject(center)
            } else {
                Text("Log not found")
            }
        }
    }

    // MARK: - Row & Pills
    private func logRow(_ entry: DiagnosticsEntry) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(entry.provider.rawValue.prefix(2))
                .font(.caption.bold())
                .padding(6)
                .background(entry.provider.color.opacity(0.15))
                .foregroundStyle(entry.provider.color)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.title)
                    .font(.subheadline)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(entry.category.rawValue)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(entry.createdAt, style: .time)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    if let d = entry.duration {
                        Text(String(format: "%.2fs", d))
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            StatusPill(status: entry.status)
        }
        .contentShape(Rectangle())
    }

    // MARK: - Actions
    @MainActor
    private func handleUnlockTap() {
        tapCount += 1
        if tapCount >= 7 {
            center.developerUnlocked = true
            center.saveSettings()
        }
    }

    @MainActor
    private func emailLogs(data: Data) {
        #if canImport(MessageUI)
        if MFMailComposeViewController.canSendMail() {
            logsDataForMail = data
            showMailComposer = true
            return
        }
        #endif
        if let url = DiagnosticsMailHelper.mailtoURL(subject: "Diagnostics Logs", body: "Please find attached logs.") {
            openURL(url)
        }
    }
}

// MARK: - Availability helper
private enum DiagnosticsProviderAvailability {
    static func isAvailable(_ provider: DiagnosticsProvider) -> Bool {
        // If your project has real availability checks (API keys, feature flags),
        // replace the switch below with those conditions.
        switch provider {
        case .openAI: return true
        case .deepSeek: return true
        case .qwen: return true
        case .openRouter: return true
        case .yahoo: return false
        case .alpha: return false
        case .other:
            return false
        @unknown default: return false
        }
    }
}

// MARK: - Helper to share Data via ShareLink without writing a permanent file
struct TemporaryFile: Transferable {
    let data: Data

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { item in
            item.data
        }
    }
}

struct StatusPill: View {
    let status: DiagnosticsStatus

    var body: some View {
        let color: Color = {
            switch status {
            case .success: return TaskinTheme.success
            case .error: return TaskinTheme.error
            case .pending: return .gray
            }
        }()
        Text(status.rawValue)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }
}

