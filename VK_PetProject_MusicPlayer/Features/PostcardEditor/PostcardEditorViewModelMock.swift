//
//  PostcardEditorViewModelMock.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI
import Combine

/// Мок редактора открыток для превью: всё состояние хранится локально,
/// экспорт сразу возвращает заданные данные без диска и рендера.
@MainActor
final class PostcardEditorViewModelMock: PostcardEditorViewModelProtocol {
    var memory: Memory?
    var errorMessage: String?

    var template: PostcardTemplate = .polaroid
    var aspectRatio: PostcardAspectRatio = .square
    var photoItem: MemoryMediaItem?
    var fontChoice: PostcardFontChoice = .rounded
    var textColor: Color = Color(white: 0.15)
    var placement: PostcardTextPlacement = .bottom

    var title: String = "Летний день"
    var caption: String = "Прогулка у реки"
    var eventDate: Date? = .now

    var isExporting = false
    var exportedFileRelativePath: String?
    var musicLine: String? = "Композиция — Исполнитель"

    private(set) var exportCallCount = 0
    /// Данные, которые вернёт `exportPostcard` (по умолчанию — плейсхолдер).
    var exportData = Data("postcard".utf8)
    var exportError: PostcardExportError?

    var isGeneratingVideo = false
    var generatedVideoRelativePath: String?
    var generatedVideoFileURL: URL?

    private(set) var generateVideoCallCount = 0
    var videoError: String?

    var canvasSize: CGSize {
        PostcardCanvas.canvasSize(aspectRatio: aspectRatio)
    }

    var renderState: PostcardRenderState {
        PostcardRenderState(
            template: template,
            aspectRatio: aspectRatio,
            photo: nil,
            title: title,
            caption: caption,
            dateText: "12 декабря 2026",
            musicLine: musicLine,
            fontChoice: fontChoice,
            textColor: textColor,
            placement: placement
        )
    }

    func makePreset(name: String) async throws -> PostcardPreset {
        PostcardPreset(name: name, templateID: template.id, aspectRatio: aspectRatio,
                       fontChoice: fontChoice, textPlacement: placement, texture: template.texture)
    }

    func applyPreset(_ preset: PostcardPreset) async throws -> String? {
        selectTemplate(PostcardTemplates.template(id: preset.templateID))
        template.texture = preset.texture
        aspectRatio = preset.aspectRatio
        fontChoice = preset.fontChoice
        placement = preset.textPlacement
        return nil
    }

    func load() async {}

    func titleChanged(_ text: String) {
        title = text
    }

    func captionChanged(_ text: String) {
        caption = text
    }

    func eventDateChanged(_ date: Date?) {
        eventDate = date
    }

    func selectTemplate(_ template: PostcardTemplate) {
        self.template = template
        fontChoice = template.defaultFont
        textColor = template.defaultTextColor
        placement = template.defaultPlacement
    }

    func selectAspectRatio(_ ratio: PostcardAspectRatio) {
        aspectRatio = ratio
    }

    func selectPhoto(_ item: MemoryMediaItem?) async {
        photoItem = item
    }

    func photoFileURL(_ item: MemoryMediaItem) -> URL {
        URL(fileURLWithPath: "/mock-media/\(item.relativePath)")
    }

    func selectFont(_ choice: PostcardFontChoice) {
        fontChoice = choice
    }

    func selectTextColor(_ color: Color) {
        textColor = color
    }

    func selectPlacement(_ placement: PostcardTextPlacement) {
        self.placement = placement
    }

    func exportPostcard() async {
        exportCallCount += 1
        if let exportError {
            errorMessage = exportError.errorDescription
            return
        }
        exportedFileRelativePath = "Export/mock/postcard.png"
    }

    func generateVideo() async {
        generateVideoCallCount += 1
        if let videoError {
            errorMessage = videoError
            return
        }
        generatedVideoRelativePath = "Export/mock/postcard.mp4"
        generatedVideoFileURL = URL(fileURLWithPath: "/mock-media/postcard.mp4")
    }

    func dismissError() {
        errorMessage = nil
    }
}