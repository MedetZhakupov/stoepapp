import SwiftUI

/// One kind of place in "Around you": what was found, or that nothing was found within the radius searched.
struct NearbyGroup: Identifiable {
    var type: PlaceType
    var places: [Report.NearbyPlace]
    var search: Report.NearbySearch?
    var id: PlaceType { type }
}

extension Report {
    /// Every kind that was searched or found, in a fixed order, so the list and the map show the same things.
    var nearbyGroups: [NearbyGroup] {
        let searched = free.nearbySearched ?? []
        let order: [PlaceType] = [.train, .metro, .tram, .bus, .supermarket, .school, .park, .other]
        return order.compactMap { type in
            let places = nearby.filter { $0.type == type }.sorted { $0.distanceM < $1.distanceM }
            let search = searched.first { $0.type == type }
            guard !places.isEmpty || search != nil else { return nil }
            return NearbyGroup(type: type, places: places, search: search)
        }
    }
}

/// "Around you" grouped by kind: every place with its distance, and "None within 1 km" for kinds with nothing nearby.
struct NearbyList: View {
    let groups: [NearbyGroup]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(groups) { group in
                VStack(alignment: .leading, spacing: 8) {
                    Label {
                        Text(group.type.title)
                    } icon: {
                        Image(systemName: group.type.systemImage)
                            .scaledSymbol(size: 13, weight: .semibold, relativeTo: .caption)
                            .foregroundStyle(.stoepAccentText)
                    }
                    .font(.stoep(.caption))
                    .foregroundStyle(.stoepInkSecondary)
                    .accessibilityAddTraits(.isHeader)

                    if group.places.isEmpty {
                        emptyText(for: group)
                            .font(.stoep(.subheadline))
                            .foregroundStyle(.stoepInkSecondary)
                    }
                    ForEach(group.places) { place in
                        HStack(alignment: .firstTextBaseline) {
                            Text(verbatim: place.name)
                                .font(.stoep(.body))
                                .foregroundStyle(.stoepInk)
                            Spacer(minLength: 8)
                            Text(verbatim: place.distanceM.formattedDistance)
                                .font(.stoep(.value))
                                .foregroundStyle(.stoepInkSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func emptyText(for group: NearbyGroup) -> Text {
        guard let search = group.search, !search.isUnavailable else { return Text("Not available right now") }
        return Text("None within \(search.radiusM.formattedDistance)")
    }
}
