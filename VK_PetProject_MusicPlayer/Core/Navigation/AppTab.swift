import Foundation

enum AppTab: String, CaseIterable, Hashable {
    case player
    case library
    case favorites
    case memories

    var title: String {
        switch self {
        case .player:
            return "Плеер"
        case .library:
            return "Треки"
        case .favorites:
            return "Избранное"
        case .memories:
            return "Воспоминания"
        }
    }

    var systemIconName: String {
        switch self {
        case .player:
            return "play.circle"
        case .library:
            return "music.note.list"
        case .favorites:
            return "heart.fill"
        case .memories:
            return "photo.stack"
        }
    }

    var showsMiniPlayer: Bool {
        self != .player
    }
}
