//
//  CacheMaintenance.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 01.12.2026.
//

import Foundation

enum CacheMaintenance {
    static func scheduleCleanup() {
        Task.detached(priority: .utility) {
            await removeExpired()
        }
    }

    static func diskUsage() async -> Int {
        async let posters = PosterDiskCache.shared.diskUsage()
        async let details = MediaDetailsStore.shared.diskUsage()
        async let masks = Task.detached(priority: .utility) {
            PosterMaskStore.shared.diskUsage()
        }.value
        let usage = await (posters, details, masks)
        return URLCache.shared.currentDiskUsage + usage.0 + usage.1 + usage.2
    }

    static func clearAll() async {
        URLCache.shared.removeAllCachedResponses()
        ImageCache.shared.removeAll()
        async let posters: Void = PosterDiskCache.shared.removeAll()
        async let details: Void = MediaDetailsStore.shared.removeAll()
        async let masks: Void = Task.detached(priority: .utility) {
            PosterMaskStore.shared.removeAll()
        }.value
        _ = await (posters, details, masks)
    }

    private static func removeExpired() async {
        async let posters: Void = PosterDiskCache.shared.removeExpired()
        async let details: Void = MediaDetailsStore.shared.removeExpired()
        async let masks: Void = Task.detached(priority: .utility) {
            PosterMaskStore.shared.removeExpired()
        }.value
        _ = await (posters, details, masks)
    }
}
