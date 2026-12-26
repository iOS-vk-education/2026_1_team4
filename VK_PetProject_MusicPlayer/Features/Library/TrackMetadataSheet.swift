import SwiftUI

extension Track {
    var canEditMetadata: Bool { remoteTrackID == nil || metadata != nil }

    var needsMetadata: Bool {
        guard remoteTrackID == nil else { return false }
        if case .placeholder = artwork { return true }
        return searchArtist.isEmpty || title.isEmpty
    }

    private var searchArtist: String {
        let value = artist.trimmingCharacters(in: .whitespacesAndNewlines)
        return ["неизвестный исполнитель", "unknown artist"].contains(value.lowercased()) ? "" : value
    }

    var metadataQuery: String {
        var name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        for pattern in [#"(?i)\.(mp3|m4a|flac|wav)$"#, #"^\d{1,2}[.\-]\s+"#,
                        #"(?i)\b\d{2,3}\s*kbps\b|\bofficial (music )?(video|audio)\b"#,
                        #"[\[\]()]|\s+[-–—]\s+"#] {
            name = name.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        name = name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if name.range(of: #"(?i)^(audio|track|recording)[_ -]*\d+$"#, options: .regularExpression) != nil {
            name = ""
        }
        let performer = searchArtist
        if performer.isEmpty || name.localizedCaseInsensitiveContains(performer) { return name }
        return name.isEmpty ? performer : "\(performer) \(name)"
    }
}

@MainActor @Observable
final class MetadataSearchModel {
    enum State: Equatable {
        case idle, loading, empty, failed(String), results([RemoteTrack])
    }

    private let search: ITunesSongSearch
    private(set) var state: State = .idle
    var selected: RemoteTrack?
    var query: String {
        didSet {
            if query != oldValue { selected = nil; state = .idle }
        }
    }

    init(track: Track, network: any NetworkServiceProtocol, delay: Duration = .milliseconds(350)) {
        query = track.metadataQuery
        search = ITunesSongSearch(network: network, delay: delay)
    }

    func load() async {
        let term = query
        guard !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { state = .idle; return }
        state = .loading
        do {
            let songs = try await search.results(for: term)
            guard !Task.isCancelled, query == term else { return }
            state = songs.isEmpty ? .empty : .results(songs)
        } catch {
            guard !Task.isCancelled, query == term else { return }
            state = .failed(error.localizedDescription)
        }
    }
}

struct TrackMetadataSheet: View {
    let track: Track
    let apply: (RemoteTrack) async throws -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var model: MetadataSearchModel
    @State private var saving = false
    @State private var error: String?

    init(track: Track, network: any NetworkServiceProtocol, apply: @escaping (RemoteTrack) async throws -> Void) {
        self.track = track
        self.apply = apply
        _model = State(initialValue: MetadataSearchModel(track: track, network: network))
    }

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            List {
                Section("Ваш трек") { TrackRowDetails(track: track) }
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Исполнитель или название", text: $model.query)
                        .autocorrectionDisabled()
                    if !model.query.isEmpty {
                        Button("Очистить", systemImage: "xmark.circle.fill") { model.query = "" }
                            .labelStyle(.iconOnly).buttonStyle(.borderless)
                    }
                }
                Section("Результаты iTunes") { results }
            }
            .scrollDismissesKeyboard(.immediately)
            .task(id: model.query) { await model.load() }
            .navigationTitle("Найти данные")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Отмена") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                VStack {
                    Text("Изменятся только данные в библиотеке. Аудиофайл останется без изменений.")
                        .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    Button(action: save) {
                        Group {
                            if saving { ProgressView() } else { Text("Применить данные") }
                        }.frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(model.selected == nil)
                }
                .padding().background(.bar)
            }
        }
        .disabled(saving)
        .interactiveDismissDisabled(saving)
        .alert("Не удалось применить данные", isPresented: Binding(
            get: { error != nil }, set: { if !$0 { error = nil } }
        )) { Button("OK") {} } message: { Text(error ?? "") }
    }

    @ViewBuilder private var results: some View {
        switch model.state {
        case .idle: Text("Введите исполнителя или название трека.")
        case .loading: ProgressView().frame(maxWidth: .infinity)
        case .empty: Text("Ничего не найдено. Измените запрос.")
        case .failed(let message):
            Text(message)
            Button("Повторить") { Task { await model.load() } }
        case .results(let songs):
            ForEach(songs) { song in
                let selected = model.selected == song
                Button { model.selected = song } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            TrackRowDetails(track: Track(title: song.title, artist: song.artistName,
                                duration: song.duration, artworkColor: AppColors.artworkPlaceholder,
                                artworkURL: song.artworkURL))
                            Text([song.albumTitle, song.releaseDate?.formatted(.dateTime.year())]
                                .compactMap { $0 }.joined(separator: " · "))
                                .font(.caption).foregroundStyle(.secondary).padding(.leading, 60)
                        }
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? AppColors.accent : Color.secondary)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func save() {
        guard let song = model.selected, !saving else { return }
        saving = true
        Task {
            defer { saving = false }
            do { try await apply(song); dismiss() }
            catch { self.error = error.localizedDescription }
        }
    }
}
