import SwiftUI

struct MediaTimeline: View {
    let memory: Memory
    @ObservedObject var editor: PostcardEditorViewModel
    let timing: (MemoryMediaItem) -> Void
    let trim: (MemoryMediaItem) -> Void
    let remove: (MemoryMediaItem) -> Void
    let move: (IndexSet, Int) -> Void
    @GestureState private var drag: Drag?

    private struct Drag {
        let index: Int
        let translation: CGFloat
    }

    private let width: CGFloat = 112
    private let spacing: CGFloat = 12

    var body: some View {
        let items = memory.timeline
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: spacing) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    VStack(spacing: 0) {
                        thumbnail(item, video: memory.videos.contains(item))
                        if memory.photos.contains(item) {
                            Button { timing(item) } label: {
                                Label("\(item.photoDuration ?? 3, specifier: "%.1f") с", systemImage: "timer")
                                    .font(.subheadline).frame(minHeight: 36)
                            }.buttonStyle(.borderless)
                        } else {
                            Button("Обрезать") { trim(item) }.font(.subheadline).buttonStyle(.borderless).frame(minHeight: 36)
                        }
                        controls(index: index, count: items.count)
                    }
                    .frame(width: width)
                    .offset(x: offset(index, count: items.count))
                    .zIndex(drag?.index == index ? 1 : 0)
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func target(_ drag: Drag, count: Int) -> Int {
        TimelineMove.target(from: drag.index, translation: drag.translation, stride: width + spacing, count: count)
    }

    private func offset(_ index: Int, count: Int) -> CGFloat {
        guard let drag else { return 0 }
        if index == drag.index { return drag.translation }
        let destination = target(drag, count: count)
        if index > drag.index && index <= destination { return -(width + spacing) }
        if index < drag.index && index >= destination { return width + spacing }
        return 0
    }

    private func controls(index: Int, count: Int) -> some View {
        HStack(spacing: 0) {
            Button("Раньше", systemImage: "chevron.left") { move([index], index - 1) }
                .disabled(index == 0)
                .frame(width: 32, height: 44)
            Image(systemName: "line.3.horizontal")
                .foregroundStyle(.secondary)
                .frame(width: 48, height: 44)
                .contentShape(Rectangle())
                .highPriorityGesture(
                    DragGesture(minimumDistance: 3, coordinateSpace: .global)
                        .updating($drag) { value, state, _ in
                            state = Drag(index: index, translation: value.translation.width)
                        }
                        .onEnded { value in
                            let drag = Drag(index: index, translation: value.translation.width)
                            let end = target(drag, count: count)
                            guard index != end else { return }
                            move([index], TimelineMove.insertionOffset(from: index, to: end))
                        }
                )
                .accessibilityHidden(true)
            Button("Позже", systemImage: "chevron.right") { move([index], index + 2) }
                .disabled(index == count - 1)
                .frame(width: 32, height: 44)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
    }

    private func thumbnail(_ item: MemoryMediaItem, video: Bool) -> some View {
        Button {
            if video { trim(item) } else { Task { await editor.selectPhoto(item) } }
        } label: {
            MemoryMediaThumbnail(fileURL: editor.photoFileURL(item), isVideo: video, size: width)
                .overlay(alignment: .topLeading) {
                    if let position = memory.timeline.firstIndex(of: item) {
                        Text("\(position + 1)").font(.caption.bold()).foregroundStyle(.white)
                            .padding(6).background(.black.opacity(0.65), in: Circle()).padding(4)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if video {
                        Label(duration(item), systemImage: "scissors")
                            .font(.caption.bold())
                            .padding(5)
                            .foregroundStyle(.white)
                            .background(.black.opacity(0.7), in: Capsule())
                            .padding(4)
                    }
                }
                .overlay {
                    if editor.photoItem?.id == item.id {
                        RoundedRectangle(cornerRadius: 10).strokeBorder(AppColors.accent, lineWidth: 3)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(video ? Text("Обрезать видео") : Text("Выбрать обложку"))
        .overlay(alignment: .topTrailing) {
            Button(role: .destructive) { remove(item) } label: {
                Image(systemName: "xmark")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(7)
                    .background(.black.opacity(0.65), in: Circle())
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Удалить кадр")
        }
    }

    private func duration(_ item: MemoryMediaItem) -> String {
        guard let time = item.duration, let range = item.playbackRange(duration: time) else { return "Видео" }
        return (range.upperBound - range.lowerBound).formattedTimecode()
    }
}

enum TimelineMove {
    static func target(from index: Int, translation: CGFloat, stride: CGFloat, count: Int) -> Int {
        let steps = Int((translation / stride).rounded())
        return min(count - 1, max(0, index + steps))
    }

    static func insertionOffset(from index: Int, to destination: Int) -> Int {
        // move(fromOffsets:toOffset:) принимает индекс до удаления исходного кадра.
        destination > index ? destination + 1 : destination
    }
}
