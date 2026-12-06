//
//  HallOverlay.swift
//  Franamed
//
//  Created by Claude on 22.11.2026.
//

import Combine
import CoreGraphics
import Foundation
import simd

/// What SwiftUI layers drawn over the Metal hall need from the frame that was just drawn:
/// how far the head sways (so things on the seats move with the seats) and where the phone is
/// (so they can slip under it instead of floating over it).
final class HallOverlay: ObservableObject, @unchecked Sendable {
    /// The eye's sway in metres, as the hall camera used it.
    @MainActor @Published private(set) var sway: SIMD2<Float> = .zero
    /// The phone's silhouette in the hall view's points: both faces, so its thickness is covered too.
    @MainActor @Published private(set) var phone: [[CGPoint]] = []

    private let lock = NSLock()
    private var lastSway: SIMD2<Float> = .zero
    private var lastPhone: [[CGPoint]] = []
    private var isScheduled = false

    private static let swayStep: Float = 0.0004
    private static let phoneStep: CGFloat = 0.5

    /// Called from the render thread after each drawn frame; only real changes reach the main thread,
    /// at most once per main-thread turn.
    func update(sway: SIMD2<Float>, phone: [[CGPoint]]) {
        let shouldSchedule = lock.withLock { () -> Bool in
            let swayMoved = simd_length(sway - lastSway) > Self.swayStep
            let phoneMoved = !Self.same(phone, lastPhone)
            guard swayMoved || phoneMoved else { return false }
            lastSway = sway
            lastPhone = phone
            guard !isScheduled else { return false }
            isScheduled = true
            return true
        }
        guard shouldSchedule else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            let (sway, phone) = self.lock.withLock { () -> (SIMD2<Float>, [[CGPoint]]) in
                self.isScheduled = false
                return (self.lastSway, self.lastPhone)
            }
            MainActor.assumeIsolated {
                if self.sway != sway { self.sway = sway }
                if !Self.same(self.phone, phone) { self.phone = phone }
            }
        }
    }

    private static func same(_ a: [[CGPoint]], _ b: [[CGPoint]]) -> Bool {
        guard a.count == b.count else { return false }
        for (left, right) in zip(a, b) {
            guard left.count == right.count else { return false }
            for (p, q) in zip(left, right) where abs(p.x - q.x) > phoneStep || abs(p.y - q.y) > phoneStep {
                return false
            }
        }
        return true
    }
}

extension HallPhoneDraw {
    /// The phone's outline on screen, in the same points the phone's hit-testing uses:
    /// the front and back face, each a quad projected exactly as the phone shader projects it.
    func silhouette(pixelScale s: Float) -> [[CGPoint]] {
        let a = args
        let distance = a.center.z
        let focal = a.stage.z
        guard distance > 0, focal > 0, s > 0 else { return [] }
        let metersPerPixel = distance / focal
        let offset = SIMD2(a.center.x - a.stage.x, -(a.center.y - a.stage.y)) * metersPerPixel
        let right = SIMD3(a.right.x, a.right.y, a.right.z)
        let up = SIMD3(a.up.x, a.up.y, a.up.z)
        let back = SIMD3(a.back.x, a.back.y, a.back.z)
        let half = SIMD2(a.face.x, a.face.y) / 2
        let corners: [SIMD2<Float>] = [SIMD2(-half.x, -half.y), SIMD2(half.x, -half.y),
                                       SIMD2(half.x, half.y), SIMD2(-half.x, half.y)]
        return [a.view.w * 0.5, -a.view.w * 0.5].map { depth in
            corners.map { delta in
                let local = SIMD2(delta.x, -delta.y) * metersPerPixel
                let p = SIMD3(offset.x, offset.y, -distance) + right * local.x + up * local.y + back * depth
                let w = max(-p.z, 0.001)
                let pixel = SIMD2(a.stage.x + focal * p.x / w, a.stage.y - focal * p.y / w)
                let point = pixel / s + layout.origin
                return CGPoint(x: CGFloat(point.x), y: CGFloat(point.y))
            }
        }
    }
}
