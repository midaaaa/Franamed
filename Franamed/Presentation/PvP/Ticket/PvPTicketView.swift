//
//  PvPTicketView.swift
//  Franamed
//
//  Created by Claude on 20.11.2026.
//

import Combine
import Metal
import SwiftUI
import UIKit

/// The PvP ticket on the main screen. Empty, it is a Room or Duel ticket (tap the title to turn it over);
/// inside a room it becomes the lobby: seats fill with players, the stub carries the room code,
/// and tearing the stub off means "ready".
///
/// What changes how:
/// - Room ↔ Duel: the ticket turns over (in Metal, with its paper edge), both faces snapshotted.
/// - Movies ↔ TV shows: the main screen flies the ticket away and back, like a vertical swipe.
/// - Entering or leaving a room of the same kind: the poster and stub content print in.
struct PvPTicketView: View {
    @ObservedObject var model: PvPTicketModel
    let mediaType: MediaType
    let width: CGFloat
    let posterHeight: CGFloat
    let edgeStyle: TicketEdgeStyle

    /// Bumped whenever the room's state changes, so the card re-reads it.
    @State private var revision = 0
    #if DEBUG
    @AppStorage(PvPLobbyBots.storageKey) private var lobbyBots = 0
    #endif

    var body: some View {
        let _ = revision
        #if DEBUG
        let _ = lobbyBots
        #endif
        let room = model.room
        let lobby = room.flatMap(Self.lobby)
        let roomMedia = room?.state.settings?.mediaType
        // A room of the other media type waits until the main screen has flown the ticket over.
        let isHeld = roomMedia != nil && roomMedia != mediaType
        PvPTicketCard(model: model, lobby: isHeld ? nil : lobby, room: room, isHeld: isHeld, mediaType: mediaType,
                      width: width, posterHeight: posterHeight, edgeStyle: edgeStyle)
            .onReceive(roomChanges) { revision &+= 1 }
    }

    private var roomChanges: AnyPublisher<Void, Never> {
        guard let room = model.room else { return Combine.Empty<Void, Never>().eraseToAnyPublisher() }
        return room.$state.map { _ in () }.receive(on: RunLoop.main).eraseToAnyPublisher()
    }

    private static func lobby(_ room: PvPMatchViewModel) -> PvPLobbyScreen? {
        guard case let .lobby(lobby) = room.screen(at: .now).content else { return nil }
        #if DEBUG
        return PvPLobbyBots.adding(UserDefaults.standard.integer(forKey: PvPLobbyBots.storageKey), to: lobby)
        #else
        return lobby
        #endif
    }
}

// MARK: - Card

private struct PvPTicketCard: View {
    @ObservedObject var model: PvPTicketModel
    let lobby: PvPLobbyScreen?
    let room: PvPMatchViewModel?
    let isHeld: Bool
    let mediaType: MediaType
    let width: CGFloat
    let posterHeight: CGFloat
    let edgeStyle: TicketEdgeStyle

    /// The kind shown at rest; it only changes once a turn has finished.
    @State private var restKind: PvPRoomKind
    @State private var turn: PvPTicketTurn?
    @State private var faces = PvPTicketFaceCache()
    @State private var isEditingProfile = false
    @AppStorage(PvPTicketStyle.mosaicKey) private var hasMosaic = true
    @AppStorage(PvPGuillocheStyle.storageKey) private var guilloche = PvPGuillocheStyle.banknote.rawValue
    @AppStorage(PvPFlipDirection.storageKey) private var flipDirection = PvPFlipDirection.towardYou.rawValue
    @Environment(\.displayScale) private var displayScale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(model: PvPTicketModel, lobby: PvPLobbyScreen?, room: PvPMatchViewModel?, isHeld: Bool, mediaType: MediaType,
         width: CGFloat, posterHeight: CGFloat, edgeStyle: TicketEdgeStyle) {
        self.model = model
        self.lobby = lobby
        self.room = room
        self.isHeld = isHeld
        self.mediaType = mediaType
        self.width = width
        self.posterHeight = posterHeight
        self.edgeStyle = edgeStyle
        // Start on the right side: swiping in from another ticket mode must not turn the card over.
        _restKind = State(initialValue: lobby?.kind ?? room?.state.kind ?? model.kind)
    }

    private var stubHeight: CGFloat { TicketStubMetrics.height(width: width, edgeStyle: edgeStyle) }
    private var size: CGSize { CGSize(width: width, height: posterHeight + stubHeight) }

    /// The kind the ticket should show: the room's own once inside, the chosen one before.
    private var targetKind: PvPRoomKind {
        isHeld ? restKind : lobby?.kind ?? room?.state.kind ?? model.kind
    }

