// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

public struct FanDetectorConfiguration: Equatable, Sendable {
    public let riseThreshold: Double
    public let minimumRPM: Double
    public let window: TimeInterval
    public let rearmRPM: Double

    public init(riseThreshold: Double, minimumRPM: Double, window: TimeInterval, rearmRPM: Double) {
        self.riseThreshold = riseThreshold
        self.minimumRPM = minimumRPM
        self.window = window
        self.rearmRPM = rearmRPM
    }
}

public struct FanAcceleration: Equatable, Sendable {
    public let baselineRPM: Double
    public let currentRPM: Double

    public init(baselineRPM: Double, currentRPM: Double) {
        self.baselineRPM = baselineRPM
        self.currentRPM = currentRPM
    }
}

public struct FanAccelerationDetector: Sendable {
    private struct Reading: Sendable {
        let date: Date
        let rpm: Double
    }

    private let configuration: FanDetectorConfiguration
    private var readings: [Reading] = []
    private var isArmed = true

    public init(configuration: FanDetectorConfiguration) {
        self.configuration = configuration
    }

    public mutating func ingest(rpm: Double, at date: Date) -> FanAcceleration? {
        readings.removeAll { date.timeIntervalSince($0.date) > configuration.window }

        if !isArmed, rpm <= configuration.rearmRPM {
            isArmed = true
            readings.removeAll()
        }

        readings.append(Reading(date: date, rpm: rpm))
        guard isArmed, rpm >= configuration.minimumRPM,
              let baseline = readings.map(\.rpm).min(),
              rpm - baseline >= configuration.riseThreshold else {
            return nil
        }

        isArmed = false
        return FanAcceleration(baselineRPM: baseline, currentRPM: rpm)
    }
}

public struct ProcessLoad: Codable, Equatable, Sendable {
    public let name: String
    public let cpuPercent: Double
    public let gpuHint: Bool

    public init(name: String, cpuPercent: Double, gpuHint: Bool = false) {
        self.name = name
        self.cpuPercent = cpuPercent
        self.gpuHint = gpuHint
    }
}

public enum ProcessSnapshotParser {
    public static func parse(_ output: String, locale: Locale = .current) -> [ProcessLoad] {
        struct Accumulator {
            var cpu = 0.0
            var gpuHint = false
        }

        var groups: [String: Accumulator] = [:]

        for line in output.split(whereSeparator: \.isNewline) {
            let fields = line.split(maxSplits: 2, whereSeparator: \.isWhitespace)
            guard fields.count == 3, Int32(fields[0]) != nil,
                  let cpu = Double(fields[1]), cpu >= 0 else { continue }

            let command = String(fields[2])
            guard !isSamplerProcess(command) else { continue }
            let name = displayName(for: command, locale: locale)
            var group = groups[name, default: Accumulator()]
            group.cpu += cpu
            group.gpuHint = group.gpuHint || indicatesGPUWork(command)
            groups[name] = group
        }

        return groups.map { name, value in
            ProcessLoad(name: name, cpuPercent: value.cpu, gpuHint: value.gpuHint)
        }
        .filter { $0.cpuPercent >= 1 }
        .sorted {
            if $0.cpuPercent == $1.cpuPercent { return $0.name < $1.name }
            return $0.cpuPercent > $1.cpuPercent
        }
    }

    private static func displayName(for command: String, locale: Locale) -> String {
        let simplifiedChinese = usesSimplifiedChinese(locale)
        if command.contains("WindowServer") {
            return simplifiedChinese ? "WindowServer（显示与动画）" : "WindowServer (display and animation)"
        }
        if command.contains("com.apple.Virtualization.VirtualMachine") {
            return simplifiedChinese ? "虚拟机（Docker / VM）" : "Virtual machine (Docker / VM)"
        }

        let spotlightNames = ["mds", "mdworker", "mdsync"]
        let executable = URL(fileURLWithPath: command).lastPathComponent
        if spotlightNames.contains(where: { executable.hasPrefix($0) }) {
            return simplifiedChinese ? "Spotlight 索引" : "Spotlight indexing"
        }
        if ["bird", "cloudd", "fileproviderd"].contains(executable) {
            return simplifiedChinese ? "iCloud 同步" : "iCloud sync"
        }
        if executable.hasPrefix("backupd") {
            return simplifiedChinese ? "Time Machine 备份" : "Time Machine backup"
        }

        if let range = command.range(of: "/.venv/bin/") {
            let projectPath = String(command[..<range.lowerBound])
            let project = URL(fileURLWithPath: projectPath).lastPathComponent
            if !project.isEmpty {
                return simplifiedChinese ? "\(project)（Python）" : "\(project) (Python)"
            }
        }

        if let range = command.range(of: ".app/") {
            let appPath = String(command[..<range.lowerBound])
            let appName = URL(fileURLWithPath: appPath).lastPathComponent
            if !appName.isEmpty { return appName }
        }

        return executable.isEmpty ? command : executable
    }

