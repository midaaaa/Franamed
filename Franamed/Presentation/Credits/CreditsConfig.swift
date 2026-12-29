//
//  CreditsConfig.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 29.12.2026.
//

import CoreGraphics
import Foundation

struct FadeCardTiming {
    var fadeIn: TimeInterval
    var hold: TimeInterval
    var fadeOut: TimeInterval
    var gapAfter: TimeInterval

    var activeDuration: TimeInterval { fadeIn + hold + fadeOut }
    var totalDuration: TimeInterval { activeDuration + gapAfter }

    func opacity(at localTime: TimeInterval) -> Double {
        guard localTime >= 0, localTime < activeDuration else { return 0 }
        if localTime < fadeIn {
            return smoothstep(localTime / max(fadeIn, 0.001))
        }
        if localTime < fadeIn + hold {
            return 1
        }
        let outTime = localTime - fadeIn - hold
        return 1 - smoothstep(outTime / max(fadeOut, 0.001))
    }

    private func smoothstep(_ t: Double) -> Double {
        let x = min(max(t, 0), 1)
        return x * x * (3 - 2 * x)
    }
}

struct CreditsTiming {
    var initialBlackHold: TimeInterval = 0.5
    var appIconCard = FadeCardTiming(fadeIn: 0.9, hold: 1.6, fadeOut: 0.9, gapAfter: 0.45)
    var creatorCard = FadeCardTiming(fadeIn: 0.9, hold: 2.0, fadeOut: 0.9, gapAfter: 0.55)

    var scrollSpeed: CGFloat = 54
    var scrollLeadIn: CGFloat = 20
    var textBlockSpacing: CGFloat = 68
    var logoSoloGap: CGFloat = 250
    var logoBetweenGap: CGFloat = 270
    var finalIconGap: CGFloat = 250

    var appIconStart: TimeInterval { initialBlackHold }
    var creatorStart: TimeInterval { appIconStart + appIconCard.totalDuration }
    var scrollStart: TimeInterval { creatorStart + creatorCard.totalDuration }
}

struct CreditsContent {
    var creatorRole = String(localized: "Created & Produced by")
    var creatorName = String(localized: "Dmitrii Filimonov")
    var directorRole = String(localized: "Creative Director")
    var directorName = String(localized: "Mustafa Natur")
    var moviesTitle = String(localized: "Credits.Movies", defaultValue: "Movies")
    var seriesTitle = String(localized: "Credits.Series", defaultValue: "Series")
    var framesTitle = String(localized: "Credits.Frames", defaultValue: "Frames")
    var dataProvidedByTitle = String(localized: "Data provided by")
    var poweredByTitle = String(localized: "Powered by")
}

enum CreditsLayout {
    static let canvasSize = CGSize(width: 960, height: 540)
    static let introIconSize: CGFloat = 200
    static let finalIconSize: CGFloat = 250
    static let tmdbLogoHeight: CGFloat = 36
    static let cloudflareLogoHeight: CGFloat = 80
    static let textBlockHeight: CGFloat = 78
}
