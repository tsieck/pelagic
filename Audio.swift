import AVFoundation
import Foundation

// A single native mix for all displays. Its clock is independent of WebKit,
// foreground-window status, and the desktop's animation frame rate.
final class OceanAudio {
    var onError: ((String) -> Void)?
    var diagnostics = false

    private var bank: Bank?
    private var graph: Graph?
    private var observer: NSObjectProtocol?
    private var ramp: Timer?
    private var enabled = false
    private var waterLevel: Float = 0
    private var callLevel: Float = 0
    private var retry: DispatchWorkItem?
    private var attempts = 0

    var status: String { graph?.status ?? "off" }

    // Call on the main thread. Both slider ranges are 0...1.
    func set(enabled: Bool, water: Double, calls: Double) {
        self.enabled = enabled
        waterLevel = Float(min(1, max(0, water)))
        callLevel = Float(min(1, max(0, calls)))
        retry?.cancel()
        attempts = 0
        update()
    }

    func stop() {
        enabled = false
        retry?.cancel()
        discardGraph()
        bank = nil
    }

    deinit {
        ramp?.invalidate()
        retry?.cancel()
        if let observer { NotificationCenter.default.removeObserver(observer) }
    }

    private func discardGraph() {
        ramp?.invalidate()
        if let observer { NotificationCenter.default.removeObserver(observer) }
        observer = nil
        graph?.stop()
        graph = nil
    }

    private func update() {
        ramp?.invalidate()
        let play = enabled && (waterLevel > 0 || callLevel > 0)
        if !play {
            if let graph, graph.engine.isRunning { fade(graph, to: 0, calls: 0, over: 0.34) }
            return
        }
        do {
            let files = try bank ?? Bank()
            bank = files
            if graph == nil {
                let fresh = try Graph(bank: files, metering: diagnostics)
                graph = fresh
                observer = NotificationCenter.default.addObserver(
                    forName: .AVAudioEngineConfigurationChange, object: fresh.engine, queue: nil
                ) { [weak self, weak fresh] _ in
                    // Never stop or release an engine on its own notification thread.
                    DispatchQueue.main.async { [weak self, weak fresh] in
                        guard let self, let fresh, self.graph === fresh else { return }
                        self.discardGraph()
                        if self.enabled { self.restart(after: 0.45) }
                    }
                }
            }
            guard let graph else { return }
            let starting = !graph.engine.isRunning
            if starting { try graph.start() }
            attempts = 0
            fade(graph, to: waterLevel, calls: callLevel, over: starting ? 1.3 : 0.10)
        } catch {
            discardGraph()
            // Audio devices can be briefly unavailable when waking or switching
            // outputs. Retry without changing the system output or its volume.
            if bank != nil && attempts < 4 {
                attempts += 1
                restart(after: Double(attempts))
            } else {
                onError?("Pelagic couldn't play sound. " + error.localizedDescription)
            }
        }
    }

