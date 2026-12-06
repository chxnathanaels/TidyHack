import Foundation
import SwiftUI
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Central live state. Samples every 2 s on a background queue and publishes on the main thread.
final class Hub: ObservableObject {
    static let shared = Hub()

    let info = SystemInfo.load()

    @Published var cpu = CPUSample()
    @Published var memory = MemorySample()
    @Published var network = NetworkSample()
    @Published var gpus: [GPUSample] = []
    @Published var battery = BatterySample()
    @Published var volumes: [VolumeSample] = []
    @Published var drives: [DriveHealth] = []
    @Published var sensors: [Sensor] = []
    @Published var fans: [Fan] = []
    @Published var processes: [ProcessUsage] = []

    @Published var cpuHistory: [Double] = []
    @Published var memHistory: [Double] = []
    @Published var downHistory: [Double] = []
    @Published var upHistory: [Double] = []
    @Published var tempHistory: [Double] = []

    #if TIDYHACK
    @Published var cores: [CoreStat] = []
    @Published var package = PackageStat()
    @Published var powerChecks: [PowerCheck] = []
    @Published var sleep = SleepReport()
    @Published var hackReady = false
    @Published var thinkpad = ThinkPadInfo()
    private lazy var hybrid = HybridMonitor()
    #endif

    private let queue = DispatchQueue(label: "tidy.sampler", qos: .utility)
    private let cpuMon = CPUMonitor()
    private let netMon = NetworkMonitor()
    private let sensorMon = SensorMonitor()
    private let procMon = ProcessMonitor()
    private var timer: Timer?
    private var tick = 0
    private var lastWidgetWrite = Date.distantPast

    private init() {
        queue.async { [weak self] in self?.sensorMon.discover() }
        start()
    }

    func start() {
        guard timer == nil else { return }
        sampleNow()
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.sampleNow() }
    }

    var hottestCPU: Double? { sensors.filter { $0.group == .cpu }.map(\.value).max() ?? sensors.map(\.value).max() }
    var mainGPU: GPUSample? { gpus.first { $0.utilization != nil } ?? gpus.first }
    var rootVolume: VolumeSample? { volumes.first { $0.path == "/" } ?? volumes.first }

    private func push(_ v: Double, into a: inout [Double], max n: Int = 60) {
        a.append(v)
        if a.count > n { a.removeFirst(a.count - n) }
    }

    private func sampleNow() {
        tick += 1
        let t = tick
        queue.async { [weak self] in
            guard let self = self else { return }
            let c = self.cpuMon.sample()
            let m = MemoryMonitor.sample()
            let n = self.netMon.sample()
            let g = GPUMonitor.sample()
            let s = self.sensorMon.sample()
            let f = self.sensorMon.fans()
            let p = self.procMon.top(6)
            let b = (t % 5 == 1) ? BatteryMonitor.sample() : nil
            let v = (t % 15 == 1) ? DiskMonitor.volumes() : nil
            let h = (t % 60 == 1) ? DiskMonitor.health() : nil
            #if TIDYHACK
            let (cores, pkg) = self.hybrid.sample(perCoreBusy: c.perCore)
            var sleepReport: SleepReport?
            var checks: [PowerCheck]?
            var ready: Bool?
            if t % 15 == 1 {
                self.hybrid.refreshLayout()
                let sr = PowerSetup.sleepReport()
                sleepReport = sr
                checks = PowerSetup.checks(hybrid: self.hybrid, sleep: sr)
                ready = PowerSetup.ready(hybrid: self.hybrid)
            }
            let tp = (t == 1) ? ThinkPadInfo.load() : nil
            #endif
            DispatchQueue.main.async {
                self.cpu = c
                self.memory = m
                self.network = n
                self.gpus = g
                self.sensors = s
                self.fans = f
                self.processes = p
                if let b = b { self.battery = b }
                if let v = v { self.volumes = v }
                if let h = h { self.drives = h }
                self.push(c.total, into: &self.cpuHistory)
                self.push(m.usage, into: &self.memHistory)
                self.push(n.down, into: &self.downHistory)
                self.push(n.up, into: &self.upHistory)
                if let hot = self.hottestCPU { self.push(hot, into: &self.tempHistory) }
                #if TIDYHACK
                self.cores = cores
                self.package = pkg
                if let sr = sleepReport { self.sleep = sr }
                if let ch = checks { self.powerChecks = ch }
                if let r = ready { self.hackReady = r }
                if let tp = tp { self.thinkpad = tp }
                #endif
                self.writeWidgetSnapshotIfNeeded()
            }
        }
    }

    private func writeWidgetSnapshotIfNeeded() {
        guard Date().timeIntervalSince(lastWidgetWrite) > 60 else { return }
        lastWidgetWrite = Date()
        let root = rootVolume
        let snap = TidySnapshot(date: Date(), cpu: cpu.total, memory: memory.usage, temperature: hottestCPU,
                                battery: battery.present ? battery.level : nil, charging: battery.charging,
                                diskFree: root?.free ?? 0, diskTotal: root?.total ?? 0)
        SnapshotStore.write(snap)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}
