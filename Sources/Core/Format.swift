import Foundation
import IOKit

enum Fmt {
    static func bytes(_ v: Double, decimals: Int = 1) -> String {
        let units = ["B", "KB", "MB", "GB", "TB", "PB"]
        var x = max(0, v)
        var i = 0
        while x >= 1000 && i < units.count - 1 { x /= 1000; i += 1 }
        return i == 0 ? "\(Int(x)) B" : String(format: "%.\(decimals)f %@", x, units[i])
    }

    static func rate(_ bytesPerSec: Double) -> String { bytes(bytesPerSec) + "/s" }

    static func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }

    static func temp(_ v: Double?) -> String {
        guard let v = v else { return "–" }
        return "\(Int(v.rounded()))°"
    }

    static func mhz(_ v: Double) -> String {
        v >= 1000 ? String(format: "%.2f GHz", v / 1000) : "\(Int(v)) MHz"
    }

    static func duration(minutes: Int) -> String {
        if minutes <= 0 { return "–" }
        return minutes >= 60 ? "\(minutes / 60)h \(minutes % 60)m" : "\(minutes)m"
    }
}

extension Double {
    var clamped01: Double { Swift.min(1, Swift.max(0, self)) }
}

/// sysctl helpers
enum Sysctl {
    static func int(_ name: String) -> Int? {
        var v: Int64 = 0
        var size = MemoryLayout<Int64>.size
        if sysctlbyname(name, &v, &size, nil, 0) == 0 {
            if size == 4 { return Int(Int32(truncatingIfNeeded: v)) }
            return Int(v)
        }
        return nil
    }

    static func string(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }
}

/// IORegistry helpers
enum IOReg {
    static func properties(ofClass cls: String) -> [String: Any]? {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(cls))
        guard svc != 0 else { return nil }
        defer { IOObjectRelease(svc) }
        var props: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(svc, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = props?.takeRetainedValue() as? [String: Any] else { return nil }
        return dict
    }

    static func allProperties(ofClass cls: String) -> [(io_object_t, [String: Any])] {
        var it: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(cls), &it) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(it) }
        var out: [(io_object_t, [String: Any])] = []
        while case let obj = IOIteratorNext(it), obj != 0 {
            var props: Unmanaged<CFMutableDictionary>?
            if IORegistryEntryCreateCFProperties(obj, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
               let dict = props?.takeRetainedValue() as? [String: Any] {
                out.append((obj, dict))
            } else {
                IOObjectRelease(obj)
            }
        }
        return out
    }

    static func exists(_ cls: String) -> Bool {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching(cls))
        if svc != 0 { IOObjectRelease(svc); return true }
        return false
    }
}
