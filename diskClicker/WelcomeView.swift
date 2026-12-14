//
//  WelcomeView.swift
//  diskClicker
//
//  Shown on first launch. The app has no Dock icon or main window, so without
//  this a new user (or an App Review tester) would see nothing happen.
//

import SwiftUI

/// The welcome window is made directly with AppKit: SwiftUI's Window scene
/// doesn't reliably come on screen in an app without a Dock icon (it can open
/// on another Space, or not be ordered in at all).
@MainActor
enum WelcomeWindow {
    static let seenKey = "hasSeenWelcome"
    private static var window: NSWindow?

    static func show() {
        let isFirstRun = !UserDefaults.standard.bool(forKey: seenKey)
        UserDefaults.standard.set(true, forKey: seenKey)

        if window == nil {
            let host = NSHostingController(rootView: WelcomeView(isFirstRun: isFirstRun)
                .environmentObject(DiskClicker.shared))
            let window = NSWindow(contentViewController: host)
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.title = "Welcome to Disk Clicker"
            window.isReleasedWhenClosed = false
            // Appear on the Space the user is looking at, even over a full-screen app.
            window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
            window.center()
            self.window = window
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    static func close() {
        window?.close()
    }
}

struct WelcomeView: View {
    let isFirstRun: Bool

    @EnvironmentObject private var clicker: DiskClicker

    var body: some View {
        VStack(spacing: 18) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 96, height: 96)

            VStack(spacing: 6) {
                Text("Welcome to Disk Clicker")
                    .font(.title.bold())
                Text("SSDs are silent, so a runaway process can write to yours for hours without you noticing, wearing it out. Disk Clicker brings back the hard-drive click so you hear it.")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 14) {
                Point(symbol: "menubar.arrow.up.rectangle",
                      title: "Lives in your menu bar",
                      text: "Click the drive icon at the top of the screen to change the mode and volume.")
                Point(symbol: "waveform",
                      title: "Auto mode listens for you",
                      text: "Everyday disk blips stay silent. When the disk stays busy, it starts clicking softly and gets louder the longer it lasts.")
                Point(symbol: "magnifyingglass",
                      title: "Hear clicking you can't explain?",
                      text: "Open Activity Monitor, choose the Disk tab and sort by Bytes Written to find the process.")
            }
            .padding(.vertical, 4)

            Picker("Mode", selection: $clicker.mode) {
                ForEach(ClickMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 260)

            HStack {
                LaunchAtLoginToggle()
                Spacer()
                Button(isFirstRun ? "Get Started" : "Done") {
                    WelcomeWindow.close()
                }
                .keyboardShortcut(.defaultAction)
                .controlSize(.large)
            }
        }
        .padding(.horizontal, 32)
        .padding(.top, 28)
        .padding(.bottom, 24)
        .frame(width: 480)
    }

    private struct Point: View {
        let symbol: String
        let title: String
        let text: String

        var body: some View {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: symbol)
                    .font(.title2)
                    .foregroundStyle(.orange)
                    .frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(text)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
