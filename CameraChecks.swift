import AppKit

// Run only from a check bundle. Exercise the same UserDefaults path as release,
// but in a distinct bundle domain and with the test soundtrack switched off.
enum CameraChecks {
    static var phase: String? {
        guard Bundle.main.bundleIdentifier == "local.pelagic.wallpaper.check" else { return nil }
        return ["write","read","reset"].first { CommandLine.arguments.contains("--camera-\($0)") }
    }

    static func prepare(_ model: Controller) {
        guard phase != nil else { return }
        model.sound = false
        model.motion = true
        model.wallpaper = true
    }

    static func run(_ phase: String, _ model: Controller, _ menu: MenuHost) {
        let chosen = Framing(zoom: 1.31, yaw: -36, pitch: 22, orbit: true)
        var issues = [String]()
        func expect(_ ok: Bool, _ name: String) {
            if !ok { issues.append(name) }
            print(ok ? "PASS" : "FAIL",name); fflush(stdout)
        }
        func after(_ delay: TimeInterval, _ action: @escaping ()->Void) {
            DispatchQueue.main.asyncAfter(deadline: .now()+delay,execute:action)
        }
        func probe(_ label: String, expected: Framing, _ done: @escaping (Double)->Void = { _ in }) {
            guard let d = model.desktops.values.first else { expect(false,"has desktop");return }
            // WebKit takes the reading between request and delivery. Opening a
            // menu can keep the main thread busy after WebKit has sampled it.
            let start = model.currentYaw
            d.web.evaluateJavaScript("window.pelagic.status()") { result,_ in
                guard let data=result as? [String:Any], let angle=data["effectiveYaw"] as? Double else {
                    expect(false,"\(label) scene loaded");return
                }
                expect(data["zoom"] as? Double == expected.zoom && data["pitch"] as? Double == expected.pitch &&
                       data["orbit"] as? Bool == expected.orbit && data["yaw"] as? Double == expected.yaw,
                       "\(label) native camera reached the renderer")
                let stop = model.currentYaw
                let difference = Framing.wrap(angle - start)
                let elapsedAngle = Framing.wrap(stop - start)
                print("Angle \(angle)°; native interval \(start) ... \(stop)")
                expect(difference >= -0.2 && difference <= elapsedAngle+0.2, "\(label) synchronized angle")
                done(angle)
            }
            d.thumbnail { image in
                expect(image != nil, "\(label) got preview")
                try? image?.tiffRepresentation.flatMap { NSBitmapImageRep(data:$0) }?.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"\(label).png"))
            }
        }
        func finish() {
            print("RESULT \(phase) \(issues.isEmpty ? "PASS" : "FAIL") \(issues)")
            fflush(stdout)
            NSApp.terminate(nil)
        }
        switch phase {
        case "write":
            model.resetView()
            model.detail=1.33
            model.water=0.62
            model.calls=0.31
            model.zoom(to:chosen.zoom)
            model.rotate(yaw:chosen.yaw,pitch:chosen.pitch)
            model.autoOrbit(true)
            expect(model.framing == chosen,"changed all controls")
            after(1.4){probe("chosen",expected:chosen);menu.show()}
            after(2.8){
                expect(menu.preview.image != nil,"live menu preview")
                if let view = menu.popup.contentViewController?.view,
                   let rep = view.bitmapImageRepForCachingDisplay(in:view.bounds) {
                    view.cacheDisplay(in:view.bounds,to:rep)
                    try? rep.representation(using:.png,properties:[:])?.write(to:URL(fileURLWithPath:"camera-panel.png"))
                }
                menu.popup.performClose(nil)
            }
            after(3.6){expect(menu.preview.image == nil,"preview released on close");finish()}
        case "read":
            expect(model.framing == chosen,"all camera values persisted across launches")
            var angle=0.0
            after(1.5){probe("restored",expected:chosen){angle=$0}}
            after(2.6){
                probe("moved",expected:chosen){ expect($0-angle>1.5,"orbit advanced") }
            }
            after(3.0){model.motion=false;angle=model.currentYaw}
            after(3.6){probe("frozen",expected:chosen){expect(abs($0-angle)<0.01,"orbit froze when paused")}}
            after(3.9){
                model.autoOrbit(false)
                expect(abs(model.currentYaw-angle)<0.01,"stopping orbit held the view")
                model.rotate(yaw:110,pitch:-38)
                model.zoom(to:0.83)
            }
            after(4.3){probe("manual",expected:Framing(zoom:0.83,yaw:110,pitch:-38,orbit:false))}
            after(4.6){model.motion=true;model.autoOrbit(true);model.resetView()}
            after(5.0){probe("default",expected:Framing())}
            after(5.6){finish()}
        default:
            expect(model.framing == Framing(),"reset persisted")
            expect(model.detail == 1.33 && model.water == 0.62 && model.calls == 0.31 && !model.sound,"reset preserved sound and detail")
            after(1.4){probe("restart",expected:Framing())}
            after(2.2){finish()}
        }
    }
}
