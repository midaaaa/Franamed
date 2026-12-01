//
//  FrameDownloads.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 24.09.2026.
//

import Foundation
import UIKit

actor FrameDownloads {
    static let shared = FrameDownloads()

    private enum Kind: Hashable {
        case frame
        case poster
    }

    private struct Request: Hashable {
        let url: URL
        let kind: Kind
    }

    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        return URLSession(configuration: configuration)
    }()

    private var running: [Request: Task<UIImage?, Never>] = [:]

    func image(for url: URL, fittingPixelWidth maxWidth: CGFloat? = nil) async -> UIImage? {
        await load(url, fittingPixelWidth: maxWidth, kind: .frame)
    }

    func poster(for url: URL, fittingPixelWidth maxWidth: CGFloat? = nil) async -> UIImage? {
        await load(url, fittingPixelWidth: maxWidth, kind: .poster)
    }

    private func load(_ url: URL, fittingPixelWidth maxWidth: CGFloat?, kind: Kind) async -> UIImage? {
        let request = Request(url: url, kind: kind)
        if let task = running[request] { return await task.value }

        let task = Task { await Self.download(url, fittingPixelWidth: maxWidth, kind: kind) }
        running[request] = task
        let image = await task.value
        running[request] = nil
        return image
    }

    @concurrent
    private static func download(_ url: URL, fittingPixelWidth maxWidth: CGFloat?, kind: Kind) async -> UIImage? {
        if kind == .poster, let cached = await PosterDiskCache.shared.data(for: url),
           let image = await prepare(cached, fittingPixelWidth: maxWidth) {
            return image
        }

        guard let (data, _) = try? await session.data(from: url),
              let image = await prepare(data, fittingPixelWidth: maxWidth) else { return nil }
        if kind == .poster {
            await PosterDiskCache.shared.store(data, for: url)
        }
        return image
    }

    private static func prepare(_ data: Data, fittingPixelWidth maxWidth: CGFloat?) async -> UIImage? {
        guard let image = UIImage(data: data) else { return nil }
        let pixelWidth = image.size.width * image.scale
        guard let maxWidth, pixelWidth > maxWidth else { return await image.byPreparingForDisplay() }
        let ratio = maxWidth / pixelWidth
        let size = CGSize(width: (image.size.width * ratio).rounded(), height: (image.size.height * ratio).rounded())
        return await image.byPreparingThumbnail(ofSize: size)
    }
}
