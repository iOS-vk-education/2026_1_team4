import SwiftUI
import AVFoundation

func movieTime(_ seconds: Double) -> String {
    let ticks = Int((seconds * 10).rounded())
    let base = String(format: "%02d:%02d", ticks / 600, ticks / 10 % 60)
    return ticks % 10 == 0 ? base : "\(base),\(ticks % 10)"
}

struct PhotoDurationView: View {
    @State var seconds: Double
    let save: (Double, Bool) -> Void
    @State private var all = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Stepper("Показ: \(seconds, specifier: "%.1f") с", value: $seconds, in: 0.5...30, step: 0.5)
                Slider(value: $seconds, in: 0.5...30, step: 0.5).accessibilityLabel("Длительность фото")
                Toggle("Для всех фотографий", isOn: $all)
            }
            .navigationTitle("Длительность фото").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Готово") { save(seconds, all); dismiss() } }
            }
        }.presentationDetents([.medium, .large])
    }
}

struct MusicDraftView: View {
    let clip: MusicClip
    let memory: Memory
    let editor: PostcardEditorViewModel
    let save: (MusicClip, Bool) -> Void
    @State private var url: URL?
    @State private var failed = false

    var body: some View {
        Group {
            if let url {
                MusicClipEditor(clip: clip, memory: memory, url: url, mediaURL: editor.photoFileURL, onSave: save)
            } else if failed {
                ContentUnavailableView("Замените недоступный трек", systemImage: "music.note")
            } else { ProgressView() }
        }.task {
            url = await editor.resolveMusicFileURL(clip.music)
            failed = url == nil
        }
    }
}

struct MusicSummary: View {
    let clip: MusicClip
    let durations: [Double]
    let editor: PostcardEditorViewModel
    @State private var name: String?
    @State private var available: Double?
    @State private var missing = false

    var body: some View {
        let start = durations.prefix(clip.first).reduce(0, +)
        let span = durations[clip.first...clip.last].reduce(0, +)
        VStack(alignment: .leading, spacing: 5) {
            Label(name ?? "Музыка", systemImage: "music.note").lineLimit(2)
                .font(.body.weight(.medium))
                .foregroundStyle(Color.primary)
            Text("Кадры \(clip.first + 1)–\(clip.last + 1) · \(movieTime(start))–\(movieTime(start + span))")
            Text("С \(movieTime(clip.offset)) в треке · \(span, specifier: "%.1f") с")
            if missing {
                Text("Трек недоступен. Замените его.").foregroundStyle(.orange)
            } else if let available, span + clip.offset > available + 0.05 {
                Text("Без музыки в конце: \(min(span, span + clip.offset - available), specifier: "%.1f") с")
                    .foregroundStyle(.orange)
            }
        }.font(.subheadline.monospacedDigit())
        .foregroundStyle(Color.secondary)
        .multilineTextAlignment(.leading)
        .task(id: clip.music) {
            available = nil
            missing = false
            name = await editor.resolveMusicLine(clip.music)
            if let url = await editor.resolveMusicFileURL(clip.music),
               let duration = try? await AVURLAsset(url: url).load(.duration), duration.seconds.isFinite {
                available = duration.seconds
            } else { missing = true }
        }
    }
}
