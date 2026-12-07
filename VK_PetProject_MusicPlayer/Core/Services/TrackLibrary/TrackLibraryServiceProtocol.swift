//
//  TrackLibraryServiceProtocol.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import Foundation

@MainActor
protocol TrackLibraryServiceProtocol {
    associatedtype ErrorType: Error

    func fetch() async -> Result<[Track], ErrorType>
}
