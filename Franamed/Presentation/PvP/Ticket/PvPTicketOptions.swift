//
//  PvPTicketOptions.swift
//  Franamed
//
//  Created by Claude on 22.11.2026.
//

import SwiftUI

/// Look-and-feel variants of the PvP ticket that are still being decided.
/// Switched from the ticket screen's debug menu; each stores its choice in user defaults.
enum PvPFlipDirection: String, CaseIterable, Identifiable {
    /// Room → Duel turns one way, Duel → Room turns back the same way it came.
    case backAndForth
    /// Every turn brings the right edge towards you and sends the left edge away.
    case towardYou

    static let storageKey = "pvpFlipDirection"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .backAndForth: "Туда и обратно"
        case .towardYou: "Всегда правым краем к себе"
        }
    }

    /// `FlipEngine.flip(towardsTrailing:)` for a turn from `old` to `new`.
    func towardsTrailing(from old: PvPRoomKind) -> Bool {
        switch self {
        case .backAndForth: old != .room
        case .towardYou: true
        }
    }
}

/// What a swipe on the ticket does while you're inside a room or duel.
enum PvPRoomSwipe: String, CaseIterable, Identifiable {
    /// The poster gives a few points with heavy resistance, then springs back to the centre.
    case rubberBand
    /// Nothing moves; a light tap of haptics says the ticket is held in place.
    case blocked
    /// The poster resists like the rubber band; a full swipe asks whether to leave.
    case leaveMenu

    static let storageKey = "pvpRoomSwipe"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .rubberBand: "Пружинит и возвращается"
        case .blocked: "Не двигается, только отклик"
        case .leaveMenu: "Свайп предлагает выйти"
        }
    }
}

/// How poster and stub content appear when you enter or leave a room.
enum PvPPrintStyle: String, CaseIterable, Identifiable {
    case ink
    case blur

    static let storageKey = "pvpPrintStyle"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .ink: "Печать краской слева направо"
        case .blur: "Размытие"
        }
    }
}

/// Colour of the guilloche lines.
enum PvPGuillocheStyle: String, CaseIterable, Identifiable {
    /// Printed ink in the mode's colour; tilting only leans it towards neighbouring hues.
    case banknote
    /// The whole spectrum runs along the lines.
    case rainbow

    static let storageKey = "pvpGuillocheStyle"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .banknote: "Как на купюре"
        case .rainbow: "Радуга"
        }
    }

    var shaderValue: Float { self == .rainbow ? 0 : 1 }
}

#if DEBUG
/// Debug: fake players added to the lobby on the ticket, to see a full room.
enum PvPLobbyBots {
    static let storageKey = "pvpLobbyBots"

    static func adding(_ count: Int, to lobby: PvPLobbyScreen) -> PvPLobbyScreen {
        guard count > 0 else { return lobby }
        let names = ["Бот с очень длинным именем", "Кинокритик", "Попкорн", "Тихий зритель", "Режиссёр", "Оператор", "Монтажёр"]
        let icons = ["popcorn", "clapper", "masks", "star", "projector", "film", "ticket"]
        let colors = ["orange", "blue", "purple", "pink", "teal", "indigo", "green"]
        let room = max(0, (lobby.kind == .duel ? 2 : 8) - lobby.players.count)
        let bots = (0..<min(count, room)).map { index in
            PvPPlayerRow(uid: "bot-\(index)", name: names[index % names.count],
                         avatar: PvPAvatar(icon: icons[index % icons.count], color: colors[index % colors.count]),
                         isYou: false, isHost: false, status: "", tone: index.isMultiple(of: 2) ? .ready : .waiting,
                         isNameHidden: false, canKick: false, canHideName: false, canHideForMe: false)
        }
        return PvPLobbyScreen(kind: lobby.kind, code: lobby.code, invite: lobby.invite, players: lobby.players + bots,
                              seats: lobby.seats, settings: lobby.settings, summary: lobby.summary,
                              primary: lobby.primary, hint: lobby.hint)
    }
}

/// The ticket screen's debug menu: every undecided variant in one place.
struct PvPTicketOptionsMenu: View {
    @AppStorage(PvPFlipDirection.storageKey) private var flip = PvPFlipDirection.towardYou.rawValue
    @AppStorage(PvPRoomSwipe.storageKey) private var swipe = PvPRoomSwipe.rubberBand.rawValue
    @AppStorage(PvPPrintStyle.storageKey) private var print = PvPPrintStyle.ink.rawValue
    @AppStorage(PvPGuillocheStyle.storageKey) private var guilloche = PvPGuillocheStyle.banknote.rawValue
    @AppStorage(PvPTearFeel.storageKey) private var tearFeel = PvPTearFeel.game.rawValue
    @AppStorage(PvPLobbyBots.storageKey) private var bots = 0

    var body: some View {
        Menu("PvP", systemImage: "ladybug") {
            picker("Переворот", selection: $flip, PvPFlipDirection.allCases.map { ($0.rawValue, $0.title) })
            picker("Свайп в комнате", selection: $swipe, PvPRoomSwipe.allCases.map { ($0.rawValue, $0.title) })
            picker("Вход и выход", selection: $print, PvPPrintStyle.allCases.map { ($0.rawValue, $0.title) })
            picker("Цвет гильоша", selection: $guilloche, PvPGuillocheStyle.allCases.map { ($0.rawValue, $0.title) })
            picker("Отрыв корешка", selection: $tearFeel, PvPTearFeel.allCases.map { ($0.rawValue, $0.title) })
            Picker(selection: $bots) {
                ForEach(0...7, id: \.self) { Text($0 == 0 ? "Без ботов" : "\($0)").tag($0) }
            } label: {
                Text("Боты в лобби")
                Text("Фальшивые игроки на билете")
            }
            .pickerStyle(.menu)
        }
    }

    private func picker(_ title: String, selection: Binding<String>, _ options: [(String, String)]) -> some View {
        Picker(selection: selection) {
            ForEach(options, id: \.0) { Text($0.1).tag($0.0) }
        } label: {
            Text(title)
            Text(options.first { $0.0 == selection.wrappedValue }?.1 ?? "")
        }
        .pickerStyle(.menu)
    }
}
#endif
