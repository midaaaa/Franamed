//
//  FlipCanvas.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 22.09.2026.
//

import SwiftUI
import MetalKit
import Combine

@MainActor
final class FlipFaces: ObservableObject {
    @Published private(set) var frontTexture: MTLTexture?
    @Published private(set) var backTexture: MTLTexture?
    @Published private(set) var frontImage: UIImage?
    @Published private(set) var backImage: UIImage?

    func capture(front: some View, back: some View, scale: CGFloat) {
        if let image = TicketSnapshot.image(of: front, scale: scale) {
            frontTexture = TicketSnapshot.texture(from: image) ?? frontTexture
            frontImage = UIImage(cgImage: image, scale: scale, orientation: .up)
        }
        if let image = TicketSnapshot.image(of: back, scale: scale) {
            backTexture = TicketSnapshot.texture(from: image) ?? backTexture
            backImage = UIImage(cgImage: image, scale: scale, orientation: .up)
        }
    }
}

struct FlipCanvas: View {
    let engine: FlipEngine
    @ObservedObject var faces: FlipFaces
    let size: CGSize
    let edgeStyle: TicketEdgeStyle
    let lighting: FlipLighting
    let isProtected: Bool
    var providesSnapshot = true

    @Environment(\.flipTilt) private var tilt
    @Environment(\.flipTear) private var tear
    @Environment(\.flipTearSnaps) private var snapsTear
    @Environment(\.flipPaperCore) private var paperCore
    @Environment(\.flipPaperIsPrint) private var paperIsPrint

    var body: some View {
        FlipRenderer(
            engine: engine,
            frontTexture: faces.frontTexture,
            backTexture: faces.backTexture,
            stubSize: size,
            edgeStyle: edgeStyle,
            lighting: lighting,
            tilt: tilt,
            isProtected: isProtected,
            tear: tear,
            snapsTear: snapsTear,
            paperCore: paperCore,
            paperIsPrint: paperIsPrint,
            providesSnapshot: providesSnapshot
        )
        .frame(width: size.width + FlipLook.canvasPadding(forStubWidth: size.width) * 2,
               height: size.height + FlipLook.canvasPadding(forStubWidth: size.width) * 2)
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }
}
