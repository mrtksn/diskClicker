//
//  diskClickerApp.swift
//  diskClicker
//
//  Created by Mertol on 25/12/24.
//

import SwiftUI

@main
struct diskClickerApp: App {
    @StateObject private var clicker = DiskClicker()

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
