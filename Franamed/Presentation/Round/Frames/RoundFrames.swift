//
//  RoundFrames.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 24.09.2026.
//

import Combine
import Foundation
import UIKit

@MainActor
final class RoundFrames: ObservableObject {
    @Published private(set) var displayedURL: URL?
    @Published private(set) var isWaiting = false
    @Published private(set) var hasPresentedFrame = false
    @Published private(set) var initialFrameError: Error?
    @Published private var frameLight: HallFrameSample = .dark
    @Published private(set) var picture: HallPicture?

    private var images: [URL: UIImage] = [:]
    private var frameLights: [URL: HallFrameSample] = [:]
    private var pictures: [URL: HallPicture] = [:]

    var displayPixelWidth: CGFloat = 0

    private static let retryCap = Duration.seconds(2)
    private static let standardBackdropWidth: CGFloat = 1280
    private static let standardBackdropPath = "/t/p/w1280/"
    private static let originalBackdropPath = "/t/p/original/"

    var hallLight: HallFrameSample {
        displayedURL == nil && isWaiting ? SpinnerGlyph.hallLight : frameLight
    }

    func show(_ url: URL?, isRoundLoading: Bool) async {
        initialFrameError = nil
        guard let url else {
            waitForRound(isLoading: isRoundLoading)
            return
        }
        guard url != displayedURL else { return }

        if images[url] == nil {
            await download(url)
        } else {
            isWaiting = false
        }
        guard !Task.isCancelled else { return }
        await prepareLight(url)
        await preparePicture(url)
        guard !Task.isCancelled else { return }
        present(url)
    }

    func image(for url: URL) -> UIImage? {
        images[url]
    }

    func light(for url: URL) -> HallFrameSample? {
        frameLights[url]
    }

    func shareFrames(first: URL?, answer: URL?) -> ShareFrames {
        ShareFrames(first: first.flatMap(image(for:)), answer: answer.flatMap(image(for:)),
                    firstLight: first.flatMap(light(for:)) ?? hallLight,
                    answerLight: answer.flatMap(light(for:)) ?? hallLight)
    }

    func preload(_ urls: [URL]) async {
        let round = Set(urls)
        images = images.filter { round.contains($0.key) }
        frameLights = frameLights.filter { round.contains($0.key) }
        pictures = pictures.filter { round.contains($0.key) }
        guard !urls.isEmpty else { return }

        let missing = urls.filter { images[$0] == nil }
        for url in urls where images[url] != nil {
            await prepareLight(url)
            await preparePicture(url)
        }

        await withTaskGroup(of: (URL, UIImage)?.self) { group in
            for url in missing {
                group.addTask {
                    await Self.downloadForPreload(url)
                }
            }
            for await result in group {
                guard let (url, image) = result, !Task.isCancelled else { continue }
                images[url] = image
                await prepareLight(url)
                await preparePicture(url)
            }
        }
    }

    private nonisolated static func downloadForPreload(_ url: URL) async -> (URL, UIImage)? {
        var attempt = 0
        while !Task.isCancelled {
            if let image = await FrameDownloads.shared.image(for: url) {
                return (url, image)
            }
            attempt += 1
            try? await Task.sleep(for: min(.milliseconds(400 * attempt), retryCap))
        }
        return nil
    }

    private func download(_ url: URL) async {
        isWaiting = true
        clearDisplayed()

        let startedAt = ContinuousClock.now
        let source = Self.source(for: url, displayPixelWidth: displayPixelWidth)
        let fitting = source == url ? nil : displayPixelWidth
        var attempt = 0
        while !Task.isCancelled {
            switch await FrameDownloads.shared.imageResult(for: source, fittingPixelWidth: fitting) {
            case let .success(image):
                guard !Task.isCancelled else { return }
                images[url] = image
                initialFrameError = nil
                return
            case let .failure(error):
                guard !Task.isCancelled else { return }
                if !hasPresentedFrame {
                    if attempt == 0 {
                        let remaining = Duration.milliseconds(600) - startedAt.duration(to: .now)
                        if remaining > .zero {
                            try? await Task.sleep(for: remaining)
                        }
                        guard !Task.isCancelled else { return }
                    }
                    isWaiting = false
                    initialFrameError = error
                }
                attempt += 1
                try? await Task.sleep(for: min(.milliseconds(400 * attempt), Self.retryCap))
            }
        }
    }

    private static func source(for url: URL, displayPixelWidth: CGFloat) -> URL {
        let link = url.absoluteString
        guard displayPixelWidth > standardBackdropWidth * 1.25, link.contains(standardBackdropPath) else { return url }
        return URL(string: link.replacingOccurrences(of: standardBackdropPath, with: originalBackdropPath)) ?? url
    }

    private func prepareLight(_ url: URL) async {
        guard frameLights[url] == nil, let image = images[url] else { return }
        if let light = await HallFrameSample.make(image) { frameLights[url] = light }
    }

    private func preparePicture(_ url: URL) async {
        guard pictures[url] == nil, let image = images[url] else { return }
        if let picture = await HallPicture.make(image) { pictures[url] = picture }
    }

    private func present(_ url: URL) {
        displayedURL = url
        frameLight = frameLights[url] ?? .dark
        picture = pictures[url]
        hasPresentedFrame = true
        initialFrameError = nil
        isWaiting = false
    }

    private func clearDisplayed() {
        displayedURL = nil
        frameLight = .dark
        picture = nil
    }

    private func waitForRound(isLoading: Bool) {
        clearDisplayed()
        hasPresentedFrame = false
        initialFrameError = nil
        isWaiting = isLoading
    }
}
