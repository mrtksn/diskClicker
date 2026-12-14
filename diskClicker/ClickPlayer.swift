//
//  ClickPlayer.swift
//  diskClicker
//
//  Synthesizes HDD head-seek clicks and plays them with sample-accurate timing
//  through an AVAudioSourceNode. No audio files are needed.
//

import AVFoundation
import os

struct ClickEvent: Sendable {
    var delay: Double   // seconds from the next render cycle
    var gain: Float
    var variant: Int
    var rate: Double    // playback speed; small changes vary the timbre between clicks
}

final class ClickPlayer: @unchecked Sendable {
    static let variantCount = 32
    private static let maxPending = 256

    private let engine = AVAudioEngine()
    private let pending = OSAllocatedUnfairLock(initialState: [ClickEvent]())
    private var sourceNode: AVAudioSourceNode?
    private var configObserver: NSObjectProtocol?
    private var wantsRunning = false
    private(set) var lastError: String?

    init() {
        // Output device changed (headphones plugged in, sample rate changed…): rebuild.
        configObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange, object: engine, queue: .main
        ) { [weak self] _ in
            guard let self, self.wantsRunning else { return }
            self.teardown()
            self.setUp()
        }
    }

    deinit {
        if let configObserver { NotificationCenter.default.removeObserver(configObserver) }
    }

    /// Call from the main thread.
    func start() {
        guard !wantsRunning else { return }
        wantsRunning = true
        setUp()
    }

    /// Call from the main thread.
    func stop() {
        guard wantsRunning else { return }
        wantsRunning = false
        teardown()
    }

    /// Thread-safe. Queues one click `delay` seconds from now.
    func click(after delay: Double, gain: Float) {
        let event = ClickEvent(delay: delay, gain: gain,
                               variant: Int.random(in: 0..<Self.variantCount),
                               rate: Double.random(in: 0.9...1.1))
        pending.withLock { queue in
            if queue.count < Self.maxPending { queue.append(event) }
        }
    }

    private func setUp() {
        var sampleRate = engine.outputNode.outputFormat(forBus: 0).sampleRate
        if sampleRate <= 0 { sampleRate = 48_000 }
        guard let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1) else { return }

        let variants = ClickSynth.makeVariants(count: Self.variantCount, sampleRate: sampleRate)
        let renderer = ClickRenderer(sampleRate: sampleRate, variants: variants, pending: pending)
        pending.withLock { $0.removeAll() }

        let node = AVAudioSourceNode(format: format) { _, _, frameCount, bufferList in
            renderer.render(frameCount: Int(frameCount), bufferList: bufferList)
            return noErr
        }
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)
        sourceNode = node

        do {
            engine.prepare()
            try engine.start()
            lastError = nil
        } catch {
            lastError = "Audio failed to start: \(error.localizedDescription)"
        }
    }

    private func teardown() {
        engine.stop()
        if let sourceNode {
            engine.detach(sourceNode)
            self.sourceNode = nil
        }
    }
}

/// Lives on the real-time audio thread. Mixes any number of overlapping clicks.
private final class ClickRenderer: @unchecked Sendable {
    private struct Voice {
        var variant: Int
        var wait: Int        // frames until the click starts
        var phase: Double    // read position in the variant's samples
        var rate: Double
        var gain: Float
    }

    private static let maxVoices = 64

    private let sampleRate: Double
    private let variants: [[Float]]
    private let pending: OSAllocatedUnfairLock<[ClickEvent]>
    private var voices: [Voice] = []
    private var incoming: [ClickEvent] = []

    init(sampleRate: Double, variants: [[Float]], pending: OSAllocatedUnfairLock<[ClickEvent]>) {
        self.sampleRate = sampleRate
        self.variants = variants
        self.pending = pending
        voices.reserveCapacity(Self.maxVoices)
        incoming.reserveCapacity(256)
    }

    func render(frameCount: Int, bufferList: UnsafeMutablePointer<AudioBufferList>) {
        let buffers = UnsafeMutableAudioBufferListPointer(bufferList)

        // Never block the audio thread: if the lock is busy, pick events up next cycle.
        _ = pending.withLockIfAvailable { queue in
            self.incoming.append(contentsOf: queue)
            queue.removeAll(keepingCapacity: true)
        }
        for event in incoming where voices.count < Self.maxVoices {
            voices.append(Voice(variant: event.variant,
                                wait: Int(event.delay * sampleRate),
                                phase: 0,
                                rate: event.rate,
                                gain: event.gain))
        }
        incoming.removeAll(keepingCapacity: true)

        for buffer in buffers {
            if let data = buffer.mData { memset(data, 0, Int(buffer.mDataByteSize)) }
        }
        guard let out = buffers.first?.mData?.assumingMemoryBound(to: Float.self) else { return }

        for index in voices.indices {
            var voice = voices[index]
            let from = min(voice.wait, frameCount)
            voice.wait -= from
            variants[voice.variant].withUnsafeBufferPointer { samples in
                let last = samples.count - 1
                var frame = from
                while frame < frameCount {
                    let i = Int(voice.phase)
                    if i >= last { voice.phase = Double(samples.count); break }
                    let frac = Float(voice.phase - Double(i))
                    out[frame] += (samples[i] + (samples[i + 1] - samples[i]) * frac) * voice.gain
                    voice.phase += voice.rate
                    frame += 1
                }
            }
            voices[index] = voice
        }
        voices.removeAll { $0.phase >= Double(variants[$0.variant].count - 1) }

        // Soft-clip so piled-up clicks never wrap around harshly.
        for frame in 0..<frameCount {
            let x = out[frame]
            if abs(x) > 0.8 { out[frame] = x > 0 ? 0.8 + 0.2 * tanhf((x - 0.8) * 5) : -0.8 - 0.2 * tanhf((-x - 0.8) * 5) }
        }
        if buffers.count > 1 {
            for channel in 1..<buffers.count {
                if let dst = buffers[channel].mData { memcpy(dst, out, frameCount * MemoryLayout<Float>.size) }
            }
        }
    }
}

