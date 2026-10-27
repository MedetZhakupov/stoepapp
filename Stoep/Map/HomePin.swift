import SwiftUI

struct HomePin: View {
    var isSelected: Bool
    var kind: MapPin.Kind = .home

    var body: some View {
        Image(systemName: kind == .works ? "hammer.fill" : "house.fill")
            .font(isSelected ? .title3 : .body)
            .foregroundStyle(kind == .works ? Color.stoepOnBrick : .stoepOnAccent)
            .padding(isSelected ? 10 : 7)
            .background(Circle().fill(fill))
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 3, y: 1)
            .animation(.spring, value: isSelected)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var fill: Color {
        switch kind {
        case .home: isSelected ? .stoepAccent : .stoepAccent.opacity(0.8)
        case .works: .stoepBrick
        }
    }
}
