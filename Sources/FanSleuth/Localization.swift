// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

enum L10n {
    static func text(_ key: String) -> String {
        Bundle.main.localizedString(forKey: key, value: key, table: nil)
    }

    static func format(_ key: String, _ arguments: CVarArg...) -> String {
        String(format: text(key), locale: Locale.current, arguments: arguments)
    }

    static func processName(_ name: String) -> String {
        switch name {
        case "WindowServer（显示与动画）", "WindowServer (display and animation)":
            return text("WindowServer (display and animation)")
        case "虚拟机（Docker / VM）", "Virtual machine (Docker / VM)":
            return text("Virtual machine (Docker / VM)")
        case "Spotlight 索引", "Spotlight indexing":
            return text("Spotlight indexing")
        case "iCloud 同步", "iCloud sync":
            return text("iCloud sync")
        case "Time Machine 备份", "Time Machine backup":
            return text("Time Machine backup")
        default:
            if name.hasSuffix("（Python）") {
                return format("%@ (Python)", String(name.dropLast(8)))
            }
            if name.hasSuffix(" (Python)") {
                return format("%@ (Python)", String(name.dropLast(9)))
            }
            return name
        }
    }

    static func thermalState(_ state: String) -> String {
        switch state {
        case "nominal", "正常", "Normal": return text("Normal")
        case "fair", "升温", "Warm": return text("Warm")
        case "serious", "高温", "Hot": return text("Hot")
        case "critical", "临界", "Critical": return text("Critical")
        default: return text("Unknown")
        }
    }
}
