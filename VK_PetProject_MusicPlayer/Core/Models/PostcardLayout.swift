import Foundation

nonisolated struct PhotoTransform: Codable, Hashable, Sendable {
    var scale: Double = 1
    /// Смещение в долях ширины и высоты холста соответственно.
    var x: Double = 0
    var y: Double = 0
    /// Угол поворота в градусах.
    var rotation: Double = 0
}

nonisolated struct PostcardLayout: Codable, Hashable, Sendable {
    var photo = PhotoTransform()
    var card = PhotoTransform()
    /// nil сохраняет оформление выбранного шаблона.
    var border: Double?
    var radius: Double?
    var padding: Double?
    var shadow: Double?
    var shadowBlur: Double?
    var shadowY: Double?
    var background: PostcardInk?
    var frameColor: PostcardInk?
    var textScale: Double = 1
    /// -1 — слева, 0 — по центру, 1 — справа.
    var alignment: Int = 0
    var hideDate = false
}
