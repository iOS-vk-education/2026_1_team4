import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

struct MusicTimelineTests {
    @Test func positionsSurviveReorderAndArchive() throws {
        var photos = (1...5).map { MemoryMediaItem(relativePath: "\($0).jpg") }
        photos[4].photoDuration = 1.5
        let source = MemoryMusic.local(trackID: UUID())
        var memory = Memory(title: "Ролик", photos: photos, music: source, kind: .video)
        let oldData = try JSONEncoder().encode(memory)
        memory = try JSONDecoder().decode(Memory.self, from: oldData)
        #expect(memory.clips.first?.last == 4)
        let ending = MusicClip(music: .local(trackID: UUID()), first: 4, last: 4, offset: 75,
                               transition: .crossfade, fadeDuration: 2)
        memory.insertClip(ending, applyToAll: true)
        #expect(memory.clips.map(\.last) == [3, 4])
        #expect(memory.clips.first?.fadeDuration == 2)
        let clips = memory.clips
        memory.setTimeline(photos.reversed())
        #expect(memory.clips == clips)
        #expect(memory.sceneDurations == [1.5, 3, 3, 3, 3])
        let decoded = try JSONDecoder().decode(Memory.self, from: JSONEncoder().encode(memory))
        #expect(decoded == memory)
        memory.insertClip(MusicClip(music: source, first: 1, last: 4), applyToAll: false)
        #expect(memory.clips == clips)
    }

    @Test func trimmedVideoAndTextCard() {
        var memory = Memory(title: "Текст", kind: .video)
        #expect(memory.sceneDurations == [3])
        var video = MemoryMediaItem(relativePath: "clip.mp4", duration: 10)
        video.trimStart = 2
        video.trimEnd = 6.5
        memory.videos = [video]
        memory.photos = [MemoryMediaItem(relativePath: "photo.jpg")]
        #expect(memory.sceneDurations == [3, 4.5])
        memory.insertClip(MusicClip(music: .local(trackID: UUID()), first: 0, last: 1), applyToAll: false)
        #expect(memory.nextMusicPosition == 1)
        memory.videos = []
        #expect(memory.clips.first?.last == 0)
        #expect(memory.nextMusicPosition == nil)
    }
}
