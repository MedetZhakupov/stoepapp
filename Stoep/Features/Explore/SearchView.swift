import SwiftUI

/// Address search: the field is focused on open, suggestions come from `/v1/suggest`, a suggestion opens the property.
struct SearchView: View {
    @Bindable var model: ExploreModel
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(.stoepInkSecondary)
                    TextField("Search an address", text: $model.searchText)
                        .font(.stoep(.body))
                        .foregroundStyle(.stoepInk)
                        .focused($isFieldFocused)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.words)
                        .onSubmit { model.submitSearch(model.searchText) }
                    if !model.searchText.isEmpty {
                        Button {
                            model.searchText = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.stoepInkTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text("Clear"))
                    }
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .background(.stoepTile, in: .capsule)

                Button("Cancel") { model.isSearching = false }
                    .font(.stoep(.headline))
                    .foregroundStyle(.stoepAccentText)
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 16)
            .padding(.top, 16)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    PasteLinkButton(style: .row) { model.openPasted($0) }
                        .padding(.bottom, 12)

                    if !model.suggestions.isEmpty {
                        Text("Addresses")
                            .textCase(.uppercase)
                            .font(.stoep(.caption))
                            .foregroundStyle(.stoepInkSecondary)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(model.suggestions) { candidate in
                            Button {
                                model.select(candidate)
                            } label: {
                                SuggestionRow(candidate: candidate, query: model.searchText)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("Address search: PDOK Locatieserver")
                        .font(.stoep(.caption))
                        .foregroundStyle(.stoepInkSecondary)
                        .padding(.top, 16)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(.stoepSurface)
        .task(id: model.searchText) { await model.loadSuggestions() }
        .onAppear { isFieldFocused = true }
    }
}

private struct SuggestionRow: View {
    let candidate: AddressCandidate
    let query: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "mappin.circle")
                .font(.system(size: 22))
                .foregroundStyle(.stoepAccent)
            VStack(alignment: .leading, spacing: 2) {
                Text(highlighted(lines.first))
                    .font(.stoep(.body))
                    .foregroundStyle(.stoepInk)
                if let second = lines.second {
                    Text(verbatim: second)
                        .font(.stoep(.footnote))
                        .foregroundStyle(.stoepInkSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    /// "Keizersgracht 123, 1015CJ Amsterdam" → street and number, then postcode and city.
    private var lines: (first: String, second: String?) {
        guard let comma = candidate.label.range(of: ", ") else { return (candidate.label, nil) }
        return (String(candidate.label[..<comma.lowerBound]), String(candidate.label[comma.upperBound...]))
    }

    /// The part of the address that matches what was typed, in bold.
    private func highlighted(_ text: String) -> AttributedString {
        var result = AttributedString(text)
        let needle = query.trimmingCharacters(in: .whitespaces)
        if !needle.isEmpty, let range = result.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) {
            result[range].font = .stoep(.body, weight: .heavy)
        }
        return result
    }
}
