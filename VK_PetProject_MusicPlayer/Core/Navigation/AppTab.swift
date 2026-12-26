import Foundation

enum AppTab: String, CaseIterable, Hashable {
    case memories
    case library

    var title: String {
        switch self {
        case .memories:
            return "Воспоминания"
        case .library:
            return "Библиотека"
        }
    }

    var systemIconName: String {
        switch self {
        case .memories:
            return "photo.stack"
        case .library:
            return "music.note.list"
        }
    }
}
