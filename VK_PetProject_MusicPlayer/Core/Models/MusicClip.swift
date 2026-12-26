import Foundation

nonisolated enum MusicTransition: String, Codable, Hashable, CaseIterable, Sendable {
    case cut, fade, crossfade
}

nonisolated struct MusicClip: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var music: MemoryMusic
    // Both endpoints are inclusive positions, not media identifiers.
    var first: Int
    var last: Int
    var offset: Double = 0
    var transition: MusicTransition = .fade
    var fadeDuration: Double = 1
}

nonisolated struct ResolvedMusic: Sendable {
    let clip: MusicClip
    let url: URL
}

nonisolated extension Memory {
    var sceneDurations: [Double] {
        let items = timeline
        guard !items.isEmpty else { return [3] } // Text-only card
        let videoIDs = Set(videos.map(\.id))
        return items.map { item in
            guard videoIDs.contains(item.id) else { return item.photoDuration ?? 3 }
            guard let duration = item.duration, let range = item.playbackRange(duration: duration) else { return 0 }
            return range.upperBound - range.lowerBound
        }
    }

    var clips: [MusicClip] {
        let end = max(0, photos.count + videos.count - 1)
        guard let musicClips else {
            return music.map { [MusicClip(id: id, music: $0, first: 0, last: end)] } ?? []
        }
        return musicClips.compactMap { clip in
            guard clip.first >= 0, clip.first <= end, clip.last >= clip.first else { return nil }
            var bounded = clip
            bounded.last = min(clip.last, end)
            return bounded
        }
    }

    var nextMusicPosition: Int? {
        let current = clips
        let positions = sceneDurations.indices
        return positions.first { i in !current.contains { ($0.first...$0.last).contains(i) } }
            ?? current.last(where: { $0.last > $0.first })?.last
    }

    mutating func setClips(_ value: [MusicClip]) {
        musicClips = value.isEmpty ? nil : value
        music = value.first?.music // Compatibility with archive cards and single-track presets
    }

    mutating func insertClip(_ clip: MusicClip, applyToAll: Bool) {
        guard clip.first >= 0, clip.first <= clip.last, clip.last < sceneDurations.count else { return }
        var result = clips.filter { $0.id != clip.id }
        guard !result.contains(where: { (clip.first...clip.last).contains($0.first) }) else { return }
        for i in result.indices {
            if result[i].first < clip.first && result[i].last >= clip.first {
                result[i].last = clip.first - 1
            }
            if applyToAll {
                result[i].transition = clip.transition
                result[i].fadeDuration = clip.fadeDuration
            }
        }
        result.append(clip)
        setClips(result.sorted { $0.first < $1.first })
    }
}
