//
//  TicketView.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 14.08.2026.
//

import SwiftUI

struct TicketView: View {
    @StateObject private var viewModel: TicketViewModel
    @StateObject private var playlists = PlaylistsViewModel()
    @StateObject private var pvp = PvPTicketModel.forApp()
    @ObservedObject var coordinator: AppCoordinator

    @Environment(\.displayScale) private var displayScale
    @Environment(\.windowGeometry) private var window

    private var pixelGrid: PixelGrid { PixelGrid(displayScale: displayScale) }

    @State private var filtersSheetMediaType: MediaType?
    @State private var playlistSheet: PlaylistSheetRoute?
    @State private var isShowingProfile = false
    @State private var isRoundDismissLocked = false
    @State private var stubReturnToken = 0
    @State private var isCardLocked = false
    @State private var isStubAway = false
    @State private var isHealingStub = false
    @State private var tearSeeds = TicketTearSeeds()
    @State private var tornTicket: (mode: TicketGameMode, mediaType: MediaType)?

    @State private var cardOffset: CGSize = .zero
    @State private var containerFrame: CGRect = .zero
    @State private var cardSize: CGSize = .zero
    @State private var cardTilt: Double = 0
    @State private var cardScale: CGFloat = 1
    @State private var hidesStub = false
    @State private var isTransitioning = false
    @State private var isRasterized = false
    @State private var isDraggingCard = false
    @State private var isStubResumable = false
    @State private var hasVerticalToolbar = false
    @State private var keyboardTop: CGFloat?
    @State private var isConfirmingPvPLeave = false
    @State private var didNudgeRoomSwipe = false
    @AppStorage(PvPRoomSwipe.storageKey) private var pvpRoomSwipe = PvPRoomSwipe.rubberBand.rawValue

    @AppStorage(TicketEdgeStyle.storageKey) private var hasScallops = false

    @Namespace private var posterZoom
    @Namespace private var filtersZoom

    init(coordinator: AppCoordinator, mediaFacade: MediaFacadeProtocol) {
        self.coordinator = coordinator
        _viewModel = StateObject(wrappedValue: TicketViewModel(mediaFacade: mediaFacade))
    }

