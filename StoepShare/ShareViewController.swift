import MapKit
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// Share extension: reads the address from the shared link's path and hands the link to the app.
/// It never loads the listing page.
final class ShareViewController: UIViewController {
    private let model = ShareModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        let host = UIHostingController(rootView: ShareView(model: model, open: { [weak self] in self?.openInApp() }, cancel: { [weak self] in self?.cancel() }))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)

        Task { await model.load(from: extensionContext?.inputItems as? [NSExtensionItem] ?? []) }
    }

    private func openInApp() {
        guard let link = model.appLink else { return }
        // Extensions can't call UIApplication.shared; reach the app through the responder chain.
        var responder: UIResponder? = self
        while let current = responder {
            if let application = current as? UIApplication {
                application.open(link.url)
                break
            }
            responder = current.next
        }
        extensionContext?.completeRequest(returningItems: nil)
    }

    private func cancel() {
        extensionContext?.cancelRequest(withError: CocoaError(.userCancelled))
    }
}

@Observable
final class ShareModel {
    enum Phase {
        case loading
        case parsed(ParsedListingAddress, URL)
        /// A link without a readable address: the app opens a search instead.
        case unreadable(URL?)
    }

    private(set) var phase: Phase = .loading
    /// A map snapshot around the parsed address, or `nil` while it's made or if the address can't be placed.
    private(set) var preview: UIImage?

    var appLink: AppLink? {
        switch phase {
        case .loading: nil
        case .parsed(_, let url): .openListing(url)
        case .unreadable(let url): url.map(AppLink.openListing)
        }
    }

    func load(from items: [NSExtensionItem]) async {
        let url = await Self.firstURL(in: items)
        if let url, let address = ListingURLParser.parse(url) {
            phase = .parsed(address, url)
            preview = await Self.mapPreview(for: address)
        } else {
            phase = .unreadable(url)
        }
    }

    /// Places the address with Apple's geocoder and snapshots the map around it. MapKit, not Mapbox:
    /// a snapshot stays well inside the extension's memory limit.
    private static func mapPreview(for address: ParsedListingAddress) async -> UIImage? {
        let query = [ "\(address.street) \(address.number)", address.city, "Nederland"].compactMap { $0 }.joined(separator: ", ")
        guard let request = MKGeocodingRequest(addressString: query),
              let location = try? await request.mapItems.first?.location else { return nil }

        let options = MKMapSnapshotter.Options()
        options.region = MKCoordinateRegion(center: location.coordinate, latitudinalMeters: 450, longitudinalMeters: 450)
        options.size = previewSize
        options.pointOfInterestFilter = .excludingAll
        guard let snapshot = try? await MKMapSnapshotter(options: options).start() else { return nil }

        let accent = UIColor(named: "AccentColor") ?? .systemBlue
        let onAccent = UIColor(named: "OnAccent") ?? .white
        return UIGraphicsImageRenderer(size: previewSize).image { _ in
            snapshot.image.draw(at: .zero)
            let point = snapshot.point(for: location.coordinate)
            let pin = CGRect(x: point.x - 18, y: point.y - 18, width: 36, height: 36)
            UIColor.white.setFill()
            UIBezierPath(ovalIn: pin.insetBy(dx: -2, dy: -2)).fill()
            accent.setFill()
            UIBezierPath(ovalIn: pin).fill()
            let house = UIImage(systemName: "house.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold))?
                .withTintColor(onAccent, renderingMode: .alwaysOriginal)
            if let house {
                house.draw(at: CGPoint(x: point.x - house.size.width / 2, y: point.y - house.size.height / 2))
            }
        }
    }

    private static let previewSize = CGSize(width: 360, height: 230)

    private static func firstURL(in items: [NSExtensionItem]) async -> URL? {
        for provider in items.flatMap({ $0.attachments ?? [] }) {
            if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
               let url = try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier) as? URL {
                return url
            }
            if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
               let text = try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier) as? String,
               let url = ListingURLParser.firstURL(in: text) {
                return url
            }
        }
        return nil
    }
}

struct ShareView: View {
    let model: ShareModel
    var open: () -> Void
    var cancel: () -> Void

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                switch model.phase {
                case .loading:
                    ProgressView()
                        .frame(maxWidth: .infinity)
                case .parsed(let address, _):
                    mapPreview
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "\(address.street) \(address.number)\(address.suffix.map { "-\($0.uppercased())" } ?? "")")
                            .stoepFont(.title)
                            .foregroundStyle(.stoepInk)
                        if let city = address.city {
                            Text(verbatim: city)
                                .font(.stoep(.subheadline))
                                .foregroundStyle(.stoepInkSecondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Text("Stoep only reads the address from a shared link. It never loads or stores the listing itself.")
                        .font(.stoep(.footnote))
                        .foregroundStyle(.stoepInkSecondary)
                case .unreadable:
                    ContentUnavailableView {
                        Label {
                            Text("No address found")
                                .font(.stoep(.section))
                                .foregroundStyle(.stoepInk)
                        } icon: {
                            Image(systemName: "mappin.slash")
                                .foregroundStyle(.stoepInkSecondary)
                        }
                    } description: {
                        Text("Open Stoep to search for the address instead.")
                            .font(.stoep(.subheadline))
                            .foregroundStyle(.stoepInkSecondary)
                    }
                }

                Spacer(minLength: 0)

                Button(action: open) {
                    Text("Open in Stoep")
                        .font(.stoep(.headline))
                        .foregroundStyle(.stoepOnAccent)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(.stoepAccent, in: .capsule)
                }
                .buttonStyle(.plain)
                .opacity(model.appLink == nil ? 0.4 : 1)
                .disabled(model.appLink == nil)
            }
            .padding(24)
            .background(.stoepSurface)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel, action: cancel)
                }
            }
            .navigationTitle(Text("Stoep"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .tint(.stoepAccent)
        .font(.stoep(.body))
    }

    private var mapPreview: some View {
        ZStack {
            Rectangle().fill(.stoepTile)
            if let preview = model.preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFill()
                    .transition(.opacity)
            } else {
                Image(systemName: "map")
                    .font(.system(size: 28))
                    .foregroundStyle(.stoepInkTertiary)
            }
        }
        .frame(height: 230)
        .frame(maxWidth: .infinity)
        .clipShape(.rect(cornerRadius: 24))
        .animation(.easeOut(duration: 0.25), value: model.preview != nil)
        .accessibilityHidden(true)
    }
}
