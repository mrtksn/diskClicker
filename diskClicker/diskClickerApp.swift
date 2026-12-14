//
//  diskClickerApp.swift
//  diskClicker
//
//  Created by Mertol on 25/12/24.
//

import SwiftUI

@main
struct diskClickerApp: App {
    @NSApplicationDelegateAdaptor private var appDelegate: AppDelegate
    @StateObject private var clicker = DiskClicker.shared

    var body: some Scene {
        MenuBarExtra {
            ContentView()
                .environmentObject(clicker)
        } label: {
            Image(systemName: clicker.isClicking ? "internaldrive.fill" : "internaldrive")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // No Dock icon and no main window: without this, a first launch looks like nothing happened.
        if !UserDefaults.standard.bool(forKey: WelcomeWindow.seenKey) {
            WelcomeWindow.show()
        }
    }
}
