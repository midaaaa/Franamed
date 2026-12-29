//
//  RoundBackground.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 25.09.2026.
//

import SwiftUI

struct RoundBackground: View {
    let light: HallFrameSample
    let frameHeight: CGFloat
    let frameMidX: CGFloat
    let picture: HallPicture?
    let isWaiting: Bool
    let phone: HallPhone
    let isProtected: Bool
    let preloadsCaptureBackdrop: Bool
    let showsCaptureBanner: Bool
    let coordinateSpace: String

    @Environment(\.displayScale) private var displayScale
    @AppStorage(DebugSettings.phoneAimKey) private var phoneAim = Double(HallPhone.Settings().aim)
    @AppStorage(DebugSettings.phoneWidthKey) private var phoneWidth = Double(HallPhone.Settings().width)
    @AppStorage(DebugSettings.phonePortraitKey) private var isPhonePortrait = HallPhone.Settings().isPortrait
    @AppStorage(DebugSettings.phoneSlowFinderKey) private var slowFinder = HallPhone.Settings().slowFinder
    @AppStorage(DebugSettings.phoneBloomKey) private var phoneBloom = Double(HallPhone.Settings().bloom)
    @AppStorage(DebugSettings.screenBloomKey) private var screenBloom = Double(HallPhone.Settings().screenBloom)
    @AppStorage(DebugSettings.phoneGridKey) private var showsGrid = HallPhone.Settings().showsGrid
    @AppStorage(DebugSettings.phoneWideKey) private var isWide = HallPhone.Settings().isWide
    @AppStorage(DebugSettings.phoneColorKey) private var color = HallPhoneColor.custom
    @State private var backdrop: (key: BackdropKey, image: UIImage)?

    var body: some View {
        GeometryReader { proxy in
            let bounds = proxy.frame(in: .named(coordinateSpace))
            let origin = bounds.minY
            let midX = frameMidX - bounds.minX
            ZStack(alignment: .topLeading) {
                if isProtected || preloadsCaptureBackdrop {
                    captureLayer(size: proxy.size, origin: origin, midX: midX)
                        .opacity(isProtected ? 1 : 0)
                }
                ProtectedContent(isProtected: isProtected) {
                    liveLayer(size: proxy.size, origin: origin, midX: midX)
                }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onChange(of: phoneSettings, initial: true) { _, settings in phone.settings = settings }
        .task {
            for isTurned in [!isPhonePortrait, isPhonePortrait] {
                for isWide in [false, true] {
                    for scale in HallPhone.Settings.zoomStops {
                        let key = HallPhoneChrome.Key(isWide: isWide, scale: scale, isTurned: isTurned)
                        if let picture = await HallPhoneChrome.picture(for: key) { phone.setChrome(picture, for: key) }
                    }
                }
            }
        }
    }

    private var phoneSettings: HallPhone.Settings {
        HallPhone.Settings(aim: Float(phoneAim), width: Float(phoneWidth),
                           isPortrait: isPhonePortrait, showsGrid: showsGrid,
                           isWide: isWide, color: HallPhoneColor.vector(color),
                           slowFinder: slowFinder, bloom: Float(phoneBloom),
                           screenBloom: Float(screenBloom))
    }

    private func liveLayer(size: CGSize, origin: CGFloat, midX: CGFloat) -> some View {
        LiveHallView(sample: light, scene: HallScene(), size: size,
                     frameTop: -origin, frameBottom: frameHeight - origin, frameMidX: midX, picture: picture,
                     isWaiting: isWaiting, phone: phone)
    }

    private func captureLayer(size: CGSize, origin: CGFloat, midX: CGFloat) -> some View {
        let key = BackdropKey(size: size, origin: origin, midX: midX, frameHeight: frameHeight,
                              light: (showsCaptureBanner || preloadsCaptureBackdrop) ? nil : light)
        return Group {
            if let backdrop, backdrop.key == key {
                Image(uiImage: backdrop.image)
                    .resizable()
                    .frame(width: size.width, height: size.height)
            } else {
                Color.black
            }
        }
        .task(id: key) { await renderBackdrop(key) }
    }

    private func renderBackdrop(_ key: BackdropKey) async {
        guard backdrop?.key != key,
              let hall = await HallSnapshot.image(sample: key.light ?? CaptureWarningBanner.hallLight,
                                                  scene: HallScene(), size: key.size, frameTop: -key.origin,
                                                  frameBottom: frameHeight - key.origin, frameMidX: key.midX,
                                                  scale: displayScale)
        else { return }
        let renderer = ImageRenderer(content: backdropContent(hall: hall, size: key.size, origin: key.origin))
        renderer.scale = displayScale
        if let image = renderer.uiImage { backdrop = (key, image) }
    }

    private func backdropContent(hall: UIImage, size: CGSize, origin: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Image(uiImage: hall)
                .resizable()
                .frame(width: size.width, height: size.height)
            if showsCaptureBanner || preloadsCaptureBackdrop {
                CaptureWarningBanner()
                    .frame(width: size.width, height: frameHeight)
                    .offset(y: -origin)
            }
        }
    }
}

private struct BackdropKey: Equatable {
    let size: CGSize
    let origin: CGFloat
    let midX: CGFloat
    let frameHeight: CGFloat
    let light: HallFrameSample?
}
