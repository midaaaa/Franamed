//
//  FlipEdge.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 22.09.2026.
//

import SwiftUI

enum FlipEdge {
    typealias Vertex = EdgeOutline.Vertex
    typealias Outline = EdgeOutline.Outline

    static func outline(size: CGSize, edgeStyle: TicketEdgeStyle, edge: TearEdge) -> Outline {
        guard size.width > 1, size.height > 1 else { return Outline() }

        let shape = ResultStubShape(edgeStyle: edgeStyle, mirrored: true, edge: edge)
        let rect = CGRect(origin: .zero, size: size)
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)

        return EdgeOutline.outline(of: shape.path(in: rect).cgPath) {
            CGPoint(x: $0.x - centre.x, y: $0.y - centre.y)
        }
    }

    /// The paper edge of any other silhouette, e.g. the whole main-screen ticket with its notches.
    static func outline(size: CGSize, custom: FlipOutline) -> Outline {
        guard size.width > 1, size.height > 1 else { return Outline() }
        let rect = CGRect(origin: .zero, size: size)
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        return EdgeOutline.outline(of: custom.path(rect).cgPath) {
            CGPoint(x: $0.x - centre.x, y: $0.y - centre.y)
        }
    }
}

/// A silhouette for the flip's paper edge other than the result stub's.
struct FlipOutline: Equatable {
    let key: AnyHashable
    let path: (CGRect) -> Path

    static func == (lhs: FlipOutline, rhs: FlipOutline) -> Bool { lhs.key == rhs.key }
}
