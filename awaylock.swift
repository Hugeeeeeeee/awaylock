import Foundation
import CoreBluetooth
import CoreGraphics

// MARK: - Constants
let hrServiceUUID  = CBUUID(string: "180D")
let hrCharUUID     = CBUUID(string: "2A37")
let discTimeout     = 5.0   // disconnect & no-HR timeout
let proximityDelay  = 5.0   // low RSSI timeout
private let proxThreshold = -60

// MARK: - Screen helpers

private func isScreenLocked() -> Bool {
    guard let dict = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
    return (dict["CGSSessionScreenIsLocked"] as? Int) == 1
}

private func lockScreen() {
    DispatchQueue.global().async {
        if let handle = dlopen("/System/Library/PrivateFrameworks/SecurityAgent.framework/SecurityAgent", RTLD_LAZY) {
            if let sym = dlsym(handle, "SACLockScreenImmediate") {
                let fn = unsafeBitCast(sym, to: (@convention(c) () -> Int32).self)
                if fn() == 0 { return }
            }
        }
        let cgsession = URL(fileURLWithPath: "/System/Library/CoreServices/Menu Extras/User.menu/Contents/Resources/CGSession")
        if FileManager.default.isExecutableFile(atPath: cgsession.path) {
            let p = Process(); p.executableURL = cgsession; p.arguments = ["-suspend"]; try? p.run()
            return
        }
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        p.arguments = ["-e", "tell application \"System Events\" to keystroke \"q\" using {command down, control down}"]
        try? p.run()
    }
}

// MARK: - Heart helpers
private func heartEmoji(_ bpm: Int) -> String {
    switch bpm {
    case   0..<40:   return "💙"
    case  40..<100:  return "💚"
    case 100..<130:  return "💛"
    case 130..<160:  return "🧡"
    default:         return "❤️‍🔥"
    }
}

private func rssiBars(_ rssi: Int) -> String {
    switch rssi {
    case -40...0:    return "■■■■"
    case -55..<(-40): return "■■■□"
    case -70..<(-55): return "■■□□"
    case -85..<(-70): return "■□□□"
    default:         return "□□□□"
    }
}

private func rssiDistance(_ rssi: Int) -> String {
    switch rssi {
    case -40...0:    return "<1m"
    case -55..<(-40): return "~1m"
    case -70..<(-55): return "~3m"
    case -85..<(-70): return "~5m"
    default:         return ">10m"
    }
}

let chartWidth = 40

private func blockSparkline(_ values: [Int], height: Int = 5) -> String {
    guard !values.isEmpty else { return "" }
    guard let mn = values.min(), let mx = values.max(), mx > mn else {
        let line = String(repeating: "▄", count: values.count)
        return String(String(repeating: line + "\n", count: height).dropLast())
    }
    let r = Double(mx - mn)
    var lines = Array(repeating: "", count: height)
    for v in values {
        let p = Double(v - mn) / r
        let filled = Int(p * Double(height))
        for row in 0..<height {
            if row < filled {
                lines[height - 1 - row].append("█")
            } else {
                lines[height - 1 - row].append(" ")
            }
        }
    }
    return lines.joined(separator: "\n")
}

private func avg(_ arr: [Int]) -> Int {
    guard !arr.isEmpty else { return -100 }
    return arr.reduce(0, +) / arr.count
}

// MARK: - State Machine
enum AppState: CustomStringConvertible {
    case idle, scanning, connecting, monitoring, locked
    var description: String {
        switch self {
        case .idle:       return "空闲"
        case .scanning:   return "扫描中"
        case .connecting: return "连接中"
        case .monitoring: return "监控中"
        case .locked:     return "已锁屏"
        }
    }
}

// MARK: - App
final class App: NSObject {
    private let nameFilter: String?
    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var hrChar: CBCharacteristic?
    private var state: AppState = .idle {
        didSet { if oldValue != state { logState(); if case .monitoring = state { sessionStart = Date() } } }
    }
    private var hasHR = false
    private var hrCount = 0
    private var hrHistory: [Int] = []
    private var currentRSSI: Int = -100
    private var rssiSamples: [Int] = []
    private var sessionStart = Date()
    private var lastLogHr: Int = 0
    private var signalTimer: Timer?     // HR stopped while monitoring
    private var discTimer: Timer?       // BLE disconnect
    private var lockedTimer: Timer?     // periodic retry when locked
    private var rssiTimer: Timer?
    private var proxTimer: Timer?
    private var statusTimer: Timer?
    private var statusProvider: (() -> String)?
    private var hasStatusBar = false
    private let spinnerSymbols = ["◐", "◓", "◑", "◒"]
    private var spinnerIndex = 0

