import SwiftUI

/// A saved home or an upcoming-works marker. The open home has no pin; its building is highlighted instead.
struct HomePin: View {
    var kind: MapPin.Kind = .home

    var body: some View {
        Image(systemName: kind == .works ? "hammer.fill" : "house.fill")
            .font(.body)
            .foregroundStyle(kind == .works ? Color.stoepOnBrick : .stoepOnAccent)
            .padding(7)
            .background(Circle().fill(kind == .works ? Color.stoepBrick : .stoepAccent.opacity(0.8)))
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 3, y: 1)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
