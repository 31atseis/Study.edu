import SwiftUI
import WebKit

public struct MaterialPreview: View {
    private let markdown: String

    public init(markdown: String) {
        self.markdown = markdown
    }

    public var body: some View {
        if MaterialPreviewResources.pageURL != nil {
            PreviewWebView(markdown: markdown)
        } else {
            ScrollView {
                Text(markdown).frame(maxWidth: .infinity, alignment: .leading).padding()
            }
        }
    }
}

enum MaterialPreviewResources {
    static let pageURL: URL? = {
        let main = Bundle.main
        let imageBundle = Bundle(for: BundleAnchor.self)
        let roots = [main.resourceURL, main.bundleURL, main.bundleURL.deletingLastPathComponent(),
                     imageBundle.resourceURL, imageBundle.bundleURL, imageBundle.bundleURL.deletingLastPathComponent()]
        return findPage(in: roots.compactMap { $0 })
    }()

    static func findPage(in roots: [URL]) -> URL? {
        for root in roots {
            let resourceBundle = root.appendingPathComponent("DesignSystem_DesignSystem.bundle", isDirectory: true)
            let locations = [root, resourceBundle, resourceBundle.appendingPathComponent("Contents/Resources")]
            for location in locations {
                let page = location.appendingPathComponent("Math/index.html")
                if FileManager.default.fileExists(atPath: page.path) { return page }
            }
        }
        return nil
    }

    private final class BundleAnchor {}
}

private struct PreviewWebView {
    let markdown: String

    func makeCoordinator() -> PreviewCoordinator { PreviewCoordinator() }

    func create(_ coordinator: PreviewCoordinator) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = coordinator
        if let page = MaterialPreviewResources.pageURL {
            view.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
        }
        return view
    }
}

#if os(macOS)
extension PreviewWebView: NSViewRepresentable {
    func makeNSView(context: Context) -> WKWebView { create(context.coordinator) }
    func updateNSView(_ view: WKWebView, context: Context) {
        context.coordinator.apply(markdown, in: view)
    }
}
#else
extension PreviewWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView { create(context.coordinator) }
    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.apply(markdown, in: view)
    }
}
#endif

private final class PreviewCoordinator: NSObject, WKNavigationDelegate {
    private var markdown = ""
    private var isReady = false
    private var pendingRender: DispatchWorkItem?

    func apply(_ value: String, in view: WKWebView) {
        guard value != markdown else { return }
        markdown = value
        queueRender(in: view)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isReady = true
        queueRender(in: webView)
    }

    func webView(
        _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
        decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
        let allowed = action.navigationType == .other && action.request.url == MaterialPreviewResources.pageURL
        decisionHandler(allowed ? .allow : .cancel)
    }

    private func queueRender(in view: WKWebView) {
        guard isReady else { return }
        pendingRender?.cancel()
        let work = DispatchWorkItem { [weak view, markdown] in
            guard let value = try? JSONEncoder().encode(markdown),
                  let literal = String(data: value, encoding: .utf8) else { return }
            view?.evaluateJavaScript("showMaterial(\(literal))", completionHandler: nil)
        }
        pendingRender = work
        DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(90), execute: work)
    }
}
