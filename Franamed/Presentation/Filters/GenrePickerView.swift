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
        List {
            if searchQuery.text.isEmpty {
                allGenresRow
            }

            ForEach(filteredGenres) { genre in
                genreRow(genre)
            }
        }
        .scrollEdgeEffectHidden(for: .bottom)
        .task {
            await viewModel.loadGenres()
        }
    }

    private var allGenresRow: some View {
        Button {
            viewModel.filters.genres = nil
        } label: {
            HStack {
                Text("All genres")
                Spacer()
                if viewModel.filters.genres == nil {
                    Image(systemName: "checkmark")
                }
            }
        }
        .foregroundStyle(.primary)
    }

    private func genreRow(_ genre: Genre) -> some View {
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
