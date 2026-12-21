import AVFoundation

@MainActor
protocol AudioPreviewPlaying: AnyObject {
    var playingTrackID: Track.ID? { get }
    func togglePreview(trackID: Track.ID, url: URL)
    func stop()
}

@MainActor
protocol PreviewAudio: AnyObject {
    var isPlaying: Bool { get }
    func play() -> Bool
    func pause()
    func stop()
}

extension AVAudioPlayer: PreviewAudio {}

@MainActor
final class AudioPreviewPlayer: AudioPreviewPlaying {
    private let makeAudio: (URL) throws -> any PreviewAudio
    private var current: (id: Track.ID, url: URL, audio: any PreviewAudio)?

    var playingTrackID: Track.ID? {
        guard let current, current.audio.isPlaying else { return nil }
        return current.id
    }

    convenience init() {
        var configured = false
        self.init { url in
            let audio = try AVAudioPlayer(contentsOf: url)
            if !configured {
                try AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
                configured = true
            }
            return audio
        }
    }

    init(makeAudio: @escaping (URL) throws -> any PreviewAudio) {
        self.makeAudio = makeAudio
    }

    func togglePreview(trackID: Track.ID, url: URL) {
        guard url.isFileURL, FileManager.default.isReadableFile(atPath: url.path) else {
            stop()
            return
        }

        if let current, current.id == trackID, current.url == url {
            if current.audio.isPlaying {
                current.audio.pause()
            } else if !current.audio.play() {
                stop()
            }
            return
        }

        stop()
        do {
            let audio = try makeAudio(url)
            if audio.play() {
                current = (trackID, url, audio)
            }
        } catch {
            // A missing or unreadable recording leaves the preview stopped.
            return
        }
    }

    func stop() {
        current?.audio.stop()
        current = nil
    }
}
