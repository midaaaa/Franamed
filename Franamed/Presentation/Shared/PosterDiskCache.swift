//
//  PosterDiskCache.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 01.12.2026.
//

import CryptoKit
import Foundation

actor PosterDiskCache {
    nonisolated static let shared = PosterDiskCache()

    private let root: URL

    init(root: URL = URL.cachesDirectory.appending(path: "Posters", directoryHint: .isDirectory)) {
        self.root = root
    }

    nonisolated func cachedData(for url: URL, at now: Date = .now) -> Data? {
        let file = fileURL(for: url)
        guard let fetchedAt = modificationDate(of: file) else { return nil }
        guard !CacheLifetime.isExpired(fetchedAt, at: now) else {
            try? FileManager.default.removeItem(at: file)
            return nil
        }
        return try? Data(contentsOf: file)
    }

    func data(for url: URL, at now: Date = .now) -> Data? {
        cachedData(for: url, at: now)
    }

    func store(_ data: Data, for url: URL, fetchedAt: Date = .now) {
        let file = fileURL(for: url)
        do {
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
            try data.write(to: file, options: .atomic)
            try FileManager.default.setAttributes([.modificationDate: fetchedAt], ofItemAtPath: file.path)
        } catch {}
    }

    func removeExpired(at now: Date = .now) {
        for file in files() {
            guard let fetchedAt = modificationDate(of: file) else { continue }
            if CacheLifetime.isExpired(fetchedAt, at: now) {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: root)
    }

    func diskUsage() -> Int {
        files().reduce(0) { result, url in
            result + ((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    nonisolated private func fileURL(for url: URL) -> URL {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8)).map { String(format: "%02x", $0) }.joined()
        return root.appendingPathComponent(digest).appendingPathExtension("image")
    }

    private func files() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
    }

    nonisolated private func modificationDate(of url: URL) -> Date? {
        try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }
}