    private func restart(after seconds: TimeInterval) {
        retry?.cancel()
        let task = DispatchWorkItem { [weak self] in
            guard let self, self.enabled else { return }
            self.update()
        }
        retry = task
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: task)
    }

    private func fade(_ g: Graph, to water: Float, calls: Float, over duration: TimeInterval) {
        let start = ProcessInfo.processInfo.systemUptime
        let w = g.sea.outputVolume
        let c = g.song.outputVolume
        let timer = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak g] tick in
            guard let g else { tick.invalidate(); return }
            let t = Float(min(1, (ProcessInfo.processInfo.systemUptime - start) / duration))
            let mix = t * t * (3 - 2 * t)
            g.sea.outputVolume = w + (water - w) * mix
            g.song.outputVolume = c + (calls - c) * mix
            if t >= 1 {
                tick.invalidate()
                if water == 0 && calls == 0 { g.engine.pause() }
            }
        }
        ramp = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private struct Bank {
        let loops: [AVAudioPCMBuffer]
        let voices: [AVAudioPCMBuffer]

        init() throws {
            func decoded(_ directory: String, _ filename: String) throws -> AVAudioPCMBuffer {
                guard let url = Bundle.main.url(forResource: filename, withExtension: nil,
                                                subdirectory: directory) else {
                    throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: filename])
                }
                let file = try AVAudioFile(forReading: url)
                guard file.length > 0, file.length <= Int64(UInt32.max),
                      let audio = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                                   frameCapacity: AVAudioFrameCount(file.length))
                else { throw CocoaError(.fileReadCorruptFile) }
                try file.read(into: audio)
                guard audio.frameLength > 0 else { throw CocoaError(.fileReadCorruptFile) }
                return audio
            }
            loops = try (1...3).map { try decoded("water", String(format: "sea-%02d.wav", $0)) }
            voices = try (1...16).map { try decoded("voices", String(format: "bay-%02d.mp3", $0)) }
            let first = voices[0].format
            guard voices.allSatisfy({ $0.format.channelCount == first.channelCount &&
                                      $0.format.sampleRate == first.sampleRate }) else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
    }

    private final class Graph {
        let engine = AVAudioEngine()
        let sea = AVAudioMixerNode()
        let song = AVAudioMixerNode()
        private let singer = AVAudioPlayerNode()
        private let tone = AVAudioUnitEQ(numberOfBands: 1)
        private let space = AVAudioUnitReverb()
        private let currents = (1...3).map { _ in AVAudioPlayerNode() }
        private let bank: Bank
        private var started = false
        private var bag: [Int] = []
        private var last: Int?
        private var played = 0
        private var nextStart: Double = 0
        private var lastEnd: Double = 0
        private var meter: Meter?

        init(bank: Bank, metering: Bool) throws {
            self.bank = bank
            let output = engine.outputNode.outputFormat(forBus: 0)
            guard output.sampleRate > 0, output.channelCount > 0,
                  let stereo = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2)
            else { throw NSError(domain: "Pelagic", code: 1, userInfo:
                                    [NSLocalizedDescriptionKey: "No sound output is available."]) }
            let main = engine.mainMixerNode
            [sea, song, singer, tone, space].forEach { engine.attach($0) }
            for (player, track) in zip(currents, bank.loops) {
                engine.attach(player)
                engine.connect(player, to: sea, format: track.format)
            }
            // Each submixer handles conversion from its files' native sample rate.
            engine.connect(sea, to: main, format: bank.loops[0].format)
            engine.connect(singer, to: song, format: bank.voices[0].format)
            engine.connect(song, to: tone, format: stereo)
            engine.connect(tone, to: space, format: stereo)
            engine.connect(space, to: main, format: stereo)
            tone.bands[0].filterType = .lowPass
            tone.bands[0].bypass = false
            space.loadFactoryPreset(.largeHall)
            space.wetDryMix = 24
            main.outputVolume = 0.90
            sea.outputVolume = 0
            song.outputVolume = 0
            if metering {
                let meter = Meter()
                self.meter = meter
                main.installTap(onBus: 0, bufferSize: 2048, format: nil) { buffer, _ in
                    meter.record(buffer)
                }
            }
        }

        func start() throws {
            try engine.start()
            if started { return } // Resume after a fade, preserving the player's clock.
            started = true
            for (player, track) in zip(currents, bank.loops) {
                player.scheduleBuffer(track, at: nil, options: .loops)
                player.play()
            }
            schedule(after: 5.3)
            singer.play()
        }

        func stop() {
            started = false
            if meter != nil { engine.mainMixerNode.removeTap(onBus: 0) }
            engine.stop()
        }

        private func clock(_ node: AVAudioPlayerNode) -> Double {
            guard let render = node.lastRenderTime, let time = node.playerTime(forNodeTime: render),
                  time.isSampleTimeValid else { return 0 }
            return Double(time.sampleTime) / time.sampleRate
        }

        private func schedule(after delay: Double) {
            if bag.isEmpty {
                bag = Array(bank.voices.indices).shuffled()
                if last == nil {
                    bag.removeAll { $0 == 0 }
                    bag.append(0)
                } else if bag.last == last { bag.swapAt(0, bag.count - 1) }
            }
            let index = bag.removeLast()
            last = index
            let clip = bank.voices[index]
            let rate = clip.format.sampleRate
            nextStart = clock(singer) + delay
            lastEnd = nextStart + Double(clip.frameLength) / rate
            let start = AVAudioTime(sampleTime: AVAudioFramePosition(nextStart * rate), atRate: rate)
            singer.pan = .random(in: -0.37...0.37)
            singer.volume = .random(in: 0.77...1.00)
            tone.bands[0].frequency = .random(in: 920...1580)
            singer.scheduleBuffer(clip, at: start, options: [], completionCallbackType: .dataPlayedBack) {
                [weak self] _ in
                DispatchQueue.main.async { [weak self] in
                    guard let self, self.started, self.engine.isRunning || self.singer.isPlaying else { return }
                    self.played += 1
                    self.schedule(after: .random(in: 38...92))
                }
            }
        }

        var status: String {
            let t = clock(singer)
            let number = (last ?? -1) + 1
            let current = (nextStart...lastEnd).contains(t) ? number : 0
            let state = engine.isRunning ? "running" : "paused"
            return String(format:
                "%@ loops=%d voices=%d waterTime=%.2f voiceTime=%.2f call=%d scheduled=%d@%.2f completed=%d water=%.2f calls=%.2f",
                state, bank.loops.count, bank.voices.count, clock(currents[0]), t, current,
                number, nextStart, played, sea.outputVolume, song.outputVolume) + (meter?.report ?? "")
        }
    }

    // Test-only output tap. Never accesses a microphone or the system mixer.
    private final class Meter {
        private let lock = NSLock()
        private var frames: UInt64 = 0
        private var rms: Float = 0
        private var peak: Float = 0
        func record(_ buffer: AVAudioPCMBuffer) {
            guard let samples = buffer.floatChannelData, buffer.frameLength > 0 else { return }
            var sum: Float = 0, highest: Float = 0
            for channel in 0..<Int(buffer.format.channelCount) {
                for frame in 0..<Int(buffer.frameLength) {
                    let v = samples[channel][frame]
                    sum += v * v
                    highest = max(highest, abs(v))
                }
            }
            guard lock.try() else { return }
            frames += UInt64(buffer.frameLength)
            rms = sqrt(sum / Float(buffer.frameLength * buffer.format.channelCount))
            peak = max(peak, highest)
            lock.unlock()
        }

        var report: String {
            lock.lock()
            let values = (frames, rms, peak)
            lock.unlock()
            return String(format: " frames=%llu rms=%.5f peak=%.5f", values.0, values.1, values.2)
        }
    }
}
