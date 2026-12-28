import SwiftUI

struct LayoutEditorButton: View {
    @ObservedObject var editor: PostcardEditorViewModel
    @State private var presented = false

    var body: some View {
        Button("Настроить оформление", systemImage: "slider.horizontal.3") { presented = true }
            .sheet(isPresented: $presented) {
                LayoutEditor(editor: editor)
                    .presentationDetents([.large])
                    .interactiveDismissDisabled()
            }
    }
}

struct LayoutDraft {
    var layouts: [UUID: PostcardLayout]
    var fallback: PostcardLayout

    subscript(id: UUID?) -> PostcardLayout {
        get { id.flatMap { layouts[$0] } ?? fallback }
        set {
            if let id { layouts[id] = newValue } else { fallback = newValue }
        }
    }

    mutating func applyStyle(from id: UUID, to ids: [UUID]) {
        var style = self[id]
        style.photo = .init()
        for key in ids {
            var copy = style
            copy.photo = self[key].photo
            self[key] = copy
        }
        fallback = style
    }
}

private struct LayoutEditor: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var editor: PostcardEditorViewModel
    let photos: [MemoryMediaItem]
    @State private var draft: LayoutDraft
    @State private var index: Int
    @State private var image: UIImage?
    @State private var editingCard = false
    @State private var saving = false
    @State private var confirmAll = false
    @GestureState private var live: PhotoTransform?

    init(editor: PostcardEditorViewModel) {
        self.editor = editor
        let items = editor.memory?.photos ?? []
        photos = items
        _index = State(initialValue: items.firstIndex { $0.id == editor.photoItem?.id } ?? 0)
        _image = State(initialValue: editor.renderState.photo)
        _draft = State(initialValue: LayoutDraft(layouts: editor.photoLayouts, fallback: editor.fallbackLayout))
    }

    private var id: UUID? { photos.isEmpty ? nil : photos[index].id }
    private var layout: PostcardLayout {
        get { draft[id] }
        nonmutating set { draft[id] = newValue }
    }
    private var layer: WritableKeyPath<PostcardLayout, PhotoTransform> { editingCard ? \.card : \.photo }
    private var state: PostcardRenderState {
        var value = editor.renderState
        value.photo = image
        value.layout = layout
        if let live { value.layout[keyPath: layer] = live }
        return value
    }

    var body: some View {
        NavigationStack {
            GeometryReader { proxy in
                VStack(spacing: 12) {
                    stage.frame(height: proxy.size.height * 0.44)
                    HStack {
                        if photos.count > 1 {
                            Button("Предыдущее фото", systemImage: "chevron.left") { move(-1) }
                                .disabled(index == 0)
                            Text("Фото \(index + 1) из \(photos.count)").font(.subheadline.monospacedDigit())
                            Button("Следующее фото", systemImage: "chevron.right") { move(1) }
                                .disabled(index == photos.count - 1)
                            Spacer()
                        }
                        Button { reset() } label: { Label("Сбросить", systemImage: "arrow.counterclockwise").labelStyle(.titleAndIcon) }
                    }.labelStyle(.iconOnly).buttonStyle(.borderless)
                    Picker("Что менять", selection: $editingCard) {
                        Text("Фото").tag(false)
                        Text("Карточка").tag(true)
                    }.pickerStyle(.segmented)
                    ScrollView {
                        VStack(spacing: 16) {
                            Text(editingCard ? "Двигайте, масштабируйте и вращайте карточку вместе с рамкой. Двойное касание — сброс." : "Двигайте фото внутри рамки. Два пальца — масштаб и поворот. Двойное касание — сброс.")
                                .font(.footnote).foregroundStyle(.secondary)
                            adjustment("Масштаб", \.scale, editingCard ? 0.35...2 : 1...6, 100, "%")
                            adjustment("Поворот", \.rotation, -180...180, 1, "°")
                            Divider()
                            LayoutStyleControls(layout: Binding(get: { layout }, set: { layout = $0 }), template: editor.template)
                            if photos.count > 1 {
                                Button("Применить стиль ко всем фото") { confirmAll = true }
                                    .confirmationDialog("Заменить оформление всех фото? Индивидуальное кадрирование сохранится.", isPresented: $confirmAll, titleVisibility: .visible) {
                                        Button("Применить") {
                                            if let id { draft.applyStyle(from: id, to: photos.map(\.id)) }
                                        }
                                    }
                            }
                            Button("Вернуть настройки шаблона", role: .destructive) { layout = .init() }
                        }.padding(.bottom)
                    }
                }.padding(.horizontal)
            }
            .navigationTitle("Оформление").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Готово") {
                        saving = true
                        Task {
                            await editor.commitLayouts(draft.layouts, fallback: draft.fallback)
                            dismiss()
                        }
                    }
                }
            }
        }.disabled(saving)
    }

    private func move(_ step: Int) {
        index += step
        image = editor.loadPhotoImage(for: photos[index])
    }

    private func reset() { layout[keyPath: layer] = .init() }

    private func adjustment(_ title: String, _ key: WritableKeyPath<PhotoTransform, Double>, _ range: ClosedRange<Double>, _ factor: Double, _ suffix: String) -> some View {
        let value = Binding<Double>(get: { layout[keyPath: layer][keyPath: key] }, set: { newValue in
            var change = layout[keyPath: layer]
            change[keyPath: key] = newValue
            layout[keyPath: layer] = constrained(change)
        })
        let displayValue = ((live?[keyPath: key] ?? value.wrappedValue) * factor).rounded()
        return HStack {
            Text(title).font(.subheadline)
            Slider(value: value, in: range) { Text(title) }
            Text("\(displayValue, format: .number)\(suffix)")
                .monospacedDigit().font(.caption).frame(width: 50, alignment: .trailing)
        }
    }

    private var stage: some View {
        GeometryReader { proxy in
            let size = editor.canvasSize
            let scale = min(proxy.size.width / size.width, proxy.size.height / size.height)
            PostcardCanvas(state: state)
                .scaleEffect(scale)
                .frame(width: size.width * scale, height: size.height * scale)
                .contentShape(Rectangle())
                .gesture(transformGesture(scale))
                .onTapGesture(count: 2) { reset() }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func constrained(_ value: PhotoTransform) -> PhotoTransform {
        var result = value.validated(relativeTo: layout[keyPath: layer], editingCard: editingCard)
        if !editingCard { return PostcardCanvas.constrainedPhoto(result, for: state) }
        result.x = min(0.45, max(-0.45, result.x))
        result.y = min(0.35, max(-0.35, result.y))
        return result
    }

    private func transformGesture(_ scale: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 3)
            .simultaneously(with: MagnifyGesture().simultaneously(with: RotateGesture()))
            .map { event in
                var result = layout[keyPath: layer]
                let drag = event.first?.translation ?? .zero
                let angle = editingCard ? 0 : (editor.template.photoRotationDegrees + layout.card.rotation) * .pi / 180
                let zoom = scale * (editingCard ? 1 : layout.card.scale)
                guard zoom.isFinite, zoom > 0 else { return result }
                result.x += (drag.width * cos(angle) + drag.height * sin(angle)) / (zoom * editor.canvasSize.width)
                result.y += (drag.height * cos(angle) - drag.width * sin(angle)) / (zoom * editor.canvasSize.height)
                result.scale *= Double(event.second?.first?.magnification ?? 1)
                result.rotation += event.second?.second?.rotation.degrees ?? 0
                return constrained(result)
            }
            .updating($live) { value, live, _ in live = value }
            .onEnded { layout[keyPath: layer] = $0 }
    }
}
