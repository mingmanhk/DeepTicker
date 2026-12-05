import SwiftUI

struct DiagnosticsLogDetailView: View {
    @EnvironmentObject private var center: DiagnosticsCenter
    let entry: DiagnosticsEntry

    @State private var selection: Int = 0

    var body: some View {
        VStack(spacing: 0) {
            header
            Picker("Sections", selection: $selection) {
                Text("Overview").tag(0)
                Text("Request").tag(1)
                Text("Response").tag(2)
                Text("Error").tag(3)
            }
            .pickerStyle(.segmented)
            .padding()

            Divider()

            TabView(selection: $selection) {
                overview.tabItem { EmptyView() }.tag(0)
                requestView.tabItem { EmptyView() }.tag(1)
                responseView.tabItem { EmptyView() }.tag(2)
                errorView.tabItem { EmptyView() }.tag(3)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(entry.provider.rawValue)
                .font(.headline)
                .padding(6)
                .background(entry.provider.color.opacity(0.15))
                .foregroundStyle(entry.provider.color)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            Text(entry.title)
                .font(.headline)
            Spacer()
            statusPill
        }
        .padding()
    }

    private var statusPill: some View {
        let color: Color = {
            switch entry.status {
            case .success: return TaskinTheme.success
            case .error: return TaskinTheme.error
            case .pending: return .gray
            }
        }()
        return Text(entry.status.rawValue)
            .font(.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.15))
            .foregroundStyle(color)
            .clipShape(Capsule())
    }

    private var overview: some View {
        List {
            LabeledContent("Provider", value: entry.provider.rawValue)
            LabeledContent("Category", value: entry.category.rawValue)
            LabeledContent("Created", value: entry.createdAt.formatted())
            if let d = entry.duration { LabeledContent("Duration", value: String(format: "%.3fs", d)) }
            if let code = entry.statusCode { LabeledContent("Status Code", value: String(code)) }
            if let err = entry.errorDescription, !err.isEmpty { LabeledContent("Error", value: err) }
        }
    }

    private var requestView: some View {
        payloadSection(title: "Request", payload: entry.request)
    }

    private var responseView: some View {
        payloadSection(title: "Response", payload: entry.response)
    }

    private var errorView: some View {
        ScrollView {
            if let err = entry.errorDescription, !err.isEmpty {
                Text(err)
                    .font(.footnote.monospaced())
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
            } else {
                Text("No error")
                    .foregroundStyle(.secondary)
                    .padding()
            }
        }
    }

    private func payloadSection(title: String, payload: DiagnosticsPayload?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if let url = payload?.url { LabeledContent("URL", value: url) }
                if let method = payload?.method { LabeledContent("Method", value: method) }
                if let headers = payload?.headers, !headers.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Headers").font(.subheadline).bold()
                        ForEach(headers.keys.sorted(), id: \.self) { key in
                            HStack(alignment: .top) {
                                Text(key).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Text(headers[key] ?? "").font(.caption)
                            }
                        }
                    }
                }
                if let body = payload?.body, let str = String(data: center.redactSensitiveData ? (DiagnosticsRedactor.redactJSONData(body) ?? body) : body, encoding: .utf8) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Body").font(.subheadline).bold()
                        Text(str)
                            .font(.footnote.monospaced())
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(Color.gray.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .padding()
        }
        .navigationTitle(title)
    }
}