enum ClickSynth {
    /// The resonances of one imaginary drive. Every click excites these same
    /// modes, so all variants sound like one machine rather than random objects.
    /// The ratios are deliberately inharmonic so no musical pitch emerges.
    private struct Mode {
        var frequency: Double
        var decay: Double
        var level: Double
    }

    private enum Kind: CaseIterable {
        case trackStep   // tiny single tick, moving to the neighbouring track
        case seek        // accelerate + land, a few ms apart
        case longSeek    // further apart, heavier landing

        static func random() -> Kind {
            let r = Double.random(in: 0..<1)
            return r < 0.3 ? .trackStep : (r < 0.8 ? .seek : .longSeek)
        }
    }

    static func makeVariants(count: Int, sampleRate: Double) -> [[Float]] {
        let base = Double.random(in: 780...980)
        let drive = [
            Mode(frequency: base * 1.00, decay: 0.0032, level: 0.55),
            Mode(frequency: base * 2.37, decay: 0.0022, level: 1.00),
            Mode(frequency: base * 3.91, decay: 0.0016, level: 0.70),
            Mode(frequency: base * 6.13, decay: 0.0010, level: 0.40),
            Mode(frequency: base * 8.70, decay: 0.0006, level: 0.25),
        ]
        return (0..<count).map { _ in makeClick(drive: drive, kind: .random(), sampleRate: sampleRate) }
    }

    /// One seek: each tick is a short strike on the drive's resonances (the
    /// "body" that pure noise lacked), a brief burst of grit at the moment of
    /// impact, and a dull, very short chassis thud. Decays are only a few
    /// milliseconds, so it reads as a tick, not a tone (which sounded like water).
    private static func makeClick(drive: [Mode], kind: Kind, sampleRate: Double) -> [Float] {
        let duration = 0.03
        let count = Int(sampleRate * duration)

        // This click's own take on the drive: slightly detuned, re-balanced modes.
        let modes = drive.map { mode in
            Mode(frequency: mode.frequency * .random(in: 0.94...1.06),
                 decay: mode.decay * .random(in: 0.75...1.3),
                 level: mode.level * .random(in: 0.6...1.3))
        }

        struct Tick { var time: Double; var level: Double; var hardness: Double }
        var ticks: [Tick]
        switch kind {
        case .trackStep:
            ticks = [Tick(time: 0, level: .random(in: 0.35...0.6), hardness: .random(in: 0.3...0.6))]
        case .seek:
            let gap = Double.random(in: 0.0018...0.006)
            ticks = [Tick(time: 0, level: .random(in: 0.4...0.7), hardness: .random(in: 0.4...0.8)),
                     Tick(time: gap, level: .random(in: 0.8...1.0), hardness: .random(in: 0.5...1.0))]
        case .longSeek:
            let gap = Double.random(in: 0.007...0.013)
            ticks = [Tick(time: 0, level: .random(in: 0.5...0.8), hardness: .random(in: 0.5...0.9)),
                     Tick(time: gap, level: 1.0, hardness: .random(in: 0.7...1.0))]
        }

        let twoPi = 2 * Double.pi
        let thudFrequency = Double.random(in: 140...210)
        let thudLevel = Double.random(in: 0.15...0.35)
        var lowpassed = 0.0
        var samples = [Double](repeating: 0, count: count)
        var peak = 0.0

        for i in 0..<count {
            let t = Double(i) / sampleRate
            let noise = Double.random(in: -1...1)
            lowpassed += (noise - lowpassed) * 0.25
            var s = 0.0
            for tick in ticks where t >= tick.time {
                let dt = t - tick.time
                // A softer strike rings the upper modes less.
                for (m, mode) in modes.enumerated() {
                    let brightness = pow(tick.hardness, Double(m) * 0.5)
                    s += sin(twoPi * mode.frequency * dt) * exp(-dt / mode.decay) * mode.level * brightness * tick.level
                }
                s += (noise - lowpassed) * exp(-dt / 0.00025) * 0.35 * tick.level * tick.hardness
                // Under one full cycle before it's gone: felt as weight, not heard as a note.
                s += sin(twoPi * thudFrequency * dt) * exp(-dt / 0.0018) * thudLevel * tick.level
            }

            // 2 ms fade-out so the tail ends cleanly.
            let remaining = duration - t
            if remaining < 0.002 { s *= remaining / 0.002 }

            samples[i] = s
            peak = max(peak, abs(s))
        }

        // Track steps stay quieter than full seeks.
        let target = kind == .trackStep ? 0.3 : 0.5
        let scale = peak > 0 ? target / peak : 0
        return samples.map { Float($0 * scale) }
    }
}
