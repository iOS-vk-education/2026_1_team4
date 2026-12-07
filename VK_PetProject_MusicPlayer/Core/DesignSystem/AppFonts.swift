//
//  AppFonts.swift
//  VK_PetProject_MusicPlayer
//
//  Created by Daniil Sukhanov on 02.12.2026.
//

import SwiftUI

enum AppFonts {
    static let largeTitle = Font.system(.title, design: .rounded, weight: .bold)
    static let title = Font.system(.title3, weight: .semibold)
    static let body = Font.system(.body)
    static let bodyEmphasized = Font.system(.body, weight: .semibold)
    static let caption = Font.system(.caption)
    static let timecode = Font.system(.caption, design: .monospaced, weight: .medium)
}
