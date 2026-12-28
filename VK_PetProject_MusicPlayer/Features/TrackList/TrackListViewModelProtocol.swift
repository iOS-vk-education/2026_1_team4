//
//  TrackListViewModelProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation
import Combine

@MainActor
protocol TrackListViewModelProtocol: ObservableObject, AnyObject {
    var state: TrackListViewState { get }
    var selectedTrack: Track? { get }
    var isSelectionMode: Bool { get }
    var selectedTrackIDs: Set<Track.ID> { get }
    var importErrorMessage: String? { get }

    func toggleFavorite(for track: Track) async
    func loadTracks() async
    /// Обрабатывает результат системного пикера; отмена выбора игнорируется.
    func handleImportSelection(_ result: Result<[URL], Error>) async
    /// Импортирует MP3 и обновляет список; текст ошибки готовит в importErrorMessage.
    func importTracks(from urls: [URL]) async
    func dismissImportError()
    func didSelectTrack(_ track: Track)
    func clearSelection()

    func toggleSelectionMode()
    func toggleSelection(for track: Track)

    func selectForDeletion(_ track: Track)
    func clearSelectedTracks()
    func confirmDeletion() async
}
