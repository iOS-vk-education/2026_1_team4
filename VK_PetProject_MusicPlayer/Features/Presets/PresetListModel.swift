import Foundation
import Observation

@MainActor
@Observable
final class PresetListModel {
    static let templates = PresetListModel(service: PresetLibraryService(
        rootURL: URL.applicationSupportDirectory.appendingPathComponent("PulseTemplates")
    ))
    private let service: any PresetLibraryServiceProtocol
    private(set) var items: [PostcardPreset] = []
    private(set) var busy = false
    private var didLoad = false
    var message: String?
    var showsEmptyState: Bool { didLoad && items.isEmpty && message == nil }

    init(service: any PresetLibraryServiceProtocol = PresetLibraryService.shared) {
        self.service = service
    }

    func refresh() async {
        await perform {
            self.items = try await self.service.fetch()
            self.didLoad = true
            self.message = nil
        }
    }

    func saveTemplate(_ style: PostcardPreset) async {
        await perform {
            try await self.service.save(style)
            self.items = try await self.service.fetch()
        }
    }

    func save(name: String, editor: any PostcardEditorViewModelProtocol) async {
        await perform {
            let item = try await editor.makePreset(name: name)
            try await self.service.save(item)
            self.items = try await self.service.fetch()
            self.message = editor.memory?.music != nil && item.musicTrackID == nil
                ? String(localized: "Пресет сохранён без музыки. Трек не найден в библиотеке.")
                : String(localized: "Пресет сохранён.")
        }
    }

    func update(_ original: PostcardPreset, name: String, editor: PostcardEditorViewModel, musicID: UUID?, creating: Bool = false) async throws {
        guard !busy, creating ? !items.contains(where: { $0.id == original.id }) : items.contains(original) else {
            throw CocoaError(.fileWriteUnknown)
        }
        busy = true
        defer { busy = false }
        var updated = try await editor.makePreset(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        updated.id = original.id
        updated.createdAt = original.createdAt
        updated.musicTrackID = musicID
        try await service.save(updated)
        if creating { items.insert(updated, at: 0) }
        else { items = items.map { $0.id == original.id ? updated : $0 } }
    }

    func apply(_ preset: PostcardPreset, editor: any PostcardEditorViewModelProtocol) async {
        await perform {
            self.message = try await editor.applyPreset(preset) ?? String(localized: "Пресет применён.")
        }
    }

    func rename(_ item: PostcardPreset, to name: String) async {
        await perform {
            try await self.service.rename(id: item.id, name: name)
            self.items = try await self.service.fetch()
        }
    }

    func delete(_ item: PostcardPreset) async {
        await perform {
            try await self.service.delete(id: item.id)
            self.items = try await self.service.fetch()
        }
    }

    private func perform(_ action: () async throws -> Void) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            try await action()
        } catch {
            message = error.localizedDescription
        }
    }
}
