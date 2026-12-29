//
//  CreditsView.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 29.12.2026.
//

import SwiftUI

struct CreditsView: View {
    let mediaFacade: MediaFacadeProtocol

    @StateObject private var model = CreditsModel()
    @State private var phone = HallPhone()
    @AppStorage(DebugSettings.phonePortraitKey) private var isPhonePortrait = HallPhone.Settings().isPortrait
    @State private var frameHeight: CGFloat = 0
    @State private var frameMidX: CGFloat = 0
    @State private var frameWidth: CGFloat = 0
    @Environment(\.windowGeometry) private var window

    private nonisolated static let backgroundSpace = "creditsBackground"
    private static let frameMaxHeightShare: CGFloat = 0.45

    private var frameMaxWidth: CGFloat {
        guard window.size.height > 0 else { return .infinity }
        return window.size.height * Self.frameMaxHeightShare * 16 / 9
    }

    private var centerShift: CGFloat {
        let insets = window.safeAreaInsets
        let safeWidth = window.size.width - insets.leading - insets.trailing
        return window.shiftToCenter(fromMidX: insets.leading + safeWidth / 2,
                                    room: (safeWidth - frameWidth) / 2)
    }

    var body: some View {
        VStack(spacing: 0) {
            FrameView(maxWidth: frameMaxWidth)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { frameWidth = $0 }
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { frameHeight = $0 }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.backgroundSpace)).midX } action: {
                    frameMidX = $0
                }
                .layoutPriority(1)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .offset(x: centerShift)
        .overlay {
            HallPhoneSurface(phone: phone, frameHeight: frameHeight, frameMidX: frameMidX,
                             onToggleOrientation: { isPhonePortrait.toggle() },
                             onTapPrevious: {},
                             onTapNext: {})
        }
        .background {
            if frameHeight > 0 {
                RoundBackground(light: model.light,
                                frameHeight: frameHeight, frameMidX: frameMidX,
                                picture: model.picture,
                                isWaiting: false,
                                phone: phone,
                                isProtected: false,
                                preloadsCaptureBackdrop: false,
                                showsCaptureBanner: false,
                                coordinateSpace: Self.backgroundSpace)
            }
        }
        .coordinateSpace(.named(Self.backgroundSpace))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { model.start(mediaFacade: mediaFacade) }
        .onDisappear { model.stop() }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        CreditsView(mediaFacade: PreviewMediaFacade())
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {} label: {
                        Image(systemName: "xmark")
                    }
                }
            }
    }
    .ignoresSafeArea()
}
#endif
