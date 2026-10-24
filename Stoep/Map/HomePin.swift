import SwiftUI

struct HomePin: View {
    var isSelected: Bool

    var body: some View {
        Image(systemName: "house.fill")
            .font(isSelected ? .title3 : .body)
            .foregroundStyle(.stoepOnAccent)
            .padding(isSelected ? 10 : 7)
            .background(Circle().fill(isSelected ? Color.stoepAccent : Color.stoepAccent.opacity(0.8)))
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 3, y: 1)
            .animation(.spring, value: isSelected)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}
