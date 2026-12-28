//
//  PostcardTemplate.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI

/// Соотношение сторон открытки: влияет на размер экспортируемого изображения.
nonisolated enum PostcardAspectRatio: String, Codable, CaseIterable, Hashable, Sendable {
    case square
    case portrait
    case landscape

    /// Ширина / высота.
    var ratio: CGFloat {
        switch self {
        case .square: return 1
        case .portrait: return 4.0 / 5.0
        case .landscape: return 3.0 / 2.0
        }
    }

    var displayName: String {
        switch self {
        case .square: return "1:1"
        case .portrait: return "4:5"
        case .landscape: return "3:2"
        }
    }
}

/// Шрифт текстовой информации на открытке.
nonisolated enum PostcardFontChoice: String, Codable, CaseIterable, Hashable, Sendable {
    case system
    case rounded
    case serif
    case monospaced

    var design: Font.Design {
        switch self {
        case .system: return .default
        case .rounded: return .rounded
        case .serif: return .serif
        case .monospaced: return .monospaced
        }
    }

    var displayName: String {
        switch self {
        case .system: return "Системный"
        case .rounded: return "Округлый"
        case .serif: return "С засечками"
        case .monospaced: return "Моноширинный"
        }
    }

    func font(size: CGFloat, weight: Font.Weight) -> Font {
        .system(size: size, weight: weight, design: design)
    }
}

/// Расположение текстовой зоны относительно фотографии.
nonisolated enum PostcardTextPlacement: String, Codable, CaseIterable, Hashable, Sendable {
    case bottom
    case top

    var displayName: String {
        switch self {
        case .bottom: return "Внизу"
        case .top: return "Сверху"
        }
    }
}

/// Фоновая текстура шаблона.
nonisolated enum PostcardTexture: String, Codable, Hashable, Sendable {
    case none
    case paper
    case vignette
    case stripes
}

/// Описание шаблона открытки — данные, отделённые от логики редактора:
/// новый стиль добавляется одной записью в `PostcardTemplates`,
/// экран и рендер остаются нетронутыми.
struct PostcardTemplate: Identifiable, Hashable {
    let id: String
    let displayName: String
    let backgroundColor: Color
    var texture: PostcardTexture
    /// Отступ карточки фотографии от краёв холста.
    let photoPadding: CGFloat
    /// Радиус скругления фотографии.
    let photoCornerRadius: CGFloat
    /// Цвет и толщина рамки-карточки вокруг фотографии.
    let photoFrameColor: Color
    let photoFramePadding: CGFloat
    /// Нижний отступ рамки: у Polaroid — место подписи на самой карточке.
    let photoFrameBottomPadding: CGFloat
    let photoShadow: Bool
    let photoRotationDegrees: Double
    let titleWeight: Font.Weight
    let defaultPlacement: PostcardTextPlacement
    let defaultFont: PostcardFontChoice
    let defaultTextColor: Color
}

/// Набор шаблонов. Композиции заметно различаются: у Polaroid — фотография
/// в белой карточке с широким нижним полем и лёгким поворотом; у Minimal —
/// чистая типографика без рамок и теней; у Retro — краповая бумага,
/// виньетка, тяжёлая serif-типографика и текст сверху.
enum PostcardTemplates {
    static let polaroid = PostcardTemplate(
        id: "polaroid",
        displayName: "Polaroid",
        backgroundColor: Color(white: 0.98),
        texture: .none,
        photoPadding: 48,
        photoCornerRadius: 4,
        photoFrameColor: .white,
        photoFramePadding: 24,
        photoFrameBottomPadding: 96,
        photoShadow: true,
        photoRotationDegrees: -2,
        titleWeight: .semibold,
        defaultPlacement: .bottom,
        defaultFont: .rounded,
        defaultTextColor: Color(white: 0.15)
    )

    static let minimal = PostcardTemplate(
        id: "minimal",
        displayName: "Minimal",
        backgroundColor: Color(white: 0.96),
        texture: .none,
        photoPadding: 24,
        photoCornerRadius: 0,
        photoFrameColor: .clear,
        photoFramePadding: 0,
        photoFrameBottomPadding: 0,
        photoShadow: false,
        photoRotationDegrees: 0,
        titleWeight: .regular,
        defaultPlacement: .bottom,
        defaultFont: .system,
        defaultTextColor: .black
    )

    static let retro = PostcardTemplate(
        id: "retro",
        displayName: "Retro",
        backgroundColor: Color(red: 0.96, green: 0.91, blue: 0.82),
        texture: .vignette,
        photoPadding: 56,
        photoCornerRadius: 2,
        photoFrameColor: Color(red: 0.45, green: 0.33, blue: 0.2),
        photoFramePadding: 10,
        photoFrameBottomPadding: 10,
        photoShadow: false,
        photoRotationDegrees: 0,
        titleWeight: .bold,
        defaultPlacement: .top,
        defaultFont: .serif,
        defaultTextColor: Color(red: 0.3, green: 0.2, blue: 0.1)
    )

    static let all: [PostcardTemplate] = [polaroid, minimal, retro]

    static func template(id: String?) -> PostcardTemplate {
        all.first { $0.id == id } ?? polaroid
    }
}

/// Короткие алиасы для вызовов в редакторе и тестах.
extension PostcardTemplate {
    static var polaroid: PostcardTemplate { PostcardTemplates.polaroid }
    static var minimal: PostcardTemplate { PostcardTemplates.minimal }
    static var retro: PostcardTemplate { PostcardTemplates.retro }
}

nonisolated enum PostcardInk: String, Codable, CaseIterable, Sendable {
    case dark, light, red, orange, yellow, green, blue

    var color: Color {
        switch self {
        case .dark: Color(white: 0.15)
        case .light: Color(white: 0.95)
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .blue: .blue
        }
    }
}
