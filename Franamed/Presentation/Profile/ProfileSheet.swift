//
//  ProfileSheet.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 14.08.2026.
//

import SwiftUI

struct ProfileSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @AppStorage(Haptics.enabledKey) private var hapticsEnabled = true
    @AppStorage(TicketEdgeStyle.storageKey) private var hasScallops = false
    @AppStorage(DebugSettings.screenProtectionKey) private var isScreenProtected = true
    @AppStorage(DebugSettings.resultStubPlacementKey) private var stubPlacement = ResultStubPlacement.behindForm

    @EnvironmentObject private var session: SessionStore
    let mediaFacade: MediaFacadeProtocol

    @State private var isConfirmingReset = false
    @State private var isCurating = false
    @State private var isShowingCredits = false
    @Namespace private var creditsZoom
    @State private var cacheSize: Int?
    @State private var isClearingCache = false

    private var cacheStatus: String {
        if isClearingCache { return String(localized: "Clearing…") }
        guard let cacheSize else { return "…" }
        return cacheSize == 0 ? String(localized: "Empty") : cacheSize.formatted(.byteCount(style: .file))
    }

    private var currentLanguageName: String {
        let code = Locale.current.language.languageCode?.identifier ?? "en"
        return Locale.current.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code.uppercased()
    }

    private var isCacheClearDisabled: Bool {
        isClearingCache || cacheSize == nil || cacheSize == 0
    }

    var body: some View {
        NavigationStack {
            List {
                if let user = session.user {
                    Section("Account") {
                        LabeledContent("Account", value: user.isAnonymous ? String(localized: "Anonymous") : (user.displayName ?? "Apple ID"))
                        if session.canModerate {
                            LabeledContent("Role", value: user.role.displayName)
                        }
                    }
                    if session.canModerate {
                        Section {
                            Toggle("Exclude my play", isOn: Binding(
                                get: { user.statsExcluded },
                                set: { excluded in Task { await session.setStatsExcluded(excluded) } }
                            ))
                        } footer: {
                            Text("While enabled, your rounds don't count toward global title and daily stats.")
                        }
                    }
                }

                if session.isAdmin {
                    Section("Team") {
                        Button("Curation") {
                            isCurating = true
                        }
                    }
                }

                Section("Settings") {
                    Toggle("Haptics", isOn: $hapticsEnabled)
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        HStack {
                            Text("Language")
                                .foregroundStyle(Color.primary)
                            Spacer()
                            Text(currentLanguageName)
                                .foregroundStyle(Color(.secondaryLabel))
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color(.tertiaryLabel))
                        }
                    }
                }

                if session.isAdmin {
                    Section {
                        Toggle("Hide frame from capture", isOn: $isScreenProtected)
                        Toggle("Clip stub with form", isOn: Binding(
                            get: { stubPlacement == .clippedByForm },
                            set: { stubPlacement = $0 ? .clippedByForm : .behindForm }
                        ))
                        Toggle("Scalloped ticket edges", isOn: $hasScallops)
                    }
                }

                Section {
                    Button {
                        Task { await clearCache() }
                    } label: {
                        LabeledContent("Clear cache", value: cacheStatus)
                    }
                    .disabled(isCacheClearDisabled)
                } footer: {
                    Text("Posters, frames, and movie info will re-download as needed. Playlists and game progress are kept.")
                }

                Section {
                    Button("Reset played", role: .destructive) {
                        isConfirmingReset = true
                    }
                    .confirmationDialog(
                        "Reset played titles in curated random?",
                        isPresented: $isConfirmingReset,
                        titleVisibility: .visible
                    ) {
                        Button("Reset", role: .destructive) {
                            Task { try? await mediaFacade.resetPlayedTitles() }
                        }
                    } message: {
                        Text("All titles will become new again. This cannot be undone.")
                    }
                } footer: {
                    Button {
                        isShowingCredits = true
                    } label: {
                        Label("Credits", systemImage: "film")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .matchedTransitionSource(id: "credits", in: creditsZoom)
                    .padding(.top, 18)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                }

                Section {
                    VStack(spacing: 10) {
                        Image("TMDB_logo")
                            .resizable()
                            .scaledToFit()
                            .frame(height: 12)

                        Text("This app uses the TMDB API but is not endorsed or certified by TMDB.")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 280)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .navigationTitle("Profile")
            .fullScreenCover(isPresented: $isCurating) {
                CuratingHostingView { isCurating = false }
            }
            .fullScreenCover(isPresented: $isShowingCredits) {
                RoundNavigation {
                    CreditsView(mediaFacade: mediaFacade)
                        .toolbar {
                            ToolbarItem(placement: .topBarLeading) {
                                Button {
                                    isShowingCredits = false
                                } label: {
                                    Image(systemName: "xmark")
                                }
                                .keyboardShortcut(.cancelAction)
                            }
                        }
                }
                .ignoresSafeArea()
                .interactiveDismissDisabled()
                .navigationTransition(.zoom(sourceID: "credits", in: creditsZoom))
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
