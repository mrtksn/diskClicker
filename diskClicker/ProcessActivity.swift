//
//  ProcessActivity.swift
//  diskClicker
//
//  Finds which apps are writing to disk right now, from the per-process I/O
//  totals the kernel keeps. This only works outside the App Sandbox: a
//  sandboxed app can't list or inspect other processes, so the Mac App Store
//  build points people to Activity Monitor instead.
//

import AppKit
import Darwin

struct ProcessWriter: Identifiable, Equatable {
    let id: String            // group key: the app bundle path, or the executable path
    let name: String
    let detail: String        // which processes make up the group
    let writeRate: Double     // bytes/s, smoothed
    let readRate: Double
    let icon: NSImage?

    static func == (a: ProcessWriter, b: ProcessWriter) -> Bool {
        a.id == b.id && a.writeRate == b.writeRate && a.readRate == b.readRate && a.detail == b.detail
    }
}

enum ProcessActivity {
    /// True when this build can see other processes (the direct download build).
    static let isAvailable: Bool = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] == nil

    static func openActivityMonitor() {
        let url = URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app")
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }
}

/// Samples every process's disk I/O counters once a second while the panel is open.
@MainActor
final class ProcessActivityMonitor: ObservableObject {
    @Published private(set) var topWriters: [ProcessWriter] = []
    @Published private(set) var isWarmingUp = true
    @Published private(set) var hiddenProcessCount = 0

    static let shared = ProcessActivityMonitor()

    private static let interval = 1.0
    private static let smoothing = 3.0          // seconds; keeps the list from flickering
    private static let minimumRate = 64.0 * 1024 // don't list apps writing less than 64 KB/s
    private static let listLength = 4

    private let queue = DispatchQueue(label: "diskClicker.processes", qos: .utility)
    private var timer: DispatchSourceTimer?
    private let sampler = ProcessSampler()
    private var iconCache: [String: NSImage] = [:]

    func start() {
        guard ProcessActivity.isAvailable, timer == nil else { return }
        isWarmingUp = true
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: Self.interval, leeway: .milliseconds(100))
        let sampler = sampler
        timer.setEventHandler { [weak self] in
            let result = sampler.sample(smoothing: Self.smoothing)
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.apply(result) }
            }
        }
        self.timer = timer
        timer.resume()
    }

    func stop() {
        timer?.cancel()
        timer = nil
        queue.async { [sampler] in sampler.reset() }
    }

    private func apply(_ result: ProcessSampler.Result?) {
        guard timer != nil, let result else { return }
        isWarmingUp = false
        hiddenProcessCount = result.hidden
        let writers = result.groups
            .filter { $0.writeRate >= Self.minimumRate }
            .sorted { $0.writeRate > $1.writeRate }
            .prefix(Self.listLength)
            .map { group in
                ProcessWriter(
                    id: group.key,
                    name: group.name,
                    detail: group.detail,
                    writeRate: group.writeRate,
                    readRate: group.readRate,
                    icon: icon(for: group)
                )
            }
        if writers != topWriters { topWriters = writers }
    }

    private func icon(for group: ProcessSampler.Group) -> NSImage? {
        if let cached = iconCache[group.key] { return cached }
        let icon = NSWorkspace.shared.icon(forFile: group.iconPath)
        icon.size = NSSize(width: 16, height: 16)
        iconCache[group.key] = icon
        return icon
    }
}

/// Confined to the monitor's queue.
final class ProcessSampler: @unchecked Sendable {
    struct Group {
        let key: String
        let name: String
        let detail: String
        let iconPath: String
        let writeRate: Double
        let readRate: Double
    }

    struct Result {
        let groups: [Group]
        let hidden: Int   // processes we weren't allowed to read (system daemons running as root)
    }

    private struct ProcessKey: Hashable {
        let pid: pid_t
        let start: UInt64 // so a reused pid isn't mistaken for the old process
    }

    private struct Totals {
        var read: UInt64
        var write: UInt64
    }

    private struct Identity {
        let key: String
        let name: String
        let processName: String
        let iconPath: String
    }

    private struct Rates {
        var read = 0.0
        var write = 0.0
        var name = ""
        var iconPath = ""
        var members: [String: Double] = [:] // process name → write rate
    }

    private var lastTotals: [ProcessKey: Totals] = [:]
    private var lastTime: UInt64 = 0
    private var identities: [ProcessKey: Identity] = [:]
    private var smoothed: [String: Rates] = [:]
    private var pids = [pid_t](repeating: 0, count: 8192)