    var body: some View {
        ZStack {
            face(restKind)
                .id(restKind)
                .modifier(PvPTurnHider(turn: turn))
            if let turn {
                PvPTicketTurnCanvas(turn: turn, size: size, outline: outline, edgeStyle: edgeStyle)
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named(PvPTicketStyle.cardSpace))
        .onChange(of: targetKind) { _, _ in startTurn() }
        .task(id: warmKey) { await warmFaces() }
        .task { await model.loadProfile() }
        .alert("Не получилось", isPresented: hasError) {
            Button("OK", role: .cancel) { model.dismissError() }
        } message: {
            Text(model.error ?? "")
        }
        .alert(closureTitle, isPresented: hasClosure) {
            Button("OK", role: .cancel) { model.close() }
        } message: {
            Text(closureMessage)
        }
        .sheet(isPresented: $isEditingProfile) {
            if let profile = model.profile {
                PvPProfileEditor(profile: profile, isSaving: model.busy == .saving) { update in
                    await model.update(update)
                }
            }
        }
    }

    // MARK: Turn

    private var outline: FlipOutline {
        let shape = PvPTicketStyle.shape(width: width, posterHeight: posterHeight, stubHeight: stubHeight, edgeStyle: edgeStyle)
        return FlipOutline(key: "\(width)|\(posterHeight)|\(edgeStyle)") { rect in shape.path(in: rect) }
    }

    private func startTurn() {
        guard turn == nil else { return }
        let target = targetKind
        guard target != restKind else { return }
        guard !reduceMotion, let front = snapshot(restKind), let back = snapshot(target) else {
            withTransaction(Transaction(animation: nil)) { restKind = target }
            return
        }
        let next = PvPTicketTurn(front: front, back: back, target: target)
        let direction = PvPFlipDirection(rawValue: flipDirection) ?? .towardYou
        next.engine.onPark = { [weak next] in
            guard let next else { return }
            finish(next)
        }
        next.engine.onDrawn = { [weak next] in next?.markDrawn() }
        next.engine.flip(towardsTrailing: direction.towardsTrailing(from: restKind))
        turn = next
        PvPSounds.shared.play(.flip)
    }

    private func finish(_ finished: PvPTicketTurn) {
        guard turn === finished else { return }
        var still = Transaction(animation: nil)
        still.disablesAnimations = true
        withTransaction(still) {
            restKind = finished.target
            turn = nil
        }
        // Another change may have come in mid-turn.
        Task { @MainActor in startTurn() }
    }

    private func snapshot(_ side: PvPRoomKind) -> MTLTexture? {
        faces.texture(key: faceKey(side)) {
            TicketSnapshot.texture(of: face(side).environment(\.ticketStubIsSnapshot, true),
                                   scale: min(displayScale, 2))
        }
    }

    private func faceKey(_ side: PvPRoomKind) -> String {
        let shown = lobby?.kind == side ? lobby : nil
        let players = shown?.players.map { "\($0.uid)\($0.tone)\($0.name)" }.joined() ?? "-"
        let rules = settings(for: side)
        return [String(describing: side), shown?.code ?? "empty", players, "\(shown?.primary.kind as Any)",
                model.code, "\(model.busy as Any)", "\(model.isJoining)", "\(rules.films?.selected ?? 0)",
                "\(rules.frames?.selected ?? 0)", "\(rules.timeLimit?.selected ?? 0)", "\(rules.health?.selected ?? 0)",
                "\(mediaType)", "\(hasMosaic)", guilloche, "\(edgeStyle)", "\(width)", "\(posterHeight)"]
            .joined(separator: "|")
    }

    /// The empty ticket turns on a tap, so both of its faces are rendered ahead while it rests.
    private var warmKey: String? {
        guard room == nil, turn == nil else { return nil }
        return faceKey(.room) + faceKey(.duel)
    }

    private func warmFaces() async {
        guard warmKey != nil else { return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        _ = snapshot(restKind)
        await Task.yield()
        guard !Task.isCancelled else { return }
        _ = snapshot(restKind == .room ? .duel : .room)
    }

    // MARK: Alerts

    private var hasError: Binding<Bool> {
        Binding { model.error != nil } set: { if !$0 { model.dismissError() } }
    }

    private var hasClosure: Binding<Bool> {
        Binding { model.closure != nil && !model.isInMatch } set: { if !$0 { model.close() } }
    }

    private var closureTitle: String {
        guard let closure = model.closure else { return "" }
        return PvPScreen(state: closedState(closure), now: .now).closedTitle ?? "Комната закрыта"
    }

    private var closureMessage: String {
        guard let closure = model.closure else { return "" }
        return PvPScreen(state: closedState(closure), now: .now).closedMessage ?? ""
    }

    private func closedState(_ closure: PvPMatchClosure) -> PvPMatchState {
        var state = room?.state ?? PvPMatchState(code: model.code)
        state.phase = .closed(closure)
        return state
    }

    // MARK: Face

    private func face(_ side: PvPRoomKind) -> some View {
        let shown = lobby?.kind == side ? lobby : nil
        return PvPTicketFace(
            kind: side,
            lobby: shown,
            isConnecting: room != nil && shown == nil,
            mediaType: mediaType,
            width: width,
            posterHeight: posterHeight,
            stubHeight: stubHeight,
            edgeStyle: edgeStyle,
            hasMosaic: hasMosaic,
            settings: settings(for: side),
            model: model,
            onFlip: flip,
            onChange: { room?.change($0, to: $1) },
            onEditProfile: { isEditingProfile = true },
            onAction: { room?.perform($0) },
            onPlayer: player,
            onLeave: { Task { await model.leave() } },
            onCreate: { Task { await model.create(mediaType: mediaType) } }
        )
    }

    private func settings(for side: PvPRoomKind) -> PvPTicketSettings {
        if let lobby, lobby.kind == side {
            func value(_ field: PvPSettingRow.Field) -> PvPSettingRow? { lobby.settings.first { $0.field == field } }
            return PvPTicketSettings(films: side == .room ? value(.films) : nil, frames: value(.frames),
                                     timeLimit: value(.timeLimit),
                                     health: side == .duel ? value(.health) ?? healthRow : nil)
        }
        func row(_ field: PvPSettingRow.Field, _ title: String, _ values: [Int], _ selected: Int, _ label: (Int) -> String) -> PvPSettingRow {
            PvPSettingRow(field: field, title: title, options: values.map { .init(value: $0, label: label($0)) },
                          selected: selected, isEditable: true)
        }
        return PvPTicketSettings(
            films: side == .room ? row(.films, "Фильмов", PvPRoomChoices.films, model.films) { "\($0)" } : nil,
            frames: row(.frames, "Кадров", PvPRoomChoices.frames, model.frames) { "\($0)" },
            timeLimit: row(.timeLimit, "Время", PvPRoomChoices.timeLimits, model.timeLimit) { "\($0) с" },
            health: side == .duel ? healthRow : nil
        )
    }

    /// A duel's HP is set by the server; until a duel says otherwise, show the last one we saw.
    private var healthRow: PvPSettingRow {
        PvPSettingRow(field: .health, title: "Здоровье", options: [.init(value: model.duelHP, label: "\(model.duelHP) HP")],
                      selected: model.duelHP, isEditable: false)
    }

    private func flip() {
        guard room == nil, turn == nil else { return }
        model.kind = model.kind == .room ? .duel : .room
    }

    private func player(_ action: PvPPlayerAction, _ uid: String) {
        switch action {
        case .kick: room?.kick(uid)
        case .hideName: room?.hideName(uid)
        case .toggleHidden: room?.toggleHiddenName(uid)
        }
    }
}

/// Hides the live face only once the turn's canvas has drawn, so the swap never shows a blank frame.
private struct PvPTurnHider: ViewModifier {
    let turn: PvPTicketTurn?

    func body(content: Content) -> some View {
        if let turn {
            PvPTurnHiderBody(turn: turn, content: content)
        } else {
            content
        }
    }
}

private struct PvPTurnHiderBody<Content: View>: View {
    @ObservedObject var turn: PvPTicketTurn
    let content: Content

    var body: some View {
        content
            .opacity(turn.isDrawn ? 0 : 1)
            .allowsHitTesting(false)
    }
}

enum PvPPlayerAction {
    case kick
    case hideName
    case toggleHidden
}

/// Keeps the hidden stub in the tear engine's snapshot, so a returning stub isn't blank.
private struct PvPStubHider: ViewModifier {
    let isHidden: Bool
    @Environment(\.ticketStubIsSnapshot) private var isSnapshot

    func body(content: Content) -> some View {
        content
            .opacity(isHidden && !isSnapshot ? 0 : 1)
            // An invisible stub must not catch taps meant for the torn one hanging below it.
            .allowsHitTesting(!isHidden)
    }
}

/// How hard the stub resists the finger. Switched in the ticket screen's debug menu.
enum PvPTearFeel: String, CaseIterable, Identifiable {
    case soft, game, snappy

    static let storageKey = "pvpTearFeel"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .soft: "Мягко, тянется дольше"
        case .game: "Как в других режимах"
        case .snappy: "Резко, рвётся быстро"
        }
    }

