import Foundation
import SwiftUI
import UniformTypeIdentifiers

struct DiagnosticsMailHelper {
    static func exportLogsFileURL(data: Data) -> URL? {
        let tempDir = FileManager.default.temporaryDirectory
        let fileURL = tempDir.appendingPathComponent("DiagnosticsLogs.json")
        do {
            try data.write(to: fileURL, options: .atomic)
            return fileURL
        } catch {
            return nil
        }
    }

    static func shareView(for data: Data) -> some View {
        let url = exportLogsFileURL(data: data)
        return Group {
            if let url {
                ShareLink(item: url, preview: .init("Diagnostics Logs", image: Image(systemName: "doc.text")))
            } else {
                Text("Failed to prepare logs for sharing")
            }
        }
    }

    static func mailtoURL(subject: String, body: String) -> URL? {
        var comps = URLComponents(string: "mailto:support@taskin.app")
        let subjectQuery = URLQueryItem(name: "subject", value: subject)
        let bodyQuery = URLQueryItem(name: "body", value: body)
        comps?.queryItems = [subjectQuery, bodyQuery]
        return comps?.url
    }
}
