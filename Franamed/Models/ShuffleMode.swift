//
//  ShuffleMode.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 07.10.2026.
//

import Foundation

enum ShuffleMode: String, Hashable, CaseIterable, Codable {
    case smart
    case random

    var summary: String {
        switch self {
        case .smart: String(localized: "New ones first, then older ones.")
        case .random: String(localized: "Off — any match, including played.")
        }
    }
}
