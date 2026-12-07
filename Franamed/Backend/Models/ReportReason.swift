//
//  ReportReason.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 30.08.2026.
//

import Foundation

enum ReportReason: String, Codable, Sendable, CaseIterable, Identifiable {
    case poster
    case notAFrame = "not_a_frame"
    case badQuality = "bad_quality"
    case unclear

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .poster: String(localized: "It's a poster")
        case .notAFrame: String(localized: "Not a frame from the title")
        case .badQuality: String(localized: "Poor quality")
        case .unclear: String(localized: "Unclear what's in the frame")
        }
    }
}
