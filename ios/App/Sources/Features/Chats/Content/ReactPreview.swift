import SwiftUI
import WebKit
import CryptoKit

private struct ReactPreviewScopeKey: EnvironmentKey { static let defaultValue: String? = nil }
extension EnvironmentValues {
    var reactPreviewScope: String? {
        get { self[ReactPreviewScopeKey.self] }
        set { self[ReactPreviewScopeKey.self] = newValue }
    }
}

enum ReactPreviewRuntimeIOS {
    private static let template: String? = {
        guard let url = Bundle.main.url(forResource: "react-preview-runtime", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let contract = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return contract["template"] as? String
    }()
    static func document(source: String) -> String {
        guard let template, let policy = DOMDisplayPolicyIOS.script,
              let data = try? JSONSerialization.data(withJSONObject: source, options: [.fragmentsAllowed]),
              let literal = String(data: data, encoding: .utf8) else {
            return "<p>Not executed: the offline React runtime or display policy is unavailable.</p>"
        }
        return template.replacingOccurrences(of: "<head>", with: "<head><script>" + policy.replacingOccurrences(of: "</script", with: "<\\/script") + "</script>")
            .replacingOccurrences(of: "__GS_REACT_STORAGE_BOOTSTRAP__", with: "")
            .replacingOccurrences(of: "__GS_REACT_SOURCE_LITERAL__", with: literal.replacingOccurrences(of: "<", with: "\\u003c"))
    }
    static func origin(scope: String) -> URL {
        let hash = SHA256.hash(data: Data(scope.utf8)).map { String(format: "%02x", $0) }.joined()
        return URL(string: "https://gs-react-\(hash.prefix(48)).invalid/")!
    }
}

/// Reveal an attached, measured canvas before waiting for JavaScript to finish.
/// Offscreen WebKit work can be throttled; didFinish alone is too late to reveal it.
private final class ReactCanvasWebView: WKWebView {
    var firstLayout: (() -> Void)?
    override func layoutSubviews() {
        super.layoutSubviews()
        guard window != nil, bounds.width > 0, bounds.height > 0, let firstLayout else { return }
        self.firstLayout = nil
        DispatchQueue.main.async(execute: firstLayout)
    }
}

/// Dedicated web origin per response/snippet. Genuine WebKit localStorage is
/// persistent, with no cookie/DOM/native-bridge access to the application.
struct ResponsiveReactPreviewIOS: View {
    let source: String
    let scope: String
    @State private var width: CGFloat = 320
    @State private var expanded = false
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        let baseHeight = min(520, max(220, width * 1.05))
        VStack(alignment: .leading, spacing: 4) {
            Button(expanded ? "Compact preview" : "Expand preview") { expanded.toggle() }
                .font(.subheadline)
                .frame(minHeight: 44)
            if failed {
                Text("The preview renderer stopped. Retry to reopen it.").font(.subheadline)
                Button("Retry preview") { attempt += 1; failed = false }.frame(minHeight: 44)
            } else {
                ReactPreviewIOS(source: source, scope: scope, onFailure: { failed = true })
                    .id(attempt)
                    .frame(maxWidth: .infinity)
                    .frame(height: expanded ? min(900, baseHeight * 1.6) : baseHeight)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onChange(of: source) { _, _ in attempt += 1; failed = false }
        .onChange(of: scope) { _, _ in attempt += 1; failed = false }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { measured in
            if measured > 0, measured.isFinite { width = measured }
        }
    }
}

struct ReactPreviewIOS: UIViewRepresentable {
    let source: String
    let scope: String
    var onFailure: () -> Void = {}
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let view = ReactCanvasWebView(frame: .zero, configuration: configuration)
        view.firstLayout = { [weak coordinator = context.coordinator, weak view] in
            if let view { coordinator?.revealCanvas(view) }
        }
        view.navigationDelegate = context.coordinator
        context.coordinator.webView = view
        view.scrollView.keyboardDismissMode = .interactive
        view.isOpaque = false
        view.backgroundColor = .clear
        view.accessibilityIdentifier = "react.preview"
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {
        context.coordinator.onFailure = onFailure
        let origin = ReactPreviewRuntimeIOS.origin(scope: scope)
        guard context.coordinator.lastSource != source || context.coordinator.origin != origin else { return }
        let coordinator = context.coordinator
        coordinator.lastSource = source
        coordinator.origin = origin
        coordinator.preparation?.cancel()
        let requestedSource = source
        coordinator.preparation = Task { @MainActor [weak coordinator, weak view] in
            let worker = Task.detached(priority: .userInitiated) {
                ReactPreviewRuntimeIOS.document(source: requestedSource)
            }
            let document = await withTaskCancellationHandler(operation: { await worker.value }, onCancel: { worker.cancel() })
            guard !Task.isCancelled, let coordinator, coordinator.active,
                  coordinator.lastSource == requestedSource, coordinator.origin == origin, let view else { return }
            coordinator.initialNavigation = true
            view.loadHTMLString(document, baseURL: origin)
        }
    }
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        coordinator.active = false
        coordinator.preparation?.cancel()
        coordinator.restoreKeyboardInset()
        view.stopLoading()
        view.navigationDelegate = nil
    }
    final class Coordinator: NSObject, WKNavigationDelegate {
        weak var webView: WKWebView?
        var active = true
        var preparation: Task<Void, Never>?
        var onFailure: () -> Void = {}
        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { fail() }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }
        private func fail(_ error: Error? = nil) {
            if let error, (error as NSError).code == NSURLErrorCancelled { return }
            guard active else { return }
            active = false
            preparation?.cancel()
            restoreKeyboardInset()
            DispatchQueue.main.async { [weak self] in self?.onFailure() }
        }
        private weak var adjustedScroll: UIScrollView?
        private var originalBottomInset: CGFloat?
        override init() {
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(keyboardChanged(_:)), name: UIResponder.keyboardDidShowNotification, object: nil)
        }
        deinit { NotificationCenter.default.removeObserver(self) }
        func restoreKeyboardInset() {
            if let scroll = adjustedScroll, let bottom = originalBottomInset {
                var inset = scroll.contentInset; inset.bottom = bottom; scroll.contentInset = inset
            }
            adjustedScroll = nil; originalBottomInset = nil
        }
        @objc private func keyboardChanged(_ note: Notification) {
            guard let web = webView, let window = web.window,
                  let keyboardValue = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue else { return }
            let keyboard = window.convert(keyboardValue.cgRectValue, from: nil)
            guard keyboard.minY < window.bounds.maxY else { restoreKeyboardInset(); return }
            // Establish actual DOM input focus, not a guessed UIKit responder
            // inside WebKit's private remote-input hierarchy. Read no values,
            // inject no events, and expose no generated-code native bridge.
            web.evaluateJavaScript("(function(){const e=document.activeElement;return !!(document.hasFocus()&&e&&e!==document.body&&(e.matches('input,textarea,select')||e.isContentEditable));})()") { [weak self, weak web] result, _ in
                #if DEBUG
                print("GS_REACT_FOCUS_CHECK: focused=\(result as? Bool == true)")
                #endif
                guard let self, let web, let window = web.window, result as? Bool == true else { return }
                var ancestor = web.superview
                var parent: UIScrollView?
                while let current = ancestor {
                    if let scroll = current as? UIScrollView { parent = scroll; break }
                    ancestor = current.superview
                }
                let scroll = parent ?? web.scrollView
                scroll.superview?.layoutIfNeeded()
                let visible = scroll.convert(scroll.bounds, to: window)
                let overlap = visible.intersection(keyboard)
                if self.adjustedScroll !== scroll { self.restoreKeyboardInset() }
                if !overlap.isNull && overlap.height > 0 {
                    if self.originalBottomInset == nil { self.originalBottomInset = scroll.contentInset.bottom }
                    self.adjustedScroll = scroll
                    var inset = scroll.contentInset
                    inset.bottom = max(self.originalBottomInset ?? 0, overlap.height)
                    if inset != scroll.contentInset { scroll.contentInset = inset }
                } else { self.restoreKeyboardInset() }
                // Actual failure pixels showed the WHOLE inline WK canvas below
                // the keyboard. Bring that native canvas into the measured
                // parent viewport, rather than subtracting visualViewport offsets
                // a second time from WebKit's already-panned DOM coordinates.
                let canvas = web.convert(web.bounds, to: window)
                let top = max(visible.minY, window.safeAreaInsets.top) + 8
                if canvas.maxY > keyboard.minY || canvas.minY < top {
                    let minimum = -scroll.adjustedContentInset.top
                    let maximum = max(minimum, scroll.contentSize.height - scroll.bounds.height + scroll.adjustedContentInset.bottom)
                    let y = min(maximum, max(minimum, scroll.contentOffset.y + canvas.minY - top))
                    if abs(y - scroll.contentOffset.y) > 0.5 {
                        scroll.setContentOffset(CGPoint(x: scroll.contentOffset.x, y: y), animated: false)
                    }
                }
                #if DEBUG
                print("GS_REACT_KEYBOARD_LAYOUT: parent=\(type(of: scroll)); viewport=\(visible); canvas=\(canvas); keyboard=\(keyboard); offset=\(scroll.contentOffset); size=\(scroll.contentSize)")
                #endif
            }
        }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            revealCanvas(webView)
        }
        func revealCanvas(_ webView: WKWebView) {
            // Run can be tapped while the new 420pt canvas is below the chat
            // viewport. Offscreen WebKit content is throttled and its controls
            // are not reliably exposed to accessibility or native hit testing.
            // Reveal the actual canvas in its containing conversation scroller;
            // do not pan the DOM or scroll the separate source-code editor.
            guard active, webView.window != nil else { return }
            var ancestor = webView.superview
            while let current = ancestor {
                if let scroll = current as? UIScrollView {
                    scroll.superview?.layoutIfNeeded()
                    let canvas = webView.convert(webView.bounds, to: scroll)
                    scroll.scrollRectToVisible(canvas.insetBy(dx: 0, dy: -8), animated: false)
                    break
                }
                ancestor = current.superview
            }
        }
        var lastSource: String?
        var origin: URL?
        var initialNavigation = true
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            let expected = action.request.url == origin || action.request.url?.absoluteString == "about:blank"
            let initial = initialNavigation && action.navigationType == .other
                && action.targetFrame?.isMainFrame != false && expected
            // Only consume the initial navigation allowance when that exact
            // document is accepted. An unrelated canceled action must not leave
            // the real first document permanently blank. Later links stay blocked.
            if initial { initialNavigation = false }
            decisionHandler(initial ? .allow : .cancel)
        }
    }
}
