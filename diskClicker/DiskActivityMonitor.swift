//
//  DiskActivityMonitor.swift
//  diskClicker
//
//  Polls the kernel's block-storage counters (the same numbers Activity Monitor
//  uses) at a high rate on a background queue and reports per-interval deltas.
//

import Foundation
import IOKit

/// Cumulative I/O counters summed over every block storage device.
struct DiskCounters {
    var bytesRead: UInt64 = 0
    var bytesWritten: UInt64 = 0
    var opsRead: UInt64 = 0
    var opsWritten: UInt64 = 0
}

enum DiskCounterReader {
    /// Reads the "Statistics" dictionary of every IOBlockStorageDriver and sums it.
    /// Returns nil if the registry can't be queried at all.
    static func read() -> DiskCounters? {
        guard let matching = IOServiceMatching("IOBlockStorageDriver") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var total = DiskCounters()
        var foundAny = false
        var service = IOIteratorNext(iterator)
        while service != 0 {
            if let property = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0),
               let stats = property.takeRetainedValue() as? [String: Any] {
                foundAny = true
                total.bytesRead += value(stats["Bytes (Read)"])
                total.bytesWritten += value(stats["Bytes (Write)"])
                total.opsRead += value(stats["Operations (Read)"])
                total.opsWritten += value(stats["Operations (Write)"])
            }
            IOObjectRelease(service)
            service = IOIteratorNext(iterator)
        }
        return foundAny ? total : nil
    }

    private static func value(_ any: Any?) -> UInt64 {
        (any as? NSNumber)?.uint64Value ?? 0
    }
}

final class DiskActivityMonitor: @unchecked Sendable {
    /// Activity during one polling interval.
    struct Sample {
        var interval: Double
        var bytesRead: UInt64
        var bytesWritten: UInt64
        var opsRead: UInt64
        var opsWritten: UInt64

        var ops: UInt64 { opsRead + opsWritten }
        var bytes: UInt64 { bytesRead + bytesWritten }
    }

    let interval: Double
    private let queue: DispatchQueue
    private let handler: (Sample?) -> Void

    // Confined to `queue`.
    private var timer: DispatchSourceTimer?
    private var previous: DiskCounters?
    private var previousTime: UInt64 = 0

    /// - Parameter handler: called on `queue` for every tick; nil means the counters are unavailable.
    init(interval: Double = 0.05, queue: DispatchQueue, handler: @escaping (Sample?) -> Void) {
        self.interval = interval
        self.queue = queue
        self.handler = handler
    }

    func start() {
        queue.async { [weak self] in
            guard let self, self.timer == nil else { return }
            self.previous = nil
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now(), repeating: self.interval, leeway: .milliseconds(5))
            timer.setEventHandler { [weak self] in self?.tick() }
            self.timer = timer
            timer.resume()
        }
    }

    func stop() {
        queue.async {
            self.timer?.cancel()
            self.timer = nil
        }
    }

    private func tick() {
        let now = DispatchTime.now().uptimeNanoseconds
        guard let current = DiskCounterReader.read() else {
            previous = nil
            handler(nil)
            return
        }
        defer {
            previous = current
            previousTime = now
        }
        guard let previous else { return } // first reading only establishes a baseline

        // Counters only go down if a disk was ejected; treat that as no activity.
        func delta(_ a: UInt64, _ b: UInt64) -> UInt64 { a >= b ? a - b : 0 }
        handler(Sample(
            interval: Double(now - previousTime) / 1_000_000_000,
            bytesRead: delta(current.bytesRead, previous.bytesRead),
            bytesWritten: delta(current.bytesWritten, previous.bytesWritten),
            opsRead: delta(current.opsRead, previous.opsRead),
            opsWritten: delta(current.opsWritten, previous.opsWritten)
        ))
    }
}
