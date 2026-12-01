//
//  MediaDetailsStore.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 01.12.2026.
//

import Foundation

actor MediaDetailsStore {
    nonisolated static let shared = MediaDetailsStore()

    private struct Entry: Codable, Sendable {
        let details: MediaDetails
        let fetchedAt: Date
    }

    private let cache: JSONFileCache<[String: Entry]>
    private var entries: [String: Entry]?

    init(fileURL: URL = URL.cachesDirectory.appending(path: "media-details.json")) {
        cache = JSONFileCache(url: fileURL)
    }

    func details(mediaType: MediaType, id: Int, at now: Date = .now) -> MediaDetails? {
        let key = Self.key(mediaType: mediaType, id: id)
        guard let entry = loadedEntries()[key] else { return nil }
        guard !CacheLifetime.isExpired(entry.fetchedAt, at: now) else {
            entries?[key] = nil
            save(entries ?? [:])
            return nil
        }
        return entry.details
    }

    func store(_ details: MediaDetails, mediaType: MediaType, id: Int, fetchedAt: Date = .now) {
        var current = loadedEntries()
        current[Self.key(mediaType: mediaType, id: id)] = Entry(details: details, fetchedAt: fetchedAt)
        entries = current
        save(current)
    }

    func removeExpired(at now: Date = .now) {
        let current = loadedEntries()
        let fresh = current.filter { !CacheLifetime.isExpired($0.value.fetchedAt, at: now) }
        guard fresh.count != current.count else { return }
        entries = fresh
        save(fresh)
    }

    func removeAll() {
        entries = [:]
        try? FileManager.default.removeItem(at: cache.url)
    }

    func diskUsage() -> Int {
        let values = try? cache.url.resourceValues(forKeys: [.fileSizeKey])
        return values?.fileSize ?? 0
    }

    private func loadedEntries() -> [String: Entry] {
        if let entries { return entries }
        let loaded = cache.load() ?? [:]
        entries = loaded
        return loaded
    }

    private func save(_ entries: [String: Entry]) {
        cache.save(entries)
    }

    private static func key(mediaType: MediaType, id: Int) -> String {
        "\(mediaType.rawValue)_\(id)"
    }
}
