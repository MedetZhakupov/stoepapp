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
        } else {
            phase = .unreadable(url)
        }
    }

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
            VStack(spacing: 20) {
                switch model.phase {
                case .loading:
                    ProgressView()
                case .parsed(let address, _):
                    VStack(spacing: 6) {
                        Image(systemName: "house.fill")
                            .font(.largeTitle)
                            .foregroundStyle(Color.accentColor)
                        Text(verbatim: "\(address.street) \(address.number)\(address.suffix.map { "-\($0.uppercased())" } ?? "")")
                            .stoepFont(.title)
                        if let city = address.city {
                            Text(verbatim: city).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                case .unreadable:
                    ContentUnavailableView(
                        "No address found",
                        systemImage: "mappin.slash",
                        description: Text("Open Stoep to search for the address instead.")
                    )
                }

                Spacer()

                Button(action: open) {
                    Text("Open in Stoep")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(model.appLink == nil)
            }
            .padding(24)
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
}
