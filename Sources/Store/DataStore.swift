import Foundation

final class DataStore {
    let directory: URL
    private(set) var warnings: [String] = []

    static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Pomodoro", isDirectory: true)
    }

    init(directory: URL = DataStore.defaultDirectory) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    var templatesURL: URL { directory.appendingPathComponent("templates.json") }
    var settingsURL: URL { directory.appendingPathComponent("settings.json") }
    var historyURL: URL { directory.appendingPathComponent("history.json") }

    static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    static func decoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    func loadTemplates() -> TemplateLibrary { load(templatesURL, fallback: .starter) }
    func loadSettings() -> Settings { load(settingsURL, fallback: Settings()) }
    func loadHistory() -> History { load(historyURL, fallback: History()) }

    func save(_ value: TemplateLibrary) { write(value, to: templatesURL) }
    func save(_ value: Settings) { write(value, to: settingsURL) }
    func save(_ value: History) { write(value, to: historyURL) }

    private func load<T: Codable>(_ url: URL, fallback: T) -> T {
        guard FileManager.default.fileExists(atPath: url.path) else { return fallback }
        do {
            let data = try Data(contentsOf: url)
            return try DataStore.decoder().decode(T.self, from: data)
        } catch {
            let backup = quarantine(url)
            warnings.append("\(url.lastPathComponent) could not be read and was moved to \(backup?.lastPathComponent ?? "a backup"). Defaults were loaded.")
            return fallback
        }
    }

    @discardableResult
    private func quarantine(_ url: URL) -> URL? {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let backup = url.deletingPathExtension().appendingPathExtension("corrupt-\(stamp).json")
        do {
            try FileManager.default.moveItem(at: url, to: backup)
            return backup
        } catch {
            return nil
        }
    }

    private func write<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? DataStore.encoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    func exportAll(templates: TemplateLibrary, settings: Settings, history: History) -> Data? {
        try? DataStore.encoder().encode(ExportBundle(templates: templates, settings: settings, history: history))
    }

    func decodeBundle(_ data: Data) -> ExportBundle? {
        try? DataStore.decoder().decode(ExportBundle.self, from: data)
    }

    func backupAll() {
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        for url in [templatesURL, settingsURL, historyURL] where FileManager.default.fileExists(atPath: url.path) {
            let copy = url.deletingPathExtension().appendingPathExtension("backup-\(stamp).json")
            try? FileManager.default.copyItem(at: url, to: copy)
        }
    }
}
