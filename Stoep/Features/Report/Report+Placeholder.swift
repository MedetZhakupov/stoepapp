import Foundation

extension Report {
    /// Shape-only report rendered with `.redacted(reason: .placeholder)` while loading.
    static let placeholder = Report(
        id: "placeholder",
        generatedAt: .now,
        address: Address(bagId: "", street: "Placeholder street", number: "00", postcode: "1000AA", city: "Amsterdam", lat: 52.37, lon: 4.89,
                         buurtCode: "", buurtName: "Neighbourhood"),
        free: Free(
            building: Building(buildYear: 1900, areaM2: 80, use: "woonfunctie", unitsInBuilding: 4, monument: false),
            energy: Energy(label: "C", registeredOn: .now),
            valueLatest: ValueLatest(year: 2025, wozEur: 520_000)
        ),
        pass: Pass(
            value: Value(woz: [WOZPoint(year: 2024, eur: 500_000), WOZPoint(year: 2025, eur: 520_000)], estimateLow: 500_000, estimateHigh: 550_000, method: nil),
            neighbourhood: NeighbourhoodStats(name: "Neighbourhood", households: 1000, familiesPct: 20, ownerOccupiedPct: 40, avgIncomeEur: 50_000)
        ),
        sources: []
    )
}
