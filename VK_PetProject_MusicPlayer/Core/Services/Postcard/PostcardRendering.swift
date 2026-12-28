//
//  PostcardRendering.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI

/// Полное состояние открытки для рендера: одно и то же значение уходит
/// и в предпросмотр, и в ImageRenderer, поэтому экспорт совпадает
/// с тем, что пользователь видит.
struct PostcardRenderState {
    var template: PostcardTemplate
    let aspectRatio: PostcardAspectRatio
    /// Фотография открытки; nil — плейсхолдер.
    var photo: UIImage?
    let title: String
    let caption: String
    let dateText: String
    /// Композиция и исполнитель текстом; nil — строка музыки не рисуется.
    let musicLine: String?
    let fontChoice: PostcardFontChoice
    let textColor: Color
    let placement: PostcardTextPlacement
    var layout: PostcardLayout = .init()

    func preview(for base: PostcardTemplate, style: PostcardPreset? = nil) -> Self {
        var template = base
        if let style { template.texture = style.texture }
        return Self(template: template, aspectRatio: style?.aspectRatio ?? aspectRatio,
                    photo: photo, title: title, caption: caption, dateText: dateText, musicLine: musicLine,
                    fontChoice: style?.fontChoice ?? base.defaultFont,
                    textColor: style?.ink?.color ?? base.defaultTextColor,
                    placement: style?.textPlacement ?? base.defaultPlacement, layout: style?.layout ?? .init())
    }

    func style(named name: String) -> PostcardPreset {
        PostcardPreset(name: name, templateID: template.id, aspectRatio: aspectRatio,
                       fontChoice: fontChoice, textPlacement: placement, texture: template.texture,
                       ink: PostcardInk.allCases.first { $0.color == textColor },
                       layout: layout == .init() ? nil : layout)
    }
}

/// Ошибки генерации и записи открытки.
enum PostcardExportError: LocalizedError {
    case renderingFailed
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .renderingFailed:
            return "Не удалось отрисовать открытку."
        case .writeFailed(let message):
            return "Не удалось сохранить файл: \(message)"
        }
    }
}

/// Рендер открытки в PNG-данные. Отдельный протокол, чтобы редактор
/// не зависел от ImageRenderer напрямую и его можно было подменить в тестах.
@MainActor
protocol PostcardRendering {
    func render(state: PostcardRenderState) throws -> Data
}

/// Реализация поверх ImageRenderer: тот же `PostcardCanvas`,
/// что и в предпросмотре, — без дополнительного масштабирования.
struct ImageRendererPostcardRendering: PostcardRendering {
    func render(state: PostcardRenderState) throws -> Data {
        let size = PostcardCanvas.canvasSize(aspectRatio: state.aspectRatio)
        let renderer = ImageRenderer(
            content: PostcardCanvas(state: state)
                .frame(width: size.width, height: size.height)
        )
        renderer.scale = 1
        renderer.isOpaque = true
        guard let image = renderer.uiImage else {
            throw PostcardExportError.renderingFailed
        }
        guard let data = image.pngData() else {
            throw PostcardExportError.renderingFailed
        }
        return data
    }
}

/// Мок для тестов: записывает вызовы, умеет отдавать данные или ошибку.
@MainActor
final class PostcardRenderingMock: PostcardRendering {
    var data: Data = Data("fake png".utf8)
    var error: PostcardExportError?

    private(set) var renderCallCount = 0
    private(set) var lastState: PostcardRenderState?
    /// Все состояния, переданные в рендер, в порядке вызовов.
    private(set) var states: [PostcardRenderState] = []
    /// Наблюдатель за состоянием на момент каждого рендера (например, для проверки выбора фото).
    var onRender: ((PostcardRenderState) -> Void)?

    func render(state: PostcardRenderState) throws -> Data {
        renderCallCount += 1
        lastState = state
        states.append(state)
        onRender?(state)
        if let error {
            throw error
        }
        return data
    }
}
