//
//  MemoryMusicPickerView.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import SwiftUI
import UniformTypeIdentifiers

private enum Constants {
    static let localSourceTitle = "Локальные"
    static let itunesSourceTitle = "iTunes"
    static let localEmptyTitle = "Библиотека пуста"
    static let localEmptySubtitle = "Импортируйте аудиофайл кнопкой выше"
    static let importTitle = "Импортировать аудио"
    static let importIcon = "square.and.arrow.down"
    static let searchPlaceholder = "Название, исполнитель или альбом"
    static let searchLoadingTitle = "Ищем композицию…"
    static let searchEmptyTitle = "Ничего не найдено"
    static let searchHintTitle = "Введите запрос для поиска"
    static let selectTitle = "Выбрать"
    static let storeTitle = "В магазине"
    static let storeIcon = "cart"
    static let doneTitle = "Готово"
    static let playIcon = "play.circle"
    static let pauseIcon = "pause.circle"
    static let artworkSize: CGFloat = 44
    static let rowSpacing: CGFloat = 12
}

/// Выбор музыкального сопровождения воспоминания: локальная библиотека
/// или каталог iTunes. Всё состояние — у MemoryDetailViewModel,
/// вью только показывает и дёргает методы протокола.
struct MemoryMusicPickerView<VM: MemoryDetailViewModelProtocol>: View {


    private enum Source: String, CaseIterable, Identifiable {
        case local
        case itunes

        var id: String { rawValue }

        var title: String {
            switch self {
            case .local: return Constants.localSourceTitle
            case .itunes: return Constants.itunesSourceTitle
            }
        }
    }

    @ObservedObject var viewModel: VM
    /// Закрытие шторки: после успешного выбора или кнопкой «Готово».
    var onDone: () -> Void

    @State private var source: Source = .local
    @State private var isDownloading = false
    @State private var searchTerm = ""
    @State private var isFileImporterPresented = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("", selection: $source) {
                    ForEach(Source.allCases) { source in
                        Text(source.title).tag(source)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)
                .padding(.vertical, 8)

                switch source {
                case .local:
                    localList
                case .itunes:
                    itunesSearch
                }

                if let errorMessage = viewModel.errorMessage {
                    Text(errorMessage)
                        .font(AppFonts.caption)
                        .foregroundStyle(AppColors.textSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                }
            }
            .background(AppColors.background.ignoresSafeArea())
            .navigationTitle(Constants.selectTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(Constants.doneTitle, action: onDone)
                }
                if source == .local {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isFileImporterPresented = true
                        } label: {
                            Image(systemName: Constants.importIcon)
                        }
                        .accessibilityLabel(Constants.importTitle)
                    }
                }
            }
            .fileImporter(
                isPresented: $isFileImporterPresented,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: true
            ) { result in
                guard case let .success(urls) = result else { return }
                Task { await viewModel.importAudioFiles(urls: urls) }
            }
            .task {
                await viewModel.loadLocalTracks()
            }
        }
        .tint(AppColors.accent)
        .disabled(isDownloading)
        .interactiveDismissDisabled(isDownloading)
        .overlay { if isDownloading { ProgressView() } }
    }

    // MARK: - Локальные треки

    private var localList: some View {
        Group {
            if viewModel.localTracks.isEmpty {
                EmptyStateView(
                    icon: "music.note",
                    title: Constants.localEmptyTitle,
                    subtitle: Constants.localEmptySubtitle
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(viewModel.localTracks) { track in
                    HStack(spacing: Constants.rowSpacing) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track.title)
                                .font(AppFonts.body)
                                .foregroundStyle(AppColors.textPrimary)
                                .lineLimit(1)
                            Text("\(track.artist) · \(track.duration.formattedTimecode())")
                                .font(AppFonts.caption)
                                .foregroundStyle(AppColors.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer()
                        if let fileURL = viewModel.fileURL(for: track) {
                            playButton(for: fileURL)
                        }
                        Button(Constants.selectTitle) {
                            Task {
                                await viewModel.selectLocalTrack(track)
                                if viewModel.errorMessage == nil, viewModel.memory?.music != nil { onDone() }
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(.vertical, 4)
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
            }
        }
    }

    // MARK: - Поиск iTunes

    private var itunesSearch: some View {
        VStack(spacing: 0) {
            TextField(Constants.searchPlaceholder, text: $searchTerm)
                .font(AppFonts.body)
                .padding(10)
                .background(AppColors.surface, in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onChange(of: searchTerm) { _, newValue in
                    viewModel.itunesSearchTermChanged(newValue)
                }

            itunesResults
        }
    }

    @ViewBuilder
    private var itunesResults: some View {
        if viewModel.isSearchingITunes {
            VStack(spacing: 8) {
                ProgressView()
                Text(Constants.searchLoadingTitle)
                    .font(AppFonts.caption)
                    .foregroundStyle(AppColors.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if viewModel.itunesResults.isEmpty {
            EmptyStateView(
                icon: "magnifyingglass",
                title: searchTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    ? Constants.searchHintTitle
                    : Constants.searchEmptyTitle,
                subtitle: ""
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(viewModel.itunesResults) { track in
                HStack(spacing: Constants.rowSpacing) {
                    artwork(for: track)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.title)
                            .font(AppFonts.body)
                            .foregroundStyle(AppColors.textPrimary)
                            .lineLimit(1)
                        Text(albumLine(for: track))
                            .font(AppFonts.caption)
                            .foregroundStyle(AppColors.textSecondary)
                            .lineLimit(2)
                        if track.duration > 0 {
                            Text(track.duration.formattedTimecode())
                                .font(AppFonts.caption)
                                .foregroundStyle(AppColors.textSecondary)
                        }
                    }
                    Spacer()
                    if let previewURL = track.previewURL {
                        playButton(for: previewURL)
                    }
                    if let pageURL = track.pageURL {
                        Link(destination: pageURL) {
                            Image(systemName: Constants.storeIcon)
                                .foregroundStyle(AppColors.textSecondary)
                        }
                        .accessibilityLabel(Constants.storeTitle)
                    }
                    Button(Constants.selectTitle) {
                        Task {
                            guard !isDownloading else { return }
                            isDownloading = true
                            defer { isDownloading = false }
                            await viewModel.selectITunesTrack(track)
                            if viewModel.errorMessage == nil, viewModel.memory?.music != nil { onDone() }
                        }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                .padding(.vertical, 4)
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
        }
    }

    @ViewBuilder
    private func artwork(for track: RemoteTrack) -> some View {
        if let artworkURL = track.artworkURL {
            AsyncImage(url: artworkURL) { image in
                image.resizable().scaledToFill()
            } placeholder: {
                AppColors.artworkPlaceholder
            }
            .frame(width: Constants.artworkSize, height: Constants.artworkSize)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        } else {
            AppColors.artworkPlaceholder
                .frame(width: Constants.artworkSize, height: Constants.artworkSize)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func albumLine(for track: RemoteTrack) -> String {
        [track.artistName, track.albumTitle]
            .compactMap { $0 }
            .joined(separator: " · ")
    }

    private func playButton(for url: URL) -> some View {
        Button {
            Task {
                await viewModel.togglePreviewPlayback(url: url)
            }
        } label: {
            Image(systemName: viewModel.playingPreviewURL == url ? Constants.pauseIcon : Constants.playIcon)
        }
        .buttonStyle(.plain)
        .foregroundStyle(AppColors.accent)
    }
}