    func reset() {
        lastTotals = [:]
        lastTime = 0
        identities = [:]
        smoothed = [:]
    }

    /// Returns nil on the first call, which only records a baseline.
    func sample(smoothing: Double) -> Result? {
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        guard count > 0 else { return nil }

        var totals: [ProcessKey: Totals] = [:]
        totals.reserveCapacity(count)
        var hidden = 0
        var instant: [String: Rates] = [:]
        let elapsed = lastTime == 0 ? 0 : Double(now - lastTime) / 1e9

        for pid in pids.prefix(count) where pid > 0 {
            var info = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0 else { hidden += 1; continue }

            let key = ProcessKey(pid: pid, start: info.ri_proc_start_abstime)
            let current = Totals(read: info.ri_diskio_bytesread, write: info.ri_diskio_byteswritten)
            totals[key] = current

            guard elapsed > 0, let previous = lastTotals[key] else { continue }
            let written = current.write &- previous.write
            let read = current.read &- previous.read
            guard written > 0 || read > 0, written < 1 << 50, read < 1 << 50 else { continue }

            let identity = identities[key] ?? Self.identify(pid)
            identities[key] = identity
            var rates = instant[identity.key] ?? Rates(name: identity.name, iconPath: identity.iconPath)
            rates.write += Double(written) / elapsed
            rates.read += Double(read) / elapsed
            rates.members[identity.processName, default: 0] += Double(written) / elapsed
            instant[identity.key] = rates
        }

        // Forget processes that have exited.
        identities = identities.filter { totals[$0.key] != nil }
        lastTotals = totals
        let firstSample = lastTime == 0
        lastTime = now
        if firstSample { return nil }

        // Exponential smoothing per group; groups that went quiet decay to zero.
        let alpha = 1 - exp(-elapsed / smoothing)
        for key in Set(smoothed.keys).union(instant.keys) {
            let sample = instant[key]
            var rates = smoothed[key] ?? Rates(name: sample?.name ?? "", iconPath: sample?.iconPath ?? "")
            rates.write += ((sample?.write ?? 0) - rates.write) * alpha
            rates.read += ((sample?.read ?? 0) - rates.read) * alpha
            var members = rates.members.mapValues { $0 * (1 - alpha) }
            for (name, rate) in sample?.members ?? [:] { members[name, default: 0] += rate * alpha }
            rates.members = members.filter { $0.value > 1024 }
            if rates.write < 1024 && rates.read < 1024 && sample == nil {
                smoothed[key] = nil
            } else {
                smoothed[key] = rates
            }
        }

        let groups = smoothed.map { key, rates in
            let names = rates.members.sorted { $0.value > $1.value }.map(\.key)
            let detail = names.count <= 1 && names.first == rates.name
                ? ""
                : names.prefix(3).joined(separator: ", ") + (names.count > 3 ? " +\(names.count - 3)" : "")
            return Group(key: key, name: rates.name, detail: detail, iconPath: rates.iconPath,
                         writeRate: rates.write, readRate: rates.read)
        }
        return Result(groups: groups, hidden: hidden)
    }

    /// Groups helpers with the app they belong to: "Google Chrome Helper" inside
    /// Google Chrome.app counts as Google Chrome.
    private static func identify(_ pid: pid_t) -> Identity {
        var nameBuffer = [CChar](repeating: 0, count: 256)
        proc_name(pid, &nameBuffer, UInt32(nameBuffer.count))
        var processName = String(cString: nameBuffer)

        var pathBuffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        let length = proc_pidpath(pid, &pathBuffer, UInt32(pathBuffer.count))
        let path = length > 0 ? String(cString: pathBuffer) : ""
        if processName.isEmpty { processName = (path as NSString).lastPathComponent }
        if processName.isEmpty { processName = "pid \(pid)" }

        if let range = path.range(of: ".app/") {
            let bundlePath = String(path[..<range.lowerBound]) + ".app"
            let bundleName = (bundlePath as NSString).lastPathComponent
            let name = FileManager.default.displayName(atPath: bundlePath)
                .replacingOccurrences(of: ".app", with: "")
            return Identity(key: bundlePath,
                            name: name.isEmpty ? String(bundleName.dropLast(4)) : name,
                            processName: processName,
                            iconPath: bundlePath)
        }
        let key = path.isEmpty ? "name:\(processName)" : path
        return Identity(key: key, name: processName, processName: processName, iconPath: path)
    }
}
