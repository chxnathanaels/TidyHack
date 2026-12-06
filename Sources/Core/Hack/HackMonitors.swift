#if TIDYHACK
import Foundation
import IOKit

// MARK: - Hybrid cores (Alder / Raptor Lake P + E cores)

struct CoreStat: Identifiable {
    enum Kind: String { case p = "P", e = "E" }
    var id: Int
    var kind: Kind
    var busy: Double          // 0...1, from host_processor_info
    var deepIdle: Double?     // C6+C7 residency 0...1
    var mhz: Double?          // effective frequency while busy
}

struct PackageStat {
    var cstates: [(String, Double)] = []   // ("PC2", 0.12) ...
    var watts: Double?
}

/// Reads IntelHybridCores (debug.hc_stat) for the P/E layout and the pmtelemetry_cpu IOReport group
/// (per-core C-state residency, APERF/MPERF, package C-states, package energy). No kext of its own.
final class HybridMonitor {
    private(set) var hcState: Int?
    private(set) var pMask: UInt64 = 0
    private(set) var eMask: UInt64 = 0
    private var ior: OpaquePointer?
    private var last: (Date, [String: Int64])?
    private let tscHz: Double = Double(Sysctl.int("machdep.tsc.frequency") ?? 0)
    private(set) var telemetryAvailable = false

    init() {
        refreshLayout()
        ior = tidy_ior_open("pmtelemetry_cpu")   // opaque C struct -> OpaquePointer
        telemetryAvailable = ior != nil
    }

    deinit { if let r = ior { tidy_ior_close(r) } }

    var hybridActive: Bool { hcState == 1 && pMask != 0 && eMask != 0 }

    func refreshLayout() {
        guard let s = Sysctl.string("debug.hc_stat") else { hcState = nil; return }
        let parts = s.split(separator: " ")
        for (i, p) in parts.enumerated() {
            if p == "state", i + 1 < parts.count { hcState = Int(parts[i + 1]) }
            if p == "P", i + 1 < parts.count { pMask = UInt64(parts[i + 1].replacingOccurrences(of: "0x", with: ""), radix: 16) ?? 0 }
            if p == "E", i + 1 < parts.count { eMask = UInt64(parts[i + 1].replacingOccurrences(of: "0x", with: ""), radix: 16) ?? 0 }
        }
    }

    func sample(perCoreBusy: [Double]) -> ([CoreStat], PackageStat) {
        var values: [String: Int64] = [:]
        if let r = ior, let d = tidy_ior_sample(r) as? [String: NSNumber] {
            for (k, v) in d { values[k] = v.int64Value }
        }
        let now = Date()
        defer { last = (now, values) }
        let dt = last.map { now.timeIntervalSince($0.0) } ?? 0
        func delta(_ key: String, mask: Int64 = -1) -> Double? {
            guard let prev = last?.1[key], let cur = values[key] else { return nil }
            var d = cur &- prev
            if mask != -1 { d = d & mask }
            return d >= 0 ? Double(d) : nil
        }
        let ticks = dt * tscHz

        var cores: [CoreStat] = []
        for i in 0..<perCoreBusy.count {
            let bit = UInt64(1) << UInt64(i)
            let kind: CoreStat.Kind = (pMask & bit) != 0 ? .p : ((eMask & bit) != 0 ? .e : (i < perCoreBusy.count / 3 ? .p : .e))
            var deep: Double?
            if ticks > 0 {
                let c6 = delta("msr/MSR_IA32_CORE_C6_RESIDENCY \(i)") ?? 0
                let c7 = delta("msr/MSR_IA32_CORE_C7_RESIDENCY \(i)") ?? 0
                if values["msr/MSR_IA32_CORE_C7_RESIDENCY \(i)"] != nil { deep = ((c6 + c7) / ticks).clamped01 }
            }
            var mhz: Double?
            if let a = delta("msr/MSR_IA32_ACNT \(i)"), let m = delta("msr/MSR_IA32_MCNT \(i)"), m > 0, tscHz > 0 {
                mhz = a / m * tscHz / 1e6
            }
            cores.append(CoreStat(id: i, kind: kind, busy: perCoreBusy[i], deepIdle: deep, mhz: mhz))
        }

        var pkg = PackageStat()
        if ticks > 0 {
            for n in ["2", "3", "6", "7", "8", "9", "10"] {
                if let d = delta("msr/MSR_IA32_PKG_C\(n)_RESIDENCY") { pkg.cstates.append(("PC\(n)", (d / ticks).clamped01)) }
            }
        }
        if dt > 0, let e = delta("msr/MSR_IA32_PKG_ENERGY_STATUS", mask: 0xFFFF_FFFF), let unitRaw = values["msr/MSR_IA32_PKG_POWER_SKU_UNIT"] {
            let esu = Double((unitRaw >> 8) & 0x1F)
            let w = e * pow(0.5, esu) / dt
            if w > 0 && w < 200 { pkg.watts = w }
        }
        return (cores, pkg)
    }
}

// MARK: - Power setup checklist

