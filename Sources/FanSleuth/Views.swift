// SPDX-FileCopyrightText: 2026 Unintended <https://github.com/Unintendedz>
// SPDX-License-Identifier: GPL-3.0-or-later

import AppKit
import FanSleuthCore
import SwiftUI

struct MenuContentView: View {
    @ObservedObject var monitor: FanMonitor

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                currentLoad
                if let latest = monitor.events.first {
                    Divider()
                    eventCard(latest, title: latest.manual ? "刚刚的分析" : "最近一次加速")
                }
                if monitor.events.count > 1 {
                    history
                }
                Divider()
                controls
            }
            .padding(16)
        }
        .frame(width: 410, height: 620)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: "fan.fill")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(fanColor)
                VStack(alignment: .leading, spacing: 2) {
                    Text(rpmText)
                        .font(.system(size: 24, weight: .bold, design: .rounded))
                    Text(sensorSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("GPU \(metric(monitor.gpuPercent))")
                    Text("热状态 \(monitor.thermalState)")
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if monitor.fanRPMs.count > 1 {
                Text(monitor.fanRPMs.enumerated().map { "风扇 \($0.offset + 1)：\(Int($0.element.rounded())) RPM" }.joined(separator: "   "))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var currentLoad: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("当前最忙")
                    .font(.headline)
                Spacer()
                Text("100% = 1 个 CPU 核心")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if monitor.currentProcesses.isEmpty {
                Text("正在建立负载基线…")
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(monitor.currentProcesses.prefix(5).enumerated()), id: \.offset) { _, process in
                    HStack {
                        Image(systemName: process.gpuHint ? "display" : "cpu")
                            .frame(width: 18)
                            .foregroundStyle(process.gpuHint ? .purple : .secondary)
                        Text(process.name)
                            .lineLimit(1)
                        Spacer()
                        Text("\(Int(process.cpuPercent.rounded()))%")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .font(.callout)
                }
            }

            Button {
                monitor.analyzeNow()
            } label: {
                Label("立即分析当前负载", systemImage: "scope")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private func eventCard(_ event: FanEvent, title: String) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text(event.date, style: .time)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(event.manual
                 ? "风扇 \(Int(event.currentRPM.rounded())) RPM · GPU \(metric(event.gpuPercent)) · 热状态 \(event.thermalState)"
                 : "风扇 \(Int(event.baselineRPM.rounded())) → \(Int(event.currentRPM.rounded())) RPM · GPU \(metric(event.gpuPercent))")
                .font(.caption)
                .foregroundStyle(.secondary)

            if event.causes.isEmpty {
                Text("单一进程仍待锁定；本次整体 GPU、系统热状态与时间已保存。")
                    .font(.callout)
            } else {
                ForEach(Array(event.causes.prefix(3).enumerated()), id: \.offset) { index, cause in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(index == 0 ? "最可能：\(cause.name)" : "其次：\(cause.name)")
                                .fontWeight(index == 0 ? .semibold : .regular)
                                .lineLimit(1)
                            Spacer()
                            Text(confidenceText(cause.confidence))
                                .font(.caption2)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(confidenceColor(cause.confidence).opacity(0.15), in: Capsule())
                                .foregroundStyle(confidenceColor(cause.confidence))
                        }
                        Text(causeEvidence(cause))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
    }

    private var history: some View {
        DisclosureGroup("历史记录（\(monitor.events.count)）") {
            VStack(spacing: 10) {
                ForEach(Array(monitor.events.dropFirst().prefix(5))) { event in
                    eventCard(event, title: event.manual ? "手动分析" : "风扇加速")
                }
            }
            .padding(.top, 8)
        }
        .font(.headline)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("触发灵敏度", selection: $monitor.sensitivity) {
                ForEach(Sensitivity.allCases) { value in
                    Text(value.title).tag(value)
                }
            }
            .pickerStyle(.segmented)

            Toggle("登录时自动启动", isOn: Binding(
                get: { monitor.launchAtLogin },
                set: { monitor.setLaunchAtLogin($0) }
            ))

            if let message = monitor.statusMessage {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text(monitor.sensitivity.thresholdDescription)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                Spacer()
                Button("退出") { NSApplication.shared.terminate(nil) }
            }

            HStack(spacing: 4) {
                Link("© 2026 Unintended", destination: URL(string: "https://github.com/Unintendedz")!)
                Text("· GPL-3.0-or-later")
            }
            .font(.caption2)
            .foregroundStyle(.tertiary)
        }
    }

    private var rpmText: String {
        guard let rpm = monitor.averageRPM else { return "等待风扇数据" }
        return "\(Int(rpm.rounded())) RPM"
    }

    private var sensorSubtitle: String {
        monitor.sensorReady ? "风扇加速监测中" : "正在连接 SMC 传感器"
    }

    private var fanColor: Color {
        guard let rpm = monitor.averageRPM else { return .secondary }
        if rpm >= 3_500 { return .red }
        if rpm >= 2_500 { return .orange }
        return .cyan
    }

    private func metric(_ value: Double?) -> String {
        value.map { "\(Int($0.rounded()))%" } ?? "—"
    }

    private func causeEvidence(_ cause: RankedCause) -> String {
        let base = "CPU 平均 \(Int(cause.averageCPU.rounded()))%，峰值 \(Int(cause.peakCPU.rounded()))%"
        return cause.gpuRelated ? base + "，并检测到 GPU 相关进程" : base
    }

    private func confidenceText(_ confidence: CauseConfidence) -> String {
        switch confidence {
        case .high: return "高置信"
        case .medium: return "中置信"
        case .low: return "线索"
        }
    }

    private func confidenceColor(_ confidence: CauseConfidence) -> Color {
        switch confidence {
        case .high: return .red
        case .medium: return .orange
        case .low: return .secondary
        }
    }
}

struct EventToastView: View {
    let event: FanEvent

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: "fan.fill")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.orange)
                .frame(width: 44, height: 44)
                .background(.orange.opacity(0.15), in: RoundedRectangle(cornerRadius: 11))
            VStack(alignment: .leading, spacing: 6) {
                Text(event.manual ? "当前负载分析" : "风扇正在加速")
                    .font(.headline)
                Text(event.manual
                     ? "风扇 \(Int(event.currentRPM.rounded())) RPM"
                     : "\(Int(event.baselineRPM.rounded())) → \(Int(event.currentRPM.rounded())) RPM")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if let cause = event.primaryCause {
                    Text("最可能：\(cause.name)")
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                    Text(event.notificationBody)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else {
                    Text("单一进程仍待锁定")
                        .font(.title3.weight(.semibold))
                    Text("打开菜单栏风扇查看已保存的系统证据。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 390, height: 150)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(.white.opacity(0.18)))
    }
}

final class ToastPresenter {
    static let shared = ToastPresenter()
    private var panel: NSPanel?
    private var dismissal: DispatchWorkItem?

    func show(_ event: FanEvent) {
        dismissal?.cancel()
        panel?.orderOut(nil)

        let size = NSSize(width: 390, height: 150)
        let panel = NSPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: EventToastView(event: event))

        if let frame = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: frame.maxX - size.width - 22, y: frame.maxY - size.height - 22))
        }
        panel.orderFrontRegardless()
        self.panel = panel

        let work = DispatchWorkItem { [weak self, weak panel] in
            panel?.orderOut(nil)
            if self?.panel === panel { self?.panel = nil }
        }
        dismissal = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 12, execute: work)
    }
}
