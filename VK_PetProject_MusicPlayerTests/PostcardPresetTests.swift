import Foundation
import SwiftUI
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct PostcardPresetTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let archive = MemoryArchiveServiceMock()
    private let tracks = TrackLibraryServiceMock(result: .success([]), delay: .zero)
    private let preset = PostcardPreset(
        name: "Лето", templateID: "retro", aspectRatio: .portrait, fontChoice: .serif,
        textPlacement: .top, texture: .stripes, ink: .blue
    )

    private func editor(for memory: Memory) async throws -> PostcardEditorViewModel {
        try await archive.save(memory)
        let editor = PostcardEditorViewModel(
            memoryID: memory.id, archiveService: archive, trackLibrary: tracks,
            rendering: PostcardRenderingMock(), videoComposer: VideoComposerMock()
        )
        await editor.load()
        return editor
    }

    @Test func createAndReuseTemplateWithoutChangingMusic() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let model = PresetListModel(service: PresetLibraryService(rootURL: root))
        let draft = PostcardEditorViewModel(preset: preset, tracks: tracks)
        draft.selectFont(.monospaced)
        try await model.update(preset, name: preset.name, editor: draft, musicID: nil, creating: true)
        let library = PresetListModel(service: PresetLibraryService(rootURL: root))
        await library.refresh()
        let saved = try #require(library.items.first)
        let id = UUID()
        let target = try await editor(for: Memory(title: "A", music: .local(trackID: id), kind: .video))
        target.loadStyle(saved)
        #expect(target.fontChoice == .monospaced)
        #expect(target.template.id == preset.templateID)
        #expect(target.memory?.music == .local(trackID: id))
    }

    @Test func emptyStateAppearsAfterLoadingAndDeletingLastPreset() async {
        let service = PresetLibraryServiceMock()
        let model = PresetListModel(service: service)
        #expect(!model.showsEmptyState)
        await model.refresh()
        #expect(model.showsEmptyState)
        await service.save(preset)
        await model.refresh()
        #expect(!model.showsEmptyState)
        await model.delete(preset)
        #expect(model.showsEmptyState)
        model.message = "Ошибка загрузки"
        #expect(!model.showsEmptyState)
    }

    @Test func presetDestinationOpensExistingOrFreshPreset() {
        let edit = PresetDestination(preset)
        #expect(!edit.creating)
        #expect(edit.item == preset)
        let new = PresetDestination()
        #expect(new.creating)
        #expect(new.item.name.isEmpty)
        #expect(new.item.id != PresetDestination().item.id)
    }

    @Test func templateThumbnailsKeepTheirOwnPlacement() {
        let draft = PostcardEditorViewModel(preset: preset, tracks: tracks)
        for selected in PostcardTemplates.all {
            draft.selectTemplate(selected)
            let state = draft.renderState
            #expect(state.preview(for: .polaroid).placement == .bottom)
            #expect(state.preview(for: .minimal).placement == .bottom)
            #expect(state.preview(for: .retro).placement == .top)
            #expect(state.preview(for: .retro).fontChoice == .serif)
        }
    }

    @Test func customTemplateReopensWithAnotherPhoto() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let source = PostcardEditorViewModel(preset: preset, tracks: tracks)
        let library = PresetListModel(service: PresetLibraryService(rootURL: root))
        await library.saveTemplate(source.renderState.style(named: "Мой стиль"))
        let saved = try #require(try await PresetLibraryService(rootURL: root).fetch().first)
        let target = PostcardEditorViewModel(preset: PresetDestination().item, tracks: tracks)
        target.samplePhoto = .lake
        let photo = try #require(target.renderState.photo)
        let preview = target.renderState.preview(for: .retro, style: saved)
        target.loadStyle(saved)
        #expect(target.renderState.photo === photo)
        #expect(target.placement == preview.placement)
        #expect(target.template.texture == .stripes)
        #expect(target.textColor == PostcardInk.blue.color)
        #expect(saved.musicTrackID == nil)
    }

    @Test func nameAndRenamePresetInEditor() async throws {
        let service = PresetLibraryServiceMock()
        let model = PresetListModel(service: service)
        var blank = preset
        blank.name = ""
        let draft = PostcardEditorViewModel(preset: blank, tracks: tracks)
        try await model.update(blank, name: " Лето ", editor: draft, musicID: nil, creating: true)
        let saved = try #require(model.items.first)
        #expect(saved.name == "Лето")
        try await model.update(saved, name: " Море ", editor: draft, musicID: nil)
        await model.refresh()
        #expect(model.items.map(\.id) == [blank.id])
        #expect(model.items.first?.name == "Море")
    }

    @Test func demoPhotosDoNotChangeSavedPreset() async throws {
        let service = PresetLibraryServiceMock()
        await service.save(preset)
        let editor = PostcardEditorViewModel(preset: preset, tracks: tracks)
        #expect(editor.memory == nil)
        #expect(editor.template.id == preset.templateID)
        #expect(editor.template.texture == preset.texture)
        #expect(editor.textColor == preset.ink?.color)
        #expect(editor.placement == preset.textPlacement)
        let coast = try #require(editor.renderState.photo)
        editor.samplePhoto = .lake
        let lake = try #require(editor.renderState.photo)
        #expect(coast !== lake)
        editor.selectAspectRatio(.square)
        await editor.saveDraft()
        #expect(editor.memory == nil)
        #expect(await service.fetch() == [preset])
    }

    @Test func editPresetInPlaceAndChangeMusic() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let service = PresetLibraryService(rootURL: root)
        let model = PresetListModel(service: service)
        var original = preset
        original.musicTrackID = UUID()
        try await service.save(original)
        await model.refresh()
        let editor = PostcardEditorViewModel(preset: original, tracks: tracks)
        editor.selectTemplate(PostcardTemplates.polaroid)
        editor.selectAspectRatio(.square)
        editor.selectFont(.monospaced)
        editor.selectPlacement(.bottom)
        editor.selectTextColor(PostcardInk.blue.color)
        editor.template.texture = .paper
        try await model.update(original, name: original.name, editor: editor, musicID: original.musicTrackID)
        let expected = PostcardPreset(id: original.id, name: original.name, templateID: PostcardTemplates.polaroid.id,
                                      aspectRatio: .square, fontChoice: .monospaced, textPlacement: .bottom,
                                      texture: .paper, ink: .blue, musicTrackID: original.musicTrackID,
                                      createdAt: original.createdAt)
        #expect(model.items == [expected])
        #expect(try await PresetLibraryService(rootURL: root).fetch() == [expected])
        try await model.update(expected, name: expected.name, editor: editor, musicID: nil)
        #expect(model.items.count == 1)
        #expect(model.items.first?.musicTrackID == nil)
    }

    @Test func createReloadRenameDelete() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let service = PresetLibraryService(rootURL: root)
        try await service.save(preset)
        let reopened = PresetLibraryService(rootURL: root)
        let loaded = try await reopened.fetch()
        #expect(loaded == [preset])
        try await reopened.rename(id: preset.id, name: "  Осень  ")
        let renamed = try await service.fetch()
        #expect(renamed.first?.name == "Осень")
        #expect(renamed.first?.id == preset.id)
        try await service.delete(id: preset.id)
        let remaining = try await reopened.fetch()
        #expect(remaining.isEmpty)
    }

    @Test func malformedEntryDoesNotDiscardOtherRows() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let service = PresetLibraryService(rootURL: root)
        try await service.save(preset)
        let file = root.appendingPathComponent("presets.json")
        let valid = try JSONSerialization.jsonObject(with: JSONEncoder().encode(preset))
        try JSONSerialization.data(withJSONObject: [valid, ["invalid": true]]).write(to: file)
        let loaded = try await service.fetch()
        #expect(loaded == [preset])
        try await service.rename(id: preset.id, name: "Море")
        let rows = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [[String: Any]]
        #expect(rows?.count == 2)
        #expect(rows?.first?["invalid"] as? Bool == true)
    }

    @Test func unreadableManifestIsNotOverwritten() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let file = root.appendingPathComponent("presets.json")
        let damaged = Data("[{".utf8)
        try damaged.write(to: file)
        let service = PresetLibraryService(rootURL: root)
        await #expect(throws: (any Error).self) { try await service.save(preset) }
        #expect(try Data(contentsOf: file) == damaged)
    }

    @Test func saveAndApplyToAnotherMemory() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let track = librarySong().previewTrack
        let file = try #require(Bundle.main.url(forResource: "music", withExtension: "mp3"))
        try await tracks.addTrack(track, fileURL: file)
        let source = try await editor(for: Memory(title: "A", music: .local(trackID: track.id), kind: .video))
        source.selectTemplate(.retro)
        source.selectFont(.monospaced)
        source.selectPlacement(.bottom)
        source.selectAspectRatio(.landscape)
        source.selectTextColor(.blue)
        let model = PresetListModel(service: PresetLibraryService(rootURL: root))
        await model.save(name: "Море", editor: source)
        let reopened = PresetListModel(service: PresetLibraryService(rootURL: root))
        await reopened.refresh()
        let item = try #require(reopened.items.first)
        #expect(item.musicTrackID == track.id)
        let target = Memory(title: "B", kind: .postcard)
        let destination = try await editor(for: target)
        await reopened.apply(item, editor: destination)
        #expect(destination.fontChoice == .monospaced)
        #expect(destination.placement == .bottom)
        #expect(destination.aspectRatio == .landscape)
        #expect(destination.textColor == .blue)
        #expect(destination.title == "B")
        let saved = try await archive.memory(id: target.id)
        #expect(saved?.templateID == "retro")
        #expect(saved?.music == .local(trackID: track.id))
        #expect(saved?.postcardSettings?.texture == item.texture)
    }

    @Test func missingTrackAppliesStyleWithNotice() async throws {
        var item = preset
        item.musicTrackID = UUID()
        let destination = try await editor(for: Memory(title: "A", kind: .video))
        let notice = try await destination.applyPreset(item)
        #expect(notice != nil)
        #expect(destination.template.texture == .stripes)
        #expect(destination.memory?.music == nil)
        #expect(destination.errorMessage == nil)
        #expect(destination.memory?.templateID == preset.templateID)
    }

    @Test func remoteMusicUsesLibraryCopy() async throws {
        let track = librarySong().previewTrack
        tracks.result = .success([track])
        let music = MemoryMusic.remote(trackID: 1, title: track.title, artistName: track.artist,
                                       artworkURL: nil, pageURL: nil, audioFileRelativePath: nil)
        let source = try await editor(for: Memory(title: "A", music: music, kind: .postcard))
        let item = try await source.makePreset(name: "Музыка")
        #expect(item.musicTrackID == track.id)
    }
}
