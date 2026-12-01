//
//  CacheLifetime.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 01.12.2026.
//

import Foundation

enum CacheLifetime {
    static func isExpired(_ fetchedAt: Date, at now: Date = .now) -> Bool {
        guard let cutoff = Calendar.current.date(byAdding: .month, value: -6, to: now) else { return true }
        return fetchedAt <= cutoff
    }
}
