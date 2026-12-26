import SwiftUI

struct EditorPresetsSection<Editor: PostcardEditorViewModelProtocol>: View {
    @ObservedObject var editor: Editor
    @Bindable var model: PresetListModel
    @State private var naming = false
    @State private var name = ""

    var body: some View {
        Section("Мои пресеты") {
            Menu("Применить пресет") {
                ForEach(model.items) { preset in
                    Button(preset.name) {
                        Task { await model.apply(preset, editor: editor) }
                    }
                }
            }
            .disabled(model.items.isEmpty)
            Button("Сохранить как пресет") {
                name = ""
                naming = true
            }
            if let message = model.message {
                Text(message).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .disabled(editor.memory == nil)
        .alert("Новый пресет", isPresented: $naming) {
            TextField("Название", text: $name)
            Button("Сохранить") {
                let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
                Task { await model.save(name: title, editor: editor) }
            }
            .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Отмена", role: .cancel) {}
        }
    }
}
