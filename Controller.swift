import Cocoa
import SwiftUI
import ServiceManagement

// Save the chosen view as one value. A running orbit is an offset from that
// view, so there are no preference writes while the camera is drifting.
struct Framing: Equatable {
    var zoom = 1.0
    var yaw = 0.0
    var pitch = 0.0
    var orbit = false
    static let storageKey = "camera.v1"
    static let orbitPeriod = 180.0
    static let zoomRange = 0.6...2.5
    static let yawRange = -180.0...180.0
    static let pitchRange = -70.0...70.0

    static func wrap(_ angle: Double) -> Double {
        var v = angle.truncatingRemainder(dividingBy: 360)
        if v > 180 { v -= 360 }
        if v < -180 { v += 360 }
        return v
    }

    static func read(_ prefs: UserDefaults) -> Framing {
        guard let saved = prefs.dictionary(forKey: storageKey) else { return Framing() }
        var value = Framing()
        func number(_ name: String, _ range: ClosedRange<Double>, _ fallback: Double) -> Double {
            guard let d = saved[name] as? Double, d.isFinite else { return fallback }
            return min(range.upperBound, max(range.lowerBound, d))
        }
        value.zoom = number("zoom", zoomRange, 1)
        value.yaw = number("yaw", yawRange, 0)
        value.pitch = number("pitch", pitchRange, 0)
        value.orbit = saved["orbit"] as? Bool ?? false
        return value
    }

    var values: [String: Any] {
        ["zoom": zoom, "yaw": yaw, "pitch": pitch, "orbit": orbit]
    }
}

final class Controller: NSObject, ObservableObject {
    private let prefs: UserDefaults
    let diagnostics: Bool
    let audio = OceanAudio()
    private(set) var desktops = [UInt32: Desktop]()
    private var offset = 0.0
    private var start = ProcessInfo.processInfo.systemUptime
    private var refreshJob: DispatchWorkItem?
    private var orbitStart = 0.0
    @Published private(set) var framing = Framing() {
        didSet {
            guard framing != oldValue else { return }
            prefs.set(framing.values, forKey: Framing.storageKey)
            refresh()
        }
    }
    @Published var pictureProblem: String?
    @Published var soundProblem: String?
    @Published var loginMessage: String?
    @Published var login = false
    @Published var displaySleeping = false
    @Published var lowPower = false
    @Published var wallpaper = true {
        didSet { prefs.set(wallpaper, forKey: "wallpaper"); rebuild() }
    }
    @Published var motion = true {
        didSet {
            let now = ProcessInfo.processInfo.systemUptime
            if oldValue { offset += now - start }
            start = now
            prefs.set(motion, forKey: "motion")
            refresh()
        }
    }
    @Published var everyDisplay = true {
        didSet { prefs.set(everyDisplay, forKey:"everyDisplay"); rebuild() }
    }
    @Published var economy = false {
        didSet { prefs.set(economy, forKey: "economy"); refresh() }
    }
    @Published var detail = 1.0 {
        didSet { prefs.set(detail, forKey: "detail"); refresh() }
    }
    @Published var sound = true {
        didSet { prefs.set(sound, forKey:"sound"); mix() }
    }
    @Published var water = 0.47 {
        didSet { prefs.set(water, forKey:"water"); mix() }
    }
    @Published var calls = 0.39 {
        didSet { prefs.set(calls, forKey:"calls"); mix() }
    }

    var sceneTime: Double { offset + (motion ? ProcessInfo.processInfo.systemUptime - start : 0) }
    var effectiveRate: Int { (economy || lowPower) ? 15 : 30 }

    init(testing: Bool) {
        diagnostics = testing
        let settings = testing ? UserDefaults(suiteName: "local.pelagic.test.\(ProcessInfo.processInfo.processIdentifier)")! : .standard
        prefs = settings
        settings.register(defaults: ["wallpaper":true, "motion":true, "everyDisplay":true, "economy":false, "detail":1.0,
                                     "sound":true, "water":testing ? 0.08 : 0.47, "calls":testing ? 0.06 : 0.39])
        wallpaper = settings.bool(forKey: "wallpaper")
        motion = settings.bool(forKey: "motion")
        everyDisplay = settings.bool(forKey: "everyDisplay")
        economy = settings.bool(forKey: "economy")
        detail = settings.double(forKey: "detail")
        sound = settings.bool(forKey: "sound")
        water = settings.double(forKey: "water")
        calls = settings.double(forKey: "calls")
        framing = Framing.read(settings)
        super.init()
        lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        audio.diagnostics = testing
        audio.onError = { [weak self] reason in self?.soundProblem = reason }
    }

