import Cocoa
import WebKit

// Finder and other apps retain the entire mouse and keyboard interaction surface.
private final class CanvasWindow: NSWindow {
    override var canBecomeMain: Bool { false }
    override var canBecomeKey: Bool { false }
    init(on screen: NSScreen) {
        super.init(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
        title = "Pelagic"
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) + 1)
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle, .fullScreenNone]
        ignoresMouseEvents = true
        isMovable = false
        hasShadow = false
        isOpaque = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        isExcludedFromWindowsMenu = true
        animationBehavior = .none
        backgroundColor = NSColor(srgbRed: 0.004, green: 0.025, blue: 0.08, alpha: 1)
        setFrame(screen.frame, display: false)
    }
}

private final class SceneMessages: NSObject, WKScriptMessageHandler {
    weak var target: Desktop?
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, let data = message.body as? [String: Any] else { return }
        if let error = data["error"] as? String { target?.failed(error) }
        else if data["ready"] as? Bool == true { target?.didLoad() }
    }
}

extension NSScreen {
    var identity: UInt32 {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }
}

final class Desktop: NSObject, WKNavigationDelegate, NSWindowDelegate {
    private let canvas: CanvasWindow
    let web: WKWebView
    private var ready = false
    private var closed = false
    private var failedCount = 0
    private var pending: DispatchWorkItem?
    private var requested = false
    private let directory = Bundle.main.resourceURL!
    weak var manager: Controller?
    var window: NSWindow { canvas }

    init(on screen: NSScreen, manager: Controller) {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let messages = SceneMessages()
        configuration.userContentController.add(messages, name: "pelagic")
        configuration.preferences.isTextInteractionEnabled = false
        canvas = CanvasWindow(on: screen)
        web = WKWebView(frame: NSRect(origin: .zero, size: screen.frame.size), configuration: configuration)
        self.manager = manager
        super.init()
        messages.target = self
        web.navigationDelegate = self
        web.autoresizingMask = [.width, .height]
        web.underPageBackgroundColor = canvas.backgroundColor
        #if VERIFY
        if CameraChecks.phase != nil { canvas.alphaValue = 0 }
        #endif
        canvas.delegate = self
        canvas.contentView = web
        load()
    }
    private func load() {
        ready = false
        let file = directory.appendingPathComponent("Scene.html")
        web.loadFileURL(file, allowingReadAccessTo: directory)
    }
    func didLoad() {
        guard !closed && !ready else { return }
        ready = true
        manager?.pictureProblem = nil
        update()
    }
    func failed(_ reason: String) {
        guard !closed else { return }
        NSLog("Pelagic renderer: %@", reason)
        ready = false
        canvas.orderOut(nil)
        guard failedCount < 3 else {
            manager?.pictureProblem = "Unable to render the scene. Turn Wallpaper off and on to try again."
            return
        }
        failedCount += 1
        pending?.cancel()
        let retry = DispatchWorkItem { [weak self] in
            if self?.closed == false { self?.load() }
        }
        pending = retry
        DispatchQueue.main.asyncAfter(deadline: .now() + Double(failedCount), execute: retry)
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failed("WebKit restarted") }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { failed(error.localizedDescription) }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { failed(error.localizedDescription) }
    }
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(navigationAction.request.url?.isFileURL == true ? .allow : .cancel)
    }
    func update(on screen: NSScreen? = nil) {
        guard !closed, let manager else { return }
        if let screen, canvas.frame != screen.frame {
            canvas.setFrame(screen.frame, display: true)
        }
        requested = manager.wallpaper
        guard ready else { return }
        if requested && !canvas.isVisible { canvas.orderFrontRegardless() }
        if !requested && canvas.isVisible { canvas.orderOut(nil) }
        configure()
    }
    private func configure() {
        guard !closed, ready, let manager else { return }
        let visible = requested && canvas.occlusionState.contains(.visible) && !manager.displaySleeping
        let seconds = manager.sceneTime
        var info = manager.framing.values
        info["playing"] = manager.motion
        info["visible"] = visible
        info["detail"] = manager.detail
        info["seconds"] = seconds
        info["fps"] = manager.effectiveRate
        info["orbitSeconds"] = manager.orbitSeconds(at: seconds)
        if let data = try? JSONSerialization.data(withJSONObject: info), let options = String(data: data, encoding: .utf8) {
            web.evaluateJavaScript("window.pelagic?.configure(\(options));", completionHandler: nil)
        }
    }
    func thumbnail(completion: @escaping (NSImage?) -> Void) {
        guard ready && !closed else { completion(nil); return }
        web.evaluateJavaScript("window.pelagic?.preview()") { result, _ in
            guard let url = result as? String, let base64 = url.split(separator: ",").last,
                  let data = Data(base64Encoded: String(base64)) else { completion(nil); return }
            completion(NSImage(data: data))
        }
    }
    func windowDidChangeOcclusionState(_ notification: Notification) { configure() }
    func close() {
        closed = true
        pending?.cancel()
        web.navigationDelegate = nil
        web.configuration.userContentController.removeScriptMessageHandler(forName: "pelagic")
        web.stopLoading()
        canvas.delegate = nil
        canvas.close()
    }
    deinit { pending?.cancel() }
}
