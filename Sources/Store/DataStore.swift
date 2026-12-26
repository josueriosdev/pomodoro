import Foundation

final class DataStore {
    let directory: URL
    var onError: ((String) -> Void)?
    private var protectedFiles = Set<URL>()
    private(set) var warnings: [String] = []

    static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("Pomodoro", isDirectory: true)
    }

    init(directory: URL = DataStore.defaultDirectory) {
        self.directory = directory
        do { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        catch { warnings.append(error.localizedDescription) }
    }

    var templatesURL: URL { directory.appendingPathComponent("templates.json") }
    var settingsURL: URL { directory.appendingPathComponent("settings.json") }
    var historyURL: URL { directory.appendingPathComponent("history.json") }

    private static func encoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        e.dateEncodingStrategy = .iso8601
        return e
    }

    private static func decoder() -> JSONDecoder {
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

    private func load<T: Decodable>(_ url: URL, fallback: T) -> T {
        guard FileManager.default.fileExists(atPath: url.path) else { return fallback }
        do {
            let data = try Data(contentsOf: url)
            return try DataStore.decoder().decode(T.self, from: data)
        } catch {
            let backup = archiveURL(url, kind: "corrupt")
            do {
                try FileManager.default.moveItem(at: url, to: backup)
                warnings.append("Moved unreadable data to \(backup.lastPathComponent). Defaults loaded.")
            } catch {
                protectedFiles.insert(url)
                warnings.append("Cannot move \(url.lastPathComponent). Saving this file is disabled until restart.")
            }
            return fallback
        }
    }

    private func archiveURL(_ url: URL, kind: String) -> URL {
        let stamp = Date().ISO8601Format().replacingOccurrences(of: ":", with: "-")
        return url.deletingPathExtension().appendingPathExtension("\(kind)-\(stamp)-\(UUID().uuidString.prefix(8)).json")
    }

    private func write<T: Encodable>(_ value: T, to url: URL) {
        do { try writeOrThrow(value, to: url) }
        catch { onError?("Cannot save \(url.lastPathComponent). \(error.localizedDescription)") }
    }

    private func writeOrThrow<T: Encodable>(_ value: T, to url: URL) throws {
        guard !protectedFiles.contains(url) else { throw CocoaError(.fileWriteNoPermission) }
        try Self.encoder().encode(value).write(to: url, options: .atomic)
    }

    func replaceAll(with bundle: ExportBundle, previous: ExportBundle) throws {
        do {
            try writeOrThrow(bundle.templates, to: templatesURL)
            try writeOrThrow(bundle.settings, to: settingsURL)
            try writeOrThrow(bundle.history, to: historyURL)
        } catch {
            try? writeOrThrow(previous.templates, to: templatesURL)
            try? writeOrThrow(previous.settings, to: settingsURL)
            try? writeOrThrow(previous.history, to: historyURL)
            throw error
        }
    }

    func exportAll(templates: TemplateLibrary, settings: Settings, history: History) throws -> Data {
        try Self.encoder().encode(ExportBundle(templates: templates, settings: settings, history: history))
    }

    func decodeBundle(_ data: Data) -> ExportBundle? {
        guard let bundle = try? Self.decoder().decode(ExportBundle.self, from: data), bundle.version == 1 else { return nil }
        return bundle
    }

    func backupAll() throws {
        guard protectedFiles.isEmpty else { throw CocoaError(.fileWriteNoPermission) }
        for url in [templatesURL, settingsURL, historyURL] where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.copyItem(at: url, to: archiveURL(url, kind: "backup"))
        }
    }
}
