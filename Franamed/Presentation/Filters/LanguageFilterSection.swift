//
//  LanguageFilterSection.swift
//  Franamed
//
//  Created by Дмитрий Филимонов on 19.08.2026.
//

import SwiftUI

struct LanguageFilterSection: View {
    private static let defaultCodes = ["en", "ru", "ja", "fr", "es"]
    private static let moreCodes = [
        "ko", "de", "it", "zh", "hi", "pt", "tr", "th", "sv", "da",
        "ar", "id", "vi", "pl", "nl", "fi", "no", "cs", "el", "he",
        "uk", "ro", "hu", "fa", "bn"
    ]

    private static func languages(for codes: [String]) -> [Language] {
        codes.map { code in
            let name = Locale.current.localizedString(forLanguageCode: code)?.localizedCapitalized ?? code.uppercased()
            return Language(code: code, name: name)
        }
    }

    @Binding var selectedCodes: [String]?
    @State private var showsAllLanguages = false

    private var orderedLanguages: [Language] {
        let codes = showsAllLanguages ? Self.defaultCodes + Self.moreCodes : Self.defaultCodes
        var result = Self.languages(for: codes)

        if let systemCode = Locale.current.language.languageCode?.identifier,
           let index = result.firstIndex(where: { $0.code == systemCode }) {
            result.insert(result.remove(at: index), at: 0)
        }

        if let englishIndex = result.firstIndex(where: { $0.code == "en" }), englishIndex != 0 {
            result.insert(result.remove(at: englishIndex), at: 1)
        }

        return result
    }

    var body: some View {
        Section {
            anyLanguageRow

            ForEach(orderedLanguages) { language in
                languageRow(language)
            }

            Button(showsAllLanguages ? LocalizedStringKey("Hide") : LocalizedStringKey("Show all")) {
                showsAllLanguages.toggle()
            }
        } header: {
            header
        } footer: {
            Text("Match any selected language.")
        }
    }

    private var anyLanguageRow: some View {
        Button {
            selectedCodes = nil
        } label: {
            HStack {
                Text("Any")
                Spacer()
                if selectedCodes == nil {
                    Image(systemName: "checkmark")
                }
            }
        }
        .foregroundStyle(.primary)
    }

    private func languageRow(_ language: Language) -> some View {
        Button {
            toggle(language.code)
        } label: {
            HStack {
                Text(language.name)
                Spacer()
                if isSelected(language.code) {
                    Image(systemName: "checkmark")
                }
            }
        }
        .foregroundStyle(.primary)
    }

    private var header: some View {
        HStack {
            Text("Original language")
            Spacer()
            if selectedCodes?.isEmpty == false {
                Button("Clear") {
                    selectedCodes = nil
                }
                .font(.caption)
                .textCase(nil)
            }
        }
    }

    private func isSelected(_ code: String) -> Bool {
        selectedCodes?.contains(code) == true
    }

    private func toggle(_ code: String) {
        var current = selectedCodes ?? []
        if let index = current.firstIndex(of: code) {
            current.remove(at: index)
        } else {
            current.append(code)
        }
        selectedCodes = current.isEmpty ? nil : current
    }
}

private struct LanguageFilterSectionPreview: View {
    @State var selectedCodes: [String]?

    var body: some View {
        Form {
            LanguageFilterSection(selectedCodes: $selectedCodes)
        }
    }
}

#Preview {
    LanguageFilterSectionPreview(selectedCodes: nil)
}
