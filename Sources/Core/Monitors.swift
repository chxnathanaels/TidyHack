import Foundation
import IOKit
import IOKit.ps
import Darwin

// MARK: - System info

struct SystemInfo {
    let modelID: String
    let cpuBrand: String
    let coreCount: Int
    let memory: Double
    let osVersion: String
    let isAppleSilicon: Bool
    let machineName: String

    static func load() -> SystemInfo {
        let model = Sysctl.string("hw.model") ?? "Mac"
        let brand = Sysctl.string("machdep.cpu.brand_string") ?? (Sysctl.string("hw.machine") ?? "")
        let v = ProcessInfo.processInfo.operatingSystemVersion
        #if arch(arm64)
        let arm = true
        #else
        let arm = false
        #endif
        return SystemInfo(modelID: model,
                          cpuBrand: brand.trimmingCharacters(in: .whitespaces),
                          coreCount: ProcessInfo.processInfo.activeProcessorCount,
                          memory: Double(ProcessInfo.processInfo.physicalMemory),
                          osVersion: "\(v.majorVersion).\(v.minorVersion).\(v.patchVersion)",
                          isAppleSilicon: arm,
                          machineName: Host.current().localizedName ?? "This Mac")
    }
}

// MARK: - CPU

struct CPUSample {
    var total: Double = 0          // 0...1
    var user: Double = 0
    var system: Double = 0
    var perCore: [Double] = []
}

final class CPUMonitor {
    private var previous: [(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32)] = []

    func sample() -> CPUSample {
        var count: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &count, &info, &infoCount) == KERN_SUCCESS,
              let info = info else { return CPUSample() }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride))
        }
        var current: [(UInt32, UInt32, UInt32, UInt32)] = []
        for i in 0..<Int(count) {
            let base = Int(CPU_STATE_MAX) * i
            current.append((UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]),
                            UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]),
                            UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]),
                            UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])))
        }
        defer { previous = current.map { (user: $0.0, system: $0.1, idle: $0.2, nice: $0.3) } }
        guard previous.count == current.count else { return CPUSample(perCore: Array(repeating: 0, count: current.count)) }

        var s = CPUSample()
        var tu = 0.0, ts = 0.0, tt = 0.0
        for (i, c) in current.enumerated() {
            let p = previous[i]
            let u = Double(c.0 &- p.user) + Double(c.3 &- p.nice)
            let sy = Double(c.1 &- p.system)
            let id = Double(c.2 &- p.idle)
            let tot = u + sy + id
            s.perCore.append(tot > 0 ? (u + sy) / tot : 0)
            tu += u; ts += sy; tt += tot
        }
        if tt > 0 { s.user = tu / tt; s.system = ts / tt; s.total = (tu + ts) / tt }
        return s
    }
}

// MARK: - Memory

struct MemorySample {
    var total: Double = 0
    var used: Double = 0
    var app: Double = 0
    var wired: Double = 0
    var compressed: Double = 0
    var cached: Double = 0
    var free: Double = 0
    var swapUsed: Double = 0
    var pressureLevel: Int = 1     // 1 normal, 2 warning, 4 critical
    var usage: Double { total > 0 ? used / total : 0 }
}

enum MemoryMonitor {
    static func sample() -> MemorySample {
        var s = MemorySample()
        s.total = Double(ProcessInfo.processInfo.physicalMemory)
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            let page = Double(vm_kernel_page_size)
            let appPages = Double(stats.internal_page_count) - Double(stats.purgeable_count)
            s.app = max(0, appPages) * page
            s.wired = Double(stats.wire_count) * page
            s.compressed = Double(stats.compressor_page_count) * page
            s.cached = (Double(stats.external_page_count) + Double(stats.purgeable_count)) * page
            s.used = s.app + s.wired + s.compressed
            s.free = max(0, s.total - s.used)
        }
        var swap = xsw_usage()
        var size = MemoryLayout<xsw_usage>.size
        if sysctlbyname("vm.swapusage", &swap, &size, nil, 0) == 0 { s.swapUsed = Double(swap.xsu_used) }
        s.pressureLevel = Sysctl.int("kern.memorystatus_vm_pressure_level") ?? 1
        return s
    }
}

// MARK: - Network

struct NetworkSample {
    var down: Double = 0     // bytes/s
    var up: Double = 0
    var totalDown: Double = 0
    var totalUp: Double = 0
    var interface: String = "–"
    var ip: String = "–"
}

final class NetworkMonitor {
    private var last: (Date, UInt64, UInt64)?

