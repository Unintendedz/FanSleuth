// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation
import FanSleuthCore
import ServiceManagement

struct FanEvent: Identifiable, Codable, Equatable {
    let id: UUID
    let date: Date
    let baselineRPM: Double
    let currentRPM: Double
    let gpuPercent: Double?
    let thermalState: String
    let causes: [RankedCause]
    let manual: Bool

    init(
        id: UUID = UUID(),
        date: Date,
        baselineRPM: Double,
        currentRPM: Double,
        gpuPercent: Double?,
        thermalState: String,
        causes: [RankedCause],
        manual: Bool
    ) {
        self.id = id
        self.date = date
        self.baselineRPM = baselineRPM
        self.currentRPM = currentRPM
        self.gpuPercent = gpuPercent
        self.thermalState = thermalState
        self.causes = causes
        self.manual = manual
    }

    var primaryCause: RankedCause? { causes.first }

    var notificationBody: String {
        guard let cause = primaryCause else {
            return "已保存最近 20 秒负载；点菜单栏风扇查看系统与进程证据。"
        }
        let cpu = Int(cause.averageCPU.rounded())
        if cause.gpuRelated, let gpuPercent {
            return "最可能是 \(cause.name)：CPU 平均 \(cpu)%，GPU \(Int(gpuPercent.rounded()))%。"
        }
        return "最可能是 \(cause.name)：CPU 平均 \(cpu)%，峰值 \(Int(cause.peakCPU.rounded()))%。"
    }
}

enum Sensitivity: Int, CaseIterable, Identifiable {
    case sensitive = 0
    case balanced = 1
    case quiet = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .sensitive: return "灵敏"
        case .balanced: return "标准"
        case .quiet: return "安静"
        }
    }

    var configuration: FanDetectorConfiguration {
        switch self {
        case .sensitive:
            return .init(riseThreshold: 500, minimumRPM: 2_300, window: 20, rearmRPM: 2_050)
        case .balanced:
            return .init(riseThreshold: 700, minimumRPM: 2_500, window: 20, rearmRPM: 2_200)
        case .quiet:
            return .init(riseThreshold: 1_000, minimumRPM: 3_000, window: 25, rearmRPM: 2_400)
        }
    }

    var thresholdDescription: String {
        switch self {
        case .sensitive: return "灵敏模式：20 秒内上升 500 RPM，且达到 2300 RPM 时提示"
        case .balanced: return "标准模式：20 秒内上升 700 RPM，且达到 2500 RPM 时提示"
        case .quiet: return "安静模式：25 秒内上升 1000 RPM，且达到 3000 RPM 时提示"
        }
    }
}

final class FanMonitor: ObservableObject {
    @Published private(set) var fanRPMs: [Double] = []
    @Published private(set) var gpuPercent: Double?
    @Published private(set) var thermalState = "正常"
    @Published private(set) var currentProcesses: [ProcessLoad] = []
    @Published private(set) var events: [FanEvent]
    @Published private(set) var sensorReady = false
    @Published private(set) var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published var statusMessage: String?
    @Published var sensitivity: Sensitivity {
        didSet {
            UserDefaults.standard.set(sensitivity.rawValue, forKey: "sensitivity")
            detector = FanAccelerationDetector(configuration: sensitivity.configuration)
        }
    }

    private let smc = SMCReader()
    private var detector: FanAccelerationDetector
    private var snapshots: [LoadSnapshot] = []
    private var sensorTimer: Timer?
    private var processTimer: Timer?
    private var isSamplingProcesses = false
    private var pendingAcceleration: FanAcceleration?
    private var manualAnalysisPending = false

    var averageRPM: Double? {
        guard !fanRPMs.isEmpty else { return nil }
        return fanRPMs.reduce(0, +) / Double(fanRPMs.count)
    }

    init() {
        let savedValue = UserDefaults.standard.object(forKey: "sensitivity") as? Int
        let rawValue = SensitivitySelection.resolvedRawValue(savedValue)
        let stored = Sensitivity(rawValue: rawValue) ?? .balanced
        sensitivity = stored
        detector = FanAccelerationDetector(configuration: stored.configuration)
        events = EventStore.load()
        startMonitoring()
    }

