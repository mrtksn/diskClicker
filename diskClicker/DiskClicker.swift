//
//  DiskClicker.swift
//  diskClicker
//
//  Ties disk activity to click sounds and implements the three modes.
//

import Foundation
import os

enum ClickMode: String, CaseIterable, Identifiable, Sendable {
    case silent, always, auto

    var id: String { rawValue }

    var title: String {
        switch self {
        case .silent: "Silent"
        case .always: "Always"
        case .auto: "Auto"
        }
    }

    var explanation: String {
        switch self {
        case .silent: "No sound."
        case .always: "Clicks on every disk access, at full volume."
        case .auto: "Stays quiet for short blips. During sustained reading or writing it starts clicking softly and gets louder the longer it lasts."
        }
    }
}

struct ClickSettings: Sendable {
    var mode: ClickMode
    var volume: Double            // 0…1
    var autoThreshold: Double     // bytes per second that counts as "busy"
    var rampUpSeconds: Double     // time from first click to full volume in auto mode
}

/// What the UI shows, published a few times per second.
struct ActivitySnapshot: Sendable {
    var available: Bool
    var readRate: Double          // bytes/s
    var writeRate: Double         // bytes/s
    var autoLevel: Double         // 0…1, how far auto mode has ramped up
    var sustained: Bool
    var clicked: Bool
}

struct ActivityPoint: Identifiable {
    let id: Int
    let read: Double
    let write: Double
}

@MainActor
final class DiskClicker: ObservableObject {
    @Published var mode: ClickMode { didSet { settingsChanged() } }
    @Published var volume: Double { didSet { settingsChanged() } }
    @Published var autoThresholdMBps: Double { didSet { settingsChanged() } }
    @Published var rampUpSeconds: Double { didSet { settingsChanged() } }

    @Published private(set) var readRate: Double = 0
    @Published private(set) var writeRate: Double = 0
    @Published private(set) var autoLevel: Double = 0
    @Published private(set) var sustained = false
    @Published private(set) var isClicking = false
    @Published private(set) var history: [ActivityPoint] = []
    @Published private(set) var errorMessage: String?

    /// Set by the popover. While it's closed only the menu bar icon is updated,
    /// so SwiftUI isn't redrawing an invisible graph several times a second.
    var isPanelVisible = false {
        didSet { if isPanelVisible { history = backgroundHistory } }
    }
    private var backgroundHistory: [ActivityPoint] = []

    static let historyLength = 120 // 30 s at 4 snapshots/s

    /// One per app: the menu bar panel and the welcome window share it.
    static let shared = DiskClicker()

    private let defaults = UserDefaults.standard
    private let player = ClickPlayer()
    private let settingsLock: OSAllocatedUnfairLock<ClickSettings>
    private let queue = DispatchQueue(label: "diskClicker.monitor", qos: .userInteractive)
    private var brain: ClickBrain!
    private var monitor: DiskActivityMonitor!
    private var nextPointID = 0

    init() {
        defaults.register(defaults: [
            Keys.mode: ClickMode.auto.rawValue,
            Keys.volume: 0.15,
            Keys.threshold: 32.0,   // MB/s: above typical background activity
            Keys.rampUp: 20.0,
        ])
        mode = ClickMode(rawValue: defaults.string(forKey: Keys.mode) ?? "") ?? .auto
        volume = defaults.double(forKey: Keys.volume)
        autoThresholdMBps = defaults.double(forKey: Keys.threshold)
        rampUpSeconds = defaults.double(forKey: Keys.rampUp)

        settingsLock = OSAllocatedUnfairLock(initialState: ClickSettings(
            mode: .silent, volume: 0, autoThreshold: 0, rampUpSeconds: 1))

        brain = ClickBrain(player: player, settings: settingsLock) { [weak self] snapshot in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.apply(snapshot) }
            }
        }
        let brain = brain!
        monitor = DiskActivityMonitor(queue: queue) { sample in brain.process(sample) }

        settingsChanged()
        monitor.start()
        ProcessActivityMonitor.shared.start()
    }

    private func settingsChanged() {
        let settings = ClickSettings(
            mode: mode,
            volume: volume,
            autoThreshold: autoThresholdMBps * 1_048_576,
            rampUpSeconds: rampUpSeconds
        )
        settingsLock.withLock { $0 = settings }

        defaults.set(mode.rawValue, forKey: Keys.mode)
        defaults.set(volume, forKey: Keys.volume)
        defaults.set(autoThresholdMBps, forKey: Keys.threshold)
        defaults.set(rampUpSeconds, forKey: Keys.rampUp)

        // Keep the audio engine off entirely in silent mode.
        if mode == .silent {
            player.stop()
        } else {
            player.start()
        }
        // Settings change from slider bindings while SwiftUI is updating the
        // view, so publish the error on the next run loop turn, not during it.
        let error = player.lastError
        if error != errorMessage {
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated { self?.errorMessage = error }
            }
        }
    }

    /// Plays a single click so the volume can be judged while adjusting it.
    func previewClick() {
        guard mode != .silent else { return }
        player.click(after: 0, gain: Float(volume))
    }

    private func apply(_ snapshot: ActivitySnapshot) {
        if !snapshot.available {
            errorMessage = "Can't read disk statistics."
        } else if errorMessage != nil, player.lastError == nil {
            errorMessage = nil
        }
        if isClicking != snapshot.clicked { isClicking = snapshot.clicked }

        backgroundHistory.append(ActivityPoint(id: nextPointID, read: snapshot.readRate, write: snapshot.writeRate))
        nextPointID += 1
        if backgroundHistory.count > Self.historyLength {
            backgroundHistory.removeFirst(backgroundHistory.count - Self.historyLength)
        }

        guard isPanelVisible else { return }
        readRate = snapshot.readRate
        writeRate = snapshot.writeRate
        autoLevel = snapshot.autoLevel
        sustained = snapshot.sustained
        history = backgroundHistory
    }

    private enum Keys {
        static let mode = "mode"
        static let volume = "volume"
        static let threshold = "autoThresholdMBps"
        static let rampUp = "rampUpSeconds"
    }
}

