//
//  PostcardCanvas.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI

/// Холст открытки в фиксированных точечных координатах.
/// Один и тот же view используется и в предпросмотре (масштабируется),
/// и в ImageRenderer (масштаб 1) — отсюда совпадение экспорта с картинкой.
/// Шаблон описывает только данные (`PostcardTemplate`), вся геометрия — здесь.
struct PostcardCanvas: View {
    private enum Constants {
        static let canvasWidth: CGFloat = 1080
        /// Бюджет текстовой зоны: заголовок, подпись, дата и музыка.
        static let textZoneHeight: CGFloat = 260
        static let textZoneSpacing: CGFloat = 14
        static let sectionSpacing: CGFloat = 28
        static let titleSize: CGFloat = 64
        static let captionSize: CGFloat = 32
        static let smallTextSize: CGFloat = 26
        static let placeholderIcon = "photo"
        static let stripeWidth: CGFloat = 3
        static let stripeSpacing: CGFloat = 28
    }

    let state: PostcardRenderState

    static func canvasSize(aspectRatio: PostcardAspectRatio) -> CGSize {
        CGSize(
            width: Constants.canvasWidth,
            height: (Constants.canvasWidth / aspectRatio.ratio).rounded()
        )
    }

    private struct Geometry {
        let canvas: CGSize
        let card: CGRect
        let aperture: CGRect
        let text: CGRect

        @MainActor init(_ state: PostcardRenderState) {
            let size = PostcardCanvas.canvasSize(aspectRatio: state.aspectRatio)
            let reserved = Constants.textZoneHeight + Constants.sectionSpacing
            let padding = min(max(0, CGFloat(state.layout.padding ?? Double(state.template.photoPadding))),
                              (size.height - reserved) / 3)
            let top = state.placement == .top
            let bounds = CGRect(x: padding, y: padding + (top ? reserved : 0),
                                width: size.width - 2 * padding,
                                height: size.height - reserved - 2 * padding)
            let border = min(max(0, CGFloat(state.layout.border ?? Double(state.template.photoFramePadding))),
                             min(bounds.width, bounds.height) / 3)
            let bottom = min(CGFloat(state.layout.border ?? Double(state.template.photoFrameBottomPadding)),
                             bounds.height / 3)
            canvas = size
            card = bounds
            aperture = CGRect(x: bounds.minX + border, y: bounds.minY + border,
                              width: bounds.width - 2 * border,
                              height: bounds.height - border - max(0, bottom))
            text = CGRect(x: padding, y: top ? padding : bounds.maxY + Constants.sectionSpacing,
                          width: bounds.width, height: Constants.textZoneHeight)
        }
    }

    static func clipFrame(for state: PostcardRenderState) -> CGRect {
        Geometry(state).aperture
    }

    private static func aspectFill(_ image: CGSize, in frame: CGSize) -> CGSize {
        let scale = max(frame.width / image.width, frame.height / image.height)
        return CGSize(width: image.width * scale, height: image.height * scale)
    }

    static func constrainedPhoto(_ transform: PhotoTransform, for state: PostcardRenderState) -> PhotoTransform {
        guard let image = state.photo?.size, image.width > 0, image.height > 0 else { return transform }
        let geometry = Geometry(state)
        let frame = geometry.aperture.size
        let base = aspectFill(image, in: frame)
        let angle = transform.rotation * .pi / 180
        let c = cos(angle), s = sin(angle)
        // Проецируем углы окна на оси повёрнутого снимка. По каждой оси
        // допустимый сдвиг равен половине запаса за границами окна.
        let width = abs(c) * Double(frame.width) + abs(s) * Double(frame.height)
        let height = abs(s) * Double(frame.width) + abs(c) * Double(frame.height)
        var result = transform
        result.scale = max(1, transform.scale, width / Double(base.width), height / Double(base.height))
        let dx = max(0, (Double(base.width) * result.scale - width) / 2)
        let dy = max(0, (Double(base.height) * result.scale - height) / 2)
        let x = transform.x * Double(geometry.canvas.width)
        let y = transform.y * Double(geometry.canvas.height)
        let u = min(dx, max(-dx, c * x + s * y))
        let v = min(dy, max(-dy, c * y - s * x))
        result.x = (c * u - s * v) / Double(geometry.canvas.width)
        result.y = (s * u + c * v) / Double(geometry.canvas.height)
        return result
    }

