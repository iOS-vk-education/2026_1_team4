import SwiftUI
import AVFoundation

struct MemoryCardView: View {
    let memory: Memory
    let rootURL: URL
    @State private var byteSize: Int64?
    @State private var duration: TimeInterval?

    private var icon: String {
        if let file = memory.exportedFile { return file.hasSuffix(".mp4") ? "video" : "photo" }
        return memory.videos.isEmpty ? "photo" : "video"
    }

    var body: some View {
        AppColors.surface
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let photo = memory.timeline.first {
                    GeometryReader { proxy in
                        MemoryMediaThumbnail(
                            fileURL: rootURL.appendingPathComponent(photo.relativePath),
                            isVideo: memory.videos.contains(photo),
                            size: proxy.size.width
                        )
                    }
                } else {
                    Image(systemName: icon)
                        .font(.largeTitle)
                        .foregroundStyle(AppColors.accent)
                        .padding(.bottom, 48)
                }
            }
            .overlay(alignment: .topLeading) {
                Text(memory.generationState == .ready ? "Готово" : "Черновик")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(.black.opacity(0.7), in: Capsule())
                    .padding(8)
            }
            .overlay(alignment: .topTrailing) {
                if memory.music != nil {
                    Image(systemName: "music.note")
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(.black.opacity(0.65), in: Circle())
                        .padding(8)
                        .accessibilityLabel("С музыкой")
                }
            }
            .overlay(alignment: .bottomLeading) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(memory.title)
                        .font(AppFonts.bodyEmphasized)
                        .lineLimit(2)
                    HStack {
                        Image(systemName: icon)
                            .accessibilityLabel(icon == "photo" ? Text("Фотооткрытка") : Text("Видео"))
                        Text(memory.eventDate ?? memory.createdAt, format: .dateTime.day().month(.abbreviated))
                    }
                    .font(AppFonts.caption)
                    if byteSize != nil || duration != nil {
                        HStack(spacing: 6) {
                            if let duration { Text(duration.formattedTimecode()) }
                            if let byteSize { Text(byteSize, format: .byteCount(style: .file)) }
                        }
                        .font(.caption2)
                    }
                }
                .foregroundStyle(.white)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.68))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .combine)
            .task(id: memory.exportedFile) {
                byteSize = nil
                duration = nil
                guard let url = memory.shareURL(in: rootURL) else { return }
                if let bytes = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                    byteSize = Int64(bytes)
                }
                if url.pathExtension.lowercased() == "mp4",
                   let time = try? await AVURLAsset(url: url).load(.duration),
                   time.seconds.isFinite, !Task.isCancelled {
                    duration = time.seconds
                }
            }
    }
}
