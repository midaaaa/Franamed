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
        configuration.timeoutIntervalForRequest = 5
        configuration.timeoutIntervalForResource = 12
        return URLSession(configuration: configuration)
    }()

    private var running: [Request: Task<Result<UIImage, Error>, Never>] = [:]

    func image(for url: URL, fittingPixelWidth maxWidth: CGFloat? = nil) async -> UIImage? {
        try? await imageResult(for: url, fittingPixelWidth: maxWidth).get()
    }

    func imageResult(for url: URL, fittingPixelWidth maxWidth: CGFloat? = nil) async -> Result<UIImage, Error> {
        await load(url, fittingPixelWidth: maxWidth, kind: .frame)
    }

    func poster(for url: URL, fittingPixelWidth maxWidth: CGFloat? = nil) async -> UIImage? {
        try? await load(url, fittingPixelWidth: maxWidth, kind: .poster).get()
    }

    private func load(_ url: URL, fittingPixelWidth maxWidth: CGFloat?, kind: Kind) async -> Result<UIImage, Error> {
        let request = Request(url: url, kind: kind)
        if let task = running[request] { return await task.value }

        let task = Task { await Self.download(url, fittingPixelWidth: maxWidth, kind: kind) }
        running[request] = task
        let result = await task.value
        running[request] = nil
        return result
    }

    @concurrent
    private static func download(_ url: URL, fittingPixelWidth maxWidth: CGFloat?, kind: Kind) async -> Result<UIImage, Error> {
        if kind == .poster, let cached = await PosterDiskCache.shared.data(for: url),
           let image = await prepare(cached, fittingPixelWidth: maxWidth) {
            return .success(image)
        }

        do {
            let (data, _) = try await session.data(from: url)
            guard let image = await prepare(data, fittingPixelWidth: maxWidth) else {
                return .failure(URLError(.cannotDecodeContentData))
            }
            if kind == .poster {
                await PosterDiskCache.shared.store(data, for: url)
            }
            return .success(image)
        } catch {
            return .failure(error)
        }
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
