//
//  PvPInkPrint.swift
//  Franamed
//
//  Created by Claude on 22.11.2026.
//

import SwiftUI

/// Content printed onto the ticket: a soft-edged band of ink sweeps left to right, still slightly wet
/// (blurred) at its head and settling as it dries. Removal lifts the old ink the same way, quicker.
struct PvPInkSweep: ViewModifier, Animatable {
    /// 0 — nothing printed, 1 — fully printed.
    var progress: Double
    /// Lifting ink away: the left side clears first instead of printing first.
    var isLifting = false

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    private static let band = 0.35

    func body(content: Content) -> some View {
        let stops: [Gradient.Stop]
        if isLifting {
            // The left side clears first: clear up to the band, ink after it.
            let edge = (1 - progress) * (1 + Self.band)
            stops = [.init(color: .clear, location: clamp(edge - Self.band)), .init(color: .black, location: clamp(edge))]
        } else {
            let head = progress * (1 + Self.band)
            stops = [.init(color: .black, location: clamp(head - Self.band)), .init(color: .clear, location: clamp(head))]
        }
        return content
            .blur(radius: 1.6 * (1 - progress))
            .mask {
                LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing)
                    .padding(.horizontal, -2)
                    .padding(.vertical, -40)
            }
    }

    private func clamp(_ value: Double) -> Double { min(max(value, 0), 1) }
}

extension AnyTransition {
    /// New content prints in after the old has lifted.
    static func pvpPrint(_ style: PvPPrintStyle, reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity.animation(.easeInOut(duration: 0.25)) }
        switch style {
        case .ink:
            return .asymmetric(
                insertion: .modifier(active: PvPInkSweep(progress: 0), identity: PvPInkSweep(progress: 1))
                    .animation(.easeOut(duration: 0.62).delay(0.22)),
                removal: .modifier(active: PvPInkSweep(progress: 0, isLifting: true),
                                   identity: PvPInkSweep(progress: 1, isLifting: true))
                    .animation(.easeIn(duration: 0.26))
            )
        case .blur:
            return .asymmetric(
                insertion: AnyTransition(.blurReplace).animation(.smooth(duration: 0.45).delay(0.12)),
                removal: AnyTransition(.blurReplace).animation(.smooth(duration: 0.28))
            )
        }
    }
}

/// Prints `content` again whenever `key` changes.
struct PvPPrinted<Key: Hashable, Content: View>: View {
    let key: Key
    @ViewBuilder let content: Content

    @AppStorage(PvPPrintStyle.storageKey) private var style = PvPPrintStyle.ink.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            content
                .id(key)
                .transition(.pvpPrint(PvPPrintStyle(rawValue: style) ?? .ink, reduceMotion: reduceMotion))
        }
        .animation(.default, value: key)
    }
}