struct PowerCheck: Identifiable {
    var id: String { title }
    var title: String
    var icon: String
    var ok: Bool?            // nil = unknown
    var detail: String
}

struct SleepReport {
    var loaded = false
    var lastSleepType: Int?
    var pc10: Double?
    var pc2: Double?
    var residencyUs: Double?
    var blockers: [String] = []
}

enum PowerSetup {
    static func sleepReport() -> SleepReport {
        var r = SleepReport()
        guard let p = IOReg.properties(ofClass: "S0ixStandby") else { return r }
        r.loaded = true
        r.lastSleepType = (p["Last sleep type"] as? NSNumber)?.intValue
        if let c = p["Last halt C-state percent"] as? [String: NSNumber] {
            r.pc10 = c["PC10"].map { $0.doubleValue / 100 }
            r.pc2 = c["PC2"].map { $0.doubleValue / 100 }
        }
        r.residencyUs = (p["Last residency us"] as? NSNumber)?.doubleValue
        r.blockers = (p["Last SLP_S0 blockers at halt"] as? [String]) ?? []
        return r
    }

    static func checks(hybrid: HybridMonitor, sleep: SleepReport) -> [PowerCheck] {
        var out: [PowerCheck] = []
        let xcpm = Sysctl.int("machdep.xcpm.mode")
        out.append(PowerCheck(title: "XCPM", icon: "bolt.fill", ok: xcpm.map { $0 == 1 },
                              detail: xcpm == 1 ? "Native CPU power management" : "XCPM is off"))
        let model = Sysctl.int("machdep.cpu.model") ?? 0
        let iceLake = model == 0x7E || model == 0x7D
        let cometLike = [0xA5, 0xA6, 0x9E, 0x8E].contains(model)
        out.append(PowerCheck(title: "CPU profile", icon: "cpu.fill", ok: iceLake ? true : (cometLike ? false : nil),
                              detail: iceLake ? "Ice Lake spoof: deep C-states unlocked"
                                : (cometLike ? "Comet/Coffee Lake spoof caps cores at C6" : "Model 0x\(String(model, radix: 16))")))
        out.append(PowerCheck(title: "Hybrid cores", icon: "square.grid.3x3.fill", ok: hybrid.hcState.map { $0 == 1 },
                              detail: hybrid.hybridActive ? "IntelHybridCores active" : "IntelHybridCores not running"))
        out.append(PowerCheck(title: "Telemetry", icon: "waveform.path.ecg", ok: hybrid.telemetryAvailable,
                              detail: hybrid.telemetryAvailable ? "pmtelemetry available" : "No pmtelemetry access"))
        out.append(PowerCheck(title: "S0ix sleep", icon: "moon.zzz.fill", ok: sleep.loaded,
                              detail: sleep.loaded ? "S0ixStandby loaded" : "S0ixStandby not loaded"))
        if sleep.loaded {
            let deep = (sleep.pc10 ?? 0) >= 0.8
            out.append(PowerCheck(title: "PC10 in sleep", icon: "leaf.fill", ok: sleep.pc10 == nil ? nil : deep,
                                  detail: sleep.pc10.map { "Last sleep \(Fmt.percent($0)) PC10" } ?? "Sleep once to measure"))
            let real = (sleep.residencyUs ?? 0) > 0
            out.append(PowerCheck(title: "Real S0ix", icon: "sparkles", ok: sleep.residencyUs == nil ? nil : real,
                                  detail: real ? "SLP_S0 reached" : "SLP_S0 not reached yet"))
        }
        return out
    }

    /// The P/E page only shows live data when the power stack is in place.
    static func ready(hybrid: HybridMonitor) -> Bool {
        let model = Sysctl.int("machdep.cpu.model") ?? 0
        return hybrid.hybridActive && hybrid.telemetryAvailable && Sysctl.int("machdep.xcpm.mode") == 1 && (model == 0x7E || model == 0x7D)
    }
}

// MARK: - ThinkPad (read-only, Vantage-style)

struct ThinkPadInfo {
    var vendor: String = "Lenovo"
    var product: String = "ThinkPad"
    var board: String = ""

    static func load() -> ThinkPadInfo {
        var i = ThinkPadInfo()
        let opts = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/options")
        guard opts != 0 else { return i }
        defer { IOObjectRelease(opts) }
        func nv(_ name: String) -> String? {
            let key = "4D1FDA02-38C7-4A6A-9CC6-4BCCA8B30102:\(name)" as CFString
            guard let ref = IORegistryEntryCreateCFProperty(opts, key, kCFAllocatorDefault, 0)?.takeRetainedValue() else { return nil }
            if let d = ref as? Data { return String(decoding: d.filter { $0 != 0 }, as: UTF8.self) }
            return ref as? String
        }
        if let v = nv("oem-vendor"), !v.isEmpty { i.vendor = v }
        if let p = nv("oem-product"), !p.isEmpty { i.product = p }
        if let b = nv("oem-board") { i.board = b }
        return i
    }
}
#endif
