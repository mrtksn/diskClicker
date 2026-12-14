//
//  ContentView.swift
//  diskClicker
//
//  Created by Mertol on 25/12/24.
//

import ServiceManagement
import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var clicker: DiskClicker
    @ObservedObject private var processes = ProcessActivityMonitor.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            Picker("Mode", selection: $clicker.mode) {
                ForEach(ClickMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            Text(clicker.mode.explanation)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if clicker.mode != .silent {
                volumeControl
            }
            if clicker.mode == .auto {
                autoControls
            }

            Divider()
            activity
            culprits

            if let error = clicker.errorMessage {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
            }

            Divider()
            HStack {
                LaunchAtLoginToggle()
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
                    .keyboardShortcut("q")
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear {
            clicker.isPanelVisible = true
            processes.isPanelVisible = true
        }
        .onDisappear {
            clicker.isPanelVisible = false
            processes.isPanelVisible = false
        }
    }

    private var header: some View {
        HStack {
            Text("Disk Clicker")
                .font(.headline)
            Circle()
                .fill(clicker.isClicking ? Color.green : Color.secondary.opacity(0.3))
                .frame(width: 8, height: 8)
                .help("Lights up while clicking")
            Spacer()
            Button {
                WelcomeWindow.show()
            } label: {
                Image(systemName: "questionmark.circle")
            }
            .buttonStyle(.borderless)
            .help("How Disk Clicker works")
        }
    }

    private var volumeControl: some View {
        HStack {
            Image(systemName: "speaker.fill")
                .foregroundStyle(.secondary)
            Slider(value: $clicker.volume, in: 0...1) { editing in
                if !editing { clicker.previewClick() }
            }
            Image(systemName: "speaker.wave.3.fill")
                .foregroundStyle(.secondary)
        }
    }

    private var autoControls: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Starts after sustained I/O above \(formatThreshold(clicker.autoThresholdMBps))")
                    .font(.caption)
                Slider(value: thresholdExponent, in: -2...6, step: 1)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Reaches full volume after \(Int(clicker.rampUpSeconds.rounded())) s")
                    .font(.caption)
                Slider(value: $clicker.rampUpSeconds, in: 2...60)
            }
            HStack(spacing: 8) {
                Text(clicker.sustained ? "Ramping" : "Idle")
                    .font(.caption)
                    .foregroundStyle(clicker.sustained ? .primary : .secondary)
                    .frame(width: 52, alignment: .leading)
                ProgressView(value: clicker.autoLevel)
                    .progressViewStyle(.linear)
                    .animation(.linear(duration: 0.25), value: clicker.autoLevel)
            }
        }
    }

    private var activity: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(formatRate(clicker.readRate), systemImage: "arrow.up.circle")
                    .foregroundStyle(.green)
                Spacer()
                Label(formatRate(clicker.writeRate), systemImage: "arrow.down.circle")
                    .foregroundStyle(.orange)
            }
            .font(.callout.monospacedDigit())
            ActivityGraph(points: clicker.history, capacity: DiskClicker.historyLength)
                .frame(height: 60)
        }
    }

    /// Which apps are writing. The direct download build lists them; the App
    /// Store build is sandboxed and can't see other processes, so it points to
    /// Activity Monitor.
    @ViewBuilder
    private var culprits: some View {
        if ProcessActivity.isAvailable {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Most disk use, last \(ProcessActivityMonitor.windowSeconds) s")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    activityMonitorButton
                }
                if processes.topProcesses.isEmpty {
                    Text(processes.coveredSeconds == 0 ? "Measuring…" : "No app used more than 1 MB.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(processes.topProcesses) { usage in
                        ProcessUsageRow(usage: usage)
                    }
                }
            }
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text("To see which app is busy, sort Activity Monitor's Disk tab by Bytes Written.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                activityMonitorButton
            }
        }
    }

    private var activityMonitorButton: some View {
        Button("Activity Monitor") { ProcessActivity.openActivityMonitor() }
            .controlSize(.small)
            .help("Open Activity Monitor. Its Disk tab shows every process, including system ones.")
    }

    /// Threshold slider moves in powers of two: 0.25, 0.5, 1 … 64 MB/s.
    private var thresholdExponent: Binding<Double> {
        Binding(
            get: { log2(clicker.autoThresholdMBps) },
            set: { clicker.autoThresholdMBps = pow(2, $0) }
        )
    }

}

struct ProcessUsageRow: View {
    let usage: ProcessUsage