    func apply(to config: inout TicketTearConfig) {
        switch self {
        case .soft:
            config.tearGain = 0.75
            config.breakStretch = 0.75
            config.creepFraction = 0.8
        case .game:
            break
        case .snappy:
            config.tearGain = 1.5
            config.breakStretch = 0.42
            config.creepFraction = 0.5
            config.stretchScale = 0.3
        }
    }
}

struct PvPTicketSettings {
    let films: PvPSettingRow?
    let frames: PvPSettingRow?
    let timeLimit: PvPSettingRow?
    var health: PvPSettingRow?
}

enum PvPTicketStyle {
    static let mosaicKey = "pvpTicketGuilloche"
    static let cardSpace = "pvpTicketCard"
    /// The same dark grey as the playlist ticket.
    static let paper = TicketInk.print.paper
    static let mono = Font.system(size: 9, weight: .semibold, design: .monospaced)
    static let label = Font.system(size: 7.5, weight: .heavy)
    static let codeDigit = Font.system(size: 24, weight: .semibold, design: .monospaced)
    /// Header and footer bands on the poster are the same height, so the seats sit at its true centre.
    static let band: CGFloat = 56
    static let slot: CGFloat = 34

    /// Guilloche ink: green for a room, red for a duel — like two banknote denominations.
    static func tint(_ kind: PvPRoomKind) -> Color {
        kind == .duel ? Color(red: 0.78, green: 0.33, blue: 0.34) : Color(red: 0.29, green: 0.66, blue: 0.56)
    }

    static func shape(width: CGFloat, posterHeight: CGFloat, stubHeight: CGFloat, edgeStyle: TicketEdgeStyle)
        -> TicketPerforationShape {
        var config = TicketTearConfig.ticket(width: width)
        config.stubExtent = stubHeight
        return TicketPerforationShape(tearLineOffset: posterHeight,
                                      tearLineSlots: TearPerforation(config: config, length: width),
                                      edgeStyle: edgeStyle,
                                      designSize: CGSize(width: width, height: posterHeight + stubHeight))
    }

    /// Building the mosaic pipeline takes about half a second on first use, so do it before the ticket shows.
    static func prepareShaders() async {
        try? await ShaderLibrary.pvpGuilloche(.float2(1, 1), .float2(0, 0), .float(0), .float(1), .color(.white))
            .compile(as: .colorEffect)
    }
}

private extension PvPScreen {
    var closedTitle: String? { if case let .closed(closed) = content { closed.title } else { nil } }
    var closedMessage: String? { if case let .closed(closed) = content { closed.message } else { nil } }
}

/// UIKit-backed controls (menus, share and paste buttons, the code field) can't be drawn into the tear
/// engine's snapshot or its flattened layer; there they swap for a plain look-alike. The switch reads the
/// environment itself, so it reacts to the values the tear engine sets on its own content.
private struct PvPLive<Live: View, Still: View>: View {
    @ViewBuilder let live: Live
    @ViewBuilder let still: Still
    @Environment(\.ticketStubIsSnapshot) private var isSnapshot
    @Environment(\.ticketContentIsFlat) private var isFlat

    var body: some View {
        if isSnapshot || isFlat { still } else { live }
    }
}

/// A button that shows no pressed state: the ticket is paper, it doesn't dim under the finger.
struct PvPPaperButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

// MARK: - Face

