import Foundation

protocol PresetLibraryServiceProtocol: Sendable {
    func fetch() async throws -> [PostcardPreset]
    func save(_ preset: PostcardPreset) async throws
    func delete(id: UUID) async throws
    func rename(id: UUID, name: String) async throws
}

actor PresetLibraryService: PresetLibraryServiceProtocol {
    static let shared = PresetLibraryService(
        rootURL: URL.applicationSupportDirectory.appendingPathComponent("PulsePresets")
    )

    private let manifest: URL

    init(rootURL: URL) {
        manifest = rootURL.appendingPathComponent("presets.json")
    }

    private struct Entry {
        let raw: Any
        let preset: PostcardPreset?
    }

    // Сохраняем неизвестные и повреждённые записи при изменении остальных.
    private func entries() throws -> [Entry] {
        guard FileManager.default.fileExists(atPath: manifest.path) else { return [] }
        let data = try Data(contentsOf: manifest)
        guard let rows = try JSONSerialization.jsonObject(with: data) as? [Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        let decoder = JSONDecoder()
        return try rows.map { row in
            let bytes = try JSONSerialization.data(withJSONObject: row, options: .fragmentsAllowed)
            return Entry(raw: row, preset: try? decoder.decode(PostcardPreset.self, from: bytes))
        }
    }

    func fetch() throws -> [PostcardPreset] {
        try entries().compactMap(\.preset).sorted { $0.createdAt > $1.createdAt }
    }

    func save(_ preset: PostcardPreset) throws {
        var item = preset
        item.name = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !item.name.isEmpty else { throw CocoaError(.fileWriteInvalidFileName) }
        let value = try JSONSerialization.jsonObject(with: JSONEncoder().encode(item))
        var rows = try entries().filter { $0.preset?.id != item.id }.map(\.raw)
        rows.append(value)
        try write(rows)
    }

    func rename(id: UUID, name: String) throws {
        guard var item = try fetch().first(where: { $0.id == id }) else { return }
        item.name = name
        try save(item)
    }

    func delete(id: UUID) throws {
        try write(entries().filter { $0.preset?.id != id }.map(\.raw))
    }

    private func write(_ rows: [Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: rows)
        try FileManager.default.createDirectory(at: manifest.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: manifest, options: .atomic)
    }
}
