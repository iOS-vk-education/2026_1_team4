import AVFoundation
import SwiftUI

struct MusicClipEditor: View {
    let memory: Memory
    let url: URL
    let mediaURL: (MemoryMediaItem) -> URL
    let onSave: (MusicClip, Bool) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var clip: MusicClip
    @State private var applyToAll = false
    @State private var player: AVPlayer?
    @State private var duration = 0.0
    @State private var failed = false

    init(clip: MusicClip, memory: Memory, url: URL, mediaURL: @escaping (MemoryMediaItem) -> URL,
         onSave: @escaping (MusicClip, Bool) -> Void) {
        self.mediaURL = mediaURL
        var draft = clip
        let end = max(0, memory.sceneDurations.count - 1)
        draft.first = min(max(0, draft.first), end)
        draft.last = min(max(draft.first, draft.last), end)
        if !(0.5...3).contains(draft.fadeDuration) { draft.fadeDuration = 1 }
        _clip = State(initialValue: draft)
        self.memory = memory
        self.url = url
        self.onSave = onSave
    }

    private var span: Double {
        let durations = memory.sceneDurations
        guard durations.indices.contains(clip.last) else { return 0 }
        return durations[clip.first...clip.last].reduce(0, +)
    }

    private var overlaps: Bool {
        let isNew = !memory.clips.contains { $0.id == clip.id }
        return memory.clips.contains { other in
            other.id != clip.id && other.first <= clip.last && clip.first <= other.last
                && !(isNew && other.first < clip.first)
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Кадры") {
                    if !memory.timeline.isEmpty { thumbnails }
                    let end = max(0, memory.sceneDurations.count - 1)
                    Stepper("Первый: \(clip.first + 1)", value: Binding(get: { clip.first }, set: {
                        clip.first = $0
                        clip.last = max($0, clip.last)
                    }), in: 0...end)
                    Stepper("Последний: \(clip.last + 1)", value: $clip.last, in: clip.first...end)
                    Text("Длительность: \(span, specifier: "%.1f") с")
                    if overlaps {
                        Text("Эти кадры уже заняты другой музыкой.").foregroundStyle(.red)
                    } else if memory.clips.contains(where: { $0.id != clip.id && $0.first < clip.first && $0.last >= clip.first }) {
                        Text("Предыдущий трек закончится на кадре \(clip.first).").foregroundStyle(.secondary)
                    }
                }
                Section("Фрагмент трека") {
                    if failed {
                        Text("Не удалось открыть трек.")
                    } else if duration > 0 {
                        Text("\(movieTime(clip.offset)) – \(movieTime(min(duration, clip.offset + span))) из \(movieTime(duration))").monospacedDigit()
                        Slider(value: $clip.offset, in: 0...duration)
                            .accessibilityLabel("Начало трека")
                        if duration - clip.offset < span {
                            Text("Последние \(span + clip.offset - duration, specifier: "%.1f") с будут без музыки.").foregroundStyle(.orange)
                        }
                        Button("Прослушать", systemImage: "play.fill", action: audition)
                            .disabled(clip.offset >= duration || span <= 0)
                        Button("Остановить", systemImage: "stop.fill") { player?.pause() }
                    } else {
                        ProgressView()
                    }
                }
                Section("Переход в конце фрагмента") {
                    Picker("Переход", selection: $clip.transition) {
                        Text("Без перехода").tag(MusicTransition.cut)
                        Text("Затухание").tag(MusicTransition.fade)
                        Text("Перекрёстное затухание").tag(MusicTransition.crossfade)
                    }
                    if clip.transition != .cut {
                        Stepper("Длительность: \(clip.fadeDuration, specifier: "%.1f") с",
                                value: $clip.fadeDuration, in: 0.5...3, step: 0.5)
                    }
                    Toggle("Применить переход ко всем трекам", isOn: $applyToAll)
                }
            }
            .navigationTitle("Музыка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        onSave(clip, applyToAll)
                        dismiss()
                    }
                    .disabled(overlaps || span <= 0 || duration <= clip.offset)
                }
            }
            .task {
                do {
                    let asset = AVURLAsset(url: url)
                    let seconds = try await asset.load(.duration).seconds
                    guard seconds.isFinite, seconds > 0 else { failed = true; return }
                    if !(0..<seconds).contains(clip.offset) { clip.offset = 0 }
                    duration = seconds
                    player = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                } catch {
                    failed = true
                }
            }
            .onChange(of: clip) { player?.pause() }
            .onDisappear { player?.pause() }
        }
    }

    private var thumbnails: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack {
                ForEach(Array(memory.timeline.enumerated()), id: \.element.id) { index, item in
                    let active = (clip.first...clip.last).contains(index)
                    VStack {
                        MemoryMediaThumbnail(fileURL: mediaURL(item), isVideo: memory.videos.contains(item), size: 60)
                            .opacity(active ? 1 : 0.4)
                            .overlay { if active { RoundedRectangle(cornerRadius: 9).strokeBorder(AppColors.accent, lineWidth: 2) } }
                        Text("\(index + 1)").font(.caption)
                    }
                }
            }
        }
    }

    private func audition() {
        guard let player else { return }
        player.pause()
        let end = min(duration, clip.offset + span)
        player.currentItem?.forwardPlaybackEndTime = CMTime(seconds: end, preferredTimescale: 600)
        player.seek(to: CMTime(seconds: clip.offset, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
        player.play()
    }
}