    var body: some View {
        NavigationStack(path: $coordinator.gamePath) {
            cardLayer
                .environment(\.posterTiltIsCovered, isTicketCovered)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    #if DEBUG
                    if viewModel.mode == .pvp {
                        ToolbarItem(placement: .topBarLeading) { PvPTicketOptionsMenu() }
                    }
                    #endif
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            isShowingProfile = true
                        } label: {
                            Image(systemName: "person.crop.circle")
                        }
                    }
                }
                .confirmationDialog(pvp.kind == .duel ? "Выйти из дуэли?" : "Выйти из комнаты?",
                                    isPresented: $isConfirmingPvPLeave, titleVisibility: .visible) {
                    Button("Выйти", role: .destructive) { Task { await pvp.leave() } }
                }
                .onChange(of: pvp.roomSettings?.mediaType) { _, media in
                    guard let media else { return }
                    flyToPvPRoom(media)
                }
                .onChange(of: coordinator.presentedRound) { _, round in
                    guard round == nil else { return }
                    scheduleStubReturn()
                }
                .fullScreenCover(item: $coordinator.presentedRound, onDismiss: refreshPlayedPlaylist) { mediaType in
                    RoundNavigation {
                        RoundView(
                            mediaFacade: viewModel.mediaFacade,
                            mediaType: mediaType,
                            mode: viewModel.mode,
                            filters: viewModel.setup(for: mediaType).filters,
                            frameCount: viewModel.setup(for: mediaType).frameCount,
                            shuffle: viewModel.setup(for: mediaType).shuffle,
                            playlists: playlists,
                            playlistID: viewModel.mode == .collection ? playlists.selectedID(for: mediaType) : nil,
                            ticketSeed: tearSeed,
                            isDismissLocked: $isRoundDismissLocked,
                            onPlaylistEmpty: {
                                Task {
                                    await playlists.reloadPlayable()
                                    coordinator.dismissRound()
                                }
                            }
                        )
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button {
                                    coordinator.dismissRound()
                                } label: {
                                    Image(systemName: "xmark")
                                }
                                .keyboardShortcut(.cancelAction)
                            }
                        }
                    }
                    .ignoresSafeArea()
                    .interactiveDismissDisabled(isRoundDismissLocked)
                    .environment(\.resultStubWidth, ticketWidth)
                    .navigationTransition(.zoom(sourceID: mediaType, in: posterZoom))
                }
                .onChange(of: coordinator.pendingPvPCode, initial: true) { _, code in
                    guard let code else { return }
                    coordinator.pendingPvPCode = nil
                    if viewModel.mode != .pvp { viewModel.select(mode: .pvp) }
                    Task { await pvp.join(code: code) }
                }
                .fullScreenCover(isPresented: isPvPMatchPresented) {
                    if let room = pvp.room {
                        PvPRoomView(viewModel: room, mediaFacade: viewModel.mediaFacade) {
                            pvp.close()
                        }
                        .environment(\.resultStubWidth, ticketWidth)
                    }
                }
                .sheet(isPresented: $isShowingProfile) {
                    ProfileSheet(mediaFacade: viewModel.mediaFacade)
                }
                .sheet(item: $filtersSheetMediaType) { mediaType in
                    RoundFiltersView(
                        mediaFacade: viewModel.mediaFacade,
                        source: viewModel.mode.roundSource,
                        mediaType: mediaType,
                        setup: viewModel.setup(for: mediaType),
                        onPlayOptionsChange: { frameCount, shuffle in
                            var setup = viewModel.setup(for: mediaType)
                            setup.frameCount = frameCount
                            setup.shuffle = shuffle
                            viewModel.saveSetup(setup, for: mediaType)
                        }
                    ) { newSetup in
                        viewModel.saveSetup(newSetup, for: mediaType)
                    }
                    .navigationTransition(.zoom(sourceID: mediaType, in: filtersZoom))
                }
                .sheet(item: $playlistSheet, onDismiss: playlists.markOpenedSeen) { route in
                    PlaylistPickerSheet(playlists: playlists, mediaType: route.mediaType, openedID: route.openedID) {
                        playlistSheet = nil
                    }
                    .ignoresSafeArea()
                    .presentationSizing(.page)
                    .task { await playlists.load() }
                    .navigationTransition(.zoom(sourceID: route.mediaType, in: route.fromPoster ? posterZoom : filtersZoom))
                }
        }
    }

    private var isTicketCovered: Bool {
        coordinator.presentedRound != nil || pvp.isInMatch || playlistSheet != nil || isShowingProfile || filtersSheetMediaType != nil
    }

    /// The lobby lives on the ticket; only the match is presented over it.
    private var isPvPMatchPresented: Binding<Bool> {
        Binding { pvp.isInMatch && pvp.room != nil } set: { presented in
            if !presented, pvp.isInMatch { pvp.close() }
        }
    }

    private func refreshPlayedPlaylist() {
        guard viewModel.mode == .collection else { return }
        Task { await playlists.reloadProgress() }
    }

    // MARK: Card cardLayer

    private var cardLayer: some View {
        GeometryReader { geo in
            let width = pixelGrid.evenAligned(TicketStyle.cardWidth(in: geo.size, edgeStyle: edgeStyle))
            let posterHeight = pixelGrid.evenAligned(width * TicketStyle.posterAspectRatio)
            let cardHeight = posterHeight + TicketStubMetrics.height(width: width, edgeStyle: edgeStyle)
            let centerY = Self.cardCenterY(containerHeight: geo.size.height, cardHeight: cardHeight,
                                           lift: centerLift(containerMidY: geo.frame(in: .global).midY))
            let shiftX = centerShift(containerMidX: geo.frame(in: .global).midX, room: (geo.size.width - width) / 2)
            let overscan = pixelGrid.aligned(max(geo.size.width - width + abs(shiftX) * 2, geo.size.height - cardHeight) / 2
                                             + Self.tearOverscanMargin, rule: .up)

            cardView(width: width, posterHeight: posterHeight, tearOverscan: overscan)
                .frame(width: width)
                .position(x: pixelGrid.snapped(geo.size.width / 2 + shiftX), y: pixelGrid.snapped(centerY))
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { containerFrame = $0 }
        }
        .ignoresSafeArea(.keyboard)
        .readsVerticalToolbar($hasVerticalToolbar)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            keyboardTop = frame.minY < window.size.height ? frame.minY : nil
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardTop = nil
        }
        .task { await viewModel.loadGenreNames() }
        .task { await PvPTicketStyle.prepareShaders() }
        .task { TicketSounds.shared.prepare() }
        .task { await playlists.load() }
    }

    private func cardView(width: CGFloat, posterHeight: CGFloat, tearOverscan: CGFloat) -> some View {
        let isInteractive = !isTransitioning && !isCardLocked && !isStubAway

        return cardFace(width: width, posterHeight: posterHeight, tearOverscan: tearOverscan)
        .allowsHitTesting(isInteractive)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { cardSize = $0 }
        .offset(cardOffset)
        .offset(y: keyboardLift)
        .animation(.smooth(duration: 0.3), value: keyboardLift)
        .rotationEffect(.degrees(cardTilt), anchor: .bottom)
        .posterSwipeTurn(degrees: cardTilt)
        .scaleEffect(cardScale)
        .gesture(TicketPanGesture(isEnabled: isInteractive,
                                  canStart: { canStartCardDrag(at: $0, width: width, posterHeight: posterHeight) },
                                  onChange: { dragChanged($0) },
                                  onEnd: { dragEnded(translation: $0, velocity: $1) }))
    }

    @ViewBuilder
    private func cardFace(width: CGFloat, posterHeight: CGFloat, tearOverscan: CGFloat) -> some View {
        let card = currentCard
        if card.mode == .pvp {
            PvPTicketView(model: pvp, mediaType: viewModel.mediaType, width: width, posterHeight: posterHeight,
                          edgeStyle: edgeStyle)
                // A room of the other media type swaps the ticket while it is off screen.
                .id(viewModel.mediaType)
        } else {
            TicketFaceView(
            card: card,
            setup: viewModel.setup(for: viewModel.mediaType),
            genreNames: viewModel.genreNames(for: viewModel.mediaType),
            width: width,
            posterHeight: posterHeight,
            isStubGrabEnabled: !isDraggingCard,
            isRasterized: isRasterized,
            hidesStub: hidesStub,
            edgeStyle: edgeStyle,
            tearEdge: TearEdge(seed: tearSeed),
            tearOverscan: tearOverscan,
            returnToken: stubReturnToken,
            posterZoom: posterZoom,
            filtersZoom: filtersZoom,
            onOpenFilters: { present { openStubSheet() } },
            onStart: { present { startOrOpenPlaylist() } },
            onOpenPoster: openPlaylistFromPoster,
            onReturnChange: { setReturning($0) },
            onStubAwayChange: { setStubAway($0) },
            onResumableChange: { isStubResumable = $0 }
            )
            .equatable()
        }
    }

    private func canStartCardDrag(at point: CGPoint, width: CGFloat, posterHeight: CGFloat) -> Bool {
        // In a PvP room the stub is torn off to get ready, so only the poster takes a swipe —
        // and then only to resist it (see `PvPRoomSwipe`).
        if currentCard.mode == .pvp { return pvp.room == nil || point.y < posterHeight }
        guard point.y >= posterHeight, currentCard.canTear else { return true }
        guard !isStubResumable else { return false }
        let grabDepth = TicketTearConfig().grabDepth
        let cardHeight = posterHeight + TicketStubMetrics.height(width: width, edgeStyle: edgeStyle)
        let isInGrabCorner = point.y > cardHeight - grabDepth && (point.x < grabDepth || point.x > width - grabDepth)
        return !isInGrabCorner
    }

    // MARK: Content

    private var tearSeed: UInt64 {
        let ticketSeed = tearSeeds.seed(mode: viewModel.mode, mediaType: viewModel.mediaType)
        guard viewModel.mode == .collection, let id = playlists.selectedID(for: viewModel.mediaType) else { return ticketSeed }
        return playlists.nextTearSeed(for: id) ?? ticketSeed
    }

    private var currentCard: TicketCard {
        var card = viewModel.card
        if card.mode == .collection {
            card.playlist = playlists.ticket(for: card.mediaType)
            card.emptyPosters = playlists.emptyPosters[card.mediaType] ?? []
        }
        return card
    }

    private func openStubSheet() {
        guard viewModel.mode != .pvp else { return }
        guard viewModel.mode == .collection else {
            filtersSheetMediaType = viewModel.mediaType
            return
        }
        playlistSheet = PlaylistSheetRoute(mediaType: viewModel.mediaType, fromPoster: false)
    }

    private func startOrOpenPlaylist() {
        guard viewModel.mode != .pvp else { return }
        guard !currentCard.canTear else {
            startRound(mediaType: viewModel.mediaType)
            return
        }
        playlistSheet = PlaylistSheetRoute(mediaType: viewModel.mediaType, fromPoster: false,
                                           openedID: playlists.selectedID(for: viewModel.mediaType))
    }

    private func openPlaylistFromPoster() {
        guard viewModel.mode == .collection else { return }
        let mediaType = viewModel.mediaType
        let selectedID = playlists.selectedID(for: mediaType)
        present {
            playlistSheet = PlaylistSheetRoute(mediaType: mediaType, fromPoster: true, openedID: selectedID)
        }
    }

    private func scheduleStubReturn() {
        Task {
            try? await Task.sleep(for: .seconds(TicketMotion.stubReturnDelay))
            stubReturnToken += 1
        }
    }

    private func startRound(mediaType: MediaType) {
        isCardLocked = true
        tornTicket = (viewModel.mode, mediaType)
        withAnimation(TicketMotion.roundCoverIn) { hidesStub = true }
        coordinator.showRound(mediaType: mediaType)
        withAnimation(.easeOut(duration: TicketMotion.returnShrinkDuration)) {
            cardScale = 1 - TicketMotion.returnShrink
        }
    }

    private func setStubAway(_ away: Bool) {
        isStubAway = away
        if !away { isCardLocked = false }
    }

    private func setReturning(_ active: Bool) {
        guard !active else {
            isHealingStub = true
            return
        }

        let healed = isHealingStub
        isHealingStub = false

        if let torn = tornTicket {
            tearSeeds.renew(mode: torn.mode, mediaType: torn.mediaType)
            tornTicket = nil
        }
        if healed {
            hidesStub = false
        } else {
            withAnimation(TicketMotion.roundCoverIn) { hidesStub = false }
        }
        revealPendingStamp()

        guard cardScale != 1 else { return }
        withAnimation(TicketMotion.returnRestore) { cardScale = 1 }
    }
    
    private func revealPendingStamp() {
        guard viewModel.mode == .collection,
              let id = playlists.selectedID(for: viewModel.mediaType),
              playlists.hasPendingStamp(id) else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(TicketMotion.stampDelay))
            withAnimation(TicketMotion.stampDrop) { playlists.revealStamp(id) }
            try? await Task.sleep(for: .seconds(TicketMotion.stampImpactDelay))
            Haptics.shared.play(.stamp)
        }
    }

    // MARK: Swipe

    private var isInPvPRoom: Bool { currentCard.mode == .pvp && pvp.room != nil }

    private var roomSwipe: PvPRoomSwipe { PvPRoomSwipe(rawValue: pvpRoomSwipe) ?? .rubberBand }

    private func dragChanged(_ translation: CGSize) {
        if !isDraggingCard {
            isDraggingCard = true
            isRasterized = true
            didNudgeRoomSwipe = false
            pvp.isEnteringCode = false
        }
        if isInPvPRoom {
            roomDragChanged(translation)
            return
        }
        cardOffset = pixelGrid.snapped(translation)
        cardTilt = TicketSwipe.tiltDegrees(for: translation, zoom: TicketStyle.zoom(forWidth: ticketWidth))
    }

    /// Inside a room the ticket must stay put — the lobby lives on it — so a swipe only meets resistance.
    private func roomDragChanged(_ translation: CGSize) {
        let distance = hypot(translation.width, translation.height)
        switch roomSwipe {
        case .blocked:
            if !didNudgeRoomSwipe, distance > 8 {
                didNudgeRoomSwipe = true
                Haptics.shared.play(.menuSelect)
            }
        case .rubberBand, .leaveMenu:
            let held = CGSize(width: Self.rubber(translation.width), height: Self.rubber(translation.height))
            cardOffset = pixelGrid.snapped(held)
            cardTilt = TicketSwipe.tiltDegrees(for: held, zoom: TicketStyle.zoom(forWidth: ticketWidth))
            if !didNudgeRoomSwipe, distance > TicketMotion.commitDistance {
                didNudgeRoomSwipe = true
                Haptics.shared.play(.menuSelect)
            }
        }
    }

    /// Gives a few points, never more: the further you pull, the less it follows.
    private static func rubber(_ value: CGFloat) -> CGFloat {
        let reach: CGFloat = 16
        return (value < 0 ? -1 : 1) * reach * (1 - exp(-abs(value) / 70))
    }

    private func dragEnded(translation: CGSize, velocity: CGSize) {
        isDraggingCard = false
        if isInPvPRoom {
            withAnimation(TicketMotion.snapBack) {
                cardOffset = .zero
                cardTilt = 0
            }
            if roomSwipe == .leaveMenu, TicketSwipe.makeThrow(translation: translation, velocity: velocity) != nil {
                isConfirmingPvPLeave = true
            }
            return
        }
        guard let thrown = TicketSwipe.makeThrow(translation: translation, velocity: velocity) else {
            withAnimation(TicketMotion.snapBack) {
                cardOffset = .zero
                cardTilt = 0
            }
            return
        }

        let flight = TicketSwipe.flightDistance(direction: thrown.direction,
                                                card: restingCardFrame,
                                                screen: window.size)

        isTransitioning = true
        isRasterized = true
        TicketSounds.shared.play(.flight)
        withAnimation(TicketMotion.flyOut) {
            cardOffset = CGSize(width: thrown.direction.width * flight,
                                height: thrown.direction.height * flight)
            cardTilt = TicketSwipe.flightTilt(from: cardTilt, direction: thrown.direction)
        } completion: {
            settle(changesMode: thrown.changesMode, step: thrown.step)
        }
    }

    private static let navigationBarHeight: CGFloat = 44
    private static let tearOverscanMargin: CGFloat = 48

    private static func cardCenterY(containerHeight: CGFloat, cardHeight: CGFloat, lift: CGFloat) -> CGFloat {
        guard containerHeight > cardHeight else { return containerHeight / 2 }
        let half = cardHeight / 2
        return min(max(containerHeight / 2 - lift, half), containerHeight - half)
    }

    private var edgeStyle: TicketEdgeStyle { TicketEdgeStyle(hasScallops: hasScallops) }

    /// Typing a PvP room code: raise the ticket just enough that the code row sits right above the keyboard.
    private var keyboardLift: CGFloat {
        guard currentCard.mode == .pvp, pvp.isEnteringCode, let keyboardTop, cardSize.height > 0,
              pvp.codeRowBottom > 0 else { return 0 }
        let codeBottom = restingCardFrame.minY + pvp.codeRowBottom
        return min(0, keyboardTop - Self.keyboardGap - codeBottom)
    }

    private static let keyboardGap: CGFloat = 10

    /// Joining a room of the other media type: throw the ticket the way a vertical swipe would,
    /// so it comes back as the Movies or TV ticket the room plays.
    private func flyToPvPRoom(_ media: MediaType) {
        guard viewModel.mode == .pvp, media != viewModel.mediaType else { return }
        guard !isTransitioning else {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(200))
                flyToPvPRoom(media)
            }
            return
        }
        var step = 1
        while viewModel.mediaType.advanced(by: step) != media, step < 4 { step += 1 }
        let direction = CGSize(width: 0, height: -1)
        let flight = TicketSwipe.flightDistance(direction: direction, card: restingCardFrame, screen: window.size)
        pvp.isEnteringCode = false
        isTransitioning = true
        TicketSounds.shared.play(.flight)
        // Slower than a flick: nobody's finger threw it, so let the eye follow it out and back.
        withAnimation(.easeIn(duration: 0.42)) {
            cardOffset = CGSize(width: 0, height: -flight)
            cardTilt = TicketSwipe.flightTilt(from: 0, direction: direction)
        } completion: {
            settle(changesMode: false, step: step, animation: .spring(response: 0.75, dampingFraction: 0.86))
        }
    }

    private var ticketWidth: CGFloat {
        let width = TicketStyle.cardWidth(in: containerFrame.size, edgeStyle: edgeStyle)
        return width > 0 ? pixelGrid.evenAligned(width) : TicketStyle.referenceWidth
    }

    private func centerLift(containerMidY: CGFloat) -> CGFloat {
        guard hasVerticalToolbar, window.size.height > 0 else { return Self.navigationBarHeight / 2 }
        return containerMidY - window.size.height / 2
    }

    private func centerShift(containerMidX: CGFloat, room: CGFloat) -> CGFloat {
        hasVerticalToolbar ? window.shiftToCenter(fromMidX: containerMidX, room: room) : 0
    }

    private var restingCardFrame: CGRect {
        CGRect(x: containerFrame.midX - cardSize.width / 2
               + centerShift(containerMidX: containerFrame.midX, room: (containerFrame.width - cardSize.width) / 2),
               y: containerFrame.minY + Self.cardCenterY(containerHeight: containerFrame.height, cardHeight: cardSize.height,
                                                      lift: centerLift(containerMidY: containerFrame.midY))
                   - cardSize.height / 2,
               width: cardSize.width, height: cardSize.height)
    }

    private func settle(changesMode: Bool, step: Int, animation: Animation = TicketMotion.settle) {
        var swap = Transaction()
        swap.disablesAnimations = true
        withTransaction(swap) {
            cardOffset = CGSize(width: -cardOffset.width, height: -cardOffset.height)
            cardTilt = -cardTilt

            if changesMode {
                viewModel.select(mode: viewModel.mode.advanced(by: step))
            } else {
                viewModel.select(mediaType: viewModel.mediaType.advanced(by: step))
            }
        }

        Task { @MainActor in
            withAnimation(animation) {
                cardOffset = .zero
                cardTilt = 0
            } completion: {
                isTransitioning = false
            }
        }
    }

    private func present(_ action: @escaping () -> Void) {
        isRasterized = false
        Task { @MainActor in action() }
    }
}

#Preview {
    TicketView(coordinator: AppCoordinator(), mediaFacade: PreviewMediaFacade())
}
