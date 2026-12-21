import SwiftUI
import WebKit

struct Authorization: Identifiable {
    let id = UUID()
    let url: URL
    let state: String
    static func trusted(_ url: URL?) -> Bool {
        guard let url else { return false }
        return url.scheme == "https" && url.host == "accounts.firefox.com" &&
            (url.port == nil || url.port == 443) && url.user == nil && url.password == nil
    }
}

struct MozillaView: UIViewRepresentable {
    let request: Authorization
    let script: String
    let finish: (UUID, String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let controller = config.userContentController
        if !request.state.isEmpty {
            controller.addUserScript(WKUserScript(source: script, injectionTime: .atDocumentStart, forMainFrameOnly: true))
            controller.add(context.coordinator, name: "folioOAuth")
        }
        let view = WKWebView(frame: .zero, configuration: config)
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: request.url))
        return view
    }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.navigationDelegate = nil
        view.stopLoading()
        view.configuration.userContentController.removeScriptMessageHandler(forName: "folioOAuth")
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        let parent: MozillaView
        init(_ parent: MozillaView) { self.parent = parent }
        func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if action.targetFrame?.isMainFrame == false { decisionHandler(.allow); return }
            decisionHandler(Authorization.trusted(action.request.url) ? .allow : .cancel)
        }
        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            let origin = message.frameInfo.securityOrigin
            guard message.name == "folioOAuth", message.frameInfo.isMainFrame,
                  origin.protocol == "https", origin.host == "accounts.firefox.com",
                  origin.port == 0 || origin.port == 443,
                  Authorization.trusted(message.webView?.url),
                  let data = message.body as? [String:String],
                  data["state"] == parent.request.state,
                  let code = data["code"], !code.isEmpty else { return }
            parent.finish(parent.request.id, code)
        }
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { parent.finish(parent.request.id, nil) }
        }
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            if (error as NSError).code != NSURLErrorCancelled { parent.finish(parent.request.id, nil) }
        }
    }
}