private struct PvPTicketFace: View {
    let kind: PvPRoomKind
    let lobby: PvPLobbyScreen?
    let isConnecting: Bool
    let mediaType: MediaType
    let width: CGFloat
    let posterHeight: CGFloat
    let stubHeight: CGFloat
    let edgeStyle: TicketEdgeStyle
    let hasMosaic: Bool
    let settings: PvPTicketSettings
    @ObservedObject var model: PvPTicketModel
    let onFlip: () -> Void
    let onChange: (PvPSettingRow.Field, Int) -> Void
    let onEditProfile: () -> Void
    let onAction: (PvPAction.Kind) -> Void
    let onPlayer: (PvPPlayerAction, String) -> Void
    let onLeave: () -> Void
    let onCreate: () -> Void

    @State private var returnToken = 0
    @State private var isCopied = false
    /// Your own tear or tap, shown before the server confirms it.
    @State private var localReady: Bool?
    @State private var arrival = Arrival.tear
    @AppStorage(PvPTearFeel.storageKey) private var tearFeel = PvPTearFeel.game.rawValue
    @Environment(\.ticketStubIsSnapshot) private var isSnapshot
    @Environment(\.ticketContentIsFlat) private var isFlat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private enum Arrival { case tear, tap }

    private var zoom: CGFloat { TicketStyle.zoom(forWidth: width) }
    private var designPosterHeight: CGFloat { posterHeight / zoom }
    private var ink: TicketInk { .stub(for: mediaType) }
    /// UIKit-backed controls can't be snapshotted or flattened; draw plain look-alikes instead.
    private var isStatic: Bool { isSnapshot || isFlat }
    private var isInRoom: Bool { lobby != nil || isConnecting }
    /// What the printed content belongs to: entering or leaving prints it again.
    private var printKey: String { lobby?.code ?? "empty" }

    /// You tore the stub: ready (guests) — the host's tear starts the match instead.
    private var isTorn: Bool { localReady ?? (lobby?.primary.kind == .unready) }

    private var shape: TicketPerforationShape {
        PvPTicketStyle.shape(width: width, posterHeight: posterHeight, stubHeight: stubHeight, edgeStyle: edgeStyle)
    }

    /// The card always sits inside the tear engine, empty or not, so entering a room only changes its
    /// content — and that content prints in instead of the whole card being rebuilt.
    var body: some View {
        if isSnapshot {
            card(hidesStub: false)
        } else {
            tearable
        }
    }

    private func card(hidesStub: Bool) -> some View {
        ZStack(alignment: .top) {
            poster
                .frame(width: width, height: posterHeight)
                .mask(alignment: .top) {
                    shape.frame(width: width, height: posterHeight + stubHeight)
                        .frame(width: width, height: posterHeight, alignment: .top)
                        .clipped()
                }
            stubPaper
                .mask(alignment: .top) {
                    shape.frame(width: width, height: posterHeight + stubHeight)
                        .offset(y: -posterHeight)
                        .frame(width: width, height: stubHeight, alignment: .top)
                        .clipped()
                }
                .modifier(PvPStubHider(isHidden: hidesStub))
                .offset(y: posterHeight)
        }
        .frame(width: width, height: posterHeight + stubHeight, alignment: .top)
    }

    private var stubPaper: some View {
        stub
            .frame(width: width, height: stubHeight)
            .background(ink.paper)
            .environment(\.ticketInk, ink)
            .foregroundStyle(ink.ink)
    }

    // MARK: Tear

    private var tearEdge: TearEdge { TearEdge(seed: UInt64(lobby?.code ?? "") ?? 7) }
    private var readyDrop: CGFloat { Self.readyDrop * zoom }

    private var tearConfig: TicketTearConfig {
        var config = TicketTearConfig.ticket(width: width)
        config.stubExtent = stubHeight
        config.edge = tearEdge
        config.backColor = ink.paper
        // A torn stub glides down into its "ready" slot instead of flying off, and comes back from there.
        config.detachSettleDistance = readyDrop
        config.detachFlightDuration = 0.45
        config.detachPushDelay = 0.45
        config.returnFlightDistance = readyDrop
        config.returnFadeFraction = 0.01
        PvPTearFeel(rawValue: tearFeel)?.apply(to: &config)
        return config
    }

    private func contentID(_ lobby: PvPLobbyScreen) -> String {
        lobby.players.map { "\($0.uid)\($0.tone)\($0.name)" }.joined() + "\(lobby.primary.kind)\(hasMosaic)\(lobby.settings.map(\.selected))"
    }

    /// Inside a room the stub tears off along its real perforation, like in the other modes.
    /// Torn means ready: the stub stays just below the ticket; its "ready" label puts it back.
    private var tearable: some View {
        TicketTear(config: tearConfig, stubShape: ResultStubShape(edgeStyle: edgeStyle, edge: tearEdge),
                   contentID: lobby.map(contentID) ?? "empty",
                   isGrabEnabled: lobby.map { !isTorn && $0.primary.isEnabled } ?? false,
                   returnToken: returnToken, onComplete: {
                       if let lobby { tear(lobby, arrival: .tear) }
                   }) {
            card(hidesStub: isTorn)
        }
        .overlay(alignment: .top) {
            if isTorn, lobby != nil {
                stubPaper
                    .mask { ResultStubShape(edgeStyle: edgeStyle, edge: tearEdge) }
                    .shadow(color: .black.opacity(0.35), radius: 8, y: 4)
                    .offset(y: posterHeight + readyDrop)
                    // After a tear the Metal stub has already glided here; after a tap the stub drops down itself.
                    .transition(.asymmetric(insertion: arrival == .tap && !reduceMotion ? .offset(y: -readyDrop) : .identity,
                                            removal: .identity))
            }
        }
        .animation(.spring(duration: 0.45, bounce: 0.2), value: isTorn)
        .onChange(of: isTorn) { old, new in
            if old, !new { returnToken &+= 1 }
        }
        .onChange(of: lobby?.primary.kind) { _, _ in localReady = nil }
    }

