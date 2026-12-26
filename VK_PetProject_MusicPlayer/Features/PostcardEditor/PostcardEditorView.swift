//
//  PostcardEditorView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI
private enum Constants {
    static let previewMaxHeight: CGFloat = 280
    static let cornerRadius: CGFloat = 12
    static let swatchSize: CGFloat = 30
    static let swatchGridColumns = 7
    static let swatchSpacing: CGFloat = 8
}

/// Экран редактора фотооткрытки: предпросмотр, выбор фото, шаблона,
/// формата, текста, типографики и экспорт PNG.
struct PostcardEditorView<ViewModel: PostcardEditorViewModelProtocol>: View {
    @ObservedObject var viewModel: ViewModel
    @Bindable var presets: PresetListModel
    var styleOnly = false

    var body: some View {
        Group {
            if !styleOnly {
                Section("Предпросмотр") {
                    PostcardCanvasPreview(viewModel: viewModel)
                }
                EditorPresetsSection(editor: viewModel, model: presets)
            }

            Section("Шаблоны") {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(PostcardTemplates.all) { template in
                            templateChip(template)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
                if let editor = viewModel as? PostcardEditorViewModel {
                    if !presets.items.isEmpty {
                        Menu("Мои шаблоны", systemImage: "square.stack") {
                            ForEach(presets.items) { preset in
                                Button(preset.name) { editor.loadStyle(preset) }
                            }
                        }
                        .font(.subheadline)
                    }
                    LayoutEditorButton(editor: editor)
                }
            }

            Section("Формат") {
                Picker("Формат", selection: aspectRatioBinding) {
                    ForEach(PostcardAspectRatio.allCases, id: \.self) { ratio in
                        Text(ratio.displayName).tag(ratio)
                    }
                }
                .pickerStyle(.segmented)
            }

            if !styleOnly {
                Section("Подпись") {
                    Toggle("Дата события", isOn: showDateBinding)
                    if viewModel.eventDate != nil {
                        DatePicker("Дата", selection: eventDateBinding, displayedComponents: [.date])
                            .datePickerStyle(.compact)
                    }
                    TextField("Название воспоминания", text: titleBinding)
                    TextField("Описание", text: captionBinding, axis: .vertical)
                        .lineLimit(3...6)
                }
            }

            Section("Оформление текста") {
                Picker(
                    "Шрифт",
                    selection: fontChoiceBinding
                ) {
                    ForEach(PostcardFontChoice.allCases, id: \.self) { choice in
                        Text(choice.displayName).tag(choice)
                    }
                }
                .pickerStyle(.menu)

                VStack(alignment: .leading, spacing: 8) {
                    Text("Цвет текста")
                        .font(.subheadline)

                    LazyVGrid(
                        columns: Array(
                            repeating: GridItem(.fixed(Constants.swatchSize), spacing: Constants.swatchSpacing),
                            count: Constants.swatchGridColumns
                        ),
                        spacing: Constants.swatchSpacing
                    ) {
                        ForEach(PostcardInk.allCases, id: \.rawValue) { swatch in
                            ColorSwatch(
                                color: swatch.color,
                                isSelected: viewModel.textColor == swatch.color,
                                action: { viewModel.selectTextColor(swatch.color) }
                            )
                        }
                    }
                }
                .padding(.vertical, 4)

                Picker(
                    "Расположение текста",
                    selection: placementBinding
                ) {
                    ForEach(PostcardTextPlacement.allCases, id: \.self) { placement in
                        Text(placement.displayName).tag(placement)
                    }
                }
                .pickerStyle(.segmented)
            }

        }
    }

    private var aspectRatioBinding: Binding<PostcardAspectRatio> {
        Binding(
            get: { viewModel.aspectRatio },
            set: { viewModel.selectAspectRatio($0) }
        )
    }

    private var showDateBinding: Binding<Bool> {
        Binding(
            get: { viewModel.eventDate != nil },
            set: { show in
                if show {
                    viewModel.eventDateChanged(viewModel.memory?.eventDate ?? Date())
                } else {
                    viewModel.eventDateChanged(nil)
                }
            }
        )
    }

    private var eventDateBinding: Binding<Date> {
        Binding(
            get: { viewModel.eventDate ?? Date() },
            set: { viewModel.eventDateChanged($0) }
        )
    }

    private var titleBinding: Binding<String> {
        Binding(
            get: { viewModel.title },
            set: { viewModel.titleChanged($0) }
        )
    }

    private var captionBinding: Binding<String> {
        Binding(
            get: { viewModel.caption },
            set: { viewModel.captionChanged($0) }
        )
    }

    private var fontChoiceBinding: Binding<PostcardFontChoice> {
        Binding(
            get: { viewModel.fontChoice },
            set: { viewModel.selectFont($0) }
        )
    }

    private var placementBinding: Binding<PostcardTextPlacement> {
        Binding(
            get: { viewModel.placement },
            set: { viewModel.selectPlacement($0) }
        )
    }

    // MARK: - Элементы

    private func templateChip(_ template: PostcardTemplate) -> some View {
        let isSelected = viewModel.template.id == template.id
        var preview = viewModel.renderState
        if !isSelected {
            preview.template = template
            preview.layout = .init()
        }
        let size = viewModel.canvasSize
        let scale = 86 / size.width

        return Button {
            if !isSelected { viewModel.selectTemplate(template) }
        } label: {
            VStack(spacing: 6) {
                PostcardCanvas(state: preview)
                    .scaleEffect(scale)
                    .frame(width: 86, height: size.height * scale)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                    .overlay(
                        RoundedRectangle(cornerRadius: 6)
                            .stroke(
                                isSelected ? Color.accentColor : Color.secondary.opacity(0.3),
                                lineWidth: isSelected ? 2 : 1
                            )
                    )

                Text(template.displayName)
                    .font(.caption)
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
        }
        .buttonStyle(.plain)
    }

    private struct ColorSwatch: View {
        let color: Color
        let isSelected: Bool
        let action: () -> Void

        var body: some View {
            Button(action: action) {
                Circle()
                    .fill(color)
                    .frame(width: Constants.swatchSize, height: Constants.swatchSize)
                    .overlay(
                        Circle()
                            .stroke(
                                isSelected ? Color.accentColor : Color.secondary.opacity(0.3),
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    )
                    .overlay(
                        isSelected
                            ? Image(systemName: "checkmark")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(color == .yellow || color == .white ? .black : .white)
                            : nil
                    )
            }
            .buttonStyle(.plain)
        }
    }

    struct PostcardCanvasPreview: View {
        @ObservedObject var viewModel: ViewModel
        var height: CGFloat = Constants.previewMaxHeight

        var body: some View {
            GeometryReader { proxy in
                let canvasSize = viewModel.canvasSize
                let scale = min(
                    proxy.size.width / canvasSize.width,
                    height / canvasSize.height
                )

                PostcardCanvas(state: viewModel.renderState)
                    .scaleEffect(scale)
                    .frame(
                        width: canvasSize.width * scale,
                        height: canvasSize.height * scale
                    )
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity)
            .frame(height: height)
        }
    }
}
