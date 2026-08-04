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
                    eventCard(
                        latest,
                        title: L10n.text(latest.manual ? "Latest analysis" : "Latest fan acceleration")
                    )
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
                    Text(L10n.format("GPU %@", metric(monitor.gpuPercent)))
                    Text(L10n.format("Thermal %@", L10n.thermalState(monitor.thermalState)))
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            if monitor.fanRPMs.count > 1 {
                Text(monitor.fanRPMs.enumerated().map {
                    L10n.format("Fan %d: %d RPM", $0.offset + 1, Int($0.element.rounded()))
                }.joined(separator: "   "))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var currentLoad: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(L10n.text("Busiest now"))
                    .font(.headline)
                Spacer()
                Text(L10n.text("100% = one CPU core"))
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if monitor.currentProcesses.isEmpty {
                Text(L10n.text("Building load baseline…"))
                    .foregroundStyle(.secondary)
            } else {
                ForEach(Array(monitor.currentProcesses.prefix(5).enumerated()), id: \.offset) { _, process in
                    HStack {
                        Image(systemName: process.gpuHint ? "display" : "cpu")
                            .frame(width: 18)
                            .foregroundStyle(process.gpuHint ? .purple : .secondary)
                        Text(L10n.processName(process.name))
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
                Label(L10n.text("Analyze current load"), systemImage: "scope")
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
                 ? L10n.format(
                    "Fan %d RPM · GPU %@ · Thermal %@",
                    Int(event.currentRPM.rounded()),
                    metric(event.gpuPercent),
                    L10n.thermalState(event.thermalState)
                 )
                 : L10n.format(
                    "Fan %d → %d RPM · GPU %@",
                    Int(event.baselineRPM.rounded()),
                    Int(event.currentRPM.rounded()),
                    metric(event.gpuPercent)
                 ))
                .font(.caption)
                .foregroundStyle(.secondary)

            if event.causes.isEmpty {
                Text(L10n.text(
                    "A single process is still unclear. Overall GPU load, thermal state, and event time were saved."
                ))
                    .font(.callout)
            } else {
                ForEach(Array(event.causes.prefix(3).enumerated()), id: \.offset) { index, cause in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(L10n.format(
                                index == 0 ? "Most likely: %@" : "Also: %@",
                                L10n.processName(cause.name)
                            ))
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
        DisclosureGroup(L10n.format("History (%d)", monitor.events.count)) {
            VStack(spacing: 10) {
                ForEach(Array(monitor.events.dropFirst().prefix(5))) { event in
                    eventCard(event, title: L10n.text(event.manual ? "Manual analysis" : "Fan acceleration"))
                }
            }
            .padding(.top, 8)
        }
        .font(.headline)
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(L10n.text("Trigger sensitivity"), selection: $monitor.sensitivity) {
                ForEach(Sensitivity.allCases) { value in
                    Text(value.title).tag(value)
                }
            }
            .pickerStyle(.segmented)

            Toggle(L10n.text("Launch at login"), isOn: Binding(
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
                Button(L10n.text("Quit")) { NSApplication.shared.terminate(nil) }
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
        guard let rpm = monitor.averageRPM else { return L10n.text("Waiting for fan data") }
        return "\(Int(rpm.rounded())) RPM"
    }

    private var sensorSubtitle: String {
        L10n.text(monitor.sensorReady ? "Watching for fan acceleration" : "Connecting to SMC sensors")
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
        L10n.format(
            cause.gpuRelated
                ? "CPU average %d%%, peak %d%%, with a GPU-related process detected"
                : "CPU average %d%%, peak %d%%",
            Int(cause.averageCPU.rounded()),
            Int(cause.peakCPU.rounded())
        )
    }

    private func confidenceText(_ confidence: CauseConfidence) -> String {
        switch confidence {
        case .high: return L10n.text("High confidence")
        case .medium: return L10n.text("Medium confidence")
        case .low: return L10n.text("Clue")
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
                Text(L10n.text(event.manual ? "Current load analysis" : "Fans are accelerating"))
                    .font(.headline)
                Text(event.manual
                     ? L10n.format("Fan %d RPM", Int(event.currentRPM.rounded()))
                     : "\(Int(event.baselineRPM.rounded())) → \(Int(event.currentRPM.rounded())) RPM")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                if let cause = event.primaryCause {
                    Text(L10n.format("Most likely: %@", L10n.processName(cause.name)))
                        .font(.title3.weight(.semibold))
                        .lineLimit(1)
                    Text(event.notificationBody)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                } else {
                    Text(L10n.text("A single process is still unclear"))
                        .font(.title3.weight(.semibold))
                    Text(L10n.text("Open FanSleuth from the menu bar to view the saved system evidence."))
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