    private func unready() {
        Haptics.shared.play(.tabHeal)
        setLocalReady(false)
        onAction(.unready)
    }

    private static let readyDrop: CGFloat = 22

    private func tear(_ lobby: PvPLobbyScreen, arrival: Arrival) {
        guard lobby.primary.isEnabled, !isTorn else { return }
        Haptics.shared.play(.tabBreak)
        self.arrival = arrival
        setLocalReady(true)
        onAction(lobby.primary.kind)
    }

    /// Shows your choice at once; if the server never confirms it, fall back to what it says.
    private func setLocalReady(_ ready: Bool) {
        localReady = ready
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(4))
            if localReady == ready { localReady = nil }
        }
    }

    // MARK: Poster

    private var poster: some View {
        ZStack {
            PvPTicketBackground(isMosaic: hasMosaic, kind: kind)
            VStack(spacing: 0) {
                header
                    .frame(height: PvPTicketStyle.band, alignment: .top)
                PvPPrinted(key: printKey) { seats }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                footer
                    .frame(height: PvPTicketStyle.band, alignment: .bottom)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 18)
            .foregroundStyle(.white)
            .frame(width: TicketStyle.referenceWidth, height: designPosterHeight)
            .scaleEffect(zoom, anchor: .topLeading)
            .frame(width: width, height: posterHeight, alignment: .topLeading)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center) {
                if isInRoom {
                    title
                } else {
                    Button(action: onFlip) {
                        HStack(spacing: 8) {
                            title
                            Image(systemName: "pencil")
                                .font(.system(size: 10, weight: .bold))
                                .frame(width: 20, height: 20)
                                .overlay { Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PvPPaperButtonStyle())
                    .accessibilityHint("Перевернуть билет")
                }
                Spacer(minLength: 8)
                if isInRoom { leaveMenu }
            }
            .frame(height: 32)
        }
    }

    private var title: some View {
        Text(kind == .duel ? "Дуэль" : "Комната")
            .font(.system(size: 26, weight: .heavy))
    }

    @ViewBuilder
    private var leaveMenu: some View {
        let label = Label("Выйти", systemImage: "rectangle.portrait.and.arrow.right")
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(.white.opacity(0.14), in: Capsule())
        PvPLive {
            Menu {
                Section(kind == .duel ? "Выйти из дуэли?" : "Выйти из комнаты?") {
                    Button("Выйти", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive, action: onLeave)
                }
            } label: {
                label
            }
            .foregroundStyle(.white)
        } still: {
            label
        }
    }

    // MARK: Seats

    private var seatedPlayers: [PvPPlayerRow] {
        (lobby?.players ?? []).filter { $0.tone != .left }
    }

    @ViewBuilder
    private var seats: some View {
        if kind == .duel { duelSeats } else { roomSeats }
    }

    /// Eight seats, two to a row, so long names have room.
    private var roomSeats: some View {
        let players = seatedPlayers
        return Grid(horizontalSpacing: 12, verticalSpacing: 14) {
            ForEach(0..<4, id: \.self) { row in
                GridRow {
                    ForEach(0..<2, id: \.self) { column in
                        let index = row * 2 + column
                        let player = players[safe: index]
                        PvPPrinted(key: player?.uid ?? "seat-\(index)") {
                            PvPTicketSeat(number: index + 1, player: player, size: 38, nameSize: 12,
                                          onPlayer: onPlayer, onEditProfile: onEditProfile)
                        }
                    }
                }
            }
        }
    }

    /// You on top, your rival below.
    private var duelSeats: some View {
        let players = seatedPlayers
        let you = players.first { $0.isYou }
        let rival = players.first { !$0.isYou }
        return VStack(spacing: 14) {
            PvPPrinted(key: you?.uid ?? "seat-1") {
                PvPTicketSeat(number: 1, player: you, size: 50, nameSize: 16,
                              onPlayer: onPlayer, onEditProfile: onEditProfile)
            }
            HStack(spacing: 8) {
                Rectangle().frame(height: 0.5)
                Text("VS").font(PvPTicketStyle.mono).tracking(2)
                Rectangle().frame(height: 0.5)
            }
            .foregroundStyle(.white.opacity(0.45))
            PvPPrinted(key: rival?.uid ?? "seat-2") {
                PvPTicketSeat(number: 2, player: rival, size: 50, nameSize: 16,
                              onPlayer: onPlayer, onEditProfile: onEditProfile)
            }
        }
    }

    // MARK: Settings

    private var footer: some View {
        VStack(spacing: 10) {
            Rectangle().frame(height: TicketStyle.ruleWidth)
            HStack(alignment: .bottom, spacing: 18) {
                if kind == .duel {
                    fact(settings.health.map { PvPScreenText.number($0.selected) } ?? "–", "ЗДОРОВЬЕ")
                } else {
                    fact(settings.films?.selectedLabel ?? "–", mediaType == .movie ? "ФИЛЬМОВ" : "СЕРИАЛОВ")
                }
                fact(settings.frames?.selectedLabel ?? "–", "КАДРОВ")
                fact(settings.timeLimit.map { PvPScreenText.clock(TimeInterval($0.selected)) } ?? "–", "ВРЕМЯ")
                Spacer(minLength: 0)
                settingsMenu
            }
        }
    }

    private func fact(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            PvPPrinted(key: "\(printKey)-\(value)") {
                Text(value)
                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            Text(label)
                .font(PvPTicketStyle.label)
                .tracking(1)
                .foregroundStyle(.white.opacity(0.75))
                .lineLimit(1)
        }
    }

    private var canEditRules: Bool {
        lobby == nil ? !isConnecting : [settings.films, settings.frames, settings.timeLimit].contains { $0?.isEditable == true }
    }

    @ViewBuilder
    private var settingsMenu: some View {
        let label = Image(systemName: "pencil")
            .font(.system(size: 11, weight: .bold))
            .frame(width: 24, height: 24)
            .overlay { Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1) }
            .contentShape(Circle())
        PvPLive {
            Menu {
                if canEditRules {
                    if let films = settings.films, kind == .room { picker(films) }
                    if let frames = settings.frames { picker(frames) }
                    if let time = settings.timeLimit { picker(time) }
                }
                Section {
                    Toggle(isOn: Binding(get: { UserDefaults.standard.object(forKey: PvPTicketStyle.mosaicKey) as? Bool ?? true },
                                         set: { UserDefaults.standard.set($0, forKey: PvPTicketStyle.mosaicKey) })) {
                        Label("Гильош на билете", systemImage: "scribble.variable")
                    }
                    Button("Мой профиль", systemImage: "person.crop.circle", action: onEditProfile)
                        .disabled(model.profile == nil)
                }
            } label: {
                label
            }
            .foregroundStyle(.white)
            .accessibilityLabel("Правила и билет")
        } still: {
            label
        }
    }

    private func picker(_ row: PvPSettingRow) -> some View {
        Picker(selection: Binding(get: { row.selected }, set: { select(row.field, $0) })) {
            ForEach(row.options) { option in Text(option.label).tag(option.value) }
        } label: {
            Text(row.title)
            Text(row.selectedLabel)
        }
        .pickerStyle(.menu)
    }

    private func select(_ field: PvPSettingRow.Field, _ value: Int) {
        guard lobby == nil else {
            onChange(field, value)
            return
        }
        switch field {
        case .films: model.films = value
        case .frames: model.frames = value
        case .timeLimit: model.timeLimit = value
        case .health: break
        }
    }

    // MARK: Stub

    /// Laid out like every other mode's stub: header and rule, the code in the middle,
    /// the barcode with its caption in the same place, and the serial under it.
    private var stub: some View {
        VStack(alignment: .leading, spacing: 0) {
            TicketStubHeader(title: "PvP", mediaType: mediaType)
            PvPPrinted(key: printKey) { codeRow }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            barcode
                .padding(.top, TicketStyle.codeGap)
        }
        .modifier(TicketStubLayout(serial: serial))
        .modifier(TicketStubFrame(width: width, edgeStyle: edgeStyle))
    }

    private var serial: String {
        TicketGameMode.pvp.serial(mediaType: mediaType, frameCount: settings.frames?.selected)
    }

    private var codeRow: some View {
        PvPCodeRow(model: model, lobby: lobby, isConnecting: isConnecting, isCopied: $isCopied)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(PvPTicketStyle.cardSpace)).maxY } action: { bottom in
                guard !isSnapshot, lobby == nil else { return }
                model.codeRowBottom = bottom
            }
    }

    private var barcodeCaption: String {
        guard let lobby else { return "" }
        if isTorn { return "ГОТОВ ✓" }
        return lobby.primary.kind == .start ? "НАЧАТЬ" : "ГОТОВ?"
    }

    /// Empty: the dashed "create" button. Inside: the barcode, whose label is the ready switch.
    /// Both take exactly the barcode's frame, so nothing above them moves.
    private var barcode: some View {
        PvPPrinted(key: lobby == nil ? "create" : barcodeCaption) {
            if let lobby {
                Button {
                    if isTorn { unready() } else { tear(lobby, arrival: .tap) }
                } label: {
                    TicketPlayCode(caption: barcodeCaption, serial: serial)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PvPPaperButtonStyle())
                .disabled(!lobby.primary.isEnabled)
                .accessibilityLabel(isTorn ? "Готов. Вернуть корешок" : barcodeCaption)
            } else {
                createButton
            }
        }
        .frame(height: TicketStyle.codeHeight)
    }

    private var createButton: some View {
        Button(action: onCreate) {
            HStack(spacing: 6) {
                if model.busy == .creating {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "person.2")
                        .font(.system(size: 13, weight: .regular))
                }
                Text(kind == .duel ? "ВЫЗВАТЬ НА ДУЭЛЬ" : "СОЗДАТЬ КОМНАТУ")
                    .font(TicketStyle.codeCaption)
                    .tracking(TicketStyle.codeCaptionTracking)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .bold))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [4, 3]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PvPPaperButtonStyle())
        .disabled(model.busy != nil || isConnecting)
    }
}

