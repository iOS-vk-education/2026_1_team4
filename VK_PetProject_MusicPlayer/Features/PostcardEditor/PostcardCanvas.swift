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
        static let titleLineLimit = 2
        static let captionLineLimit = 4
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

    static func clipFrame(for state: PostcardRenderState) -> CGRect {
        let template = state.template
        let size = canvasSize(aspectRatio: state.aspectRatio)
        let textHeight = Constants.textZoneHeight + Constants.sectionSpacing
        let edge = template.photoPadding + template.photoFramePadding
        let height = size.height - textHeight - 2 * template.photoPadding
            - template.photoFramePadding - template.photoFrameBottomPadding
        return CGRect(x: edge, y: edge + (state.placement == .top ? textHeight : 0),
                      width: size.width - 2 * edge, height: height)
    }

    var body: some View {
        let size = Self.canvasSize(aspectRatio: state.aspectRatio)
        ZStack {
            state.template.backgroundColor
            textureOverlay(size: size)
            VStack(spacing: Constants.sectionSpacing) {
                if state.placement == .top {
                    if hasText { textZone }
                    photoCard
                } else {
                    photoCard
                    if hasText { textZone }
                }
            }
            .padding(state.template.photoPadding)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
    }

    private var hasText: Bool {
        !state.title.isEmpty || !state.caption.isEmpty
            || !state.dateText.isEmpty || !(state.musicLine ?? "").isEmpty
    }

    // MARK: - Фотография

    private var photoCard: some View {
        let template = state.template
        return ZStack {
            template.photoFrameColor
            photoContent
                .padding(EdgeInsets(
                    top: template.photoFramePadding,
                    leading: template.photoFramePadding,
                    bottom: template.photoFrameBottomPadding,
                    trailing: template.photoFramePadding
                ))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: template.photoCornerRadius))
        .rotationEffect(.degrees(template.photoRotationDegrees))
        .modifier(CardShadow(enabled: template.photoShadow))
    }

    @ViewBuilder
    private var photoContent: some View {
        if let photo = state.photo {
            Image(uiImage: photo)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: state.template.photoCornerRadius))
        } else {
            RoundedRectangle(cornerRadius: state.template.photoCornerRadius)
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
        VStack(spacing: Constants.textZoneSpacing) {
            if !state.title.isEmpty {
                Text(state.title)
                    .font(state.template.defaultFont.font(size: Constants.titleSize, weight: state.template.titleWeight))
                    .lineLimit(Constants.titleLineLimit)
                    .minimumScaleFactor(0.7)
            }
            if !state.caption.isEmpty {
                Text(state.caption)
                    .font(state.fontChoice.font(size: Constants.captionSize, weight: .regular))
                    .lineLimit(Constants.captionLineLimit)
                    .minimumScaleFactor(0.8)
            }
            if !state.dateText.isEmpty {
                Text(state.dateText)
                    .font(state.fontChoice.font(size: Constants.smallTextSize, weight: .regular))
            }
            if let musicLine = state.musicLine, !musicLine.isEmpty {
                Text(musicLine)
                    .font(state.fontChoice.font(size: Constants.smallTextSize, weight: .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(state.textColor)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .frame(height: Constants.textZoneHeight)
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

/// Тень карточки фотографии: у шаблонных данных это булев флаг,
/// а тень в SwiftUI — модификатор, поэтому вынесена отдельно.
private struct CardShadow: ViewModifier {
    let enabled: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.shadow(color: .black.opacity(0.25), radius: 18, x: 0, y: 8)
        } else {
            content
        }
    }
}