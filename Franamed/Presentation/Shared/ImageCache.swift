//
//  ImageCache.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 15.08.2026.
//

import Combine
import Foundation
import UIKit

final class ImageCache: @unchecked Sendable {
    nonisolated static let shared = ImageCache()
    nonisolated(unsafe) let didStore = PassthroughSubject<URL, Never>()
    private nonisolated(unsafe) let cache = NSCache<NSURL, UIImage>()

    nonisolated func image(for url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    nonisolated func store(_ image: UIImage, for url: URL) {
        cache.setObject(image, forKey: url as NSURL)
        didStore.send(url)
    }

    nonisolated func poster(for url: URL) async -> UIImage? {
        if let cached = image(for: url) { return cached }
        guard let loaded = await FrameDownloads.shared.poster(for: url) else { return nil }
        store(loaded, for: url)
        return loaded
    }

    nonisolated func removeAll() {
        cache.removeAllObjects()
    }
}
