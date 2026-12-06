//
//  StubVisibility.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 29.08.2026.
//

import SwiftUI

struct StubVisibility: ViewModifier {
    @Environment(\.ticketStubIsAway) private var isAway
    @Environment(\.ticketStubIsSnapshot) private var isSnapshot
    let isHidden: Bool

    func body(content: Content) -> some View {
        content.opacity(!isSnapshot && (isAway || isHidden) ? 0 : 1)
    }
}

extension EnvironmentValues {
    @Entry var ticketStubIsAway = false
    @Entry var ticketStubIsSnapshot = false
    /// The tear engine is flattening the ticket with `drawingGroup`: UIKit-backed controls (menus,
    /// text fields, paste buttons) can't be drawn there and must swap for plain look-alikes.
    @Entry var ticketContentIsFlat = false
}
