import Foundation

nonisolated struct PostcardPreset: Identifiable, Codable, Hashable, Sendable {
    var id = UUID()
    var name: String
    let templateID: String
    let aspectRatio: PostcardAspectRatio
    let fontChoice: PostcardFontChoice
    let textPlacement: PostcardTextPlacement
    let texture: PostcardTexture
    var ink: PostcardInk?
    var musicTrackID: UUID?
    var layout: PostcardLayout?
    var createdAt = Date.now
}
