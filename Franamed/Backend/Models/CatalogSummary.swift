//
//  CatalogSummary.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 29.12.2026.
//

import Foundation

struct CatalogSummary: Codable, Sendable, Equatable {
    let movies: Int
    let series: Int
    let titles: Int
    let frames: Int?
}
