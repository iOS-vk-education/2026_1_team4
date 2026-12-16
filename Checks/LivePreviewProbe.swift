import Testing
import Foundation
import AVFoundation
@testable import VK_PetProject_MusicPlayer
@MainActor @Test func livePreviewProbe() async throws {
    let network = NetworkService()
    let tracks = try await network.searchSongs(SearchQuery(term: "Coldplay", limit: 5))
    let track = try #require(tracks.first { $0.previewURL != nil })
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let archive = MemoryArchiveService(rootURL: root)
    let library = TrackLibraryService(rootURL: root.appendingPathComponent("Library"))
    let memory = Memory(title: "Test", kind: .postcard)
    try await archive.save(memory)
    let vm = MemoryDetailViewModel(memoryID: memory.id, archiveService: archive, mediaLoader: PhotosMediaLoaderMock(), trackLibrary: library, network: network, audioDownloader: URLSessionMusicPreviewDownloader())
    await vm.load()
    await vm.selectITunesTrack(track)
    #expect(vm.errorMessage == nil)
    #expect(vm.localTracks.count == 1)
    let editor = PostcardEditorViewModel(memoryID: memory.id, archiveService: archive, trackLibrary: library, rendering: ImageRendererPostcardRendering())
    await editor.load()
    await editor.generateVideo()
    #expect(editor.errorMessage == nil)
    let output = try #require(editor.generatedVideoFileURL)
    let audio = try AVAudioFile(forReading: output)
    let samples = try #require(AVAudioPCMBuffer(pcmFormat: audio.processingFormat, frameCapacity: 160000))
    try audio.read(into: samples)
    let channel = try #require(samples.floatChannelData?[0])
    #expect(UnsafeBufferPointer(start: channel, count: Int(samples.frameLength)).contains { abs($0) > 0.001 })
}
