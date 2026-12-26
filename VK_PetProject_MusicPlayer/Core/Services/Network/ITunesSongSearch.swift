import Foundation

struct ITunesSongSearch {
    let network: any NetworkServiceProtocol
    let delay: Duration

    func results(for term: String) async throws -> [RemoteTrack] {
        let query = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        try await Task.sleep(for: delay)
        try Task.checkCancellation()
        let songs = try await network.searchSongs(SearchQuery(term: query))
        try Task.checkCancellation()
        var seen = Set<Int>()
        return songs.filter { seen.insert($0.id).inserted }
    }
}
