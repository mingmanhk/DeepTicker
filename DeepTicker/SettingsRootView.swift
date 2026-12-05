import SwiftUI

struct SettingsRootView: View {
    @EnvironmentObject private var center: DiagnosticsCenter
    @State private var tapCount = 0

    var body: some View {
        NavigationStack {
            List {
                header
                Section("General") {
                    // Add general settings rows here as needed
                }
                if center.developerUnlocked {
                    Section("Developer") {
                        NavigationLink(destination: DebugSettingsView().environmentObject(center)) {
                            Label("Debug", systemImage: "ladybug")
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbarTitleDisplayMode(.inline)
        }
    }

    private var header: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: "app.fill")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 56, height: 56)
                    .foregroundStyle(Color.accentColor)
                    .onTapGesture(count: 7) {
                        incrementUnlock()
                    }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your App")
                        .font(.headline)
                    Text(center.developerUnlocked ? "Developer mode unlocked" : "Hidden: tap the icon 7 times to unlock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }

    private func incrementUnlock() {
        center.developerUnlocked = true
        center.saveSettings()
    }
}
