//
//  MemoryArchiveViewModelProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Combine

@MainActor
protocol MemoryArchiveViewModelProtocol: ObservableObject, AnyObject {
    var state: MemoryArchiveListViewState { get }

    func loadMemories() async
    /// Создаёт воспоминание с непустым названием и перезагружает список.
    func createMemory(title: String, kind: MemoryKind) async
    func deleteMemory(id: Memory.ID) async
}