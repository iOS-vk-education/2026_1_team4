//
//  MemoryArchiveListViewState.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation

enum MemoryArchiveListViewState: Equatable, Sendable {
    case loading
    case empty
    case error(String)
    case content([Memory])
}