    func orbitSeconds(at seconds: Double) -> Double {
        guard framing.orbit else { return 0 }
        return max(0, seconds - orbitStart).truncatingRemainder(dividingBy: Framing.orbitPeriod)
    }

    var currentYaw: Double {
        Framing.wrap(framing.yaw + 360 * orbitSeconds(at: sceneTime) / Framing.orbitPeriod)
    }

    func zoom(to value: Double) {
        framing.zoom = min(Framing.zoomRange.upperBound, max(Framing.zoomRange.lowerBound, value))
    }

    func rotate(yaw: Double? = nil, pitch: Double? = nil) {
        var camera = framing
        if let yaw {
            orbitStart = sceneTime
            camera.yaw = Framing.wrap(yaw)
        }
        if let pitch {
            camera.pitch = min(Framing.pitchRange.upperBound, max(Framing.pitchRange.lowerBound, pitch))
        }
        if framing == camera && yaw != nil && camera.orbit { refresh() }
        else { framing = camera }
    }

    func autoOrbit(_ value: Bool) {
        guard value != framing.orbit else { return }
        var camera = framing
        // Stop on the current heading instead of jumping back to the start.
        camera.yaw = currentYaw
        camera.orbit = value
        orbitStart = sceneTime
        framing = camera
    }

    func resetView() {
        orbitStart = sceneTime
        framing = Framing()
    }

    func begin() {
        let local = NotificationCenter.default
        let space = NSWorkspace.shared.notificationCenter
        local.addObserver(self, selector: #selector(screenChange), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        local.addObserver(self, selector: #selector(power), name: .NSProcessInfoPowerStateDidChange, object: nil)
        space.addObserver(self, selector: #selector(sleepScreens), name: NSWorkspace.screensDidSleepNotification, object: nil)
        space.addObserver(self, selector: #selector(wakeScreens), name: NSWorkspace.screensDidWakeNotification, object: nil)
        space.addObserver(self, selector: #selector(wakeMachine), name: NSWorkspace.didWakeNotification, object: nil)
        space.addObserver(self, selector: #selector(screenChange), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        space.addObserver(self, selector: #selector(endSession), name: NSWorkspace.sessionDidResignActiveNotification, object: nil)
        space.addObserver(self, selector: #selector(resumeSession), name: NSWorkspace.sessionDidBecomeActiveNotification, object: nil)
        readLogin()
        rebuild()
        mix()
    }
    @objc private func endSession() { audio.stop(); sleepScreens() }
    @objc private func resumeSession() { wakeScreens(); mix() }
    @objc private func power() { lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled; refresh() }
    @objc private func sleepScreens() { displaySleeping = true; refresh() }
    @objc private func wakeScreens() { displaySleeping = false; screenChange() }
    @objc private func wakeMachine() { wakeScreens(); mix() }
    @objc private func screenChange() {
        refreshJob?.cancel()
        let job = DispatchWorkItem { [weak self] in self?.rebuild() }
        refreshJob = job
        DispatchQueue.main.asyncAfter(deadline: .now()+0.25, execute: job)
    }

    func rebuild() {
        let displays = wallpaper ? (everyDisplay ? NSScreen.screens : Array(NSScreen.screens.prefix(1))) : []
        for id in Array(desktops.keys) where !displays.contains(where: { $0.identity == id }) {
            desktops.removeValue(forKey: id)?.close()
        }
        for screen in displays {
            if desktops[screen.identity] == nil {
                desktops[screen.identity] = Desktop(on: screen, manager: self)
            }
            desktops[screen.identity]?.update(on: screen)
        }
        if !wallpaper { pictureProblem = nil }
    }
    func refresh() { desktops.values.forEach { $0.update() } }
    func mix() {
        soundProblem = nil
        audio.set(enabled: sound, water: water, calls: calls)
    }

    func readLogin() {
        guard !diagnostics else { return }
        let status = SMAppService.mainApp.status
        login = status == .enabled || status == .requiresApproval
        loginMessage = status == .requiresApproval ? "Allow Pelagic in Login Items in System Settings." : nil
    }
    func configureLogin(_ value: Bool) {
        guard !diagnostics else { return }
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            readLogin()
        } catch {
            readLogin()
            loginMessage = error.localizedDescription
        }
    }
    func teardown() {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        refreshJob?.cancel()
        audio.stop()
        desktops.values.forEach { $0.close() }
        desktops.removeAll()
        if diagnostics { prefs.removePersistentDomain(forName: "local.pelagic.test.\(ProcessInfo.processInfo.processIdentifier)") }
    }
}