    init(nameFilter: String?) {
        self.nameFilter = nameFilter
        super.init()
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(screenUnlocked),
            name: NSNotification.Name("com.apple.screenIsUnlocked"), object: nil)
        central = CBCentralManager(delegate: self, queue: nil)
    }

    deinit {
        DistributedNotificationCenter.default().removeObserver(self)
        [signalTimer, discTimer, lockedTimer, rssiTimer, statusTimer, proxTimer].forEach { $0?.invalidate() }
        clearStatusBar()
    }

    // MARK: - Status Bar

    private func startStatusBar(_ provider: @escaping () -> String, interval: TimeInterval = 0.5) {
        stopStatusBar()
        statusProvider = provider
        hasStatusBar = true
        drawStatusBar()
        statusTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.drawStatusBar()
        }
        RunLoop.main.add(statusTimer!, forMode: .common)
    }

    private func drawStatusBar() {
        guard let line = statusProvider?() else { return }
        print("\r\(line)\u{1B}[K", terminator: ""); fflush(stdout)
    }

    private func stopStatusBar() {
        statusTimer?.invalidate(); statusTimer = nil
        statusProvider = nil
        clearStatusBar()
    }

    private func clearStatusBar() {
        guard hasStatusBar else { return }
        print("\r\u{1B}[K", terminator: ""); fflush(stdout)
        hasStatusBar = false
    }

    private func restoreStatusBar() {
        guard statusProvider != nil else { return }
        hasStatusBar = true; drawStatusBar()
    }

    // MARK: - Log

    private func log(_ msg: String) {
        clearStatusBar()
        let df = DateFormatter(); df.dateFormat = "HH:mm:ss"
        print("[\(df.string(from: Date()))] \(msg)")
        DispatchQueue.main.async { [weak self] in self?.restoreStatusBar() }
    }

    private func logState() {
        let map: [AppState: String] = [.idle: "⏹", .scanning: "📡", .connecting: "🔗", .monitoring: "❤️", .locked: "🔒"]
        log("\(map[state] ?? "") \(state)")
    }

    // MARK: - Status Lines

    private func scanningLine() -> String {
        let s = spinnerSymbols[spinnerIndex % spinnerSymbols.count]; spinnerIndex += 1
        let target = nameFilter ?? (hasHR ? "HR" : "BLE")
        let mode = nameFilter != nil ? "\(target)" : target
        return "\(s) 📡 扫描 \(mode)..."
    }

    private func monitoringLine() -> String {
        if hasHR, !hrHistory.isEmpty {
            let last = hrHistory.last!
            let mn = hrHistory.min()!, mx = hrHistory.max()!
            let bars = rssiBars(currentRSSI), dist = rssiDistance(currentRSSI)
            return "\(heartEmoji(last)) \(last) bpm  [\(mn)–\(mx)]  📶\(bars)\(dist) \(currentRSSI)"
        }
        let bars = rssiBars(currentRSSI), dist = rssiDistance(currentRSSI)
        return "📶 \(bars)\(dist) \(currentRSSI)"
    }

    private func lockedLine() -> String {
        let bars = rssiBars(currentRSSI), dist = rssiDistance(currentRSSI)
        let rssi = "\(bars)\(dist) \(currentRSSI)"
        if hasHR, !hrHistory.isEmpty {
            let last = hrHistory.last!
            return "🔒 已锁屏  \(heartEmoji(last)) \(last) bpm  📶\(rssi)"
        }
        return "🔒 已锁屏  📶\(rssi)"
    }

    // MARK: - Signal Timer

    private func startSignalTimer() {
        signalTimer?.invalidate()
        signalTimer = Timer.scheduledTimer(withTimeInterval: discTimeout, repeats: false) { [weak self] _ in
            guard let self = self, case .monitoring = self.state else { return }
            self.lock(because: "超过 \(Int(discTimeout)) 秒未收到心率")
        }
        RunLoop.main.add(signalTimer!, forMode: .common)
    }

    private func stopSignalTimer() { signalTimer?.invalidate(); signalTimer = nil }

    private func tryForceReconnect() {
        guard let p = peripheral, p.state == .connected || p.state == .connecting else { return }
        log("🔌 断开残留连接，准备重新扫描")
        central.cancelPeripheralConnection(p)
    }

    private func logLockSummary(reason: String) {
        let dur = Date().timeIntervalSince(sessionStart)
        let m = Int(dur / 60), s = Int(dur.truncatingRemainder(dividingBy: 60))
        let hr = hrHistory.last ?? 0
        if hr > 0 { lastLogHr = hr }
        let bars = rssiBars(currentRSSI), dist = rssiDistance(currentRSSI)
        log("📊 锁屏总结 ──────────────────────")
        log("   原因: \(reason)")
        log("   使用时长: \(m)分\(s)秒")
        log("   信号: \(bars)\(dist) (RSSI=\(currentRSSI))")
        log("   心率: \(lastLogHr) bpm  总读数: \(hrCount)")
        log("──────────────────────────────")
    }

    private func startLockedTimer() {
        lockedTimer?.invalidate()
        lockedTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            guard let self = self, case .locked = self.state else { return }
            if self.peripheral?.state == .connected || self.peripheral?.state == .connecting {
                self.central.cancelPeripheralConnection(self.peripheral!)
            } else if self.central.isScanning == false {
                self.state = .scanning
                self.central.scanForPeripherals(withServices: self.scanServices())
                self.startStatusBar { [weak self] in self?.scanningLine() ?? "" }
            }
        }
        RunLoop.main.add(lockedTimer!, forMode: .common)
    }

    private func lock(because reason: String) {
        guard !isScreenLocked() else { return }
        state = .locked
        stopProximityTimer()
        stopSignalTimer()
        logLockSummary(reason: reason)
        startStatusBar { [weak self] in self?.lockedLine() ?? "" }
        tryForceReconnect()
        lockScreen()
        startLockedTimer()
    }

    @objc private func onProximityLock() {
        proxTimer = nil
        guard case .monitoring = state else { return }
        lock(because: "距离过远 (\(rssiDistance(currentRSSI)))")
    }

    private func stopProximityTimer() { proxTimer?.invalidate(); proxTimer = nil }

    @objc private func screenUnlocked() {
        sessionStart = Date()
        log("🟢 屏幕已解锁")
    }

    // MARK: - RSSI Polling

    private func startRSSIPolling() {
        rssiTimer?.invalidate()
        peripheral?.readRSSI()
        rssiTimer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            self?.peripheral?.readRSSI()
        }
        RunLoop.main.add(rssiTimer!, forMode: .common)
    }

    private func stopRSSIPolling() { rssiTimer?.invalidate(); rssiTimer = nil }

    // MARK: - Scan Control

    private func scanServices() -> [CBUUID]? {
        nameFilter != nil ? nil : [hrServiceUUID]
    }

    private func startScan() {
        stopStatusBar()
        state = .scanning
        central.scanForPeripherals(withServices: scanServices())
        startStatusBar { [weak self] in self?.scanningLine() ?? "" }
    }

    private func stopScan() { central.stopScan(); stopStatusBar() }

}

