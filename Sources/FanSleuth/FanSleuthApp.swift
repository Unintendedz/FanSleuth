// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import SwiftUI

@main
struct FanSleuthApp: App {
    @StateObject private var monitor = FanMonitor()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView(monitor: monitor)
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "fan.fill")
                if let rpm = monitor.averageRPM {
                    Text("\(Int(rpm.rounded()))")
                        .monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)

        Window(L10n.text("FanSleuth Preview"), id: "preview") {
            MenuContentView(monitor: monitor)
        }
        .windowResizability(.contentSize)
        .defaultLaunchBehavior(CommandLine.arguments.contains("--preview") ? .presented : .suppressed)
    }
}
