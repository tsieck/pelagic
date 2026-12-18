import SwiftUI
import AppKit

// Only read the wallpaper while its controls are open, with at most one
// thumbnail in flight. No screen recording or desktop interaction required.
final class CameraMonitor: ObservableObject {
    @Published private(set) var image: NSImage?
    @Published private(set) var heading = 0.0
    private var timer: Timer?
    private var fetching = false
    private weak var model: Controller?

    func start(_ model: Controller) {
        stop()
        self.model = model
        let timer = Timer(timeInterval: 0.14, repeats: true) { [weak self] _ in self?.tick() }
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
        tick()
    }
    func stop() {
        timer?.invalidate()
        timer = nil
        model = nil
        image = nil
    }
    private func tick() {
        guard !fetching, let model else { return }
        let yaw = model.currentYaw.rounded()
        if heading != yaw { heading = yaw }
        guard let screen = NSScreen.screens.first, let surface = model.desktops[screen.identity] else {
            if image != nil { image = nil }
            return
        }
        fetching = true
        surface.thumbnail { [weak self, weak surface] shot in
            guard let self else { return }
            self.fetching = false
            if let surface, self.model?.desktops[screen.identity] === surface, let shot {
                self.image = shot
            }
        }
    }
}

private struct CameraPreview: View {
    @ObservedObject var model: Controller
    @ObservedObject var preview: CameraMonitor
    @State private var start: CGPoint?

    var body: some View {
        let frame = preview.image ?? NSImage(named: "Preview") ?? NSImage()
        Image(nsImage: frame)
            .resizable().scaledToFit()
            .frame(width: 348, height: 158)
            .background(Color(red: 0.004, green: 0.024, blue: 0.075))
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 3).onChanged { drag in
                guard model.wallpaper else { return }
                let origin = start ?? CGPoint(x: model.currentYaw, y: model.framing.pitch)
                start = origin
                model.rotate(yaw: (origin.x - drag.translation.width * 0.72).rounded(),
                             pitch: (origin.y + drag.translation.height * 0.68).rounded())
            }.onEnded { _ in start = nil })
            .help("Drag to rotate the camera")
    }
}

private struct CameraRows: View {
    @ObservedObject var model: Controller
    @ObservedObject var preview: CameraMonitor

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Label("Camera", systemImage: "camera").fontWeight(.medium)
                Spacer()
                Button("Reset View", action: model.resetView)
                    .disabled(model.framing == Framing())
                    .help("Reset zoom and rotation and turn off auto-orbit")
            }
            axis("Zoom", value: model.framing.zoom * 100, range: 60...250, suffix: "%") {
                model.zoom(to: $0 / 100)
            }
            axis("Horizontal", value: model.framing.orbit ? preview.heading : model.framing.yaw,
                 range: Framing.yawRange, suffix: "°") { model.rotate(yaw: $0) }
            axis("Vertical", value: model.framing.pitch, range: Framing.pitchRange,
                 suffix: "°") { model.rotate(pitch: $0) }
            HStack {
                Toggle("Auto-orbit", isOn: Binding(get: { model.framing.orbit }, set: model.autoOrbit))
                    .toggleStyle(.checkbox)
                Spacer()
                Text("3 min per orbit").foregroundColor(.secondary).font(.caption)
            }
        }
    }

    private func axis(_ name: String, value: Double, range: ClosedRange<Double>, suffix: String,
                      set: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 9) {
            Text(name).frame(width: 72, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { set($0.rounded()) }), in: range)
                .accessibilityLabel(name)
            Text("\(Int(value.rounded()))\(suffix)").monospacedDigit()
                .foregroundColor(.secondary).frame(width: 44, alignment: .trailing)
        }.font(.system(size: 12))
    }
}

