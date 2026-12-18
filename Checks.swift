import AppKit
import WebKit

// Test our own renderer and output mixer. Only process identifiers and window
// levels are used to compare the desktop layers. No screen or mic capture.
private func logCheck(_ message:String) {
    print(message);fflush(stdout)
}
private func inspect(_ model:Controller, label:String, save:Bool=false) {
    logCheck("\n\(label) audio \(model.audio.status)")
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String:Any]] ?? []
    let finder = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first?.processIdentifier
    let iconLevel = Int(CGWindowLevelForKey(.desktopIconWindow))
    let desktopLevel = Int(CGWindowLevelForKey(.desktopWindow))
    let finderLayers = list.enumerated().compactMap { i,entry -> String? in
        guard let pid = entry[kCGWindowOwnerPID as String] as? Int32, let layer = entry[kCGWindowLayer as String] as? Int,
              pid == finder && layer < -1 else { return nil }
        return "index=\(i) layer=\(layer)"
    }
    logCheck("system desktop=\(desktopLevel) icons=\(iconLevel) Finder=\(finderLayers)")
    for (id,d) in model.desktops {
        let w=d.window
        let index=list.firstIndex { ($0[kCGWindowNumber as String] as? Int) == w.windowNumber } ?? -1
        let level=w.level.rawValue
        logCheck("screen=\(id) \(w.screen?.localizedName ?? "detached") frame=\(w.frame) desktopFrame=\(String(describing:w.screen?.frame)) order=\(index) layer=\(level) belowIcons=\(desktopLevel < level && level < iconLevel) mouseThrough=\(w.ignoresMouseEvents) allSpaces=\(w.collectionBehavior.contains(.canJoinAllSpaces)) key=\(w.canBecomeKey) visible=\(w.isVisible) unoccluded=\(w.occlusionState.contains(.visible))")
        d.web.evaluateJavaScript("window.pelagic?.status()") { result,error in logCheck("scene=\(String(describing: result)) \(String(describing:error))") }
        if save {
            d.web.evaluateJavaScript("window.pelagic?.snapshot()") { result,_ in
                guard let png=result as? String, let part=png.split(separator:",").last, let data=Data(base64Encoded:String(part)) else { return }
                try? data.write(to:URL(fileURLWithPath:"wallpaper-\(id)-\(label).png"))
            }
        }
    }
}
func runChecks(_ model: Controller,_ menu:MenuHost) {
    at(1) {
        menu.show()
        logCheck("Status bar button \(String(describing: menu.item.button?.image)) visible=\(menu.item.isVisible) popup=\(menu.popup.isShown)")
    }
    at(1.7) {
        if let view = menu.popup.contentViewController?.view {
            logCheck("Panel size \(view.bounds)")
            if let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                view.cacheDisplay(in:view.bounds,to:rep)
                try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"controls-preview.png"))
            }
        }
        menu.popup.performClose(nil)
    }
    func at(_ t:Double,_ f:@escaping ()->Void) {
        DispatchQueue.main.asyncAfter(deadline:.now()+t,execute:f)
    }
    at(2){inspect(model,label:"first",save:true)}
    at(4){inspect(model,label:"second",save:true)}
    at(6){model.motion = false}
    at(7){inspect(model,label:"pause")}
    at(8){inspect(model,label:"still");model.motion = true}
    at(9){model.detail = 1.33;model.economy = true}
    at(10){inspect(model,label:"fine");model.wallpaper = false}
    at(11){inspect(model,label:"hidden");model.detail=1;model.wallpaper = true}
    at(13){inspect(model,label:"restored");model.sound=false}
    at(14){inspect(model,label:"muted");model.sound=true}
    at(16){inspect(model,label:"resumed")}
    at(19){inspect(model,label:"next")}
    at(21){NSApp.terminate(nil)}
}
