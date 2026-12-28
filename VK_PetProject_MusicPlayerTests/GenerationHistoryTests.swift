import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct GenerationHistoryTests {
    @Test func statusRequiresNonblankPath() {
        var memory = Memory(title: "A", kind: .postcard)
        #expect(memory.generationState == .draft)
        for path in ["", "  "] {
            memory.exportedFile = path
            #expect(memory.generationState == .draft)
        }
        for path in ["Export/a.png", "Export/b.mp4"] {
            memory.exportedFile = path
            #expect(memory.generationState == .ready)
        }
    }

    @Test func filteringPreservesArchive() async {
        let service = MemoryArchiveServiceMock()
        let draft = Memory(title: "A", createdAt: .distantPast, kind: .postcard)
        let ready = Memory(title: "B", kind: .video, exportedFile: "Export/b.mp4")
        service.memories = [draft, ready]
        let model = MemoryArchiveViewModel(archiveService: service)
        await model.loadMemories()
        model.filter = .draft
        #expect(model.visibleState == .content([draft]))
        model.filter = .ready
        #expect(model.visibleState == .content([ready]))
        model.filter = nil
        #expect(model.visibleState == .content([ready, draft]))
        #expect(service.fetchCallCount == 1)
    }

    @Test func shareOnlyExistingExportAndDeleteIt() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let service = MemoryArchiveService(rootURL: root)
        var memory = Memory(title: "A", kind: .video)
        #expect(memory.shareURL(in: root) == nil)
        memory.exportedFile = "Export/custom.mp4"
        try await service.save(memory)
        #expect(memory.shareURL(in: root) == nil)
        let url = root.appendingPathComponent("Export/custom.mp4")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data([1]).write(to: url)
        #expect(memory.shareURL(in: root) == url.resolvingSymlinksInPath())
        try await service.delete(id: memory.id)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(memory.shareURL(in: root) == nil)
    }
}
