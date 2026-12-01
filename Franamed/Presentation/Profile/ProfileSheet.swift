//
//  ProfileSheet.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 14.08.2026.
//

import SwiftUI

struct ProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(Haptics.enabledKey) private var hapticsEnabled = true
    @AppStorage(TicketEdgeStyle.storageKey) private var hasScallops = false
    @AppStorage(DebugSettings.screenProtectionKey) private var isScreenProtected = true
    @AppStorage(DebugSettings.resultStubPlacementKey) private var stubPlacement = ResultStubPlacement.behindForm

    @EnvironmentObject private var session: SessionStore
    let mediaFacade: MediaFacadeProtocol

    @State private var isConfirmingReset = false
    @State private var isCurating = false
    @State private var cacheSize: Int?
    @State private var isClearingCache = false

    private var cacheStatus: String {
        if isClearingCache { return "Очистка…" }
        guard let cacheSize else { return "…" }
        return cacheSize == 0 ? "Пусто" : cacheSize.formatted(.byteCount(style: .file))
    }

    private var isCacheClearDisabled: Bool {
        isClearingCache || cacheSize == nil || cacheSize == 0
    }

    var body: some View {
        NavigationStack {
            List {
                if let user = session.user {
                    Section("Аккаунт") {
                        LabeledContent("Аккаунт", value: user.isAnonymous ? "Анонимный" : (user.displayName ?? "Apple ID"))
                        if session.canModerate {
                            LabeledContent("Роль", value: user.role.displayName)
                        }
                    }
                    if session.canModerate {
                        Section {
                            Toggle("Не учитывать мою игру", isOn: Binding(
                                get: { user.statsExcluded },
                                set: { excluded in Task { await session.setStatsExcluded(excluded) } }
                            ))
                        } footer: {
                            Text("Пока включено, твои раунды не попадают в общую статистику тайтлов и ежедневки.")
                        }
                    }
                }

                if session.isAdmin {
                    Section("Для команды") {
                        Button("Курация") {
                            isCurating = true
                        }
                    }
                }

                Section("Настройки") {
                    Toggle("Вибрация", isOn: $hapticsEnabled)
                }

                #if DEBUG
                Section {
                    Toggle("Прятать кадр от съёмки", isOn: $isScreenProtected)
                    Toggle("Обрезать корешок формой", isOn: Binding(
                        get: { stubPlacement == .clippedByForm },
                        set: { stubPlacement = $0 ? .clippedByForm : .behindForm }
                    ))
                    Toggle("Вырезы по краю билета", isOn: $hasScallops)
                }
                #endif

                Section {
                    Button {
                        Task { await clearCache() }
                    } label: {
                        LabeledContent("Очистить кэш", value: cacheStatus)
                    }
                    .disabled(isCacheClearDisabled)
                } footer: {
                    Text("Постеры, кадры и сведения о фильмах скачаются заново по мере показа. Подборки и игровой прогресс сохранятся.")
                }

                Section {
                    Button("Сбросить сыгранное", role: .destructive) {
                        isConfirmingReset = true
                    }
                    .confirmationDialog(
                        "Сбросить сыгранное в курируемом рандоме?",
                        isPresented: $isConfirmingReset,
                        titleVisibility: .visible
                    ) {
                        Button("Сбросить", role: .destructive) {
                            Task { try? await mediaFacade.resetPlayedTitles() }
                        }
                    } message: {
                        Text("Все тайтлы снова станут новыми. Это нельзя отменить.")
                    }
                }
            }
            .navigationTitle("Профиль")
            .fullScreenCover(isPresented: $isCurating) {
                CuratingHostingView { isCurating = false }
            }
            .task { cacheSize = await CacheMaintenance.diskUsage() }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
        }
    }

    private func clearCache() async {
        isClearingCache = true
        await CacheMaintenance.clearAll()
        cacheSize = 0
        isClearingCache = false
    }
}

#if DEBUG
#Preview {
    ProfileSheet(mediaFacade: PreviewMediaFacade())
        .environmentObject(SessionStore(auth: PreviewAuthService()))
}
#endif