// MARK: - CBCentralManagerDelegate
extension App: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        if central.state == .poweredOn {
            log("✅ 蓝牙已就绪")
            startScan()
        } else {
            log("📴 蓝牙: \(central.state)")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard state == .scanning || state == .locked else { return }
        if let filter = nameFilter {
            guard (peripheral.name ?? "").localizedCaseInsensitiveContains(filter) else { return }
        }
        log("📱 发现 \(peripheral.name ?? "?")，自动连接...")
        stopScan()
        state = .connecting
        self.peripheral = peripheral
        peripheral.delegate = self
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        discTimer?.invalidate(); discTimer = nil
        lockedTimer?.invalidate(); lockedTimer = nil
        stopStatusBar()
        log("🔗 已连接 \(peripheral.name ?? "?")")
        currentRSSI = -100
        hrCount = 0
        hrHistory = []
        rssiSamples.removeAll()
        hasHR = false
        peripheral.discoverServices([hrServiceUUID])
        startRSSIPolling()

        if case .locked = state {
            startStatusBar { [weak self] in self?.lockedLine() ?? "" }
        } else {
            state = .monitoring
        }
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        log("❌ 连接失败: \(error?.localizedDescription ?? "?")")
        startScan()
    }

    func centralManager(_ central: CBCentralManager, didDisconnect peripheral: CBPeripheral, error: Error?) {
        stopStatusBar()
        stopRSSIPolling()
        stopProximityTimer()
        log("🔌 已断开")
        hrChar = nil
        stopSignalTimer()
        stopScan()

        lockedTimer?.invalidate(); lockedTimer = nil
        discTimer?.invalidate()
        discTimer = Timer.scheduledTimer(withTimeInterval: discTimeout, repeats: false) { [weak self] _ in
            guard let self = self else { return }
            self.discTimer = nil
            guard !isScreenLocked() else { return }
            self.lock(because: "断开超过 \(Int(discTimeout)) 秒")
        }
        RunLoop.main.add(discTimer!, forMode: .common)

        state = .scanning
        central.scanForPeripherals(withServices: scanServices())
        startStatusBar { [weak self] in self?.scanningLine() ?? "" }
    }
}

