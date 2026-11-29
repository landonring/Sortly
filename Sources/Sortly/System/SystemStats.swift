import Foundation
import IOKit
import IOKit.ps

struct SystemSample {
    var cpuPercent: Double = 0
    var memoryBytes: UInt64 = 0
    var gpuPercent: Double?
    var batteryPercent: Int?
    var isCharging: Bool = false
    var powerSource: String = "Unknown"
}

/// Samples the app's own CPU and memory, the system's GPU load, and the power
/// source. Only runs while the System pane is on screen.
final class SystemSampler: ObservableObject {
    @Published private(set) var sample = SystemSample()

    private var timer: Timer?
    private var lastCPUSeconds: Double = 0
    private var lastSampleDate = Date()

    func start() {
        guard timer == nil else { return }
        lastCPUSeconds = cpuSeconds()
        lastSampleDate = Date()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Sampling

    private func refresh() {
        let now = Date()
        let elapsed = max(now.timeIntervalSince(lastSampleDate), 0.001)
        let total = cpuSeconds()

        var updated = sample
        updated.cpuPercent = max(total - lastCPUSeconds, 0) / elapsed * 100
        updated.memoryBytes = memoryFootprint()
        updated.gpuPercent = gpuUtilization()

        let power = powerState()
        updated.batteryPercent = power.percent
        updated.isCharging = power.charging
        updated.powerSource = power.source

        sample = updated
        lastCPUSeconds = total
        lastSampleDate = now
    }

    private func cpuSeconds() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        let user = Double(info.user_time.seconds) + Double(info.user_time.microseconds) / 1_000_000
        let system = Double(info.system_time.seconds) + Double(info.system_time.microseconds) / 1_000_000
        return user + system
    }

    private func memoryFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return 0 }
        return info.phys_footprint
    }

    /// macOS has no public per-process GPU figure, so this reads the accelerator's
    /// own utilisation — i.e. the whole machine's GPU, not just this app's share.
    private func gpuUtilization() -> Double? {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var best: Double?
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            guard let stats = IORegistryEntryCreateCFProperty(
                entry,
                "PerformanceStatistics" as CFString,
                kCFAllocatorDefault,
                0
            )?.takeRetainedValue() as? [String: Any] else { continue }

            if let value = stats["Device Utilization %"] as? NSNumber {
                best = max(best ?? 0, value.doubleValue)
            } else if let value = stats["GPU Activity(%)"] as? NSNumber {
                best = max(best ?? 0, value.doubleValue)
            }
        }
        return best
    }

    private func powerState() -> (percent: Int?, charging: Bool, source: String) {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return (nil, false, "Unknown")
        }

        for source in sources {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            let state = description[kIOPSPowerSourceStateKey] as? String ?? ""
            let charging = description[kIOPSIsChargingKey] as? Bool ?? false
            let current = description[kIOPSCurrentCapacityKey] as? Int
            let maxCapacity = description[kIOPSMaxCapacityKey] as? Int

            var percent: Int?
            if let current, let maxCapacity, maxCapacity > 0 {
                percent = Int((Double(current) / Double(maxCapacity) * 100).rounded())
            }

            let label = state == "AC Power" ? "Plugged in" : (state.isEmpty ? "Unknown" : state)
            return (percent, charging, label)
        }
        return (nil, false, "Plugged in")
    }
}
