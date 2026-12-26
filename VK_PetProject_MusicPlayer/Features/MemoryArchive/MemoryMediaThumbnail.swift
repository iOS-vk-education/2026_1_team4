//
//  MemoryMediaThumbnail.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI
import ImageIO
import AVFoundation

/// Миниатюра медиа в строке списка: у фото — даунсэмпл через ImageIO
/// (оригинал в память не грузится), у видео — первый кадр AVAssetImageGenerator.
struct MemoryMediaThumbnail: View {
    enum ThumbnailLoader {
        static let maxPixelSize: CGFloat = 160

        /// Фото: ImageIO отдаёт уже уменьшенный копию без декодирования оригинала.
        static func photoThumbnail(at url: URL, pixelSize: CGFloat = maxPixelSize) -> UIImage? {
            let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
            guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions) else { return nil }
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: pixelSize
            ]
            guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            return UIImage(cgImage: cgImage)
        }

        /// Видео: первый кадр с ограничением размера — полный декод не требуется.
        /// В SDK iOS 27 актуальна async-перегрузка `image(at:)`, возвращающая
        /// кортеж (image, actualTime); синхронная copyCGImage deprecated.
        static func videoFirstFrame(at url: URL) async -> UIImage? {
            let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: maxPixelSize, height: maxPixelSize)
            guard let (cgImage, _) = try? await generator.image(at: .zero) else { return nil }
            return UIImage(cgImage: cgImage)
        }
    }

    private enum Constants {
        static let frameSize: CGFloat = 56
        static let cornerRadius: CGFloat = 10
        static let photoIcon = "photo"
        static let videoIcon = "play.rectangle"
    }

    let fileURL: URL
    let isVideo: Bool
    var size: CGFloat = Constants.frameSize
    @Environment(\.displayScale) private var displayScale

    @State private var thumbnail: UIImage?

    var body: some View {
        Group {
            if let thumbnail {
                Image(uiImage: thumbnail)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: isVideo ? Constants.videoIcon : Constants.photoIcon)
                    .foregroundStyle(AppColors.textSecondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: Constants.cornerRadius))
        .task(id: fileURL) {
            if isVideo {
                thumbnail = await ThumbnailLoader.videoFirstFrame(at: fileURL)
            } else {
                thumbnail = ThumbnailLoader.photoThumbnail(at: fileURL, pixelSize: min(1024, size * displayScale))
            }
        }
    }
}
