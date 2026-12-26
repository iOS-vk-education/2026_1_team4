//
//  AppTabTests.swift
//  VK_PetProject_MusicPlayerTests
//

import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@Suite("AppTab")
@MainActor
struct AppTabTests {
    @Test("в навигации ровно два таба в порядке приоритета продукта")
    func hasTwoTabsInOrder() {
        #expect(AppTab.allCases == [.memories, .library])
    }

    @Test("стартовая вкладка — «Воспоминания»")
    func memoriesIsFirst() {
        #expect(AppTab.allCases.first == .memories)
    }

    @Test("заголовки и иконки соответствуют макету")
    func titlesAndIcons() {
        #expect(AppTab.memories.title == "Воспоминания")
        #expect(AppTab.library.title == "Библиотека")
        #expect(AppTab.memories.systemIconName == "photo.stack")
        #expect(AppTab.library.systemIconName == "music.note.list")
    }

    @Test("заголовки табов уникальны")
    func titlesAreUnique() {
        let titles = AppTab.allCases.map(\.title)
        #expect(Set(titles).count == titles.count)
    }
}