/// Runs on the monitor queue: turns each I/O sample into clicks.
final class ClickBrain: @unchecked Sendable {
    // Tuning
    private static let publishInterval = 0.25
    private static let sustainTimeConstant = 2.0   // seconds of busy needed to count as "sustained" (~1.8 s)
    private static let sustainOn = 0.6
    private static let sustainOff = 0.3
    private static let rampDownSeconds = 3.0
    private static let autoMinGain = 0.08          // auto mode's first clicks are this quiet
    private static let maxClicksPerTick = 3        // at 20 ticks/s ≈ 60 clicks/s, a busy-disk chatter

    private let player: ClickPlayer
    private let settings: OSAllocatedUnfairLock<ClickSettings>
    private let onSnapshot: (ActivitySnapshot) -> Void

    // Confined to the monitor queue.
    private var busyLevel = 0.0
    private var sustained = false
    private var autoLevel = 0.0
    private var windowRead: UInt64 = 0
    private var windowWrite: UInt64 = 0
    private var windowTime = 0.0
    private var clickedInWindow = false

    init(player: ClickPlayer,
         settings: OSAllocatedUnfairLock<ClickSettings>,
         onSnapshot: @escaping (ActivitySnapshot) -> Void) {
        self.player = player
        self.settings = settings
        self.onSnapshot = onSnapshot
    }

    func process(_ sample: DiskActivityMonitor.Sample?) {
        guard let sample else {
            onSnapshot(ActivitySnapshot(available: false, readRate: 0, writeRate: 0,
                                        autoLevel: 0, sustained: false, clicked: false))
            return
        }
        let settings = settings.withLock { $0 }
        let dt = max(sample.interval, 0.001)

        updateAutoLevel(bytesPerSecond: Double(sample.bytes) / dt, dt: dt, settings: settings)

        let modeGain: Double
        switch settings.mode {
        case .silent:
            modeGain = 0
        case .always:
            modeGain = 1
        case .auto:
            // Quadratic curve: lingers quiet for a while, then swells.
            modeGain = autoLevel > 0
                ? Self.autoMinGain + (1 - Self.autoMinGain) * autoLevel * autoLevel
                : 0
        }

        if modeGain > 0, settings.volume > 0, sample.ops > 0 {
            // More operations → more clicks, but logarithmically, like a seeking head.
            let count = min(Self.maxClicksPerTick, 1 + Int(log2(Double(sample.ops)) / 2))
            for _ in 0..<count {
                // Uneven loudness: most clicks moderate, the odd one hard.
                let accent = Double.random(in: 0..<1) < 0.12 ? 1.0 : Double.random(in: 0.45...0.85)
                let gain = modeGain * settings.volume * accent
                var time = Double.random(in: 0..<dt)
                player.click(after: time, gain: Float(gain))

                // Sometimes the head steps across a few tracks: a quick, fading "tk-tk-tk".
                if Double.random(in: 0..<1) < 0.15 {
                    var stepGain = gain
                    for _ in 0..<Int.random(in: 1...3) {
                        time += Double.random(in: 0.007...0.02)
                        stepGain *= Double.random(in: 0.55...0.8)
                        player.click(after: time, gain: Float(stepGain))
                    }
                }
            }
            clickedInWindow = true
        }

        windowRead += sample.bytesRead
        windowWrite += sample.bytesWritten
        windowTime += dt
        if windowTime >= Self.publishInterval {
            onSnapshot(ActivitySnapshot(
                available: true,
                readRate: Double(windowRead) / windowTime,
                writeRate: Double(windowWrite) / windowTime,
                autoLevel: autoLevel,
                sustained: sustained,
                clicked: clickedInWindow
            ))
            windowRead = 0
            windowWrite = 0
            windowTime = 0
            clickedInWindow = false
        }
    }

    /// Auto mode: an exponential moving average of "was the disk busy this tick".
    /// It only crosses the "sustained" threshold after ~2 s of continuous work, so
    /// the background blips macOS does all the time never trigger it. While
    /// sustained, the level ramps up to 1 over `rampUpSeconds`; afterwards it
    /// falls back over a few seconds.
    private func updateAutoLevel(bytesPerSecond: Double, dt: Double, settings: ClickSettings) {
        let busy: Double = bytesPerSecond >= settings.autoThreshold ? 1 : 0
        busyLevel += (busy - busyLevel) * min(1, dt / Self.sustainTimeConstant)

        if sustained {
            if busyLevel < Self.sustainOff { sustained = false }
        } else if busyLevel > Self.sustainOn {
            sustained = true
        }

        if sustained {
            autoLevel = min(1, autoLevel + dt / max(settings.rampUpSeconds, 0.1))
        } else {
            autoLevel = max(0, autoLevel - dt / Self.rampDownSeconds)
        }
    }
}
