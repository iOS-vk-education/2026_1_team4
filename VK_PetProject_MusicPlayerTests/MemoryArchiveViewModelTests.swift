import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
struct MemoryArchiveViewModelTests {
    private let service = MemoryArchiveServiceMock()
    private let older = Memory(title: "A", createdAt: Date(timeIntervalSince1970: 10), kind: .video)
    private let newer = Memory(title: "B", createdAt: Date(timeIntervalSince1970: 20), kind: .postcard)

    @Test func newestFirst() async {
        service.memories = [older, newer]
        let model = MemoryArchiveViewModel(archiveService: service)
        await model.loadMemories()
        #expect(model.state == .content([newer, older]))
    }

    @Test(arguments: [MemoryKind.postcard, .video])
    func draftOpensSavedMemory(kind: MemoryKind) async throws {
        service.memories = [older]
        let model = MemoryArchiveViewModel(archiveService: service)
        let result = await model.createMemory(kind: kind)
        let id = try #require(result)
        let draft = try #require(service.memories.first { $0.id == id })
        #expect(draft.kind == kind)
        #expect(!draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(draft.title.contains(draft.createdAt.formatted(.dateTime.day().month(.abbreviated))))
        #expect(model.state == .content([draft, older]))
    }

    @Test func failedSaveDoesNotNavigate() async {
        service.error = .unavailable
        let model = MemoryArchiveViewModel(archiveService: service)
        let id = await model.createMemory(kind: .video)
        #expect(id == nil)
        #expect(service.memories.isEmpty)
        #expect(model.state == .error(MemoryArchiveServiceMock.ServiceError.unavailable.localizedDescription))
    }

    @Test func deletionUpdatesArchive() async {
        service.memories = [older, newer]
        let model = MemoryArchiveViewModel(archiveService: service)
        await model.loadMemories()
        await model.deleteMemory(id: newer.id)
        #expect(model.state == .content([older]))
        await model.deleteMemory(id: older.id)
        #expect(model.state == .empty)
    }

    @Test func retryRestoresContent() async {
        service.memories = [older]
        service.error = .unavailable
        let model = MemoryArchiveViewModel(archiveService: service)
        await model.loadMemories()
        #expect(model.state == .error(MemoryArchiveServiceMock.ServiceError.unavailable.localizedDescription))
        service.error = nil
        await model.loadMemories()
        #expect(model.state == .content([older]))
    }

    @Test func renamePersistsAndRejectsBlankTitle() async {
        service.memories = [older]
        let detail = MemoryDetailViewModel(
            memoryID: older.id,
            archiveService: service,
            mediaLoader: PhotosMediaLoaderMock(),
            trackLibrary: TrackLibraryServiceMock(delay: .zero),
            network: NetworkServiceMock(),
            audioDownloader: MusicPreviewDownloaderMock()
        )
        await detail.load()
        await detail.rename(to: "  Лето  ")
        await detail.rename(to: "  ")
        #expect(detail.memory?.title == "Лето")
        #expect(service.memories.first?.title == "Лето")
    }
}
