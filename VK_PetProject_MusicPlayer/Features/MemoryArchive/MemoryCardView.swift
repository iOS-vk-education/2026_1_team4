import SwiftUI

struct MemoryCardView: View {
    let memory: Memory
    let rootURL: URL

    private var icon: String { memory.kind == .postcard ? "photo" : "video" }

    var body: some View {
        AppColors.surface
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let photo = memory.photos.first {
                    GeometryReader { proxy in
                        MemoryMediaThumbnail(
                            fileURL: rootURL.appendingPathComponent(photo.relativePath),
                            isVideo: false,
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
                            .accessibilityLabel(memory.kind == .postcard ? Text("Фотооткрытка") : Text("Видео"))
                        Text(memory.createdAt, format: .dateTime.day().month(.abbreviated))
                    }
                    .font(AppFonts.caption)
                }
                .foregroundStyle(.white)
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.68))
            }
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .accessibilityElement(children: .combine)
    }
}
