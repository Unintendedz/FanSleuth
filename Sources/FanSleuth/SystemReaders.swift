// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import FanSleuthCore
import IOKit

// SMC layout and read sequence adapted from MacThrottle (MIT), which in turn
// follows Stats. The bundled third-party notice preserves the license.
private typealias SMCBytes = (
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8,
    UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8, UInt8
)

private struct SMCKeyData {
    struct KeyInfo {
        var dataSize: IOByteCount32 = 0
        var dataType: UInt32 = 0
        var dataAttributes: UInt8 = 0
    }

    var key: UInt32 = 0
    var vers: (UInt8, UInt8, UInt8, UInt8, UInt16) = (0, 0, 0, 0, 0)
    var pLimitData: (UInt16, UInt16, UInt32, UInt32, UInt32) = (0, 0, 0, 0, 0)
    var keyInfo = KeyInfo()
    var padding: UInt16 = 0
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes: SMCBytes = (
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
        0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0
    )
}

final class SMCReader {
    private var connection: io_connect_t = 0
    private var cachedFanCount: Int?

    init?() {
        guard let matching = IOServiceMatching("AppleSMC") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == kIOReturnSuccess else {
            return nil
        }
        let device = IOIteratorNext(iterator)
        IOObjectRelease(iterator)
        guard device != 0 else { return nil }
        defer { IOObjectRelease(device) }
        guard IOServiceOpen(device, mach_task_self_, 0, &connection) == kIOReturnSuccess else { return nil }
    }

    deinit {
        if connection != 0 { IOServiceClose(connection) }
    }

    func readFanRPMs() -> [Double] {
        let count: Int
        if let cachedFanCount {
            count = cachedFanCount
        } else {
            count = Int(readBytes(key: "FNum")?.first ?? 0)
            cachedFanCount = count
        }

        guard count > 0 else { return [] }
        return (0..<count).compactMap { index in
            guard let bytes = readBytes(key: "F\(index)Ac"),
                  let value = SMCValueDecoder.decode(bytes),
                  value >= 0, value < 20_000 else { return nil }
            return value
        }
    }

    private func readBytes(key: String) -> [UInt8]? {
        guard key.utf8.count == 4 else { return nil }
        var input = SMCKeyData()
        var output = SMCKeyData()
        input.key = key.utf8.reduce(0) { ($0 << 8) | UInt32($1) }
        input.data8 = 9

        guard call(input: &input, output: &output) == kIOReturnSuccess else { return nil }
        let size = Int(output.keyInfo.dataSize)
        guard (1...32).contains(size) else { return nil }

        input.keyInfo.dataSize = output.keyInfo.dataSize
        input.data8 = 5
        guard call(input: &input, output: &output) == kIOReturnSuccess else { return nil }

        return withUnsafeBytes(of: &output.bytes) { Array($0.prefix(size)) }
    }

    private func call(input: inout SMCKeyData, output: inout SMCKeyData) -> kern_return_t {
        var outputSize = MemoryLayout<SMCKeyData>.stride
        return IOConnectCallStructMethod(
            connection,
            2,
            &input,
            MemoryLayout<SMCKeyData>.stride,
            &output,
            &outputSize
        )
    }
}

enum GPUReader {
    static func utilization() -> Double? {
        guard let matching = IOServiceMatching("IOAccelerator") else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == kIOReturnSuccess else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var values: [Double] = []
        while true {
            let service = IOIteratorNext(iterator)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            guard let raw = IORegistryEntryCreateCFProperty(
                service,
                "PerformanceStatistics" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? [String: Any],
            let value = raw["Device Utilization %"] as? NSNumber else { continue }
            values.append(value.doubleValue)
        }
        return values.max()
    }
}

enum ProcessSampler {
    static func sample() -> [ProcessLoad] {
        let process = Process()
        let pipe = Pipe()
        process.executableURL = URL(fileURLWithPath: "/bin/ps")
        process.arguments = ["-A", "-ww", "-o", "pid=,pcpu=,comm="]
        process.standardOutput = pipe
        process.standardError = FileHandle.nullDevice
        var environment = ProcessInfo.processInfo.environment
        environment["LC_ALL"] = "C"
        process.environment = environment

        do {
            try process.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let output = String(data: data, encoding: .utf8) else { return [] }
            return ProcessSnapshotParser.parse(output)
        } catch {
            return []
        }
    }
}
