//
//  CreditsCanvasView.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 29.12.2026.
//

import SwiftUI

struct CreditsCanvasView: View {
    let elapsed: TimeInterval
    let summary: CatalogSummary?
    let timing: CreditsTiming
    let content: CreditsContent

    private var canvasHeight: CGFloat { CreditsLayout.canvasSize.height }
    private var centerY: CGFloat { canvasHeight / 2 }

    var body: some View {
        ZStack {
            Color.black

            appIconCard
            creatorCard
            scrollingRoll
        }
        .frame(width: CreditsLayout.canvasSize.width, height: canvasHeight)
        .clipped()
    }

    // MARK: Intro Cards

    @ViewBuilder
    private var appIconCard: some View {
        let opacity = timing.appIconCard.opacity(at: elapsed - timing.appIconStart)
        if opacity > 0 {
            CreditsAppIconTile(size: CreditsLayout.introIconSize)
                .opacity(opacity)
        }
    }

    @ViewBuilder
    private var creatorCard: some View {
        let opacity = timing.creatorCard.opacity(at: elapsed - timing.creatorStart)
        if opacity > 0 {
            CreditsRoleBlock(role: content.creatorRole, value: content.creatorName)
                .opacity(opacity)
        }
    }

    // MARK: Scrolling Roll

    @ViewBuilder
    private var scrollingRoll: some View {
        if elapsed >= timing.scrollStart {
            let scrollOffset = CGFloat(elapsed - timing.scrollStart) * timing.scrollSpeed
            let layout = Self.rollLayout(timing: timing)
            let rawFinalY = canvasHeight + timing.scrollLeadIn + layout.finalIconCenter - scrollOffset
            let finalY = max(rawFinalY, centerY)
            let rollTop = canvasHeight + timing.scrollLeadIn - scrollOffset

            Color.clear
                .frame(width: CreditsLayout.canvasSize.width, height: canvasHeight)
                .overlay(alignment: .top) {
                    VStack(spacing: 0) {
                        CreditsRoleBlock(role: content.directorRole, value: content.directorName)
                            .frame(height: CreditsLayout.textBlockHeight)

                        Spacer().frame(height: timing.textBlockSpacing)

                        CreditsRoleBlock(role: content.moviesTitle, value: moviesValue)
                            .frame(height: CreditsLayout.textBlockHeight)

                        Spacer().frame(height: timing.textBlockSpacing)

                        CreditsRoleBlock(role: content.seriesTitle, value: seriesValue)
                            .frame(height: CreditsLayout.textBlockHeight)

                        Spacer().frame(height: timing.textBlockSpacing)

                        CreditsRoleBlock(role: content.framesTitle, value: framesValue)
                            .frame(height: CreditsLayout.textBlockHeight)

                        Spacer().frame(height: timing.logoSoloGap)

                        CreditsLogoBlock(
                            title: content.dataProvidedByTitle,
                            imageName: "TMDB_logo",
                            imageHeight: CreditsLayout.tmdbLogoHeight
                        )
                        .frame(height: layout.tmdbBlockHeight)

                        Spacer().frame(height: timing.logoBetweenGap)

                        CreditsLogoBlock(
                            title: content.poweredByTitle,
                            imageName: "Cloudflare_logo",
                            imageHeight: CreditsLayout.cloudflareLogoHeight
                        )
                        .frame(height: layout.cloudflareBlockHeight)
                    }
                    .frame(width: CreditsLayout.canvasSize.width)
                    .fixedSize(horizontal: false, vertical: true)
                    .offset(y: rollTop)
                }
                .overlay {
                    CreditsAppIconTile(size: CreditsLayout.finalIconSize)
                        .position(x: CreditsLayout.canvasSize.width / 2, y: finalY)
                }
                .frame(width: CreditsLayout.canvasSize.width, height: canvasHeight)
                .clipped()
        }
    }

    private static func rollLayout(timing: CreditsTiming) -> RollLayout {
        let tmdbBlockHeight = CreditsLayout.tmdbLogoHeight + CreditsLogoBlock.headerHeight
        let cloudflareBlockHeight = CreditsLayout.cloudflareLogoHeight + CreditsLogoBlock.headerHeight
        let upperTextHeight = CreditsLayout.textBlockHeight * 4 + timing.textBlockSpacing * 3
        let beforeFinalIcon = upperTextHeight
            + timing.logoSoloGap
            + tmdbBlockHeight
            + timing.logoBetweenGap
            + cloudflareBlockHeight
            + timing.finalIconGap
        return RollLayout(
            tmdbBlockHeight: tmdbBlockHeight,
            cloudflareBlockHeight: cloudflareBlockHeight,
            finalIconCenter: beforeFinalIcon + CreditsLayout.finalIconSize / 2
        )
    }

    static func finishTime(timing: CreditsTiming) -> TimeInterval {
        let layout = rollLayout(timing: timing)
        let travel = CreditsLayout.canvasSize.height / 2 + timing.scrollLeadIn + layout.finalIconCenter
        return timing.scrollStart + TimeInterval(travel / max(timing.scrollSpeed, 1))
    }

    private var moviesValue: String {
        summary.map { "\($0.movies)" } ?? "…"
    }

    private var seriesValue: String {
        summary.map { "\($0.series)" } ?? "…"
    }

    private var framesValue: String {
        guard let summary else { return "…" }
        return summary.frames.map { "\($0)" } ?? "—"
    }
}

private struct RollLayout {
    let tmdbBlockHeight: CGFloat
    let cloudflareBlockHeight: CGFloat
    let finalIconCenter: CGFloat
}

// MARK: Subviews

private struct CreditsRoleBlock: View {
    let role: String
    let value: String

    var body: some View {
        VStack(spacing: 10) {
            Text(role.uppercased())
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .tracking(2.6)
                .foregroundStyle(.white.opacity(0.6))

            Text(value)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .multilineTextAlignment(.center)
    }
}

private struct CreditsLogoBlock: View {
    static let headerHeight: CGFloat = 34

    let title: String
    let imageName: String
    let imageHeight: CGFloat

    var body: some View {
        VStack(spacing: 14) {
            Text(title.uppercased())
                .font(.system(size: 13, weight: .semibold, design: .rounded))
                .tracking(2.4)
                .foregroundStyle(.white.opacity(0.55))

            Image(imageName)
                .resizable()
                .scaledToFit()
                .frame(height: imageHeight)
        }
    }
}

private struct CreditsAppIconTile: View {
    let size: CGFloat

    var body: some View {
        Image("icon-Dark")
            .resizable()
            .interpolation(.high)
            .antialiased(true)
            .frame(width: size, height: size)
    }
}
