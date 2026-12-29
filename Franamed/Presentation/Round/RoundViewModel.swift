//
//  RoundViewModel.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 15.08.2026.
//

import Foundation
import Combine

@MainActor
final class RoundViewModel: ObservableObject {
    let mediaType: MediaType
    let source: RoundSource
    let frameCount: Int
    let shuffle: ShuffleMode
    let playlistId: String?
    @Published private(set) var attemptsMade = 0
    let filters: MediaFilters

    @Published private(set) var mediaItemWithBackdrops: MediaItemWithBackdrops?
    @Published private(set) var isLoading = true
    @Published private(set) var error: Error?
    @Published private(set) var isPlaylistEmpty = false
    @Published private(set) var searchResults: [MediaItem] = []
    @Published private(set) var hasSearched = false

    @Published var answerText = ""
    private var selectedSuggestion: MediaItem?
    private var searchToken = 0
    @Published private(set) var attemptsRemaining: Int
    @Published private(set) var outcome: RoundOutcome?
    @Published private(set) var revealedCount = 1
    @Published private(set) var currentFrameIndex = 0
    @Published private(set) var details: MediaDetails?
    @Published private(set) var genreNames: [String] = []
    @Published private(set) var stats: RoundStats?
    @Published private(set) var recordedFinishes = 0
    private var detailsTask: Task<Void, Never>?
    private var isFetchingDetails = false
    private var pendingResume: PlaylistRoundResume?
    private let onResumeChange: ((PlaylistRoundResume?) -> Void)?
    private let mediaFacade: MediaFacadeProtocol

    init(mediaFacade: MediaFacadeProtocol, mediaType: MediaType = .movie, source: RoundSource = .tmdb, filters: MediaFilters = MediaFilters(), frameCount: Int = 6, shuffle: ShuffleMode = .smart, playlistId: String? = nil, resume: PlaylistRoundResume? = nil, onResumeChange: ((PlaylistRoundResume?) -> Void)? = nil) {
        self.mediaFacade = mediaFacade
        self.mediaType = mediaType
        self.source = source
        self.filters = filters
        self.frameCount = frameCount
        self.shuffle = shuffle
        self.playlistId = playlistId
        self.attemptsRemaining = frameCount
        self.pendingResume = playlistId == nil ? nil : resume
        self.onResumeChange = onResumeChange
    }

    func loadRound() async {
        defer {
            isLoading = false
        }

        isLoading = true
        error = nil
        outcome = nil
        stats = nil
        mediaItemWithBackdrops = nil
        closeSearch()
        attemptsRemaining = frameCount
        answerText = ""
        revealedCount = 1
        currentFrameIndex = 0
        attemptsMade = 0
        details = nil
        selectedSuggestion = nil

        if let resume = pendingResume {
            pendingResume = nil
            mediaItemWithBackdrops = resume.media
            restore(attemptsMade: resume.attemptsMade)
            prefetchDetails(for: resume.media.item)
            prefetchGenreNames()
            return
        }

        let startedAt = ContinuousClock.now
        do {
            let loaded = try await fetchRound()
            mediaItemWithBackdrops = loaded
            updateResume()
            prefetchDetails(for: loaded.item)
            prefetchGenreNames()
        } catch let error as BackendError where error.isPlaylistEmpty {
            isPlaylistEmpty = true
        } catch {
            let remaining = Duration.milliseconds(600) - startedAt.duration(to: .now)
            if remaining > .zero {
                try? await Task.sleep(for: remaining)
            }
            self.error = error
        }
    }

    private func fetchRound() async throws -> MediaItemWithBackdrops {
        if let playlistId {
            return try await mediaFacade.fetchPlaylistRound(playlistId: playlistId, frameCount: frameCount)
        }
        return try await mediaFacade.fetchRound(source: source, mediaType: mediaType, filters: filters, frameCount: frameCount, shuffle: shuffle)
    }

    private func restore(attemptsMade made: Int) {
        attemptsMade = min(max(made, 0), frameCount - 1)
        attemptsRemaining = frameCount - attemptsMade
        revealedCount = min(attemptsMade + 1, frameCount)
        currentFrameIndex = revealedCount - 1
    }

    private func updateResume() {
        guard playlistId != nil else { return }
        let unfinished = outcome == nil ? mediaItemWithBackdrops : nil
        onResumeChange?(unfinished.map { PlaylistRoundResume(media: $0, attemptsMade: attemptsMade, frameCount: frameCount) })
    }