    func sample() -> NetworkSample {
        var s = NetworkSample()
        var ib: UInt64 = 0, ob: UInt64 = 0
        if tidy_net_totals(&ib, &ob) == 1 {
            let now = Date()
            if let l = last {
                let dt = now.timeIntervalSince(l.0)
                if dt > 0 {
                    s.down = ib >= l.1 ? Double(ib - l.1) / dt : 0
                    s.up = ob >= l.2 ? Double(ob - l.2) / dt : 0
                }
            }
            last = (now, ib, ob)
            s.totalDown = Double(ib); s.totalUp = Double(ob)
        }
        (s.interface, s.ip) = Self.primaryAddress()
        return s
    }

    static func primaryAddress() -> (String, String) {
        var addrs: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&addrs) == 0, let first = addrs else { return ("–", "–") }
        defer { freeifaddrs(addrs) }
        var best: (String, String)?
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let a = p {
            let flags = Int32(a.pointee.ifa_flags)
            if let sa = a.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET),
               flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 {
                let name = String(cString: a.pointee.ifa_name)
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(sa, socklen_t(sa.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
                let ip = String(cString: host)
                if best == nil || name.hasPrefix("en") { best = (name, ip) }
                if name == "en0" { break }
            }
            p = a.pointee.ifa_next
        }
        return best ?? ("–", "–")
    }
}

// MARK: - GPU

struct GPUSample {
    var name: String = "GPU"
    var utilization: Double? = nil   // 0...1
}

enum GPUMonitor {
    static func sample() -> [GPUSample] {
        var out: [GPUSample] = []
        for (obj, props) in IOReg.allProperties(ofClass: "IOAccelerator") {
            defer { IOObjectRelease(obj) }
            var g = GPUSample()
            if let stats = props["PerformanceStatistics"] as? [String: Any] {
                if let u = (stats["Device Utilization %"] as? NSNumber) ?? (stats["GPU Activity(%)"] as? NSNumber) {
                    g.utilization = (u.doubleValue / 100).clamped01
                }
            }
            if let m = props["model"] as? String {
                g.name = m
            } else {
                var parent: io_registry_entry_t = 0
                if IORegistryEntryGetParentEntry(obj, kIOServicePlane, &parent) == KERN_SUCCESS {
                    if let ref = IORegistryEntryCreateCFProperty(parent, "model" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() {
                        if let d = ref as? Data { g.name = String(decoding: d.filter { $0 != 0 }, as: UTF8.self) }
                        else if let s = ref as? String { g.name = s }
                    }
                    IOObjectRelease(parent)
                }
            }
            out.append(g)
        }
        return out
    }
}

// MARK: - Battery

struct BatterySample {
    var present = false
    var level: Double = 0            // 0...1
    var charging = false
    var pluggedIn = false
    var minutesLeft: Int = 0
    var cycles: Int = 0
    var health: Double? = nil        // max / design
    var designCapacity: Int = 0      // mAh
    var maxCapacity: Int = 0         // mAh
    var temperature: Double? = nil
    var voltage: Double? = nil       // V
    var amperage: Double? = nil      // A (negative = discharging)
    var watts: Double? { guard let v = voltage, let a = amperage else { return nil }; return v * a }
    var manufacturer: String = ""
    var deviceName: String = ""
}

enum BatteryMonitor {
    static func sample() -> BatterySample {
        var b = BatterySample()
        if let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
           let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] {
            for ps in list {
                guard let d = IOPSGetPowerSourceDescription(blob, ps)?.takeUnretainedValue() as? [String: Any] else { continue }
                if (d[kIOPSTypeKey] as? String) == kIOPSInternalBatteryType {
                    b.present = true
                    let cur = (d[kIOPSCurrentCapacityKey] as? Double) ?? 0
                    let mx = (d[kIOPSMaxCapacityKey] as? Double) ?? 100
                    b.level = mx > 0 ? (cur / mx).clamped01 : 0
                    b.charging = (d[kIOPSIsChargingKey] as? Bool) ?? false
                    b.pluggedIn = (d[kIOPSPowerSourceStateKey] as? String) == kIOPSACPowerValue
                    let t = (d[kIOPSTimeToEmptyKey] as? Int) ?? -1
                    b.minutesLeft = b.pluggedIn ? ((d[kIOPSTimeToFullChargeKey] as? Int) ?? 0) : t
                }
            }
        }
        if let p = IOReg.properties(ofClass: "AppleSmartBattery") {
            b.present = true
            func n(_ k: String) -> NSNumber? { p[k] as? NSNumber }
            b.cycles = n("CycleCount")?.intValue ?? 0
            b.designCapacity = n("DesignCapacity")?.intValue ?? 0
            let rawMax = n("AppleRawMaxCapacity")?.intValue ?? 0
            let nominal = n("NominalChargeCapacity")?.intValue ?? 0
            let maxCap = n("MaxCapacity")?.intValue ?? 0
            b.maxCapacity = rawMax > 0 ? rawMax : (nominal > 0 ? nominal : (maxCap > 100 ? maxCap : 0))
            if b.designCapacity > 0 && b.maxCapacity > 0 { b.health = Double(b.maxCapacity) / Double(b.designCapacity) }
            if let t = n("Temperature")?.doubleValue, t > 0 { b.temperature = t > 1000 ? t / 100 : t }
            if let v = n("Voltage")?.doubleValue, v > 0 { b.voltage = v / 1000 }
            if let a = (n("InstantAmperage") ?? n("Amperage"))?.int64Value { b.amperage = Double(a) / 1000 }
            b.manufacturer = (p["Manufacturer"] as? String) ?? ""
            b.deviceName = (p["DeviceName"] as? String) ?? ""
            if let ext = p["ExternalConnected"] as? Bool { b.pluggedIn = ext }
        }
        return b
    }
}