// MARK: - Code row

/// The 6-digit code with a slot on each side, both the same width so the code never moves:
/// left — paste while typing, copy once inside; right — clear while typing, a spinner while joining, share inside.
private struct PvPCodeRow: View {
    @ObservedObject var model: PvPTicketModel
    let lobby: PvPLobbyScreen?
    let isConnecting: Bool
    @Binding var isCopied: Bool
    @Environment(\.ticketInk) private var ink
    /// Read here, inside the tear engine's content, so its snapshot and flattening both see it.
    @Environment(\.ticketStubIsSnapshot) private var isSnapshot
    @Environment(\.ticketContentIsFlat) private var isFlat

    private var isStatic: Bool { isSnapshot || isFlat }

    private var isJoining: Bool { model.isJoining || isConnecting }

    var body: some View {
        // Both slots always take their width, even when empty, so the code stays dead centre.
        HStack(spacing: 0) {
            ZStack { Color.clear; leftSlot }
                .frame(width: PvPTicketStyle.slot, height: PvPTicketStyle.slot)
            Spacer(minLength: 2)
            digits
            Spacer(minLength: 2)
            ZStack { Color.clear; rightSlot }
                .frame(width: PvPTicketStyle.slot, height: PvPTicketStyle.slot)
        }
        .font(.system(size: 17, weight: .light))
        .animation(.snappy, value: isJoining)
        .animation(.snappy, value: model.code.isEmpty)
    }