    func selectSuggestion(_ item: MediaItem) {
        selectedSuggestion = item
        answerText = item.title
    }

    private var pickedSuggestionId: Int? {
        guard let selectedSuggestion, selectedSuggestion.title == answerText else { return nil }
        return selectedSuggestion.id
    }

    func submitAnswer() {
        guard outcome == nil, let mediaItemWithBackdrops else { return }
        closeSearch()
        answerText = answerText.trimmingCharacters(in: .whitespacesAndNewlines)
        let submittedAnswer = answerText
        let item = mediaItemWithBackdrops.item
        attemptsMade += 1
        let isCorrect: Bool
        if let pickedId = pickedSuggestionId {
            isCorrect = pickedId == item.id
        } else {
            isCorrect = [item.title, item.originalTitle].contains {
                $0.caseInsensitiveCompare(submittedAnswer) == .orderedSame
            }
        }
        answerText = ""
        if isCorrect {
            outcome = .correct
            reportFinish(of: item, solvedAtFrame: attemptsMade)
            revealedCount = frameCount
        } else {
            attemptsRemaining -= 1

            if revealedCount < frameCount {
                revealedCount += 1
                currentFrameIndex = revealedCount - 1
            }

            if attemptsRemaining == 0 {
                outcome = .incorrect
                reportFinish(of: item, solvedAtFrame: nil)
            }
        }
        updateResume()
    }

    private func reportFinish(of item: MediaItem, solvedAtFrame: Int?) {
        guard source == .curated || playlistId != nil else { return }
        Task { [weak self, mediaFacade, mediaType, frameCount, playlistId] in
            let stats = await mediaFacade.finishRound(mediaType: mediaType, tmdbId: item.id, frameCount: frameCount, solvedAtFrame: solvedAtFrame, playlistId: playlistId)
            guard let self else { return }
            recordedFinishes += 1
            guard mediaItemWithBackdrops?.item.id == item.id else { return }
            self.stats = stats
        }
    }

    private func prefetchDetails(for item: MediaItem) {
        detailsTask?.cancel()
        isFetchingDetails = true
        detailsTask = Task { @MainActor [weak self] in
            guard let self else { return }
            defer { isFetchingDetails = false }
            let fetched = try? await mediaFacade.fetchDetails(mediaType: mediaType, id: item.id)
            guard !Task.isCancelled else { return }
            details = fetched
        }
    }

    func retryDetailsIfNeeded() {
        if details == nil, !isFetchingDetails, let item = mediaItemWithBackdrops?.item {
            prefetchDetails(for: item)
        }
        prefetchGenreNames()
    }

    private func prefetchGenreNames() {
        guard genreNames.isEmpty, let ids = filters.genres, !ids.isEmpty else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            let all = (try? await mediaFacade.fetchGenres(mediaType: mediaType)) ?? []
            genreNames = all.filter { ids.contains($0.id) }.map(\.name)
        }
    }

    func showPreviousFrame() {
        currentFrameIndex = max(currentFrameIndex - 1, 0)
    }

    func showNextFrame() {
        currentFrameIndex = min(currentFrameIndex + 1, revealedCount - 1)
    }

    private func closeSearch() {
        searchToken &+= 1
        searchResults = []
        hasSearched = false
    }

    func searchAnswer() async {
        let trimmedQuery = answerText.trimmingCharacters(in: .whitespacesAndNewlines)
        let token = searchToken

        guard !trimmedQuery.isEmpty else {
            searchResults = []
            hasSearched = false
            return
        }

        do {
            try await Task.sleep(for: .milliseconds(400))
        } catch {
            return
        }

        guard token == searchToken, outcome == nil else { return }

        do {
            let language = detectTMDBLanguage(from: trimmedQuery)
            let results = try await mediaFacade.searchMedia(mediaType: mediaType, query: trimmedQuery, language: language)
            guard token == searchToken, outcome == nil else { return }

            var seenTitles = Set<String>()
            searchResults = results.filter { seenTitles.insert($0.title).inserted }
            hasSearched = true
        } catch {
            guard token == searchToken, outcome == nil else { return }
            searchResults = []
            hasSearched = true
        }
    }

    private static let cyrillicRange: ClosedRange<Unicode.Scalar> = "\u{0400}"..."\u{04FF}"

    private func detectTMDBLanguage(from text: String) -> String {
        let isCyrillic = text.unicodeScalars.contains { Self.cyrillicRange.contains($0) }
        return isCyrillic ? "ru-RU" : "en-US"
    }
}

