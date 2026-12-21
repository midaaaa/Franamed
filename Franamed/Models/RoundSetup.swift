//
//  RoundSetup.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 26.08.2026.
//

import Foundation

struct RoundSetup: Hashable, Codable {
    var filters = MediaFilters()
    var frameCount = 6
    var shuffle = ShuffleMode.smart
}
