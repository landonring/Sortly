import SwiftUI

struct SystemView: View {
    @ObservedObject var sampler: SystemSampler

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "What it's using")
                    HStack(spacing: 10) {
                        StatTile(
                            label: "CPU",
                            value: String(format: "%.1f%%", sampler.sample.cpuPercent),
                            caption: "This app, right now"
                        )
                        StatTile(
                            label: "Memory",
                            value: memoryText,
                            caption: "Resident footprint"
                        )
                        StatTile(
                            label: "GPU",
                            value: sampler.sample.gpuPercent.map { String(format: "%.0f%%", $0) } ?? "—",
                            caption: "Whole system"
                        )
                    }
                }

                VStack(alignment: .leading, spacing: 8) {
                    FieldLabel(text: "Power")
                    HStack(spacing: 10) {
                        Image(systemName: powerSymbol)
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(sampler.sample.isCharging ? Color.green : Color.secondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(powerTitle)
                                .font(.system(size: 12.5, weight: .semibold))
                            Text(powerSubtitle)
                                .font(.system(size: 10.5))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.9))
                }

                Text("Sampled every couple of seconds while this pane is open, and not at all when it's closed. macOS doesn't publish per-app GPU numbers, so the GPU figure is the whole machine's load.")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 22)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .onAppear { sampler.start() }
        .onDisappear { sampler.stop() }
    }

    private var memoryText: String {
        ByteCountFormatter.string(fromByteCount: Int64(sampler.sample.memoryBytes), countStyle: .memory)
    }

    private var powerSymbol: String {
        guard sampler.sample.batteryPercent != nil else { return "powerplug" }
        return sampler.sample.isCharging ? "battery.100.bolt" : "battery.75"
    }

    private var powerTitle: String {
        if let battery = sampler.sample.batteryPercent {
            return sampler.sample.isCharging ? "Battery \(battery)% · charging" : "Battery \(battery)%"
        }
        return "Plugged in"
    }

    private var powerSubtitle: String {
        if sampler.sample.batteryPercent == nil {
            return "No battery on this Mac — desktop power only."
        }
        return sampler.sample.powerSource
    }
}

private struct StatTile: View {
    var label: String
    var value: String
    var caption: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            FieldLabel(text: label)
            Text(value)
                .font(.system(size: 20, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(caption)
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.04)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 0.9))
    }
}
