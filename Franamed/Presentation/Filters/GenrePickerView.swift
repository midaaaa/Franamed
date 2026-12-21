//
//  GenrePickerView.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 18.08.2026.
//

import Combine
import SwiftUI

final class GenreSearchQuery: ObservableObject {
    @Published var text = ""
}

struct GenrePickerView: View {
    @ObservedObject var viewModel: RoundFiltersViewModel
    @ObservedObject var searchQuery: GenreSearchQuery

    private var filteredGenres: [Genre] {
        guard !searchQuery.text.isEmpty else { return viewModel.genres }
        return viewModel.genres.filter { $0.name.localizedCaseInsensitiveContains(searchQuery.text) }
    }

    var body: some View {
        List(filteredGenres) { genre in
            Button {
                viewModel.toggleGenre(genre.id)
            } label: {
                HStack {
                    Text(genre.name)
                    Spacer()
                    if isSelected(genre) {
                        Image(systemName: "checkmark")
                    }
                }
            }
            .foregroundStyle(.primary)
        }
        .scrollEdgeEffectHidden(for: .bottom)
        .task {
            await viewModel.loadGenres()
        }
    }

    private func isSelected(_ genre: Genre) -> Bool {
        viewModel.filters.genres?.contains(genre.id) == true
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        GenrePickerView(
            viewModel: RoundFiltersViewModel(mediaFacade: PreviewMediaFacade(), source: .tmdb, mediaType: .movie, initialSetup: RoundSetup()),
            searchQuery: GenreSearchQuery()
        )
    }
}
#endif
