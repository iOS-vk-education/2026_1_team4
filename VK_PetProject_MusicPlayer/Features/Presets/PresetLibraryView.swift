import SwiftUI

struct PresetLibraryView: View {
    let tracks: any TrackLibraryServiceProtocol
    @Binding var editingPreset: Bool
    @State private var draft: PostcardEditorViewModel?
    @State private var selected: PostcardPreset?
    @State private var musicID: UUID?
    @State private var songs: [Track] = []
    @State private var saveError: String?
    @State private var model = PresetListModel()
    @State private var editing: PostcardPreset?
    @State private var name = ""
    @State private var namingNew = false
    @State private var creating = false

    var body: some View {
        if let selected, let draft {
            editor(selected, draft: draft)
        } else {
            presetList
        }
    }

    private var presetList: some View {
        List {
            Button("Создать шаблон", systemImage: "plus") {
                name = ""
                namingNew = true
            }
            .font(.subheadline)
            if let message = model.message {
                Text(message)
                Button("Повторить") {
                    model.message = nil
                    Task { await model.refresh() }
                }
            }
            ForEach(model.items) { item in
                Button {
                    open(item)
                } label: {
                    PresetRow(preset: item).contentShape(Rectangle())
                }
                    .buttonStyle(.plain)
                    .accessibilityHint("Изменить оформление пресета")
                    .swipeActions(allowsFullSwipe: false) {
                        Button("Удалить", systemImage: "trash", role: .destructive) {
                            Task { await model.delete(item) }
                        }
                        Button("Переименовать", systemImage: "pencil") {
                            name = item.name
                            editing = item
                        }
                        .tint(AppColors.accent)
                    }
            }
        }
        .listStyle(.plain)
        .disabled(model.busy)
        .task { await model.refresh() }
        .alert("Новый шаблон", isPresented: $namingNew) {
            TextField("Название", text: $name)
            Button("Далее") {
                let base = PostcardTemplates.polaroid
                open(PostcardPreset(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                    templateID: base.id, aspectRatio: .square, fontChoice: base.defaultFont,
                                    textPlacement: base.defaultPlacement, texture: base.texture), creating: true)
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Отмена", role: .cancel) {}
        }
        .alert("Переименовать пресет", isPresented: Binding(
            get: { editing != nil }, set: { if !$0 { editing = nil } }
        ), presenting: editing) { item in
            TextField("Название", text: $name)
            Button("Сохранить") {
                let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                Task { await model.rename(item, to: title) }
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Отмена", role: .cancel) {}
        }
    }

    private func editor(_ item: PostcardPreset, draft: PostcardEditorViewModel) -> some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                HStack {
                    Button("Отмена") { closeEditor() }
                    Spacer()
                    Text(item.name).font(.headline).lineLimit(1)
                    Spacer()
                    Button("Сохранить") {
                        Task {
                            do {
                                try await model.update(item, editor: draft, musicID: musicID, creating: creating)
                                closeEditor()
                            } catch { saveError = error.localizedDescription }
                        }
                    }.bold()
                }.padding(.horizontal).padding(.bottom, 8)

                PostcardEditorView<PostcardEditorViewModel>.PostcardCanvasPreview(
                    viewModel: draft, height: min(240, proxy.size.height * 0.34)
                )
                Form {
                    StyleControls(editor: draft, model: model)
                    Picker("Музыка", selection: $musicID) {
                        Text("Без музыки").tag(UUID?.none)
                        if let id = item.musicTrackID, !songs.contains(where: { $0.id == id }) {
                            Text("Текущий трек").tag(Optional(id))
                        }
                        ForEach(songs) { song in
                            Text("\(song.artist) — \(song.title)").tag(Optional(song.id))
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .disabled(model.busy)
        .task { songs = (try? await tracks.fetch()) ?? [] }
        .alert("Не удалось сохранить пресет", isPresented: Binding(
            get: { saveError != nil }, set: { if !$0 { saveError = nil } }
        )) { Button("OK") {} } message: { Text(saveError ?? "") }
    }

    private func open(_ item: PostcardPreset, creating: Bool = false) {
        self.creating = creating
        draft = PostcardEditorViewModel(preset: item, tracks: tracks)
        musicID = item.musicTrackID
        selected = item
        editingPreset = true
    }

    private func closeEditor() {
        editingPreset = false
        selected = nil
        draft = nil
    }

    private struct StyleControls: View {
        @ObservedObject var editor: PostcardEditorViewModel
        let model: PresetListModel

        var body: some View {
            Picker("Пример фото", selection: $editor.samplePhoto) {
                Text("Море").tag(PostcardEditorViewModel.SamplePhoto.coast)
                Text("Горы").tag(PostcardEditorViewModel.SamplePhoto.lake)
            }
            PostcardEditorView(viewModel: editor, presets: model, styleOnly: true)
            Picker("Текстура", selection: $editor.template.texture) {
                Text("Нет").tag(PostcardTexture.none)
                Text("Бумага").tag(PostcardTexture.paper)
                Text("Виньетка").tag(PostcardTexture.vignette)
                Text("Полосы").tag(PostcardTexture.stripes)
            }
        }
    }
}

private struct PresetRow: View {
    let preset: PostcardPreset

    var body: some View {
        let template = PostcardTemplates.template(id: preset.templateID)
        HStack(spacing: 12) {
            RoundedRectangle(cornerRadius: 6)
                .fill(template.backgroundColor)
                .aspectRatio(preset.aspectRatio.ratio, contentMode: .fit)
                .overlay(alignment: preset.textPlacement == .top ? .top : .bottom) {
                    Text(verbatim: "Aa")
                        .font(preset.fontChoice.font(size: 18, weight: template.titleWeight))
                        .foregroundStyle(preset.ink?.color ?? template.defaultTextColor)
                        .padding(3)
                }
                .frame(width: 56, height: 56)
                .accessibilityHidden(true)
            VStack(alignment: .leading) {
                Text(preset.name).font(.headline)
                Text("\(template.displayName) · \(preset.aspectRatio.displayName)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            if preset.musicTrackID != nil {
                Image(systemName: "music.note").accessibilityLabel("С музыкой")
            }
            Image(systemName: "pencil").foregroundStyle(.secondary).accessibilityHidden(true)
        }
    }
}
