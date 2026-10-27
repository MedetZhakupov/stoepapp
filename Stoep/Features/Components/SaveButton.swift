import SwiftData
import SwiftUI

/// Saves or unsaves a home. The only place the brick colour is used.
struct SaveButton: View {
    let report: Report

    @Environment(\.modelContext) private var modelContext
    @Query private var saved: [SavedHome]
    @State private var savedCount = 0

    init(report: Report) {
        self.report = report
        let bagId = report.address.bagId
        _saved = Query(filter: #Predicate<SavedHome> { $0.bagId == bagId })
    }

    private var isSaved: Bool { !saved.isEmpty }

    var body: some View {
        Button(action: toggleSaved) {
            Image(systemName: isSaved ? "heart.fill" : "heart")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(.stoepOnAccent)
                .frame(width: 44, height: 44)
                .background(.stoepAccent, in: .circle)
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isSaved ? Text("Saved") : Text("Save"))
        .accessibilityAddTraits(isSaved ? .isSelected : [])
        .sensoryFeedback(.success, trigger: savedCount)
    }

    private func toggleSaved() {
        if let home = saved.first {
            modelContext.delete(home)
        } else {
            modelContext.insert(SavedHome(report: report))
            savedCount += 1
        }
    }
}