struct Panel: View {
    @ObservedObject var model: Controller
    let preview: CameraMonitor
    @State private var settings = false
    private let accent = Color(red:0.33,green:0.81,blue:0.91)

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment:.bottomLeading) {
                CameraPreview(model: model, preview: preview)
                LinearGradient(colors:[.clear, .black.opacity(0.84)], startPoint: .center, endPoint: .bottom)
                    .allowsHitTesting(false)
                HStack(alignment:.center) {
                    Text("Pelagic").font(.system(size:20, weight:.semibold, design:.rounded)).allowsHitTesting(false)
                    Spacer()
                    Button { model.motion.toggle() } label: {
                        Image(systemName:model.motion ? "pause.fill" : "play.fill").font(.system(size:12))
                            .frame(width:30,height:30).background(.white.opacity(0.17),in:Circle())
                    }
                    .disabled(!model.wallpaper)
                    .help(model.motion ? "Pause animation" : "Resume animation")
                    .accessibilityLabel(model.motion ? "Pause animation" : "Resume animation")
                }.buttonStyle(.plain).foregroundColor(.white).padding(.horizontal,16).padding(.bottom,10)
            }.frame(width:348, height:158)
            VStack(spacing: 11) {
                HStack {
                    Label("Live wallpaper", systemImage:"desktopcomputer")
                    Spacer()
                    Toggle("Live wallpaper",isOn:$model.wallpaper).labelsHidden().toggleStyle(.switch)
                }
                Divider()
                CameraRows(model: model, preview: preview)
                Divider()
                HStack {
                    Label("Underwater sound", systemImage:model.sound ? "speaker.wave.2" : "speaker.slash")
                    Spacer()
                    Toggle("Underwater sound",isOn:$model.sound).labelsHidden().toggleStyle(.switch)
                }
                VStack(spacing:10) {
                    level("Ocean",value:$model.water)
                    level("Whale calls",value:$model.calls)
                }.disabled(!model.sound).opacity(model.sound ? 1 : 0.6)
                if let message = model.pictureProblem ?? model.soundProblem {
                    Text(message).font(.caption).foregroundColor(.orange).fixedSize(horizontal:false,vertical:true)
                }
                Divider()
                DisclosureGroup("Settings",isExpanded:$settings) {
                    VStack(alignment:.leading,spacing:10) {
                        Picker("ASCII detail",selection:$model.detail) {
                            Text("Coarse").tag(0.77)
                            Text("Balanced").tag(1.0)
                            Text("Fine").tag(1.33)
                        }.pickerStyle(.segmented).labelsHidden().accessibilityLabel("ASCII detail")
                        Toggle("All displays",isOn:$model.everyDisplay)
                        Toggle("Save energy at 15 fps",isOn:$model.economy)
                        if model.lowPower { Text("Using 15 fps in Low Power Mode.").foregroundColor(.secondary) }
                        Toggle("Open at login", isOn:Binding(get:{model.login},set:{model.configureLogin($0)}))
                        if let note = model.loginMessage {
                            Text(note).font(.caption).foregroundColor(.secondary).fixedSize(horizontal:false,vertical:true)
                        }
                    }.toggleStyle(.checkbox).font(.system(size:12)).padding(.top,8)
                }
                HStack {
                    Text(model.wallpaper ? (model.motion ? "Swimming" : "Motion paused") : "Wallpaper hidden")
                        .foregroundColor(.secondary)
                    Spacer()
                    Button("Quit Pelagic") { NSApp.terminate(nil) }.keyboardShortcut("q")
                }.font(.system(size:12))
            }.padding(16)
        }.frame(width:348).fixedSize(horizontal:true,vertical:true).controlSize(.small).tint(accent)
    }
    func level(_ name:String,value:Binding<Double>) -> some View {
        HStack(spacing:9) {
            Text(name).frame(width:72,alignment:.leading)
            Slider(value:value,in:0...1).accessibilityLabel(name)
            Text("\(Int((value.wrappedValue*100).rounded()))%")
                .foregroundColor(.secondary).monospacedDigit().frame(width:44,alignment:.trailing)
        }.font(.system(size:12))
    }
}

final class MenuHost: NSObject, NSPopoverDelegate, NSWindowDelegate {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    let popup = NSPopover()
    let model: Controller
    let preview = CameraMonitor()
    private var controls: NSWindow?
    init(model: Controller) {
        self.model = model
        super.init()
        if let button=item.button {
            let image = NSImage(named:"Menu") ?? NSImage(systemSymbolName:"water.waves",accessibilityDescription:"Pelagic")
            image?.isTemplate = true
            image?.size = NSSize(width:18,height:18)
            button.image = image
            button.toolTip = "Pelagic • Live wallpaper and sound"
            button.setAccessibilityLabel("Pelagic")
            button.target = self
            button.action = #selector(pressed)
            button.sendAction(on:[.leftMouseUp, .rightMouseUp])
        }
        popup.behavior = .transient
        popup.contentViewController = NSHostingController(rootView:Panel(model:model, preview:preview))
        popup.delegate = self
        popup.animates = true
    }
    @objc private func pressed() {
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            func action(_ title:String,_ selector:Selector){
                let entry = menu.addItem(withTitle:title, action:selector, keyEquivalent:"")
                entry.target = self
            }
            action(model.sound ? "Mute Sound" : "Enable Sound",#selector(mute))
            action(model.wallpaper ? "Hide Wallpaper" : "Show Wallpaper",#selector(showDesktop))
            menu.addItem(.separator())
            action("Quit Pelagic",#selector(quit))
            item.menu = menu
            item.button?.performClick(nil)
            item.menu = nil
        } else if popup.isShown { popup.performClose(nil) } else { show() }
    }
    @objc private func mute() { model.sound.toggle() }
    @objc private func showDesktop() { model.wallpaper.toggle() }
    @objc private func quit() { NSApp.terminate(nil) }
    func popoverDidClose(_ notification: Notification) { preview.stop() }
    func windowWillClose(_ notification: Notification) { preview.stop() }
    func show() {
        model.readLogin()
        if let button=item.button, item.isVisible, button.window?.isVisible == true,
           button.window?.screen != nil {
            popup.show(relativeTo:button.bounds, of:button, preferredEdge:.minY)
            if popup.isShown { preview.start(model); return }
        }
        // Reopening the .app still works if the menu bar is too crowded for our icon.
        if controls == nil {
            let panel = NSPanel(contentViewController:NSHostingController(rootView:Panel(model:model,preview:preview)))
            panel.delegate = self
            panel.title="Pelagic"
            panel.styleMask = [.titled,.closable,.utilityWindow]
            panel.isReleasedWhenClosed=false
            panel.hidesOnDeactivate = false
            panel.center()
            controls=panel
        }
        NSApp.activate(ignoringOtherApps:true)
        controls?.makeKeyAndOrderFront(nil)
        preview.start(model)
    }
}
