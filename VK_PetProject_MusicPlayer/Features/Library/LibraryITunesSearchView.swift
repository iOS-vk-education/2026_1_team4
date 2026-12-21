import SwiftUI

struct LibraryITunesSearchView: View {
    @State var model: LibraryITunesSearchViewModel
    let onAdded: () async -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var term = ""
    @State private var retry = 0
    @State private var addition: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            VStack {
                Text("Музыка из iTunes · Превью до 30 секунд")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                content
            }
            .navigationTitle("Поиск в iTunes")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $term, prompt: "Трек или исполнитель")
            .task(id: SearchRequest(term: term, retry: retry)) { await model.load(term) }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") {
                        addition?.cancel()
                        dismiss()
                    }
                }
            }
            .alert("Ошибка импорта", isPresented: Binding(
                get: { model.importError != nil },
                set: { if !$0 { model.importError = nil } }
            )) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(model.importError ?? "")
            }
        }
        .onDisappear { addition?.cancel() }
    }

    private struct SearchRequest: Equatable {
        let term: String
        let retry: Int
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .idle:
            ContentUnavailableView("Введите название или исполнителя", systemImage: "magnifyingglass")
        case .loading:
            ProgressView("Поиск…").frame(maxHeight: .infinity)
        case .empty:
            ContentUnavailableView.search(text: term)
        case .error(let message):
            ContentUnavailableView {
                Label("Ошибка поиска", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Повторить") { retry += 1 }
            }
        case .results(let songs):
            List(songs) { song in
                HStack {
                    TrackRowDetails(track: song.previewTrack)
                    if model.addingID == song.id {
                        ProgressView()
                    } else if song.previewURL != nil {
                        Button("Добавить") { add(song) }
                            .buttonStyle(.borderless)
                            .disabled(addition != nil)
                    } else {
                        Text("Нет превью").font(.caption)
                    }
                }
            }
            .listStyle(.plain)
        }
    }

    private func add(_ song: RemoteTrack) {
        guard addition == nil else { return }
        addition = Task {
            defer { addition = nil }
            if await model.add(song) {
                await onAdded()
                if !Task.isCancelled { dismiss() }
            }
        }
    }
}
