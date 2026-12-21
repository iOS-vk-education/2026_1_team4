import AVKit
import SwiftUI

struct ClipTrimView: View {
    let item: MemoryMediaItem
    let url: URL
    let save: (Double, Double, Double) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var player: AVPlayer?
    @State private var duration = 0.0
    @State private var start = 0.0
    @State private var end = 0.0
    @State private var failed = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                if failed {
                    ContentUnavailableView("Не удалось открыть клип", systemImage: "video.slash")
                } else if duration > 0 {
                    VideoPlayer(player: player)
                    controls
                } else {
                    ProgressView()
                }
            }
            .navigationTitle("Обрезка видео")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        save(start, end, duration)
                        dismiss()
                    }
                    .disabled(duration <= 0 || end <= start)
                }
            }
            .task {
                do {
                    let asset = AVURLAsset(url: url)
                    guard let track = try await asset.loadTracks(withMediaType: .video).first else {
                        failed = true
                        return
                    }
                    let seconds = try await track.load(.timeRange).duration.seconds
                    guard seconds.isFinite, seconds > 0 else { failed = true; return }
                    start = item.playbackRange(duration: seconds)?.lowerBound ?? 0
                    end = item.playbackRange(duration: seconds)?.upperBound ?? seconds
                    duration = seconds
                    player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                    seek(start)
                } catch {
                    failed = true
                }
            }
            .onDisappear { player?.pause() }
        }
    }

    private var controls: some View {
        VStack(alignment: .leading) {
            Text("Начало · \(start, format: .number.precision(.fractionLength(1))) с")
            Slider(value: Binding(get: { start }, set: {
                start = min($0, max(0, end - 0.1))
                seek(start)
            }), in: 0...duration)
            .accessibilityLabel("Начало")
            Text("Конец · \(end, format: .number.precision(.fractionLength(1))) с")
            Slider(value: Binding(get: { end }, set: {
                end = max($0, min(duration, start + 0.1))
                seek(max(start, end - 0.04))
            }), in: 0...duration)
            .accessibilityLabel("Конец")
            Button("Посмотреть фрагмент", systemImage: "play.fill") {
                seek(start)
                player?.currentItem?.forwardPlaybackEndTime = CMTime(seconds: end, preferredTimescale: 600)
                player?.play()
            }
            .buttonStyle(.bordered)
        }
        .monospacedDigit()
        .padding()
    }

    private func seek(_ seconds: Double) {
        player?.pause()
        player?.currentItem?.forwardPlaybackEndTime = .invalid
        player?.seek(to: CMTime(seconds: seconds, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }
}
