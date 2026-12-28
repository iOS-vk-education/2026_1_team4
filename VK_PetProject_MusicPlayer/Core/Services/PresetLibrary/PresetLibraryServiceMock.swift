import Foundation

actor PresetLibraryServiceMock: PresetLibraryServiceProtocol {
    private var items: [PostcardPreset] = []

    func fetch() -> [PostcardPreset] { items }

    func save(_ preset: PostcardPreset) {
        delete(id: preset.id)
        items.insert(preset, at: 0)
    }

    func delete(id: UUID) {
        items.removeAll { $0.id == id }
    }

    func rename(id: UUID, name: String) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        items[index].name = name
    }
}
