import CoreBluetooth
import Foundation
import HealthKit
import Observation
import Hybrid12Engine

/// Live heart rate: any Bluetooth heart-rate broadcast (WHOOP, Garmin, Polar, chest straps) or
/// Apple Watch through Apple Health. Turned on in Plan > WHOOP and heart rate. Remembers the device.
@Observable
final class HeartRateMonitor: NSObject {
    enum State: Equatable {
        case off, bluetoothOff, notAllowed, searching, connecting(String), connected(String)
    }

    static let enabledKey = "hr.enabled"
    static let deviceKey = "hr.device"
    static let maxKey = "hr.max"

    private(set) var state: State = .off
    /// Latest beats per minute (nil when no fresh reading).
    private(set) var bpm: Int?
    private(set) var lastReading: Date?
    /// Recent readings, kept 4 hours, for time in zone at Finish.
    private(set) var samples: [HeartRate.Sample] = []

    var isEnabled: Bool { UserDefaults.standard.bool(forKey: Self.enabledKey) }

    /// Bluetooth broadcast (WHOOP, Garmin, Polar, chest straps...) or Apple Watch through Apple Health.
    var source: HeartSource {
        get {
            access(keyPath: \.source)
            return UserDefaults.standard.string(forKey: "hr.source").flatMap(HeartSource.init(rawValue:)) ?? .bluetooth
        }
        set {
            guard newValue != source else { return }
            let wasOn = isEnabled
            if wasOn { stop() }
            withMutation(keyPath: \.source) { UserDefaults.standard.set(newValue.rawValue, forKey: "hr.source") }
            if wasOn { start() }
        }
    }

    struct Found: Identifiable, Equatable {
        let id: UUID
        let name: String
    }
    /// Heart-rate devices seen while choosing.
    private(set) var found: [Found] = []
    private(set) var choosing = false
    @ObservationIgnored private var seen: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private let health = HKHealthStore()
    @ObservationIgnored private var watchQuery: HKAnchoredObjectQuery?
    var isConnected: Bool { if case .connected = state { return true } else { return false } }

    /// Max heart rate for zones: set by hand in Plan > WHOOP, else the age estimate.
    var maxHR: Int {
        get {
            access(keyPath: \.maxHR)
            let set = UserDefaults.standard.integer(forKey: Self.maxKey)
            return set > 0 ? set : HeartRate.defaultMax
        }
        set {
            withMutation(keyPath: \.maxHR) { UserDefaults.standard.set(newValue, forKey: Self.maxKey) }
        }
    }

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripheral: CBPeripheral?
    @ObservationIgnored private var scanTimer: Timer?

    private static let hrService = CBUUID(string: "180D")
    private static let hrMeasurement = CBUUID(string: "2A37")

    override init() {
        super.init()
        if isEnabled { start() }
    }

    /// A reading older than 5 seconds is stale (strap off or out of range).
    func freshBPM(at date: Date = Date()) -> Int? {
        guard let bpm, let t = lastReading, date.timeIntervalSince(t) < source.freshSeconds else { return nil }
        return bpm
    }

