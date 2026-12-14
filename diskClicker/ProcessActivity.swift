//
//  ProcessActivity.swift
//  diskClicker
//
//  Finds which apps used the disk most over the last 30 seconds (the span the
//  panel's graph shows), from the per-process I/O totals the kernel keeps.
//  This only works outside the App Sandbox: a sandboxed app can't list or
//  inspect other processes, so the Mac App Store build points people to
//  Activity Monitor instead.
//

import AppKit
import Darwin

struct ProcessUsage: Identifiable, Equatable {
    let id: String            // group key: the app bundle path, or the executable path
    let name: String
    let detail: String        // which processes make up the group
    let bytesRead: UInt64     // over the window
    let bytesWritten: UInt64
    let readingNow: Bool      // moved data in the latest one-second sample
    let writingNow: Bool
    let icon: NSImage?

    var total: UInt64 { bytesRead + bytesWritten }

    static func == (a: ProcessUsage, b: ProcessUsage) -> Bool {
        a.id == b.id && a.readingNow == b.readingNow && a.writingNow == b.writingNow && a.bytesRead == b.bytesRead && a.bytesWritten == b.bytesWritten && a.detail == b.detail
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

/// Samples every process's disk I/O once a second in the background, so the
/// list covers the whole window as soon as the panel opens. The list itself is
/// only rebuilt while the panel is visible.
@MainActor
final class ProcessActivityMonitor: ObservableObject {
    @Published private(set) var topProcesses: [ProcessUsage] = []
    @Published private(set) var coveredSeconds = 0

    static let shared = ProcessActivityMonitor()

    static let windowSeconds = 30               // matches the activity graph
    private static let interval = 1.0
    private static let minimumBytes: UInt64 = 1 << 20  // don't list apps that moved less than 1 MB
    private static let listLength = 5

    var isPanelVisible = false {
        didSet { if isPanelVisible { publish() } }
    }

    private let queue = DispatchQueue(label: "diskClicker.processes", qos: .utility)
    private var timer: DispatchSourceTimer?
    private let sampler = ProcessSampler()
    private var buckets: [[String: ProcessSampler.Usage]] = []   // one per second, oldest first
    private var groups: [String: ProcessSampler.GroupInfo] = [:]
    private var iconCache: [String: NSImage] = [:]

    func start() {
        guard ProcessActivity.isAvailable, timer == nil else { return }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: Self.interval, leeway: .milliseconds(200))
        let sampler = sampler
        timer.setEventHandler { [weak self] in
            guard let sample = sampler.sample() else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated { self?.record(sample) }
            }
        }
        self.timer = timer
        timer.resume()
    }

    private func record(_ sample: ProcessSampler.Sample) {
        buckets.append(sample.usage)
        if buckets.count > Self.windowSeconds { buckets.removeFirst(buckets.count - Self.windowSeconds) }
        groups.merge(sample.groups) { _, new in new }
        if isPanelVisible { publish() }
        // Forget groups that dropped out of the window.
        if groups.count > 500 {
            let live = Set(buckets.flatMap(\.keys))
            groups = groups.filter { live.contains($0.key) }
        }
    }

    private func publish() {
        coveredSeconds = buckets.count
        var totals: [String: ProcessSampler.Usage] = [:]
        for bucket in buckets {
            for (key, usage) in bucket { totals[key, default: .init()].add(usage) }
        }
        let list = totals
            .filter { $0.value.read + $0.value.written >= Self.minimumBytes }
            .sorted { $0.value.read + $0.value.written > $1.value.read + $1.value.written }
            .prefix(Self.listLength)
            .compactMap { key, usage -> ProcessUsage? in
                guard let info = groups[key] else { return nil }
                let members = usage.members.sorted { $0.value > $1.value }.map(\.key)
                let detail = members.count <= 1 && members.first == info.name
                    ? ""
                    : members.prefix(3).joined(separator: ", ") + (members.count > 3 ? " +\(members.count - 3)" : "")
                let now = buckets.last?[key]
                return ProcessUsage(id: key, name: info.name, detail: detail,
                                    bytesRead: usage.read, bytesWritten: usage.written,
                                    readingNow: (now?.read ?? 0) > 0,
                                    writingNow: (now?.written ?? 0) > 0,
                                    icon: icon(key: key, path: info.iconPath))
            }
        if list != topProcesses { topProcesses = list }
    }

    private func icon(key: String, path: String) -> NSImage? {
        if let cached = iconCache[key] { return cached }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icon.size = NSSize(width: 16, height: 16)
        iconCache[key] = icon
        return icon
    }
}

/// Confined to the monitor's queue.
final class ProcessSampler: @unchecked Sendable {
    struct Usage: Sendable {
        var read: UInt64 = 0
        var written: UInt64 = 0
        var members: [String: UInt64] = [:]   // process name → bytes, for the row's detail line

        mutating func add(_ other: Usage) {
            read += other.read
            written += other.written
            members.merge(other.members, uniquingKeysWith: +)
        }
    }

    struct GroupInfo: Sendable {
        let name: String
        let iconPath: String
    }

    struct Sample: Sendable {
        let usage: [String: Usage]      // bytes moved since the previous sample, per group
        let groups: [String: GroupInfo]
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

    private var lastTotals: [ProcessKey: Totals] = [:]
    private var lastSampleTime: UInt64 = 0   // mach_absolute_time, the clock ri_proc_start_abstime uses
    private var identities: [ProcessKey: Identity] = [:]
    private var pids = [pid_t](repeating: 0, count: 8192)

    /// Returns nil on the first call, which only records a baseline.
    func sample() -> Sample? {
        let count = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size)))
        guard count > 0 else { return nil }

        let firstSample = lastTotals.isEmpty
        let now = mach_absolute_time()
        var totals: [ProcessKey: Totals] = [:]
        totals.reserveCapacity(count)
        var usage: [String: Usage] = [:]
        var groups: [String: GroupInfo] = [:]

        for pid in pids.prefix(count) where pid > 0 {
            var info = rusage_info_v4()
            let status = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
                    proc_pid_rusage(pid, RUSAGE_INFO_V4, $0)
                }
            }
            guard status == 0 else { continue } // root processes are off limits

            let key = ProcessKey(pid: pid, start: info.ri_proc_start_abstime)
            let current = Totals(read: info.ri_diskio_bytesread, write: info.ri_diskio_byteswritten)
            totals[key] = current

            // A process that started since the last sample counts from zero, so
            // a short burst by a new process isn't missed.
            let started = info.ri_proc_start_abstime > lastSampleTime
            guard let previous = lastTotals[key] ?? (started && !firstSample ? Totals(read: 0, write: 0) : nil)
            else { continue }
            let written = current.write &- previous.write
            let read = current.read &- previous.read
            guard written > 0 || read > 0, written < 1 << 50, read < 1 << 50 else { continue }

            let identity = identities[key] ?? Self.identify(pid)
            identities[key] = identity
            var entry = usage[identity.key] ?? Usage()
            entry.read += read
            entry.written += written
            entry.members[identity.processName, default: 0] += read + written
            usage[identity.key] = entry
            groups[identity.key] = GroupInfo(name: identity.name, iconPath: identity.iconPath)
        }

        // Forget processes that have exited.
        identities = identities.filter { totals[$0.key] != nil }
        lastTotals = totals
        lastSampleTime = now
        return firstSample ? nil : Sample(usage: usage, groups: groups)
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
