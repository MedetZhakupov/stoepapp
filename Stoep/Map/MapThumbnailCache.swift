import MapKit
import UIKit

/// Small map snapshots of saved homes, made once with `MKMapSnapshotter` and cached on disk per BAG id and appearance.
actor MapThumbnailCache {
    static let shared = MapThumbnailCache()

    private let directory: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let directory = caches.appending(path: "MapThumbnails", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }()
    private var memory: [String: UIImage] = [:]

    func image(bagId: String, coordinate: CLLocationCoordinate2D, size: CGSize, isDark: Bool) async -> UIImage? {
        let key = "\(bagId)-\(isDark ? "dark" : "light")"
        if let image = memory[key] { return image }
        let file = directory.appending(path: "\(key).png")
        if let data = try? Data(contentsOf: file), let image = UIImage(data: data) {
            memory[key] = image
            return image
        }
        guard let image = await Self.snapshot(coordinate: coordinate, size: size, isDark: isDark) else { return nil }
        memory[key] = image
        try? image.pngData()?.write(to: file, options: .atomic)
        return image
    }

    @MainActor
    private static func snapshot(coordinate: CLLocationCoordinate2D, size: CGSize, isDark: Bool) async -> UIImage? {
        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: coordinate, latitudinalMeters: 220, longitudinalMeters: 220)
        options.size = size
        options.pointOfInterestFilter = .excludingAll
        options.traitCollection = UITraitCollection(userInterfaceStyle: isDark ? .dark : .light)
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }

        // The home as an accent dot with a white ring, like the map pin.
        let accent = UIColor(named: "AccentColor")?.resolvedColor(with: options.traitCollection) ?? .systemBlue
        return UIGraphicsImageRenderer(size: size).image { _ in
            snapshot.image.draw(at: .zero)
            let point = snapshot.point(for: coordinate)
            let dot = CGRect(x: point.x - 7, y: point.y - 7, width: 14, height: 14)
            UIColor.white.setFill()
            UIBezierPath(ovalIn: dot.insetBy(dx: -2, dy: -2)).fill()
            accent.setFill()
            UIBezierPath(ovalIn: dot).fill()
        }
    }
}
