//
//  RoundFiltersView.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 18.08.2026.
//

import SwiftUI

struct RoundFiltersView: View {
    private static let applyBottomSpace: CGFloat = 20

    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: RoundFiltersViewModel
    @State private var applyBottomGap: CGFloat = 0
    let onApply: (RoundSetup) -> Void
    let onPlayOptionsChange: (Int, ShuffleMode) -> Void

    init(mediaFacade: MediaFacadeProtocol, source: RoundSource, mediaType: MediaType, setup: RoundSetup, onPlayOptionsChange: @escaping (Int, ShuffleMode) -> Void, onApply: @escaping (RoundSetup) -> Void) {
        _viewModel = StateObject(wrappedValue: RoundFiltersViewModel(mediaFacade: mediaFacade, source: source, mediaType: mediaType, initialSetup: setup))
        self.onApply = onApply
        self.onPlayOptionsChange = onPlayOptionsChange
    }

    private var frameCountBinding: Binding<Double> {
        Binding(
            get: { Double(viewModel.frameCount) },
            set: { viewModel.frameCount = Int($0) }
        )
    }

    private var minVoteCountBinding: Binding<Double?> {
        Binding(
            get: { viewModel.filters.minVoteCount.map(Double.init) },
            set: { viewModel.filters.minVoteCount = $0.map { Int($0) } }
        )
    }

    private var yearSectionFooterText: LocalizedStringKey {
        switch viewModel.mediaType {
        case .movie: "Movie release year."
        case .tv: "First season release year."
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                DifficultyFilterSection(frameCount: $viewModel.frameCount)
                if viewModel.source == .curated {
                    ShuffleFilterSection(shuffle: $viewModel.shuffle)
                }

                YearRangeFilterSection(
                    earliestYear: MediaFilters.earliestYear,
                    currentYear: RoundFiltersViewModel.currentYear,
                    footerText: yearSectionFooterText,
                    isEnabled: $viewModel.limitYears,
                    yearFrom: $viewModel.yearFrom,
                    yearTo: $viewModel.yearTo
                )

                OptionalThresholdFilterSection(
                    title: "Rating",
                    toggleTitle: "At least",
                    footer: "Average TMDB viewer rating.",
                    range: 0...10,
                    step: 0.5,
                    defaultValue: RoundFiltersViewModel.defaultMinRating,
                    formattedValue: { $0.formatted(.number.precision(.fractionLength(1))) },
                    isEnabled: $viewModel.limitRating,
                    value: $viewModel.filters.minRating
                )

                GenresFilterSection(viewModel: viewModel)

                OptionalThresholdFilterSection(
                    title: "Votes",
                    toggleTitle: "Minimum",
                    footer: "Number of viewer votes. Ratings with few votes are unreliable.",
                    range: 0...5000,
                    step: 100,
                    defaultValue: RoundFiltersViewModel.defaultMinVoteCount,
                    formattedValue: { Int($0).formatted() },
                    isEnabled: $viewModel.limitVoteCount,
                    value: minVoteCountBinding
                )

                LanguageFilterSection(selectedCodes: $viewModel.filters.originalLanguages)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
            .interactiveDismissDisabled(viewModel.hasChanges)
            .toolbar { toolbarContent }
            .safeAreaInset(edge: .bottom) { applyButton }
            .task { await viewModel.loadGenres() }
            .onChange(of: viewModel.frameCount) { onPlayOptionsChange(viewModel.frameCount, viewModel.shuffle) }
            .onChange(of: viewModel.shuffle) { onPlayOptionsChange(viewModel.frameCount, viewModel.shuffle) }
            .task(id: viewModel.previewFilters) { await viewModel.refreshPreview(filters: viewModel.previewFilters) }
        }
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            if viewModel.hasChanges {
                Menu {
                    Button("Discard changes", role: .destructive) {
                        dismiss()
                    }
                } label: {
                    Image(systemName: "xmark")
                }
            } else {
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Clear", systemImage: "arrow.counterclockwise") {
                viewModel.clearFilters()
            }
            .disabled(!viewModel.hasFilters)
        }
    }

    private var applyButton: some View {
        Button {
            onApply(viewModel.setup)
            dismiss()
        } label: {
            ZStack {
                Text(viewModel.applyButtonTitle)
                    .opacity(viewModel.isCheckingPreview ? 0 : 1)
                if viewModel.isCheckingPreview {
                    ProgressView()
                }
            }
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .tint(viewModel.isApplyDisabled ? .gray : Accent.action)
        .foregroundStyle(viewModel.isApplyDisabled ? .white : Accent.actionForeground)
        .disabled(viewModel.isApplyDisabled)
        .padding(.horizontal, 32)
        .padding(.top, 8)
        .padding(.bottom, applyBottomGap)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { inset in
            applyBottomGap = max(0, Self.applyBottomSpace - inset)
        }
    }
}

#if DEBUG
#Preview {
    RoundFiltersView(mediaFacade: PreviewMediaFacade(), source: .tmdb, mediaType: .movie, setup: RoundSetup(), onPlayOptionsChange: { _, _ in }) { _ in }
}

#Preview("Курируемый") {
    RoundFiltersView(mediaFacade: PreviewMediaFacade(), source: .curated, mediaType: .movie, setup: RoundSetup(), onPlayOptionsChange: { _, _ in }) { _ in }
}
#endif
