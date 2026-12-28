//
//  RoundErrorBanner.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 24.12.2026.
//

import SwiftUI

enum RoundErrorKind: Equatable {
    case noInternet
    case vpnRequired
    case noMatches
    case generic(String)

    init(error: Error, source: RoundSource) {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .dataNotAllowed, .internationalRoamingOff:
                self = .noInternet
                return
            case .networkConnectionLost, .timedOut, .cannotConnectToHost, .cannotFindHost, .dnsLookupFailed,
                 .secureConnectionFailed, .serverCertificateUntrusted, .cannotLoadFromNetwork,
                 .badServerResponse, .zeroByteResource, .cannotDecodeRawData, .cannotDecodeContentData:
                self = .vpnRequired
                return
            default:
                break
            }
        }

        if error is DecodingError, source == .tmdb {
            self = .vpnRequired
            return
        }

        if error is CuratedRoundError {
            self = .noMatches
            return
        }

        if let tmdbError = error as? TMDBError {
            switch tmdbError {
            case .emptyResults, .noSuitableMovieFound:
                self = .noMatches
                return
            case .httpError, .invalidResponse:
                self = source == .tmdb ? .vpnRequired : .generic(tmdbError.localizedDescription)
                return
            }
        }

        if let backendError = error as? BackendError, backendError.isPoolExhausted || backendError.isNotPlayable {
            self = .noMatches
            return
        }

        self = .generic(error.localizedDescription)
    }

    var symbol: String {
        switch self {
        case .noInternet: "wifi.slash"
        case .vpnRequired: "network.slash"
        case .noMatches: "magnifyingglass"
        case .generic: "exclamationmark.triangle"
        }
    }

    var accentColor: Color {
        switch self {
        case .noInternet, .vpnRequired, .generic: Color(red: 0.89, green: 0.29, blue: 0.29)
        case .noMatches: .white
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .noInternet: "No internet connection"
        case .vpnRequired: "Couldn't reach TMDB"
        case .noMatches: "Nothing found"
        case .generic: "Couldn't load round"
        }
    }

    var subtitle: Text {
        switch self {
        case .noInternet: Text("Check your connection and try again")
        case .vpnRequired: Text("Try turning on a VPN and retry")
        case .noMatches: Text("Try changing filters or retry")
        case let .generic(detail):
            detail.isEmpty ? Text("Try again later") : Text(detail)
        }
    }
}

struct RoundErrorBanner: View {
    let kind: RoundErrorKind

    private static let renderSize = CGSize(width: 400, height: 225)

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: kind.symbol)
                .font(.system(size: 34))
                .symbolRenderingMode(.palette)
                .foregroundStyle(kind.accentColor, .white)
            VStack(spacing: 4) {
                Text(kind.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white)
                kind.subtitle
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
                    .lineLimit(2)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @MainActor
    func hallContent(size: CGSize, displayScale: CGFloat) async -> (light: HallFrameSample, picture: HallPicture?) {
        let targetSize = size.width > 0 && size.height > 0 ? size : Self.renderSize
        let renderer = ImageRenderer(content: frame(width: targetSize.width, height: targetSize.height).background(.black))
        renderer.scale = max(displayScale, 2)
        guard let image = renderer.uiImage else { return (.dark, nil) }
        async let light = HallFrameSample.make(image)
        async let picture = HallPicture.make(image)
        return await (light ?? .dark, picture)
    }
}

#if DEBUG
#Preview("No internet") {
    RoundErrorBanner(kind: .noInternet)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .background(.black)
}

#Preview("VPN required") {
    RoundErrorBanner(kind: .vpnRequired)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .background(.black)
}

#Preview("Nothing found") {
    RoundErrorBanner(kind: .noMatches)
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .background(.black)
}
#endif