    func setEnabled(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: Self.enabledKey)
        on ? start() : stop()
    }

    /// Forget the saved device and look again (for a new WHOOP or strap).
    func findAgain() {
        UserDefaults.standard.removeObject(forKey: Self.deviceKey)
        if let p = peripheral { central?.cancelPeripheralConnection(p) }
        peripheral = nil
        connectOrScan()
    }

    func summary(from start: Date, to end: Date) -> HeartRate.Summary? {
        HeartRate.summary(samples, from: start, to: end, max: maxHR)
    }

    // MARK: Connection

    /// Lists every heart-rate device nearby for 12 seconds so you can pick one.
    func chooseDevice() {
        guard source == .bluetooth else { return }
        if !isEnabled { UserDefaults.standard.set(true, forKey: Self.enabledKey) }
        found = []
        seen = [:]
        choosing = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: true])
        }
        if let central {
            for p in central.retrieveConnectedPeripherals(withServices: [Self.hrService]) { note(p, name: p.name) }
            if central.state == .poweredOn { central.scanForPeripherals(withServices: [Self.hrService]) }
        }
        scanTimer?.invalidate()
        scanTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
            guard let self, self.choosing else { return }
            self.choosing = false
            self.central?.stopScan()
        }
    }

    func use(_ f: Found) {
        choosing = false
        guard let p = seen[f.id] else { return }
        if let old = peripheral, old.identifier != p.identifier { central?.cancelPeripheralConnection(old) }
        connect(p)
    }

    private func note(_ p: CBPeripheral, name: String?) {
        guard seen[p.identifier] == nil else { return }
        seen[p.identifier] = p
        found.append(Found(id: p.identifier, name: name ?? p.name ?? "Heart-rate device"))
    }

    private func start() {
        if source == .appleWatch { startWatch(); return }
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main,
                                       options: [CBCentralManagerOptionShowPowerAlertKey: true])
        } else {
            connectOrScan()
        }
    }

    private func stop() {
        if let q = watchQuery { health.stop(q); watchQuery = nil }
        choosing = false
        scanTimer?.invalidate()
        central?.stopScan()
        if let p = peripheral { central?.cancelPeripheralConnection(p) }
        peripheral = nil
        bpm = nil
        state = .off
    }

    private func connectOrScan() {
        guard isEnabled, source == .bluetooth, !choosing, let central, central.state == .poweredOn else { return }
        // The saved device, or one already connected to this phone (WHOOP's own app keeps it connected).
        if let id = UserDefaults.standard.string(forKey: Self.deviceKey).flatMap(UUID.init(uuidString:)),
           let known = central.retrievePeripherals(withIdentifiers: [id]).first {
            connect(known)
            return
        }
        let connected = central.retrieveConnectedPeripherals(withServices: [Self.hrService])
        if let p = connected.first(where: { ($0.name ?? "").localizedCaseInsensitiveContains("whoop") }) ?? connected.first {
            connect(p)
            return
        }
        state = .searching
        central.scanForPeripherals(withServices: [Self.hrService])
        // Prefer a WHOOP; if none shows up in 8 seconds, take any heart-rate device found.
        scanTimer?.invalidate()
        scanTimer = Timer.scheduledTimer(withTimeInterval: 8, repeats: false) { [weak self] _ in
            guard let self, case .searching = self.state, let any = self.firstSeen else { return }
            self.connect(any)
        }
    }

    @ObservationIgnored private var firstSeen: CBPeripheral?

    private func connect(_ p: CBPeripheral) {
        scanTimer?.invalidate()
        central?.stopScan()
        peripheral = p
        p.delegate = self
        state = .connecting(p.name ?? "Heart rate")
        central?.connect(p)
    }

    // MARK: Apple Watch through Apple Health

    private func startWatch() {
        guard HKHealthStore.isHealthDataAvailable(), let type = HKQuantityType.quantityType(forIdentifier: .heartRate) else {
            state = .notAllowed
            return
        }
        state = .searching
        Task { @MainActor in
            do { try await health.requestAuthorization(toShare: [], read: [type]) } catch { state = .notAllowed; return }
            guard isEnabled, source == .appleWatch, watchQuery == nil else { return }
            let predicate = HKQuery.predicateForSamples(withStart: Date().addingTimeInterval(-120), end: nil)
            let handle: @Sendable (HKAnchoredObjectQuery, [HKSample]?, [HKDeletedObject]?, HKQueryAnchor?, Error?) -> Void = { [weak self] _, samples, _, _, _ in
                let unit = HKUnit.count().unitDivided(by: .minute())
                let values = (samples as? [HKQuantitySample] ?? [])
                    .filter { $0.endDate > Date().addingTimeInterval(-120) }
                    .sorted { $0.endDate < $1.endDate }
                    .map { Int($0.quantity.doubleValue(for: unit).rounded()) }
                guard !values.isEmpty else { return }
                DispatchQueue.main.async {
                    guard let self else { return }
                    self.state = .connected("Apple Watch")
                    for v in values where (25...240).contains(v) { self.record(v) }
                }
            }
            let q = HKAnchoredObjectQuery(type: type, predicate: predicate, anchor: nil, limit: HKObjectQueryNoLimit, resultsHandler: handle)
            q.updateHandler = handle
            watchQuery = q
            health.execute(q)
            if case .searching = state { state = .connecting("Apple Watch") }
        }
    }

    private func record(_ value: Int) {
        let now = Date()
        bpm = value
        lastReading = now
        samples.append(HeartRate.Sample(date: now, bpm: value))
        let cutoff = now.addingTimeInterval(-4 * 3600)
        if let first = samples.first, first.date < cutoff { samples.removeAll { $0.date < cutoff } }
    }
}

extension HeartRateMonitor: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            if choosing { central.scanForPeripherals(withServices: [Self.hrService]) } else { connectOrScan() }
        case .unauthorized: state = .notAllowed
        case .poweredOff: state = .bluetoothOff
        default: break
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? ""
        if choosing {
            note(peripheral, name: name.isEmpty ? nil : name)
        } else if name.localizedCaseInsensitiveContains("whoop") {
            connect(peripheral)
        } else if firstSeen == nil {
            firstSeen = peripheral
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Self.deviceKey)
        state = .connected(peripheral.name ?? "Heart rate")
        peripheral.discoverServices([Self.hrService])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        retry()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        bpm = nil
        retry()
    }

    private func retry() {
        guard isEnabled, let p = peripheral else { return }
        state = .connecting(p.name ?? "Heart rate")
        // A pending connect waits until the device is back in range.
        central?.connect(p)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        for s in peripheral.services ?? [] where s.uuid == Self.hrService {
            peripheral.discoverCharacteristics([Self.hrMeasurement], for: s)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for c in service.characteristics ?? [] where c.uuid == Self.hrMeasurement {
            peripheral.setNotifyValue(true, for: c)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard let data = characteristic.value, let value = HeartRate.bpm(fromMeasurement: [UInt8](data)) else { return }
        record(value)
    }
}
