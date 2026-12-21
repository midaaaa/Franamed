//
//  RoundFiltersView.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 18.08.2026.
//

import SwiftUI
import UIKit

struct RoundFiltersView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var viewModel: RoundFiltersViewModel
    let onApply: (RoundSetup) -> Void
    let onPlayOptionsChange: (Int, ShuffleMode) -> Void

    init(mediaFacade: MediaFacadeProtocol, source: RoundSource, mediaType: MediaType, setup: RoundSetup, onPlayOptionsChange: @escaping (Int, ShuffleMode) -> Void, onApply: @escaping (RoundSetup) -> Void) {
        _viewModel = StateObject(wrappedValue: RoundFiltersViewModel(mediaFacade: mediaFacade, source: source, mediaType: mediaType, initialSetup: setup))
        self.onApply = onApply
        self.onPlayOptionsChange = onPlayOptionsChange
    }

    var body: some View {
        FiltersNavigationRepresentable(
            viewModel: viewModel,
            onApply: onApply,
            onPlayOptionsChange: onPlayOptionsChange,
            onDismiss: { dismiss() }
        )
        .ignoresSafeArea()
        .interactiveDismissDisabled(viewModel.hasChanges)
    }
}

private struct FiltersNavigationRepresentable: UIViewControllerRepresentable {
    let viewModel: RoundFiltersViewModel
    let onApply: (RoundSetup) -> Void
    let onPlayOptionsChange: (Int, ShuffleMode) -> Void
    let onDismiss: () -> Void

    func makeUIViewController(context: Context) -> FiltersNavigationController {
        FiltersNavigationController(
            viewModel: viewModel,
            onApply: onApply,
            onPlayOptionsChange: onPlayOptionsChange,
            onDismiss: onDismiss
        )
    }

    func updateUIViewController(_ controller: FiltersNavigationController, context: Context) {
        controller.syncState()
    }
}

private struct RoundFiltersFormView: View {
    @ObservedObject var viewModel: RoundFiltersViewModel
    let onPlayOptionsChange: (Int, ShuffleMode) -> Void
    let onOpenGenres: () -> Void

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

            GenresFilterSection(viewModel: viewModel, onOpen: onOpenGenres)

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
        .scrollEdgeEffectHidden(for: .bottom)
        .task { await viewModel.loadGenres() }
        .onChange(of: viewModel.frameCount) { onPlayOptionsChange(viewModel.frameCount, viewModel.shuffle) }
        .onChange(of: viewModel.shuffle) { onPlayOptionsChange(viewModel.frameCount, viewModel.shuffle) }
        .task(id: viewModel.previewFilters) { await viewModel.refreshPreview(filters: viewModel.previewFilters) }
    }
}

private final class FilterHost: UIHostingController<AnyView> {
    var pinnedToolbarItems: [UIBarButtonItem]?

    override var toolbarItems: [UIBarButtonItem]? {
        get { pinnedToolbarItems ?? super.toolbarItems }
        set { super.toolbarItems = newValue }
    }

    override func setToolbarItems(_ toolbarItems: [UIBarButtonItem]?, animated: Bool) {
        super.setToolbarItems(pinnedToolbarItems ?? toolbarItems, animated: animated)
    }
}

private final class FiltersNavigationController: UINavigationController {
    enum ApplyStyle: Equatable {
        case active
        case unchanged
        case nothingFound
        case loading
    }

    struct ApplyStateKey: Equatable {
        let title: String
        let style: ApplyStyle
    }

    private let viewModel: RoundFiltersViewModel
    private let onApply: (RoundSetup) -> Void
    private let onPlayOptionsChange: (Int, ShuffleMode) -> Void
    private let onDismiss: () -> Void
    private let searchQuery = GenreSearchQuery()

    private let applyButton = UIButton(type: .system)
    private lazy var applyWidthConstraint = applyButton.widthAnchor.constraint(equalToConstant: Self.applyMaxWidth)
    private var lastApplyState: ApplyStateKey?
    private var lastHasChanges: Bool?

