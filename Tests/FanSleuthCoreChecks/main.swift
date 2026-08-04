// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import Darwin
import Foundation
import FanSleuthCore

var failures = 0

func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard !condition() else { return }
    failures += 1
    FileHandle.standardError.write(Data("FAIL: \(message)\n".utf8))
}

let start = Date(timeIntervalSince1970: 1_000)
var detector = FanAccelerationDetector(configuration: .init(
    riseThreshold: 700,
    minimumRPM: 2_500,
    window: 15,
    rearmRPM: 2_200
))
expect(detector.ingest(rpm: 1_800, at: start) == nil, "an idle fan stays quiet")
expect(detector.ingest(rpm: 2_100, at: start.addingTimeInterval(5)) == nil, "a small rise stays quiet")
let acceleration = detector.ingest(rpm: 2_550, at: start.addingTimeInterval(10))
expect(acceleration?.baselineRPM == 1_800, "the trigger preserves the measured baseline")
expect(acceleration?.currentRPM == 2_550, "the trigger preserves the current speed")
expect(detector.ingest(rpm: 3_200, at: start.addingTimeInterval(12)) == nil, "a high fan produces one alert")
expect(detector.ingest(rpm: 2_000, at: start.addingTimeInterval(15)) == nil, "low speed rearms silently")
expect(detector.ingest(rpm: 2_750, at: start.addingTimeInterval(20)) != nil, "a new rise alerts after rearming")

let psOutput = """
93887 255.1 /Users/x/projects/_draft/auto_football/.venv/bin/python3
80344 54.7 /Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)
37367 40.3 /Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Helper (GPU).app/Contents/MacOS/Google Chrome Helper (GPU)
  624 38.6 /System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer
99999 5.0 /bin/ps
"""
let parsed = ProcessSnapshotParser.parse(psOutput, locale: Locale(identifier: "en"))
expect(parsed.map(\.name) == [
    "auto_football (Python)",
    "Google Chrome",
    "WindowServer (display and animation)",
], "English locales receive English system process names")
let simplifiedChineseParsed = ProcessSnapshotParser.parse(
    psOutput,
    locale: Locale(identifier: "zh-Hans")
)
expect(simplifiedChineseParsed.map(\.name) == [
    "auto_football（Python）",
    "Google Chrome",
    "WindowServer（显示与动画）",
], "Simplified Chinese locales receive Chinese system process names")
if parsed.count >= 2 {
    expect(abs(parsed[0].cpuPercent - 255.1) < 0.01, "project CPU remains intact")
    expect(abs(parsed[1].cpuPercent - 95.0) < 0.01, "app helper CPU is summed")
    expect(parsed[1].gpuHint, "GPU helpers mark the owning app")
} else {
    expect(false, "parsed output contains the expected process groups")
}

let now = Date(timeIntervalSince1970: 2_000)
let snapshots = [
    LoadSnapshot(timestamp: now.addingTimeInterval(-15), gpuPercent: 80, processes: [
        .init(name: "Google Chrome", cpuPercent: 200, gpuHint: true),
        .init(name: "Python", cpuPercent: 50),
    ]),
    LoadSnapshot(timestamp: now.addingTimeInterval(-5), gpuPercent: 75, processes: [
        .init(name: "Google Chrome", cpuPercent: 180, gpuHint: true),
        .init(name: "Python", cpuPercent: 60),
    ]),
    LoadSnapshot(timestamp: now, gpuPercent: 70, processes: [
        .init(name: "Google Chrome", cpuPercent: 5, gpuHint: true),
        .init(name: "Python", cpuPercent: 70),
    ]),
]
let ranked = CauseRanker.rank(snapshots: snapshots, now: now, window: 20)
expect(ranked.first?.name == "Google Chrome", "recent load remains evidence after the process cools")
expect(abs((ranked.first?.averageCPU ?? 0) - 128.333) < 0.01, "average CPU covers the full evidence window")
expect(ranked.first?.peakCPU == 200, "peak CPU is retained")

let gpuSnapshots = [LoadSnapshot(timestamp: now, gpuPercent: 90, processes: [
    .init(name: "Video Renderer", cpuPercent: 20, gpuHint: true),
    .init(name: "Background Script", cpuPercent: 30),
])]
let gpuRanked = CauseRanker.rank(snapshots: gpuSnapshots, now: now, window: 20)
expect(gpuRanked.first?.name == "Video Renderer", "high GPU load raises a GPU-capable process")
expect(gpuRanked.first?.gpuRelated == true, "the cause exposes GPU evidence")

let bits = Float(1_816.5).bitPattern
let floatBytes = [
    UInt8(bits & 0xff),
    UInt8((bits >> 8) & 0xff),
    UInt8((bits >> 16) & 0xff),
    UInt8((bits >> 24) & 0xff),
]
expect(SMCValueDecoder.decode(floatBytes) == 1_816.5, "Apple Silicon fan floats decode in little-endian order")
expect(SMCValueDecoder.decode([0x1c, 0x20]) == 1_800, "legacy FPE2 fan values decode correctly")

expect(SensitivitySelection.resolvedRawValue(nil) == 1, "a fresh install starts at balanced sensitivity")
expect(SensitivitySelection.resolvedRawValue(0) == 0, "a saved sensitivity is preserved")
expect(SensitivitySelection.resolvedRawValue(99) == 1, "an unknown saved value falls back to balanced")

if failures > 0 {
    exit(1)
}

print("FanSleuthCoreChecks: all checks passed")
