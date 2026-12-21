//
//  TicketViewModel.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 04.10.2026.
//

import Foundation
import Combine

@MainActor
final class TicketViewModel: ObservableObject {
    let mediaFacade: MediaFacadeProtocol
    @Published private(set) var mediaType: MediaType = .movie
    @Published private(set) var mode: TicketGameMode = .curated
    @Published private(set) var setupBySource: [RoundSource: [MediaType: RoundSetup]] = [:]
    @Published private(set) var genreNamesByType: [MediaType: [Int: String]] = [:]

    private let defaults: UserDefaults

    private static let mediaTypeKey = "ticket.mediaType"
    private static let modeKey = "ticket.mode"
    private static let setupBySourceKey = "ticket.setupBySource"

    init(mediaFacade: MediaFacadeProtocol, defaults: UserDefaults = .standard) {
        self.mediaFacade = mediaFacade
        self.defaults = defaults

        if let rawValue = defaults.object(forKey: Self.modeKey) as? Int,
           let storedMode = TicketGameMode(rawValue: rawValue) {
            mode = storedMode
        }
        if let rawValue = defaults.string(forKey: Self.mediaTypeKey),
           let storedMediaType = MediaType(rawValue: rawValue) {
            mediaType = storedMediaType
        }
        if let data = defaults.data(forKey: Self.setupBySourceKey),
           let storedSetup = try? JSONDecoder().decode([RoundSource: [MediaType: RoundSetup]].self, from: data) {
            setupBySource = storedSetup
        }
    }

    private static let posterPaths: [MediaType: String] = [
        .movie: "bcaBRNNuxC2N4DsffAilIueQOVc.jpg",
        .tv: "7TOPrmrJ8qO5cKJa7r6WSnjim54.jpg",
    ]

    var card: TicketCard {
        TicketCard(mediaType: mediaType, posterPath: Self.posterPaths[mediaType], mode: mode)
    }

    func setup(for mediaType: MediaType) -> RoundSetup {
        setupBySource[mode.roundSource]?[mediaType] ?? RoundSetup()
    }

    func genreNames(for mediaType: MediaType) -> [String] {
        guard let ids = setup(for: mediaType).filters.genres, !ids.isEmpty,
              let lookup = genreNamesByType[mediaType] else { return [] }
        return ids.compactMap { lookup[$0] }
    }

    func loadGenreNames() async {
        for mediaType in MediaType.allCases where genreNamesByType[mediaType] == nil {
            let genres = (try? await self.mediaFacade.fetchGenres(mediaType: mediaType)) ?? []
            genreNamesByType[mediaType] = Dictionary(
                genres.map { ($0.id, $0.name) },
                uniquingKeysWith: { first, _ in first }
            )
        }
    }

    func select(mediaType: MediaType) {
        self.mediaType = mediaType
        defaults.set(mediaType.rawValue, forKey: Self.mediaTypeKey)
    }

    func select(mode: TicketGameMode) {
        self.mode = mode
        defaults.set(mode.rawValue, forKey: Self.modeKey)
    }

    func saveSetup(_ roundSetup: RoundSetup, for mediaType: MediaType) {
        setupBySource[mode.roundSource, default: [:]][mediaType] = roundSetup
        if let data = try? JSONEncoder().encode(setupBySource) {
            defaults.set(data, forKey: Self.setupBySourceKey)
        }
    }
}
