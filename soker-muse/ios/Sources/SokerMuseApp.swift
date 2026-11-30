import SwiftUI
import WebKit

@main
struct SokerMuseApp: App {
    var body: some Scene {
        WindowGroup {
            PreviewWebView()
                .background(Color.white.ignoresSafeArea())
                .preferredColorScheme(.light)
        }
    }
}

private struct PreviewWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let nativeLayout = WKUserScript(
            source: """
            const nativeStyle = document.createElement('style');
            nativeStyle.textContent = `
                html, body { background: white; }
                .preview { width: 100%; padding: 0; }
                .preview-strip { height: 33px; margin: 0; border-radius: 0; padding: 0 7px; }
                .phone-shell {
                    height: calc(100dvh - 33px);
                    min-height: 0;
                    border-radius: 0;
                    box-shadow: none;
                    display: grid;
                    grid-template-rows: auto minmax(0, 1fr) auto;
                    overflow: visible;
                    isolation: auto;
                    --bottom-height: 0px;
                }
                .status-bar { display: none; }
                .app-header, .bottom-stack { position: relative; inset: auto; }
                .header-actions { padding-top: 12px; }
                .viewport { padding-top: 14px; padding-bottom: 10px; }
                .bottom-stack { padding: 8px 16px 16px; }
                .top-veil, .glass-pill, .phone-shell:has(.sheet[open])::after {
                    -webkit-backdrop-filter: none;
                    backdrop-filter: none;
                }
            `;
            document.head.append(nativeStyle);
            """,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        )
        configuration.userContentController.addUserScript(nativeLayout)

        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        if let page = Bundle.main.url(forResource: "index", withExtension: "html") {
            webView.loadFileURL(page, allowingReadAccessTo: page)
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
