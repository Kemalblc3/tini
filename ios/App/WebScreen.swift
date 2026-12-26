import SwiftUI
import WebKit

/// Uygulamanın yüzü: yayındaki Tını sayfası. Sayfa güncellenince uygulama da güncellenir.
struct WebScreen: UIViewRepresentable {
    static let home = URL(string: "https://kemalblc3.github.io/tini/")!

    func makeCoordinator() -> Bridge { Bridge() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.userContentController.addScriptMessageHandler(context.coordinator, contentWorld: .page, name: "tini")
        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = .black
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.scrollView.bounces = false
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.load(URLRequest(url: Self.home))
        return web
    }

    func updateUIView(_ view: WKWebView, context: Context) {}
}

/// Sayfa ile uygulama arasındaki köprü. Yalnızca kendi sayfamızdan gelen iletileri kabul eder.
final class Bridge: NSObject, WKScriptMessageHandlerWithReply, WKNavigationDelegate, WKUIDelegate {
    @MainActor
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) async -> (Any?, String?) {
        let origin = message.frameInfo.securityOrigin
        guard message.frameInfo.isMainFrame, origin.protocol == "https", origin.host == WebScreen.home.host,
              let body = message.body as? [String: Any], let type = body["type"] as? String else { return (nil, "izin yok") }
        switch type {
        case "login":
            guard let cid = body["cid"] as? String, let access = body["access"] as? String, let refresh = body["refresh"] as? String else { return (nil, "eksik") }
            Auth.shared.save(cid: cid, access: access, refresh: refresh, expires: (body["expires"] as? Double ?? 0) / 1000)
            Engine.shared.foreground()
            return (true, nil)
        case "token":
            do {
                let token = try await Auth.shared.token(force: body["force"] as? Bool ?? false)
                return (["access": token, "expires": Auth.shared.expires * 1000], nil)
            } catch let error as Auth.Failure { return (["status": error.status], nil) } catch { return (["status": 0], nil) }
        case "offset":
            if let id = body["id"] as? String { Engine.shared.setOffset(id: id, ms: body["ms"] as? Double ?? 0) }
            return (true, nil)
        case "status":
            return (Engine.shared.status, nil)
        case "card":
            await Engine.shared.setEnabled(body["on"] as? Bool ?? true)
            return (Engine.shared.status, nil)
        case "logout":
            Auth.shared.clear()
            await Engine.shared.stop()
            return (true, nil)
        default: return (nil, "bilinmiyor")
        }
    }

    func webView(_ web: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = action.request.url, url.scheme == "https" { UIApplication.shared.open(url) }
        return nil
    }

    func webView(_ web: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        // İnternet yoksa birkaç saniyede bir yeniden dene
        if (error as NSError).code == NSURLErrorCancelled { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak web] in if web?.url == nil { web?.load(URLRequest(url: WebScreen.home)) } }
    }

    func webView(_ web: WKWebView, didFinish navigation: WKNavigation!) {
        guard Demo.on else { return }
        // Derleme testi: sayfa gerçekten çiziliyor mu
        DispatchQueue.main.asyncAfter(deadline: .now() + 12) {
            web.evaluateJavaScript("JSON.stringify([location.href,document.title,!document.getElementById('setup').hidden,!!(window.webkit&&webkit.messageHandlers.tini),(()=>{const g=document.createElement('canvas').getContext('webgl2');return g?g.getParameter(g.VERSION):'yok'})(),document.getElementById('msg').textContent])") { value, error in
                try? "\(value ?? "-") \(error?.localizedDescription ?? "")\n".write(to: URL.documentsDirectory.appending(path: "web.txt"), atomically: true, encoding: .utf8)
            }
        }
    }

    func webViewWebContentProcessDidTerminate(_ web: WKWebView) { web.reload() }
}
