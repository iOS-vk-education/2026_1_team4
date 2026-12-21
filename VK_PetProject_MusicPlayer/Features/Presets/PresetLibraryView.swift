import SwiftUI

struct PresetLibraryView: View {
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
                PresetRow(preset: item)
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
        .overlay {
            if model.items.isEmpty && model.message == nil {
                if model.busy {
                    ProgressView()
                } else {
                    ContentUnavailableView {
                        Label("Пока нет пресетов", systemImage: "paintpalette")
                    } description: {
                        Text("Сохраните оформление в редакторе открытки.")
                    }
                }
            }
        }
        .task { await model.refresh() }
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
        }
    }
}