    // MARK: Digits

    @ViewBuilder
    private var digits: some View {
        if let lobby {
            Button {
                copy(lobby.code)
            } label: {
                PvPCodeDigits(code: lobby.code)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PvPPaperButtonStyle())
            .accessibilityLabel("Код \(lobby.code), скопировать")
        } else {
            PvPCodeDigits(code: model.code, cursor: model.isEnteringCode && !isJoining ? model.code.count : nil)
                .allowsHitTesting(false)
                .background {
                    if !isStatic {
                        PvPCodeInput(text: $model.code, isFocused: $model.isEnteringCode, length: PvPRoomLink.length,
                                     isLocked: isJoining)
                            .padding(.vertical, -8)
                    }
                }
                .onChange(of: model.code) { _, code in
                    guard PvPRoomLink.isValid(code) else { return }
                    model.isEnteringCode = false
                    Task { await model.join() }
                }
        }
    }

    // MARK: Slots

    @ViewBuilder
    private var leftSlot: some View {
        if let lobby {
            Button {
                copy(lobby.code)
            } label: {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: PvPTicketStyle.slot, height: PvPTicketStyle.slot)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PvPPaperButtonStyle())
            .accessibilityLabel(isCopied ? "Скопировано" : "Скопировать код")
            .transition(.opacity)
        } else if isStatic {
            Image(systemName: "doc.on.clipboard")
        } else {
            PvPPasteControl(tint: ink.ink, paper: ink.paper, isEnabled: !isJoining) { text in
                model.paste(text)
                model.isEnteringCode = false
                Task { await model.join() }
            }
            .frame(width: PvPTicketStyle.slot, height: PvPTicketStyle.slot)
            .transition(.opacity)
        }
    }

    @ViewBuilder
    private var rightSlot: some View {
        if isJoining {
            ProgressView()
                .controlSize(.small)
                .transition(.opacity)
        } else if let lobby {
            if let invite = lobby.invite, !isStatic {
                ShareLink(item: invite.url, message: Text(invite.text)) {
                    Image(systemName: "square.and.arrow.up")
                        .frame(width: PvPTicketStyle.slot, height: PvPTicketStyle.slot)
                        .contentShape(Rectangle())
                }
                .buttonStyle(PvPPaperButtonStyle())
                .accessibilityLabel("Поделиться приглашением")
            } else {
                Image(systemName: "square.and.arrow.up")
            }
        } else if !model.code.isEmpty {
            Button {
                model.code = ""
                model.isEnteringCode = true
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .symbolRenderingMode(.hierarchical)
                    .frame(width: PvPTicketStyle.slot, height: PvPTicketStyle.slot)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PvPPaperButtonStyle())
            .accessibilityLabel("Стереть код")
            .transition(.opacity)
        }
    }

    private func copy(_ code: String) {
        UIPasteboard.general.string = code
        Haptics.shared.play(.menuSelect)
        withAnimation(.snappy) { isCopied = true }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            withAnimation(.snappy) { isCopied = false }
        }
    }
}

private struct PvPCodeDigits: View {
    let code: String
    var cursor: Int?

    var body: some View {
        let digits = Array(code)
        HStack(spacing: 4) {
            ForEach(0..<PvPRoomLink.length, id: \.self) { index in
                VStack(spacing: 2) {
                    ZStack {
                        if index < digits.count {
                            Text(String(digits[index])).font(PvPTicketStyle.codeDigit)
                        } else if index == cursor {
                            Rectangle()
                                .frame(width: 1.5, height: 20)
                                .modifier(PvPCaretBlink(resetKey: code.count))
                        } else {
                            Circle().frame(width: 3, height: 3).opacity(0.35)
                        }
                    }
                    .frame(width: 20, height: 28)
                    Rectangle().frame(width: 18, height: 1.2)
                }
                if index == 2 { Spacer().frame(width: 6) }
            }
        }
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(code.isEmpty ? "Код не введён" : code)
    }
}

/// The system caret's rhythm: solid while you type, then a soft on-off blink.
private struct PvPCaretBlink: ViewModifier {
    let resetKey: Int
    @State private var isOn = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .opacity(isOn ? 1 : 0)
            .task(id: resetKey) {
                isOn = true
                guard !reduceMotion else { return }
                try? await Task.sleep(for: .milliseconds(600))
                while !Task.isCancelled {
                    withAnimation(.easeInOut(duration: 0.12)) { isOn.toggle() }
                    try? await Task.sleep(for: .milliseconds(isOn ? 600 : 420))
                }
            }
    }
}

// MARK: - Seats

/// One seat: the avatar (or a dashed circle with the seat number) with the name beside it.
private struct PvPTicketSeat: View {
    let number: Int
    let player: PvPPlayerRow?
    let size: CGFloat
    let nameSize: CGFloat
    let onPlayer: (PvPPlayerAction, String) -> Void
    let onEditProfile: () -> Void