    var body: some View {
        HStack(spacing: 6) {
            ActivityDots(reading: usage.readingNow, writing: usage.writingNow)
            if let icon = usage.icon {
                Image(nsImage: icon)
                    .resizable()
                    .frame(width: 16, height: 16)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(usage.name)
                    .lineLimit(1)
                if !usage.detail.isEmpty {
                    Text(usage.detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            Spacer(minLength: 8)
            // The list is ordered by this total; the split is underneath.
            VStack(alignment: .trailing, spacing: 0) {
                Text(formatBytes(usage.total))
                HStack(spacing: 6) {
                    Text("↑ " + formatBytes(usage.bytesRead))
                        .foregroundStyle(.green)
                    Text("↓ " + formatBytes(usage.bytesWritten))
                        .foregroundStyle(.orange)
                }
                .font(.caption)
            }
            .monospacedDigit()
        }
        .font(.callout)
        .help("Last \(ProcessActivityMonitor.windowSeconds) s: wrote \(formatBytes(usage.bytesWritten)), read \(formatBytes(usage.bytesRead))")
    }
}

/// Two lights to the left of each app: green while it's reading, orange
/// while it's writing, in the last second. They fade out when it stops.
struct ActivityDots: View {
    let reading: Bool
    let writing: Bool

    var body: some View {
        VStack(spacing: 3) {
            dot(lit: reading, color: .green)
            dot(lit: writing, color: .orange)
        }
        .accessibilityElement()
        .accessibilityLabel(reading && writing ? "Reading and writing" : reading ? "Reading" : writing ? "Writing" : "Idle")
    }

    private func dot(lit: Bool, color: Color) -> some View {
        Circle()
            .fill(lit ? color : Color.secondary.opacity(0.2))
            .frame(width: 5, height: 5)
            .shadow(color: lit ? color.opacity(0.8) : .clear, radius: 2)
            .animation(lit ? .easeIn(duration: 0.1) : .easeOut(duration: 0.6), value: lit)
    }
}

/// Opt-in launch at login through the system's login items.
struct LaunchAtLoginToggle: View {
    @State private var isOn = SMAppService.mainApp.status == .enabled

    var body: some View {
        Toggle("Launch at login", isOn: $isOn)
            .toggleStyle(.checkbox)
            .onChange(of: isOn) { _, enabled in
                do {
                    if enabled {
                        try SMAppService.mainApp.register()
                    } else {
                        try SMAppService.mainApp.unregister()
                    }
                } catch {
                    isOn = SMAppService.mainApp.status == .enabled
                }
            }
    }
}

struct ActivityGraph: View {
    let points: [ActivityPoint]
    let capacity: Int

    var body: some View {
        GeometryReader { geo in
            let peak = max(points.map { max($0.read, $0.write) }.max() ?? 0, 512 * 1024)
            let step = geo.size.width / CGFloat(max(capacity - 1, 1))
            let offset = CGFloat(capacity - points.count) * step

            ZStack {
                RoundedRectangle(cornerRadius: 6)
                    .fill(Color.secondary.opacity(0.08))
                line(\.write, peak: peak, step: step, offset: offset, size: geo.size)
                    .stroke(Color.orange, lineWidth: 1.5)
                line(\.read, peak: peak, step: step, offset: offset, size: geo.size)
                    .stroke(Color.green, lineWidth: 1.5)
            }
        }
    }

    private func line(_ key: KeyPath<ActivityPoint, Double>, peak: Double, step: CGFloat,
                      offset: CGFloat, size: CGSize) -> Path {
        Path { path in
            for (index, point) in points.enumerated() {
                let x = offset + CGFloat(index) * step
                let y = size.height - 2 - CGFloat(point[keyPath: key] / peak) * (size.height - 4)
                if index == 0 { path.move(to: CGPoint(x: x, y: y)) } else { path.addLine(to: CGPoint(x: x, y: y)) }
            }
        }
    }
}

private let rateFormatter: ByteCountFormatter = {
    let formatter = ByteCountFormatter()
    formatter.countStyle = .binary
    formatter.allowsNonnumericFormatting = false // "0 KB", not "Zero KB"
    formatter.allowedUnits = [.useKB, .useMB, .useGB]
    return formatter
}()

private func formatRate(_ bytesPerSecond: Double) -> String {
    rateFormatter.string(fromByteCount: Int64(bytesPerSecond)) + "/s"
}

private func formatBytes(_ bytes: UInt64) -> String {
    rateFormatter.string(fromByteCount: Int64(clamping: bytes))
}

private func formatThreshold(_ mbps: Double) -> String {
    mbps < 1 ? "\(Int(mbps * 1024)) KB/s" : "\(Int(mbps)) MB/s"
}

#Preview {
    ContentView()
        .environmentObject(DiskClicker())
}
