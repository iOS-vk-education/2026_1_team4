import SwiftUI

struct PresetDestination: Hashable {
    let item: PostcardPreset
    let creating: Bool

    init(_ preset: PostcardPreset? = nil) {
        let base = PostcardTemplates.polaroid
        item = preset ?? PostcardPreset(name: "", templateID: base.id, aspectRatio: .square,
                                        fontChoice: base.defaultFont, textPlacement: base.defaultPlacement,
                                        texture: base.texture)
        creating = preset == nil
    }
}

struct PresetLibraryView: View {
    let tracks: any TrackLibraryServiceProtocol
    @Binding var destination: PresetDestination?
    @State private var model = PresetListModel()
    @State private var editing: PostcardPreset?
    @State private var name = ""

    var body: some View {
        List {
            if let message = model.message {
                Text(message)
                Button("Повторить") {
                    model.message = nil
                    Task { await model.refresh() }
                }
            }
            ForEach(model.items) { item in
                Button {
                    destination = PresetDestination(item)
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
        .overlay {
            if model.showsEmptyState {
                VStack {
                    EmptyStateView(
                        icon: "square.stack",
                        title: "Пока нет пресетов",
                        subtitle: "Сохраните оформление и музыку, чтобы использовать их в других воспоминаниях."
                    )
                    .multilineTextAlignment(.center)
                    Button { destination = PresetDestination() } label: {
                        Label("Создать пресет", systemImage: "plus").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
                .padding()
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Создать пресет", systemImage: "plus") { destination = PresetDestination() }
            }
        }
        .disabled(model.busy)
        .task { await model.refresh() }
        .navigationDestination(item: $destination) { route in
            PresetEditor(route: route, tracks: tracks, model: model)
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
}

private struct PresetEditor: View {
    let route: PresetDestination
    let tracks: any TrackLibraryServiceProtocol
    let model: PresetListModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var draft: PostcardEditorViewModel
    @State private var name: String
    @State private var musicID: UUID?
    @State private var songs: [Track] = []
    @State private var saveError: String?

    init(route: PresetDestination, tracks: any TrackLibraryServiceProtocol, model: PresetListModel) {
        self.route = route
        self.tracks = tracks
        self.model = model
        _draft = StateObject(wrappedValue: PostcardEditorViewModel(preset: route.item, tracks: tracks))
        _name = State(initialValue: route.item.name)
        _musicID = State(initialValue: route.item.musicTrackID)
    }

    var body: some View {
        GeometryReader { proxy in
            VStack(spacing: 0) {
                PostcardEditorView<PostcardEditorViewModel>.PostcardCanvasPreview(
                    viewModel: draft, height: min(240, proxy.size.height * 0.34)
                )
                Form {
                    TextField("Название шаблона", text: $name)
                    StyleControls(editor: draft, model: model)
                    Picker("Музыка", selection: $musicID) {
                        Text("Без музыки").tag(UUID?.none)
                        if let id = route.item.musicTrackID, !songs.contains(where: { $0.id == id }) {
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
        .navigationTitle(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Новый шаблон" : name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Сохранить") {
                    Task {
                        do {
                            try await model.update(route.item, name: name, editor: draft, musicID: musicID, creating: route.creating)
                            dismiss()
                        } catch { saveError = error.localizedDescription }
                    }
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .disabled(model.busy)
        .task { songs = (try? await tracks.fetch()) ?? [] }
        .alert("Не удалось сохранить пресет", isPresented: Binding(
            get: { saveError != nil }, set: { if !$0 { saveError = nil } }
        )) { Button("OK") {} } message: { Text(saveError ?? "") }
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