    var body: some View {
        HStack(spacing: 9) {
            Group {
                if let player {
                    PvPLive {
                        PvPPlayerMenu(player: player, onPlayer: onPlayer, onEditProfile: onEditProfile) {
                            PvPTicketAvatar(player: player, size: size)
                        }
                    } still: {
                        PvPTicketAvatar(player: player, size: size)
                    }
                } else {
                    Circle()
                        .strokeBorder(.white.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        .overlay {
                            Text(String(format: "%02d", number))
                                .font(.system(size: size * 0.24, weight: .medium, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.55))
                        }
                }
            }
            .frame(width: size, height: size)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.map { $0.isYou ? "Вы" : $0.name } ?? " ")
                    .font(.system(size: nameSize, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(String(format: "%02d", number))
                    .font(.system(size: 8, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .opacity(player == nil ? 0 : 1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct PvPTicketAvatar: View {
    let player: PvPPlayerRow
    let size: CGFloat

    var body: some View {
        PvPAvatarView(avatar: player.avatar, size: size,
                      isDimmed: player.tone == .away || player.tone == .offline)
            .overlay(alignment: .top) {
                if player.isHost {
                    Image(systemName: "crown.fill")
                        .font(.system(size: size * 0.22))
                        .foregroundStyle(PlaylistStyle.gold)
                        .offset(y: -size * 0.3)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if player.tone == .ready, !player.isHost {
                    Image(systemName: "checkmark")
                        .font(.system(size: size * 0.16, weight: .heavy))
                        .foregroundStyle(.black)
                        .frame(width: size * 0.34, height: size * 0.34)
                        .background(PvPHealth.green, in: Circle())
                        .overlay { Circle().strokeBorder(.black, lineWidth: 1.5) }
                        .offset(x: 2, y: 2)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.snappy, value: player.tone)
    }
}

/// Native menu on a player: for yourself it opens the profile, for others the host's tools.
private struct PvPPlayerMenu<Label: View>: View {
    let player: PvPPlayerRow
    let onPlayer: (PvPPlayerAction, String) -> Void
    let onEditProfile: () -> Void
    @ViewBuilder let label: Label

    var body: some View {
        Menu {
            Section(player.isYou ? "Вы" : player.name) {
                if player.isYou {
                    Button("Изменить профиль", systemImage: "person.crop.circle", action: onEditProfile)
                }
                if player.canHideForMe {
                    Button(player.isNameHidden ? "Показать имя" : "Скрыть имя", systemImage: player.isNameHidden ? "eye" : "eye.slash") {
                        onPlayer(.toggleHidden, player.uid)
                    }
                }
                if player.canHideName {
                    Button("Скрыть имя для всех", systemImage: "person.crop.circle.badge.exclamationmark") {
                        onPlayer(.hideName, player.uid)
                    }
                }
                if player.canKick {
                    Button("Удалить из комнаты", systemImage: "person.fill.xmark", role: .destructive) {
                        onPlayer(.kick, player.uid)
                    }
                }
            }
        } label: {
            label
        }
        .menuStyle(.button)
        .buttonStyle(PvPPaperButtonStyle())
    }
}

// MARK: - Background

/// Dark grey like the playlist ticket; the guilloche lines shift colour with tilt and can be switched off.
private struct PvPTicketBackground: View {
    let isMosaic: Bool
    let kind: PvPRoomKind

    @ObservedObject private var motion = PosterTilt.shared
    @AppStorage(PvPGuillocheStyle.storageKey) private var style = PvPGuillocheStyle.banknote.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.posterSwipeTurn) private var swipeTurn

    var body: some View {
        GeometryReader { proxy in
            let tilt = reduceMotion ? .zero : motion.phase + SIMD2(swipeTurn, 0)
            let shader = PvPGuillocheStyle(rawValue: style) ?? .banknote
            PvPTicketStyle.paper
                .colorEffect(ShaderLibrary.pvpGuilloche(.float2(proxy.size), .float2(tilt.x, tilt.y),
                                                     .float(isMosaic ? 0.5 : 0), .float(shader.shaderValue),
                                                     .color(PvPTicketStyle.tint(kind))),
                             isEnabled: isMosaic)
        }
        .posterTilt()
    }
}

#if DEBUG
/// The ticket in any state: pass a lobby fixture to see it inside a room.
private struct PvPTicketPreview: View {
    var kind: PvPRoomKind = .room
    var lobby: PvPMatchState?
    var code = ""
    var mediaType: MediaType = .movie
    var edgeStyle: TicketEdgeStyle = .straight

    @StateObject private var model = PvPTicketModel(service: PvPPreviewService(), makeSession: PvPPreview.session)

    var body: some View {
        PvPTicketCard(model: model, lobby: lobby.flatMap(PvPPreview.lobby), room: nil, isHeld: false, mediaType: mediaType,
                      width: 293, posterHeight: 440, edgeStyle: edgeStyle)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(.black)
            .onAppear {
                model.kind = kind
                model.code = code
            }
    }
}

private func readyGuest() -> PvPMatchState {
    var state = PvPMatchFixtures.lobbyGuest
    if let index = state.players.firstIndex(where: \.isYou) { state.players[index].ready = true }
    return state
}

#Preview("Пустой: комната") { PvPTicketPreview() }
#Preview("Пустой: дуэль") { PvPTicketPreview(kind: .duel) }
#Preview("Пустой: сериалы, фестоны") { PvPTicketPreview(mediaType: .tv, edgeStyle: .scalloped) }
#Preview("Ввод кода") { PvPTicketPreview(code: "4829") }
#Preview("Комната: хост") { PvPTicketPreview(lobby: PvPMatchFixtures.lobbyHost) }
#Preview("Комната: хост один") { PvPTicketPreview(lobby: PvPMatchFixtures.lobbyAlone) }
#Preview("Комната: гость") { PvPTicketPreview(lobby: PvPMatchFixtures.lobbyGuest) }
#Preview("Комната: гость готов (корешок оторван)") { PvPTicketPreview(lobby: readyGuest()) }
#Preview("Дуэль: лобби") { PvPTicketPreview(kind: .duel, lobby: PvPMatchFixtures.lobbyDuel) }

#Preview("Живой билет со сценарием") {
    @Previewable @StateObject var model = PvPTicketModel(service: PvPPreviewService(), makeSession: PvPPreview.session)
    PvPTicketView(model: model, mediaType: .movie, width: 293, posterHeight: 440, edgeStyle: .straight)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
}
#endif