    private static func usesSimplifiedChinese(_ locale: Locale) -> Bool {
        let identifier = locale.identifier.replacingOccurrences(of: "_", with: "-").lowercased()
        return identifier == "zh" || identifier.hasPrefix("zh-hans") || identifier.hasPrefix("zh-cn")
    }

    private static func indicatesGPUWork(_ command: String) -> Bool {
        let lower = command.lowercased()
        return lower.contains("gpu") || lower.contains("renderer") ||
            lower.contains("windowserver") || lower.contains("metal")
    }

    private static func isSamplerProcess(_ command: String) -> Bool {
        let executable = URL(fileURLWithPath: command).lastPathComponent.lowercased()
        return ["ps", "fansleuth", "fansleuthcorechecks"].contains(executable)
    }
}

public struct LoadSnapshot: Sendable {
    public let timestamp: Date
    public let gpuPercent: Double?
    public let processes: [ProcessLoad]

    public init(timestamp: Date, gpuPercent: Double?, processes: [ProcessLoad]) {
        self.timestamp = timestamp
        self.gpuPercent = gpuPercent
        self.processes = processes
    }
}

public enum CauseConfidence: String, Codable, Sendable {
    case high
    case medium
    case low
}

public struct RankedCause: Codable, Equatable, Sendable {
    public let name: String
    public let averageCPU: Double
    public let peakCPU: Double
    public let gpuRelated: Bool
    public let confidence: CauseConfidence
}

public enum CauseRanker {
    public static func rank(snapshots: [LoadSnapshot], now: Date, window: TimeInterval) -> [RankedCause] {
        struct Accumulator {
            var cpuSum = 0.0
            var peakCPU = 0.0
            var gpuHint = false
        }

        let recent = snapshots.filter {
            let age = now.timeIntervalSince($0.timestamp)
            return age >= 0 && age <= window
        }
        guard !recent.isEmpty else { return [] }

        var groups: [String: Accumulator] = [:]
        for snapshot in recent {
            for process in snapshot.processes {
                var group = groups[process.name, default: Accumulator()]
                group.cpuSum += process.cpuPercent
                group.peakCPU = max(group.peakCPU, process.cpuPercent)
                group.gpuHint = group.gpuHint || process.gpuHint
                groups[process.name] = group
            }
        }

        let gpuValues = recent.compactMap(\.gpuPercent)
        let averageGPU = gpuValues.isEmpty ? 0 : gpuValues.reduce(0, +) / Double(gpuValues.count)
        let sampleCount = Double(recent.count)

        return groups.map { name, value -> (cause: RankedCause, score: Double) in
            let averageCPU = value.cpuSum / sampleCount
            let gpuRelated = value.gpuHint && averageGPU >= 50
            let gpuScore = gpuRelated ? averageGPU * 0.8 : 0
            let score = averageCPU + value.peakCPU * 0.25 + gpuScore
            let confidence: CauseConfidence
            if averageCPU >= 100 || value.peakCPU >= 200 {
                confidence = .high
            } else if averageCPU >= 30 || gpuRelated {
                confidence = .medium
            } else {
                confidence = .low
            }
            return (RankedCause(
                name: name,
                averageCPU: averageCPU,
                peakCPU: value.peakCPU,
                gpuRelated: gpuRelated,
                confidence: confidence
            ), score)
        }
        .filter { $0.score >= 5 }
        .sorted {
            if $0.score == $1.score { return $0.cause.name < $1.cause.name }
            return $0.score > $1.score
        }
        .map(\.cause)
    }
}

public enum SMCValueDecoder {
    public static func decode(_ bytes: [UInt8]) -> Double? {
        if bytes.count == 4 {
            let bits = UInt32(bytes[0]) |
                (UInt32(bytes[1]) << 8) |
                (UInt32(bytes[2]) << 16) |
                (UInt32(bytes[3]) << 24)
            let value = Double(Float(bitPattern: bits))
            return value.isFinite ? value : nil
        }
        if bytes.count == 2 {
            let value = (UInt16(bytes[0]) << 8) | UInt16(bytes[1])
            return Double(value) / 4
        }
        return nil
    }
}

public enum SensitivitySelection {
    public static func resolvedRawValue(_ storedRawValue: Int?) -> Int {
        guard let storedRawValue, (0...2).contains(storedRawValue) else { return 1 }
        return storedRawValue
    }
}
