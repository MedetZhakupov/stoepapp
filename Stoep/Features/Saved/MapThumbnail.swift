import CoreLocation
import SwiftUI

/// A 64 pt map snapshot of a saved home, loaded off the scroll path from `MapThumbnailCache`.
struct MapThumbnail: View {
    let bagId: String
    let coordinate: CLLocationCoordinate2D

    @Environment(\.colorScheme) private var colorScheme
    @State private var image: UIImage?

    private static let size = CGSize(width: 64, height: 64)

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14).fill(.stoepTile)
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .transition(.opacity)
            } else {
                Image(systemName: "house.fill")
                    .foregroundStyle(.stoepAccentText)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(.rect(cornerRadius: 14))
        .accessibilityHidden(true)
        .task(id: colorScheme) {
            let loaded = await MapThumbnailCache.shared.image(bagId: bagId, coordinate: coordinate, size: Self.size, isDark: colorScheme == .dark)
            withAnimation(.easeOut(duration: 0.2)) { image = loaded }
        }
    }
}