// MARK: - CBPeripheralDelegate
extension App: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let services = peripheral.services else { return }
        if let svc = services.first(where: { $0.uuid == hrServiceUUID }) {
            hasHR = true
            log("💓 心率服务已发现")
            peripheral.discoverCharacteristics([hrCharUUID], for: svc)
        } else {
            log("💓 设备不支持心率服务，使用 RSSI 监控")
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let char = service.characteristics?.first(where: { $0.uuid == hrCharUUID }) else {
            log("❌ 未找到心率特征值，使用 RSSI 监控")
            return
        }
        hrChar = char
        log("💓 心率传感器已就绪")
        peripheral.setNotifyValue(true, for: char)
    }

    func peripheral(_ peripheral: CBPeripheral, didReadRSSI rssi: NSNumber, error: Error?) {
        currentRSSI = rssi.intValue
        rssiSamples.append(rssi.intValue)
        if rssiSamples.count > 5 { rssiSamples.removeFirst() }
        drawStatusBar()

        if case .monitoring = state {
            let smoothed = avg(rssiSamples)
            if smoothed < proxThreshold {
                if proxTimer == nil {
                    log("📶 距离过远 (\(rssiDistance(smoothed)))，\(Int(proximityDelay))秒后锁屏")
                    proxTimer = Timer.scheduledTimer(withTimeInterval: proximityDelay, repeats: false) { [weak self] _ in
                        self?.onProximityLock()
                    }
                    RunLoop.main.add(proxTimer!, forMode: .common)
                }
            } else {
                if let t = proxTimer {
                    t.invalidate(); proxTimer = nil
                }
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard hasHR, error == nil, let data = characteristic.value, data.count >= 2 else { return }

        let flags = data[0]
        let bpm: Int
        if flags & 0x01 == 0 { bpm = Int(data[1]) }
        else if data.count >= 3 { bpm = Int(data[1]) | (Int(data[2]) << 8) }
        else { bpm = 0 }

        hrCount += 1
        hrHistory.append(bpm)

        if case .locked = state {
            log("💚 心率已恢复 \(bpm) bpm  📶\(rssiBars(currentRSSI))\(rssiDistance(currentRSSI)) \(currentRSSI)")
            state = .monitoring
            startSignalTimer()
            startStatusBar { [weak self] in self?.monitoringLine() ?? "" }
            return
        }

        startSignalTimer()
        if hrCount == 1 {
            startStatusBar { [weak self] in self?.monitoringLine() ?? "" }
        }

        if hrCount == 1 || hrCount % 10 == 0 {
            if hrHistory.count > 1 {
                print(blockSparkline(Array(hrHistory.suffix(chartWidth)), height: 5))
            }
            let mn = hrHistory.min()!, mx = hrHistory.max()!
            log("\(heartEmoji(bpm)) \(bpm) bpm  [\(mn)–\(mx)]  📶\(rssiBars(currentRSSI)) \(currentRSSI)")
        } else {
            drawStatusBar()
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        if characteristic.isNotifying { log("✅ 心率上报已激活") }
    }
}

// MARK: - Entry Point
signal(SIGINT, SIG_IGN)
let sigSrc = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
sigSrc.setEventHandler { print("\n\u{1B}[K👋 已退出"); exit(0) }
sigSrc.resume()

let filter = CommandLine.arguments.dropFirst().first { !$0.hasPrefix("-") }

print("╔═══════════════════════════════════════════════╗")
print("║              🔒 AwayLock / 离座锁屏            ║")
if let f = filter { print("║     🎯 \(f)                                   ║") }
print("║     ⏱ No HR: 5s | Disc: 5s | Dist: 5s      ║")
print("║     📡 Lock when RSSI < -60                   ║")
print("║     💚 HR mode  | 🔵 Any BLE (w/ filter)      ║")
print("║     ⌨️  Ctrl+C to exit                         ║")
print("╚═══════════════════════════════════════════════╝")
print("  Usage: ./awaylock [device-name]")
print("  Examples: ./awaylock HUAWEI   # filter + HR")
print("            ./awaylock          # auto: HR devices only")

let app = App(nameFilter: filter)
RunLoop.main.run()