// MARK: - Disks

struct VolumeSample: Identifiable {
    var id: String { path }
    var name: String
    var path: String
    var total: Double
    var free: Double
    var used: Double { max(0, total - free) }
    var usage: Double { total > 0 ? used / total : 0 }
}

struct DriveHealth: Identifiable {
    var id: String { model }
    var model: String
    var life: Double            // 0...1
    var temperature: Int
    var written: Double
    var read: Double
    var powerOnHours: Int
    var powerCycles: Int
    var unsafeShutdowns: Int
    var mediaErrors: Int
    var warning: Int
}

enum DiskMonitor {
    static func volumes() -> [VolumeSample] {
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeTotalCapacityKey,
                                      .volumeAvailableCapacityForImportantUsageKey, .volumeAvailableCapacityKey,
                                      .volumeIsInternalKey]
        guard let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) else { return [] }
        var out: [VolumeSample] = []
        for u in urls {
            guard let v = try? u.resourceValues(forKeys: Set(keys)) else { continue }
            let total = Double(v.volumeTotalCapacity ?? 0)
            guard total > 1e9 else { continue }
            let free = Double(v.volumeAvailableCapacityForImportantUsage ?? Int64(v.volumeAvailableCapacity ?? 0))
            out.append(VolumeSample(name: v.volumeName ?? u.lastPathComponent, path: u.path, total: total, free: free))
        }
        return out.sorted { $0.path == "/" ? true : ($1.path == "/" ? false : $0.name < $1.name) }
    }

    static func health() -> [DriveHealth] {
        var buf = [TidySMART](repeating: TidySMART(), count: 4)
        let n = Int(tidy_nvme_smart(&buf, 4))
        return (0..<n).map { i in
            var s = buf[i]
            let model = withUnsafeBytes(of: &s.model) { raw -> String in
                String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
            }
            return DriveHealth(model: model.isEmpty ? "NVMe SSD" : model,
                               life: Double(max(0, 100 - Int(s.percentUsed))) / 100,
                               temperature: Int(s.temperature),
                               written: s.bytesWritten, read: s.bytesRead,
                               powerOnHours: Int(s.powerOnHours), powerCycles: Int(s.powerCycles),
                               unsafeShutdowns: Int(s.unsafeShutdowns), mediaErrors: Int(s.mediaErrors),
                               warning: Int(s.criticalWarning))
        }
    }
}

// MARK: - Sensors (SMC on Intel / VirtualSMC, HID on Apple Silicon)

struct Sensor: Identifiable, Hashable {
    enum Group: String, CaseIterable { case cpu = "CPU", gpu = "GPU", battery = "Battery", storage = "Storage", system = "System" }
    var id: String { key }
    var key: String
    var name: String
    var group: Group
    var value: Double
}

struct Fan: Identifiable {
    var id: Int
    var rpm: Double
    var min: Double
    var max: Double
}

final class SensorMonitor {
    private var tempKeys: [String] = []
    private var discovered = false
    private let names: [String: String] = [
        "TC0P": "CPU proximity", "TC0D": "CPU die", "TC0E": "CPU die", "TC0F": "CPU die", "TC0H": "CPU heatsink",
        "TCAD": "CPU package", "TCXC": "CPU PECI", "TCSA": "System agent", "TCGC": "Intel graphics",
        "TG0P": "GPU proximity", "TG0D": "GPU die", "TB0T": "Battery", "TB1T": "Battery 1", "TB2T": "Battery 2",
        "TA0P": "Ambient", "Ts0P": "Palm rest", "TH0P": "SSD", "TH0x": "SSD", "Tm0P": "Mainboard",
        "TN0P": "PCH", "TN0D": "PCH die", "TW0P": "Wi-Fi", "TPCD": "PCH die",
    ]