    deinit {
        sensorTimer?.invalidate()
        processTimer?.invalidate()
    }

    func analyzeNow() {
        guard !snapshots.isEmpty else {
            manualAnalysisPending = true
            sampleProcesses()
            return
        }
        let rpm = averageRPM ?? 0
        recordEvent(
            acceleration: FanAcceleration(baselineRPM: rpm, currentRPM: rpm),
            manual: true
        )
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        Task { @MainActor in
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                } else {
                    try await SMAppService.mainApp.unregister()
                }
                launchAtLogin = SMAppService.mainApp.status == .enabled
                statusMessage = enabled ? "已加入登录启动项" : "已从登录启动项移除"
            } catch {
                launchAtLogin = SMAppService.mainApp.status == .enabled
                statusMessage = "登录启动设置待重试：\(error.localizedDescription)"
            }
        }
    }

    private func startMonitoring() {
        pollSensors()
        sampleProcesses()
        sensorTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.pollSensors()
        }
        processTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            self?.sampleProcesses()
        }
    }

    private func pollSensors() {
        let now = Date()
        let readings = smc?.readFanRPMs() ?? []
        fanRPMs = readings
        sensorReady = !readings.isEmpty
        gpuPercent = GPUReader.utilization()
        thermalState = Self.thermalStateName(ProcessInfo.processInfo.thermalState)

        guard let rpm = averageRPM,
              let acceleration = detector.ingest(rpm: rpm, at: now) else { return }
        if snapshots.isEmpty {
            pendingAcceleration = acceleration
        } else {
            recordEvent(acceleration: acceleration, manual: false)
        }
    }

    private func sampleProcesses() {
        guard !isSamplingProcesses else { return }
        isSamplingProcesses = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let processes = ProcessSampler.sample()
            let gpu = GPUReader.utilization()
            DispatchQueue.main.async {
                guard let self else { return }
                self.isSamplingProcesses = false
                self.currentProcesses = Array(processes.prefix(8))
                if let gpu { self.gpuPercent = gpu }
                let now = Date()
                self.snapshots.append(LoadSnapshot(
                    timestamp: now,
                    gpuPercent: gpu ?? self.gpuPercent,
                    processes: processes
                ))
                self.snapshots.removeAll { now.timeIntervalSince($0.timestamp) > 30 }

                if let acceleration = self.pendingAcceleration {
                    self.pendingAcceleration = nil
                    self.recordEvent(acceleration: acceleration, manual: false)
                }
                if self.manualAnalysisPending {
                    self.manualAnalysisPending = false
                    let rpm = self.averageRPM ?? 0
                    self.recordEvent(
                        acceleration: FanAcceleration(baselineRPM: rpm, currentRPM: rpm),
                        manual: true
                    )
                }
            }
        }
    }

    private func recordEvent(acceleration: FanAcceleration, manual: Bool) {
        let now = Date()
        let causes = Array(CauseRanker.rank(snapshots: snapshots, now: now, window: 20).prefix(5))
        let event = FanEvent(
            date: now,
            baselineRPM: acceleration.baselineRPM,
            currentRPM: acceleration.currentRPM,
            gpuPercent: gpuPercent,
            thermalState: thermalState,
            causes: causes,
            manual: manual
        )
        events.insert(event, at: 0)
        events = Array(events.prefix(30))
        EventStore.save(events)
        ToastPresenter.shared.show(event)
    }

    private static func thermalStateName(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal: return "正常"
        case .fair: return "升温"
        case .serious: return "高温"
        case .critical: return "临界"
        @unknown default: return "未知"
        }
    }
}

private enum EventStore {
    static func load() -> [FanEvent] {
        guard let data = try? Data(contentsOf: fileURL),
              let events = try? JSONDecoder().decode([FanEvent].self, from: data) else { return [] }
        return events
    }

    static func save(_ events: [FanEvent]) {
        guard let data = try? JSONEncoder().encode(events) else { return }
        let directory = fileURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }

    private static var fileURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("FanSleuth", isDirectory: true).appendingPathComponent("events.json")
    }
}
