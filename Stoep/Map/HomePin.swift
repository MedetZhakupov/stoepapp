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

/// An "Around you" place on the map: an icon chip (the names are in the list below), or the home in Delft blue.
struct PlaceMarker: View {
    let place: MapPlace

    var body: some View {
        Image(systemName: place.systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(place.isHome ? Color.stoepOnAccent : .stoepAccentText)
            .frame(width: 28, height: 28)
            .background(place.isHome ? Color.stoepAccent : .stoepSurface, in: .circle)
            .overlay(Circle().stroke(place.isHome ? Color.white : .stoepSeparator, lineWidth: place.isHome ? 2 : 1))
            .shadow(radius: 2, y: 1)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityLabel(Text(verbatim: place.label))
    }
}
