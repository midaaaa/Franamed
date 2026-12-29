//
//  CreditsModel.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 29.12.2026.
//

import Combine
import QuartzCore
import SwiftUI
import UIKit

@MainActor
final class CreditsModel: ObservableObject {
    @Published private(set) var picture: HallPicture?
    @Published private(set) var light: HallFrameSample = .dark
    @Published private(set) var summary: CatalogSummary?

    let timing: CreditsTiming
    let content: CreditsContent

    private var displayLink: CADisplayLink?
    private var startTimestamp: CFTimeInterval?
    private var lastLightElapsed: TimeInterval = -.infinity
    private var isRendering = false
    private var isFinished = false
    private var summaryTask: Task<Void, Never>?

    private static let lightingInterval: TimeInterval = 1.0 / 30.0 - 0.002

    init(timing: CreditsTiming = CreditsTiming(), content: CreditsContent = CreditsContent()) {
        self.timing = timing
        self.content = content
    }

    func start(mediaFacade: MediaFacadeProtocol) {
        loadSummaryIfNeeded(mediaFacade: mediaFacade)
        guard displayLink == nil, !isFinished else { return }
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
        summaryTask?.cancel()
        summaryTask = nil
    }

    private func loadSummaryIfNeeded(mediaFacade: MediaFacadeProtocol) {
        guard summary == nil, summaryTask == nil else { return }
        summaryTask = Task {
            if let fetched = try? await mediaFacade.fetchCatalogSummary() {
                self.summary = fetched
            }
            self.summaryTask = nil
        }
    }

    @objc private func step(_ link: CADisplayLink) {
        guard !isRendering else { return }
        let timestamp = link.targetTimestamp
        if startTimestamp == nil {
            startTimestamp = timestamp
        }
        let elapsed = timestamp - (startTimestamp ?? timestamp)
        let finishTime = CreditsCanvasView.finishTime(timing: timing)
        let clampedElapsed = min(elapsed, finishTime)
        let reachedEnd = elapsed >= finishTime

        let shouldUpdateLight = reachedEnd || (clampedElapsed - lastLightElapsed >= Self.lightingInterval)
        if shouldUpdateLight {
            lastLightElapsed = clampedElapsed
        }

        guard let image = renderCanvasImage(at: clampedElapsed) else { return }
        isRendering = true

        Task {
            async let nextPicture = HallPicture.make(image)
            async let nextLight: HallFrameSample? = shouldUpdateLight ? HallFrameSample.make(image) : nil

            let (pic, sample) = await (nextPicture, nextLight)
            if let pic {
                self.picture = pic
            }
            if let sample {
                self.light = sample
            }
            self.isRendering = false

            if reachedEnd {
                self.isFinished = true
                self.displayLink?.invalidate()
                self.displayLink = nil
            }
        }
    }

    private func renderCanvasImage(at elapsed: TimeInterval) -> UIImage? {
        let view = CreditsCanvasView(
            elapsed: elapsed,
            summary: summary,
            timing: timing,
            content: content
        )
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
