//
//  PvPTicketFlip.swift
//  Franamed
//
//  Created by Claude on 22.11.2026.
//

import Combine
import Metal
import SwiftUI

/// One turn of the PvP ticket. At rest the ticket is plain SwiftUI; for the turn both faces are
/// snapshotted and handed to the same Metal renderer the result stub turns in, with the edge traced
/// along the whole ticket outline (notches included) in the dark stub's paper colour.
@MainActor
final class PvPTicketTurn: ObservableObject, Identifiable {
    let id = UUID()
    let engine = FlipEngine()
    let front: MTLTexture
    let back: MTLTexture
    let target: PvPRoomKind
    /// The canvas has put its first frame on screen; until then the live face stays visible.
    @Published private(set) var isDrawn = false

    func markDrawn() {
        guard !isDrawn else { return }
        isDrawn = true
    }

    init(front: MTLTexture, back: MTLTexture, target: PvPRoomKind) {
        self.front = front
        self.back = back
        self.target = target
    }
}

/// Snapshots of the two faces, kept warm so a tap turns the ticket on the very next frame.
@MainActor
final class PvPTicketFaceCache {
    private var images: [String: MTLTexture] = [:]
    private var order: [String] = []

    func texture(key: String, render: () -> MTLTexture?) -> MTLTexture? {
        if let cached = images[key] { return cached }
        guard let texture = render() else { return nil }
        images[key] = texture
        order.append(key)
        if order.count > 6 { images[order.removeFirst()] = nil }
        return texture
    }

    func has(_ key: String) -> Bool { images[key] != nil }
}

struct PvPTicketTurnCanvas: View {
    @ObservedObject var turn: PvPTicketTurn
    let size: CGSize
    let outline: FlipOutline
    let edgeStyle: TicketEdgeStyle

    var body: some View {
        let padding = max(FlipLook.canvasPadding(forStubWidth: size.width), size.height * 0.14)
        FlipRenderer(engine: turn.engine, frontTexture: turn.front, backTexture: turn.back, stubSize: size,
                     edgeStyle: edgeStyle, lighting: .neutral, tilt: 0, isProtected: false,
                     paperCore: TicketInk.stub(for: .tv).core, providesSnapshot: false, outline: outline)
            .frame(width: size.width + padding * 2, height: size.height + padding * 2)
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
    }
}