    private weak var rootHost: FilterHost?
    private weak var genresHost: FilterHost?
    private var clearFiltersItem: UIBarButtonItem?
    private var clearGenresItem: UIBarButtonItem?

    private static let applyHorizontalInset: CGFloat = 24
    private static let applyHeight: CGFloat = 52
    private static let applyMaxWidth: CGFloat = 480
    private static let toolbarMinBottomGap: CGFloat = 16
    private static let primaryToolbarActionIdentifier = "filters.primaryToolbarAction"
    private static let searchAnchorIdentifier = "filters.searchAnchor"

    init(
        viewModel: RoundFiltersViewModel,
        onApply: @escaping (RoundSetup) -> Void,
        onPlayOptionsChange: @escaping (Int, ShuffleMode) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.viewModel = viewModel
        self.onApply = onApply
        self.onPlayOptionsChange = onPlayOptionsChange
        self.onDismiss = onDismiss
        super.init(nibName: nil, bundle: nil)
        applyButton.addTarget(self, action: #selector(handleApply), for: .touchUpInside)
        NSLayoutConstraint.activate([
            applyWidthConstraint,
            applyButton.heightAnchor.constraint(equalToConstant: Self.applyHeight),
        ])
        setViewControllers([makeRoot()], animated: false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setToolbarHidden(false, animated: false)
        syncState()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        let systemBottom = view.safeAreaInsets.bottom - additionalSafeAreaInsets.bottom
        let extra = max(0, Self.toolbarMinBottomGap - systemBottom)
        if additionalSafeAreaInsets.bottom != extra { additionalSafeAreaInsets.bottom = extra }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let width = min(Self.applyMaxWidth, max(0, view.bounds.width - 2 * Self.applyHorizontalInset))
        if applyWidthConstraint.constant != width {
            applyWidthConstraint.constant = width
        }
    }

    func syncState() {
        syncApplyButton()
        syncCloseItem()
        clearFiltersItem?.isEnabled = viewModel.hasFilters
        clearGenresItem?.isEnabled = viewModel.filters.genres != nil
        isModalInPresentation = viewModel.hasChanges
    }

    private var currentApplyStyle: ApplyStyle {
        if viewModel.isCheckingPreview { return .loading }
        if viewModel.previewResultsCount == 0 { return .nothingFound }
        if !viewModel.hasChanges { return .unchanged }
        return .active
    }

    private func syncApplyButton() {
        let stateKey = ApplyStateKey(title: viewModel.applyButtonTitle, style: currentApplyStyle)
        guard lastApplyState != stateKey else { return }
        lastApplyState = stateKey

        var configuration = stateKey.style == .active
            ? UIButton.Configuration.prominentGlass()
            : UIButton.Configuration.glass()
        configuration.title = stateKey.style == .loading ? nil : stateKey.title
        configuration.showsActivityIndicator = stateKey.style == .loading
        switch stateKey.style {
        case .active:
            configuration.baseBackgroundColor = UIColor(Accent.action)
            configuration.baseForegroundColor = UIColor(Accent.actionForeground)
        case .unchanged:
            configuration.baseForegroundColor = .white
        case .nothingFound:
            configuration.baseForegroundColor = .secondaryLabel
        case .loading:
            configuration.activityIndicatorColorTransformer = UIConfigurationColorTransformer { _ in .white }
        }
        configuration.buttonSize = .large
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var attributes = attributes
            attributes.font = .preferredFont(forTextStyle: .headline)
            return attributes
        }
        applyButton.configuration = configuration
        applyButton.isUserInteractionEnabled = stateKey.style == .active
    }

    private func syncCloseItem() {
        let hasChanges = viewModel.hasChanges
        guard lastHasChanges != hasChanges, let rootHost else { return }
        lastHasChanges = hasChanges
        rootHost.navigationItem.leftBarButtonItem = makeCloseItem(hasChanges: hasChanges)
    }

    private func makeRoot() -> UIViewController {
        let root = RoundFiltersFormView(
            viewModel: viewModel,
            onPlayOptionsChange: onPlayOptionsChange,
            onOpenGenres: { [weak self] in self?.openGenres() }
        )
        let host = FilterHost(rootView: AnyView(root))
        host.view.backgroundColor = .clear
        let item = host.navigationItem
        item.largeTitleDisplayMode = .never
        item.backButtonDisplayMode = .minimal
        item.leftBarButtonItem = makeCloseItem(hasChanges: viewModel.hasChanges)
        lastHasChanges = viewModel.hasChanges

        let clearItem = UIBarButtonItem(
            title: String(localized: "Clear"),
            image: UIImage(systemName: "arrow.counterclockwise"),
            primaryAction: UIAction { [weak self] _ in self?.viewModel.clearFilters() }
        )
        clearItem.isEnabled = viewModel.hasFilters
        item.rightBarButtonItem = clearItem
        clearFiltersItem = clearItem

        item.searchController = UISearchController(searchResultsController: nil)
        item.preferredSearchBarPlacement = .integrated
        item.searchBarPlacementAllowsToolbarIntegration = true

        let applyItem = UIBarButtonItem(customView: applyButton)
        applyItem.hidesSharedBackground = true
        applyItem.identifier = Self.primaryToolbarActionIdentifier

        let searchAnchor = item.searchBarPlacementBarButtonItem
        searchAnchor.identifier = Self.searchAnchorIdentifier
        searchAnchor.isHidden = true

        host.pinnedToolbarItems = [.flexibleSpace(), applyItem, .flexibleSpace(), searchAnchor]
        rootHost = host
        return host
    }

    private func openGenres() {
        guard transitionCoordinator == nil, viewControllers.count == 1 else { return }
        searchQuery.text = ""
        pushViewController(makeGenres(), animated: true)
    }

    private func makeGenres() -> UIViewController {
        let genres = GenrePickerView(viewModel: viewModel, searchQuery: searchQuery)
        let host = FilterHost(rootView: AnyView(genres))
        host.view.backgroundColor = .clear
        let item = host.navigationItem
        item.title = String(localized: "Genres")
        item.largeTitleDisplayMode = .never

        let clearItem = UIBarButtonItem(
            title: String(localized: "Clear"),
            image: UIImage(systemName: "arrow.counterclockwise"),
            primaryAction: UIAction { [weak self] _ in self?.viewModel.filters.genres = nil }
        )
        clearItem.isEnabled = viewModel.filters.genres != nil
        item.rightBarButtonItem = clearItem
        clearGenresItem = clearItem

        let search = UISearchController(searchResultsController: nil)
        search.searchResultsUpdater = self
        search.obscuresBackgroundDuringPresentation = false
        item.searchController = search
        item.preferredSearchBarPlacement = .integrated
        item.searchBarPlacementAllowsToolbarIntegration = true

        let searchItem = item.searchBarPlacementBarButtonItem
        searchItem.identifier = Self.primaryToolbarActionIdentifier
        host.pinnedToolbarItems = [searchItem]
        genresHost = host
        return host
    }

    private func makeCloseItem(hasChanges: Bool) -> UIBarButtonItem {
        if hasChanges {
            let discard = UIAction(title: String(localized: "Discard changes"), attributes: .destructive) { [weak self] _ in
                self?.onDismiss()
            }
            return UIBarButtonItem(image: UIImage(systemName: "xmark"), menu: UIMenu(children: [discard]))
        }
        return UIBarButtonItem(systemItem: .close, primaryAction: UIAction { [weak self] _ in self?.onDismiss() })
    }

    @objc private func handleApply() {
        onApply(viewModel.setup)
        onDismiss()
    }
}

extension FiltersNavigationController: UISearchResultsUpdating {
    func updateSearchResults(for searchController: UISearchController) {
        searchQuery.text = searchController.searchBar.text ?? ""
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