    /// Enumerates SMC temperature keys once (slow on Apple Silicon, so off the main thread).
    func discover() {
        guard !discovered else { return }
        discovered = true
        #if arch(x86_64)
        guard tidy_smc_open() == 1 else { return }
        let n = Int(tidy_smc_key_count())
        var keys: [String] = []
        var buf = [CChar](repeating: 0, count: 5)
        for i in 0..<n {
            guard tidy_smc_key_at(Int32(i), &buf) == 1 else { continue }
            let k = String(cString: buf)
            guard k.hasPrefix("T"), k.count == 4 else { continue }
            var v = 0.0
            var t = [CChar](repeating: 0, count: 5)
            if tidy_smc_read(k, &v, &t) == 1, v > 5, v < 125 { keys.append(k) }
        }
        tempKeys = keys
        #endif
    }

    private func group(for key: String, name: String) -> Sensor.Group {
        let n = name.lowercased()
        if key.hasPrefix("TC") || n.contains("cpu") || n.contains("tdie") || n.contains("pmu") || n.contains("soc") { return .cpu }
        if key.hasPrefix("TG") || n.contains("gpu") { return .gpu }
        if key.hasPrefix("TB") || n.contains("batt") || n.contains("gas gauge") { return .battery }
        if key.hasPrefix("TH") || n.contains("nand") || n.contains("ssd") { return .storage }
        return .system
    }

    func sample() -> [Sensor] {
        var out: [Sensor] = []
        #if arch(x86_64)
        for k in tempKeys {
            var v = 0.0
            var t = [CChar](repeating: 0, count: 5)
            guard tidy_smc_read(k, &v, &t) == 1, v > 5, v < 125 else { continue }
            let name = names[k] ?? Self.describe(k)
            out.append(Sensor(key: k, name: name, group: group(for: k, name: name), value: v))
        }
        #else
        if let dict = tidy_hid_temperatures() as? [String: NSNumber] {
            for (name, v) in dict {
                out.append(Sensor(key: name, name: name, group: group(for: "", name: name), value: v.doubleValue))
            }
        }
        #endif
        return out.sorted { $0.group.rawValue == $1.group.rawValue ? $0.name < $1.name : $0.group.rawValue < $1.group.rawValue }
    }

    private static func describe(_ k: String) -> String {
        if k.hasPrefix("TC"), let c = k.dropFirst(2).first, c.isNumber { return "CPU core \(c)" }
        if k.hasPrefix("TC") { return "CPU \(k.suffix(2))" }
        return k
    }

    func fans() -> [Fan] {
        guard tidy_smc_open() == 1 else { return [] }
        var v = 0.0
        var t = [CChar](repeating: 0, count: 5)
        guard tidy_smc_read("FNum", &v, &t) == 1, v > 0 else { return [] }
        return (0..<Int(v)).compactMap { i in
            var rpm = 0.0, mn = 0.0, mx = 0.0
            guard tidy_smc_read("F\(i)Ac", &rpm, &t) == 1 else { return nil }
            _ = tidy_smc_read("F\(i)Mn", &mn, &t)
            _ = tidy_smc_read("F\(i)Mx", &mx, &t)
            return Fan(id: i, rpm: rpm, min: mn, max: mx > 0 ? mx : 6000)
        }
    }
}

// MARK: - Processes (top CPU)

struct ProcessUsage: Identifiable {
    var id: Int32 { pid }
    var pid: Int32
    var name: String
    var cpu: Double      // percent of one core
}

final class ProcessMonitor {
    private var last: [Int32: UInt64] = [:]
    private var lastDate = Date()
    private let timebase: Double = {
        var tb = mach_timebase_info_data_t()
        mach_timebase_info(&tb)
        return Double(tb.numer) / Double(tb.denom)
    }()

    func top(_ n: Int = 5) -> [ProcessUsage] {
        let maxPids = Int(proc_listallpids(nil, 0))
        guard maxPids > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: maxPids + 32)
        let got = Int(proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size)))
        let now = Date()
        let dt = now.timeIntervalSince(lastDate)
        var current: [Int32: UInt64] = [:]
        var out: [ProcessUsage] = []
        for pid in pids.prefix(max(0, got)) where pid > 0 {
            var info = proc_taskinfo()
            let size = Int32(MemoryLayout<proc_taskinfo>.size)
            guard proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &info, size) == size else { continue }
            let t = info.pti_total_user + info.pti_total_system
            current[pid] = t
            if let prev = last[pid], dt > 0, t >= prev {
                let ns = Double(t - prev) * timebase
                let pct = ns / (dt * 1e9) * 100
                if pct > 0.5 {
                    var name = [CChar](repeating: 0, count: 256)
                    proc_name(pid, &name, UInt32(name.count))
                    out.append(ProcessUsage(pid: pid, name: String(cString: name), cpu: pct))
                }
            }
        }
        last = current
        lastDate = now
        return Array(out.sorted { $0.cpu > $1.cpu }.prefix(n))
    }
}