    var body: some View {
        let geometry = Geometry(state)
        let size = geometry.canvas
        ZStack {
            state.layout.background?.color ?? state.template.backgroundColor
            textureOverlay(size: size)
            photoCard(geometry)
            textZone
                .frame(width: geometry.text.width, height: geometry.text.height)
                .position(x: geometry.text.midX, y: geometry.text.midY)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    // MARK: - Фотография

    private func photoCard(_ geometry: Geometry) -> some View {
        let template = state.template
        let layout = state.layout
        let card = geometry.card
        let window = geometry.aperture
        let radius = CGFloat(layout.radius ?? Double(template.photoCornerRadius))
        return ZStack {
            layout.frameColor?.color ?? template.photoFrameColor
            photoContent(geometry)
                .frame(width: window.width, height: window.height)
                .clipShape(RoundedRectangle(cornerRadius: radius))
                .offset(y: window.midY - card.midY)
        }
        .frame(width: card.width, height: card.height)
        .clipShape(RoundedRectangle(cornerRadius: radius))
        .compositingGroup()
        .scaleEffect(layout.card.scale)
        .rotationEffect(.degrees(template.photoRotationDegrees + layout.card.rotation))
        .shadow(color: .black.opacity(layout.shadow ?? (template.photoShadow ? 0.25 : 0)),
                radius: layout.shadowBlur ?? 18, y: layout.shadowY ?? 8)
        .position(x: card.midX + CGFloat(layout.card.x) * geometry.canvas.width,
                  y: card.midY + CGFloat(layout.card.y) * geometry.canvas.height)
    }

    @ViewBuilder
    private func photoContent(_ geometry: Geometry) -> some View {
        if let photo = state.photo, photo.size.width > 0, photo.size.height > 0 {
            let transform = Self.constrainedPhoto(state.layout.photo, for: state)
            let base = Self.aspectFill(photo.size, in: geometry.aperture.size)
            Image(uiImage: photo)
                .resizable()
                .frame(width: base.width, height: base.height)
                .scaleEffect(transform.scale)
                .rotationEffect(.degrees(transform.rotation))
                .offset(x: CGFloat(transform.x) * geometry.canvas.width, y: CGFloat(transform.y) * geometry.canvas.height)
        } else {
            Rectangle()
                .fill(Color(white: 0.9))
                .overlay {
                    Image(systemName: Constants.placeholderIcon)
                        .font(.system(size: 72))
                        .foregroundStyle(Color(white: 0.6))
                }
        }
    }

    // MARK: - Текстовая зона

    private var textZone: some View {
        let scale = CGFloat(state.layout.textScale)
        return ViewThatFits(in: .vertical) {
            textLines(scale).fixedSize(horizontal: false, vertical: true)
            textLines(scale * 0.85).fixedSize(horizontal: false, vertical: true)
            textLines(scale * 0.7).fixedSize(horizontal: false, vertical: true)
            textLines(scale * 0.55).minimumScaleFactor(0.5)
        }
        .foregroundStyle(state.textColor)
    }

    private func textLines(_ scale: CGFloat) -> some View {
        let alignment = state.layout.alignment
        return VStack(alignment: alignment < 0 ? .leading : alignment > 0 ? .trailing : .center,
                      spacing: Constants.textZoneSpacing * scale) {
            if !state.title.isEmpty {
                Text(state.title)
                    .font(state.template.defaultFont.font(size: Constants.titleSize * scale, weight: state.template.titleWeight))
            }
            if !state.caption.isEmpty {
                Text(state.caption)
                    .font(state.fontChoice.font(size: Constants.captionSize * scale, weight: .regular))
            }
            if !state.layout.hideDate && !state.dateText.isEmpty {
                Text(state.dateText)
                    .font(state.fontChoice.font(size: Constants.smallTextSize * scale, weight: .regular))
            }
            if let musicLine = state.musicLine, !musicLine.isEmpty {
                Text(musicLine)
                    .font(state.fontChoice.font(size: Constants.smallTextSize * scale, weight: .regular))
            }
        }
        .multilineTextAlignment(alignment < 0 ? .leading : alignment > 0 ? .trailing : .center)
        .frame(maxWidth: .infinity, alignment: alignment < 0 ? .leading : alignment > 0 ? .trailing : .center)
    }

    // MARK: - Текстуры

    @ViewBuilder
    private func textureOverlay(size: CGSize) -> some View {
        switch state.template.texture {
        case .none:
            Color.clear
        case .paper:
            LinearGradient(
                colors: [Color.black.opacity(0.04), Color.clear, Color.black.opacity(0.06)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .vignette:
            RadialGradient(
                colors: [Color.clear, Color.black.opacity(0.22)],
                center: .center,
                startRadius: size.width * 0.35,
                endRadius: size.width * 0.8
            )
        case .stripes:
            Canvas { context, canvasSize in
                var x: CGFloat = 0
                while x < canvasSize.width {
                    context.fill(
                        Path(CGRect(x: x, y: 0, width: Constants.stripeWidth, height: canvasSize.height)),
                        with: .color(.black.opacity(0.04))
                    )
                    x += Constants.stripeSpacing
                }
            }
        }
    }
}
