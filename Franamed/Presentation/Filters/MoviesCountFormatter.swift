//
//  MoviesCountFormatter.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 19.08.2026.
//

import Foundation

enum MoviesCountFormatter {
    private static let maxReachablePages = 500
    private static let resultsPerPage = 20
    static let maxReachableResults = maxReachablePages * resultsPerPage

    static func applyButtonTitle(for resultsCount: Int?, mediaType: MediaType, hasChanges: Bool) -> String {
        guard let resultsCount else {
            return hasChanges ? String(localized: "Apply") : String(localized: "Found")
        }

        let cappedCount = min(resultsCount, maxReachableResults)
        guard cappedCount > 0 else {
            return String(localized: "Nothing found")
        }

        if cappedCount >= maxReachableResults {
            let maxText = "\(maxReachableResults.formatted())+"
            if hasChanges {
                return switch mediaType {
                case .movie: String(localized: "Apply (~\(maxText) movies)")
                case .tv: String(localized: "Apply (~\(maxText) series)")
                }
            }
            return switch mediaType {
            case .movie: String(localized: "Found ~\(maxText) movies")
            case .tv: String(localized: "Found ~\(maxText) series")
            }
        }

        if hasChanges {
            return switch mediaType {
            case .movie: String(localized: "Apply (~\(cappedCount) movies)")
            case .tv: String(localized: "Apply (~\(cappedCount) series)")
            }
        }

        return switch mediaType {
        case .movie: String(localized: "Found ~\(cappedCount) movies")
        case .tv: String(localized: "Found ~\(cappedCount) series")
        }
    }
}
