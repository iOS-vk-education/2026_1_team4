import AVFoundation
import Testing
import UIKit
@testable import VK_PetProject_MusicPlayer

@MainActor
struct MixedTimelineTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    @Test func draggingFramesInBothDirections() {
        #expect(TimelineMove.target(from: 1, translation: 50, stride: 124, count: 4) == 1)
        #expect(TimelineMove.target(from: 1, translation: -500, stride: 124, count: 4) == 0)
        #expect(TimelineMove.target(from: 1, translation: 500, stride: 124, count: 4) == 3)
        #expect(TimelineMove.target(from: 1, translation: 115, stride: 124, count: 4) == 2)
        #expect(TimelineMove.insertionOffset(from: 1, to: 2) == 3)
        #expect(TimelineMove.insertionOffset(from: 3, to: 1) == 1)
    }

    @Test func moveUpdatesImmediatelyAndRollsBackOnFailure() async {
        let archive = MemoryArchiveServiceMock()
        let first = MemoryMediaItem(relativePath: "a.jpg")
        let second = MemoryMediaItem(relativePath: "b.jpg")
        let original = Memory(title: "Лето", photos: [first, second], kind: .postcard)
        archive.memories = [original]
        let editor = PostcardEditorViewModel(
            memoryID: original.id, archiveService: archive, trackLibrary: TrackLibraryServiceMock(delay: .zero),
            rendering: PostcardRenderingMock(), videoComposer: VideoComposerMock()
        )
        await editor.load()
        archive.error = .unavailable
        editor.moveMedia(from: [0], to: 2)
        #expect(editor.memory?.timeline == [second, first])
        await editor.orderSave?.value
        #expect(editor.memory == original)
        #expect(editor.errorMessage != nil)
    }

    @Test func importMoveTrimAndReload() async throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = MemoryArchiveService(rootURL: root)
        let memory = Memory(title: "Лето", kind: .postcard)
        try await archive.save(memory)
        let file = root.appendingPathComponent("source")
        try Data([1]).write(to: file)
        let photo = MediaImportFile(sourceURL: file, suggestedFilename: "a.jpg", isVideo: false)
        let clip = MediaImportFile(sourceURL: file, suggestedFilename: "b.mov", isVideo: true, duration: 5)
        let imported = try await archive.addMedia(memoryID: memory.id, files: [photo, clip, photo])
        let video = try #require(imported.videos.first)
        #expect(imported.timeline == [imported.photos[0], video, imported.photos[1]])
        let editor = PostcardEditorViewModel(
            memoryID: memory.id, archiveService: archive, trackLibrary: TrackLibraryServiceMock(delay: .zero),
            rendering: PostcardRenderingMock(), videoComposer: VideoComposerMock()
        )
        await editor.load()
        editor.moveMedia(from: [1], to: 0)
        await editor.orderSave?.value
        await editor.trimVideo(id: video.id, start: 1.25, end: 4, duration: 5)
        await editor.trimVideo(id: video.id, start: 4, end: 2, duration: 5)
        let reopened = try await MemoryArchiveService(rootURL: root).memory(id: memory.id)
        #expect(reopened?.timeline.first?.id == video.id)
        #expect(reopened?.timeline.first?.playbackRange(duration: 5) == 1.25..<4)
        let removed = try await archive.removeMedia(memoryID: memory.id, mediaIDs: [video.id])
        #expect(removed.timeline == imported.photos)
    }

    @Test func legacyMediaAndInvalidTrims() {
        let photo = MemoryMediaItem(relativePath: "a.jpg")
        var clip = MemoryMediaItem(relativePath: "b.mov")
        let old = Memory(title: "A", photos: [photo], videos: [clip], kind: .video)
        #expect(old.timeline == [photo, clip])
        #expect(clip.playbackRange(duration: 5) == 0..<5)
        clip.trimStart = 5
        #expect(clip.playbackRange(duration: 5) == nil)
    }

    @Test func mixedExportUsesSelectedFramesAndSound() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let original = root.appendingPathComponent("original.mp4")
        let output = root.appendingPathComponent("result.mp4")
        let music = try #require(Bundle.main.url(forResource: "music", withExtension: "mp3"))
        let composer = AVFoundationVideoComposer()
        let rect = CGRect(x: 0, y: 0, width: 128, height: 128)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        func frame(_ color: UIColor) -> UIImage {
            UIGraphicsImageRenderer(bounds: rect, format: format).image { context in
                color.setFill()
                context.fill(rect)
            }
        }
        try await composer.composeVideo(sceneImages: [frame(.red), frame(.blue)], musicFileURL: music,
                                        outputURL: original, secondsPerScene: 1)
        var item = MemoryMediaItem(relativePath: "original.mp4")
        item.trimStart = 1.1
        item.trimEnd = 1.8
        let clip = VideoScene.Clip(url: original, item: item, frame: rect, rotation: 0)
        let still = VideoScene(background: frame(.green))
        try await composer.composeTimeline([still, VideoScene(background: frame(.black), clip: clip), still],
                                           music: nil, output: output)
        let asset = AVURLAsset(url: output)
        let duration = try await asset.load(.duration)
        #expect(abs(duration.seconds - 6.7) < 0.06)
        let audio = try await asset.loadTracks(withMediaType: .audio)
        #expect(audio.count == 1)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        for second in [1.0, 3.3, 5.0] {
            let time = CMTime(seconds: second, preferredTimescale: 600)
            let (image, _) = try await generator.image(at: time)
            let context = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                                  bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
            context.draw(image, in: CGRect(x: 0, y: 0, width: 1, height: 1))
            let bytes = try #require(context.data?.assumingMemoryBound(to: UInt8.self))
            #expect(bytes[second == 3.3 ? 2 : 1] > 170)
        }
    }
}
