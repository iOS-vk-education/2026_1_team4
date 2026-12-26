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
        case .results:
            resultsContent
        }
    }

    private var resultsContent: some View {
        let songs = model.newSongs
        return VStack(spacing: 0) {
            newTracksHeader(count: songs.count)

            if songs.isEmpty {
                ContentUnavailableView {
                    Label("Все найденные треки уже в библиотеке", systemImage: "checkmark.circle")
                } description: {
                    Text("Скачанные треки можно найти в разделе «Библиотека».")
                }
                .frame(maxHeight: .infinity)
            } else {
                List(songs) { song in
                    HStack {
                        TrackRowDetails(track: song.previewTrack)
                        rowAccessory(for: song)
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func newTracksHeader(count: Int) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Новые треки")
                .font(AppFonts.bodyEmphasized)
                .foregroundStyle(AppColors.textPrimary)
            Spacer(minLength: 8)
            Text("Найдено новых: \(count)")
                .font(AppFonts.caption)
                .foregroundStyle(AppColors.textSecondary)
        }
        .padding(.horizontal)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private func rowAccessory(for song: RemoteTrack) -> some View {
        switch model.rowState(for: song) {
        case .adding:
            ProgressView()
        case .inLibrary:
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill")
                Text("В библиотеке")
                    .lineLimit(1)
            }
            .font(AppFonts.caption.weight(.semibold))
            .foregroundStyle(AppColors.accent)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(AppColors.accent.opacity(0.14), in: Capsule())
            .fixedSize(horizontal: true, vertical: true)
            .accessibilityLabel(Text("Уже в библиотеке"))
        case .available:
            Button("Добавить") { add(song) }
                .buttonStyle(.borderless)
                .disabled(addition != nil)
        case .noPreview:
            Text("Нет превью")
                .font(.caption)
                .foregroundStyle(AppColors.textSecondary)
        }
    }

    private func add(_ song: RemoteTrack) {
        guard addition == nil else { return }
        addition = Task {
            defer { addition = nil }
            if await model.add(song) {
                await onAdded()
            }
        }
    }
}
