//
//  NetworkServiceTests.swift
//  VK_PetProject_MusicPlayerTests
//
//  Created by Daniil Sukhanov on 12.12.2026.
//

import Foundation
import Testing
@testable import VK_PetProject_MusicPlayer

@MainActor
@Suite("NetworkService")
struct NetworkServiceTests {
    // MARK: - Сборка URL

    @Test("searchURL добавляет term, media, entity, country, limit")
    func searchURLAddsRequiredParams() throws {
        let url = try NetworkService.searchURL(entity: "song", query: SearchQuery(term: "rock"))
        #expect(url.path == "/search")

        let items = try #require(queryItems(from: url))
        #expect(items["term"] == "rock")
        #expect(items["media"] == "music")
        #expect(items["entity"] == "song")
        #expect(items["country"] == "RU")
        #expect(items["limit"] == "25")
    }

    @Test("фильтр добавляет parameter attribute")
    func filterAddsAttributeParam() throws {
        let url = try NetworkService.searchURL(
            entity: "song",
            query: SearchQuery(term: "любимка", filter: .songTitle)
        )
        let items = try #require(queryItems(from: url))
        #expect(items["attribute"] == "songTerm")
    }

    @Test("limit ограничивается диапазоном 1...200")
    func limitClampedToOneToTwoHundred() throws {
        let tooSmall = try NetworkService.searchURL(entity: "song", query: SearchQuery(term: "a", limit: 0))
        let tooBig = try NetworkService.searchURL(entity: "song", query: SearchQuery(term: "a", limit: 500))

        #expect(queryItems(from: tooSmall)?["limit"] == "1")
        #expect(queryItems(from: tooBig)?["limit"] == "200")
    }

    @Test("пустой term выбрасывает emptyTerm")
    func emptyTermThrowsEmptyTerm() {
        #expect(throws: NetworkError.self) {
            _ = try NetworkService.searchURL(entity: "song", query: SearchQuery(term: "   "))
        }
    }

    @Test("lookupURL собирает id, country и опциональные параметры")
    func lookupURLBuildsIdAndCountry() throws {
        let url = try NetworkService.lookupURL(id: 1880729582, entity: "song", limit: 25)
        #expect(url.path == "/lookup")

        let items = try #require(queryItems(from: url))
        #expect(items["id"] == "1880729582")
        #expect(items["country"] == "RU")
        #expect(items["entity"] == "song")
        #expect(items["limit"] == "25")
    }

    // MARK: - Декодирование и маппер

    @Test("ответ API декодируется: трек, исполнитель, альбом")
    func responseDecodesAndMaps() throws {
        let json = """
        {
          "resultCount": 3,
          "results": [
            {
              "wrapperType": "track", "kind": "song",
              "artistId": 24, "collectionId": 10, "trackId": 11,
              "artistName": "NILETTO", "collectionName": "Любимка - Single", "trackName": "Любимка",
              "previewUrl": "https://audio-ssl.itunes.apple.com/preview.m4a",
              "artworkUrl100": "https://is1-ssl.mzstatic.com/image/thumb/Feature/1/100x100bb.jpg",
              "trackTimeMillis": 219697, "releaseDate": "2019-05-03T12:00:00Z",
              "primaryGenreName": "Поп", "trackViewUrl": "https://music.apple.com/ru/album/x"
            },
            {
              "wrapperType": "artist", "artistId": 24, "artistName": "NILETTO",
              "artistLinkUrl": "https://music.apple.com/ru/artist/niletto/24",
              "primaryGenreName": "Поп"
            },
            {
              "wrapperType": "collection", "kind": "album",
              "collectionId": 10, "collectionName": "Любимка", "artistId": 24,
              "artistName": "NILETTO", "trackCount": 1,
              "artworkUrl100": "https://is1-ssl.mzstatic.com/image/thumb/Feature/2/100x100bb.jpg",
              "releaseDate": "2019-05-03T12:00:00Z", "primaryGenreName": "Поп",
              "collectionViewUrl": "https://music.apple.com/ru/album/x"
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(ITunesResponse.self, from: json)
        #expect(response.resultCount == 3)

        let track = try #require(ITunesMapper.track(from: response.results[0]))
        #expect(track.id == 11)
        #expect(track.title == "Любимка")
        #expect(track.artistName == "NILETTO")
        #expect(track.albumID == 10)
        #expect(track.duration == 219.697)
        #expect(track.artworkURL?.absoluteString.contains("600x600") == true)
        #expect(track.previewURL?.host == "audio-ssl.itunes.apple.com")
        #expect(track.pageURL != nil)
        #expect(track.releaseDate != nil)

        let artist = try #require(ITunesMapper.artist(from: response.results[1]))
        #expect(artist.id == 24)
        #expect(artist.name == "NILETTO")
        #expect(artist.linkURL != nil)

        let album = try #require(ITunesMapper.album(from: response.results[2]))
        #expect(album.id == 10)
        #expect(album.title == "Любимка")
        #expect(album.trackCount == 1)
        #expect(album.pageURL != nil)
    }

    // MARK: - Mock

    @Test("Mock отдаёт настроенные данные и считает вызовы")
    func mockReturnsConfiguredData() async throws {
        let mock = NetworkServiceMock()
        let track = RemoteTrack(
            id: 1,
            title: "Test",
            artistName: "Artist",
            artistID: nil,
            albumTitle: nil,
            albumID: nil,
            duration: 100,
            genre: nil,
            releaseDate: nil,
            artworkURL: nil,
            previewURL: nil,
            pageURL: nil
        )
        mock.songsResult = [track]

        let songs = try await mock.searchSongs(SearchQuery(term: "test"))
        #expect(songs == mock.songsResult)
        #expect(mock.searchCallCount == 1)

        mock.error = .notFound
        await #expect(throws: NetworkError.self) {
            _ = try await mock.searchSongs(SearchQuery(term: "test"))
        }
    }

    // MARK: - Helper

    private func queryItems(from url: URL) -> [String: String]? {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems else {
            return nil
        }
        var dictionary = [String: String]()
        for item in items {
            dictionary[item.name] = item.value
        }
        return dictionary
    }
}