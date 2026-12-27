import CoreBluetooth
import Foundation
import Observation

/// Bluetooth Low Energy links in both roles. Knows nothing about profiles or messages.
@Observable
final class BluetoothRadio: NSObject, LinkLayer {
    /// Whether Bluetooth can be used, and why not.
    enum Status {
        case notAsked, starting, on, off, denied, unsupported
    }

    private(set) var status: Status
    private(set) var linkCount = 0
    @ObservationIgnored var onEvent: ((LinkEvent) -> Void)?
    @ObservationIgnored var onStatusChange: (() -> Void)?

    private static let service = CBUUID(string: "B632F23D-2D86-4262-917A-95569942C673")
    private static let characteristic = CBUUID(string: "99022C2A-A347-4D62-BA22-F383C315EFC5")
    private static let maxOutgoing = 6
    private static let maxIncoming = 8
    private static let maxQueuedSegments = 256

    private final class Link {
        enum Endpoint {
            case outgoing(CBPeripheral, CBCharacteristic)
            case incoming(CBCentral)
        }

        let id = LinkID()
        let endpoint: Endpoint
        var queue: [Data] = []
        var joiner = LinkSegmenter()

        init(_ endpoint: Endpoint) { self.endpoint = endpoint }

        var limit: Int {
            switch endpoint {
            case .outgoing(let peripheral, _): peripheral.maximumWriteValueLength(for: .withoutResponse)
            case .incoming(let central): central.maximumUpdateValueLength
            }
        }
    }

    private struct Backoff {
        var failures = 0
        var until = Date.distantPast
        /// Already linked the other way round, so connecting again would only cost energy.
        var isDuplicate = false
    }

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripheral: CBPeripheralManager?
    @ObservationIgnored private var outbox: CBMutableCharacteristic?
    @ObservationIgnored private var isRunning = false
    /// True until a window appears.
    ///
    /// - Important: Workaround. Keep the initial value. iOS can relaunch Orbit in the background for a Bluetooth event
    ///   without ever showing a window, and foreground scan timers would then stop as soon as the app is suspended.
    @ObservationIgnored private var isInBackground = true
    /// Connections iOS kept from before a relaunch.
    ///
    /// - Important: Workaround. These must be closed. Their encryption sessions ended with the old process, while the
    ///   neighbor still considers the link usable. Closing it makes both phones connect and authenticate again.
    @ObservationIgnored private var restored: [CBPeripheral] = []
    @ObservationIgnored private var links: [LinkID: Link] = [:]
    /// Connecting and connected neighbors.
    ///
    /// - Important: Core Bluetooth doesn't retain a peripheral. Without this reference, connection attempts end silently.
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var backoffs: [UUID: Backoff] = [:]
    @ObservationIgnored private var scanTask: Task<Void, Never>?
    @ObservationIgnored private var boostUntil = Date.distantPast
    @ObservationIgnored private var isolatedSince = Date.now

    override init() {
        status = switch CBManager.authorization {
        case .notDetermined: .notAsked
        case .allowedAlways: .starting
        default: .denied
        }
        super.init()
    }

    /// Creates the managers, which shows the system prompt the first time.
    ///
    /// - Important: The restore identifiers let iOS relaunch Orbit after ending it in the background. Core Bluetooth raises an
    ///   exception if an identifier is set and the delegate lacks the matching `willRestoreState` method, so remove neither alone.
    func activate() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main, options: [
            CBCentralManagerOptionShowPowerAlertKey: false, CBCentralManagerOptionRestoreIdentifierKey: "orbit-central",
        ])
        peripheral = CBPeripheralManager(delegate: self, queue: .main, options: [
            CBPeripheralManagerOptionShowPowerAlertKey: false, CBPeripheralManagerOptionRestoreIdentifierKey: "orbit-peripheral",
        ])
    }

    /// Starts scanning, advertising and accepting links.
    func start() {
        guard !isRunning else { return }
        isRunning = true
        isolatedSince = .now
        activate()
        publish()
        scheduleScan()
    }

    /// Ends every link and all radio activity. Backoffs are forgotten.
    func stop() {
        isRunning = false
        scanTask?.cancel()
        scanTask = nil
        if central?.state == .poweredOn {
            central?.stopScan()
            for neighbor in peripherals.values { central?.cancelPeripheralConnection(neighbor) }
        }
        if peripheral?.state == .poweredOn {
            peripheral?.stopAdvertising()
            // !!!: Workaround. A peripheral has no call to disconnect a central. Removing the service makes centrals give up
            // the link themselves. Without this, a phone that stopped sharing would stay connected.
            peripheral?.removeAllServices()
        }
        outbox = nil
        peripherals = [:]
        backoffs = [:]
        dropAllLinks()
    }

    /// Queues a packet and sends as much as Core Bluetooth accepts now. The rest follows when it reports free space.
    func send(_ packet: Data, on id: LinkID) {
        guard let link = links[id] else { return }
        let segments = LinkSegmenter.split(packet, limit: link.limit)
        // Never queue part of a packet. The mesh handles the loss.
        guard link.queue.count + segments.count <= Self.maxQueuedSegments else { return }
        link.queue += segments
        flush(link)
    }

    /// Closes a second link to a neighbor that is already connected the other way round.
    func close(_ id: LinkID) {
        // A peripheral cannot disconnect a central, so only outgoing links close here.
        guard case .outgoing(let neighbor, _) = links[id]?.endpoint else { return }
        // !!!: Workaround. Keep the long wait. The neighbor continues to advertise, so a normal backoff would open and close
        // the same duplicate link every minute. `remove(_:)` ends the wait early when the remaining link is lost.
        backoffs[neighbor.identifier] = Backoff(until: .now + 900, isDuplicate: true)
        central?.cancelPeripheralConnection(neighbor)
    }

    /// Scans continuously for a short time while someone is looking for people.
    func boostDiscovery() {
        boostUntil = .now + 20
        if isRunning, !isInBackground { scheduleScan() }
    }

    /// Switches between Orbit's own scan schedule and the one iOS applies in the background.
    func setInBackground(_ value: Bool) {
        guard isInBackground != value else { return }
        isInBackground = value
        if isRunning { scheduleScan() }
    }

    // MARK: Links

    private func add(_ endpoint: Link.Endpoint, isOutgoing: Bool) {
        let link = Link(endpoint)
        links[link.id] = link
        linkCount = links.count
        onEvent?(.up(link.id, isOutgoing: isOutgoing))
    }

    private func remove(_ link: Link?) {
        guard let link, links.removeValue(forKey: link.id) != nil else { return }
        linkCount = links.count
        if links.isEmpty { isolatedSince = .now }
        if case .incoming = link.endpoint {
            // !!!: Workaround. Core Bluetooth doesn't tell whether a central and a peripheral are the same phone, so it is unknown
            // which closed duplicate belongs to this link. Allow connecting to all of them again.
            backoffs = backoffs.filter { !$0.value.isDuplicate }
            if isInBackground { rescan(after: 1) }
            updateAdvertising()
        }
        onEvent?(.down(link.id))
    }

    private func dropAllLinks() {
        for link in Array(links.values) { remove(link) }
    }

    private func link(to neighbor: CBPeripheral) -> Link? {
        links.values.first {
            if case .outgoing(let other, _) = $0.endpoint { other.identifier == neighbor.identifier } else { false }
        }
    }

    private func link(from sender: CBCentral) -> Link? {
        links.values.first {
            if case .incoming(let other) = $0.endpoint { other.identifier == sender.identifier } else { false }
        }
    }

    private func flush(_ link: Link) {
        while let segment = link.queue.first {
            switch link.endpoint {
            case .outgoing(let neighbor, let characteristic):
                guard neighbor.canSendWriteWithoutResponse else { return }
                neighbor.writeValue(segment, for: characteristic, type: .withoutResponse)
            case .incoming(let receiver):
                guard let outbox, peripheral?.updateValue(segment, for: outbox, onSubscribedCentrals: [receiver]) == true else { return }
            }
            link.queue.removeFirst()
        }
    }

    private func receive(_ segment: Data, on link: Link) {
        if let packet = link.joiner.join(segment) { onEvent?(.packet(packet, link.id)) }
    }

    // MARK: Scanning and advertising

    /// Requested scan and pause times in seconds. A nil pause means continuous.
    private var duty: (scan: Double, pause: Double?) {
        if isInBackground { return (60, nil) }
        if boostUntil > .now { return (max(1, boostUntil.timeIntervalSinceNow), nil) }
        let process = ProcessInfo.processInfo
        let isCrowded = links.count >= 6
        if process.isLowPowerModeEnabled || process.thermalState == .serious || process.thermalState == .critical {
            return isCrowded ? (2, 20) : (3, 15)
        }
        if isCrowded { return (3, 15) }
        // A brief increase after becoming isolated, then the regular schedule.
        if links.isEmpty, isolatedSince.timeIntervalSinceNow > -60 { return (5, 5) }
        return (5, 10)
    }

    private func scheduleScan() {
        scanTask?.cancel()
        guard isRunning, central?.state == .poweredOn else { return }
        if isInBackground {
            // iOS schedules background scans itself.
            scan()
            return
        }
        scanTask = Task { [weak self] in
            while !Task.isCancelled, let self {
                let duty = duty
                scan()
                guard (try? await Task.sleep(for: .seconds(duty.scan), tolerance: .seconds(1))) != nil else { return }
                if let pause = duty.pause {
                    if central?.state == .poweredOn { central?.stopScan() }
                    guard (try? await Task.sleep(for: .seconds(pause), tolerance: .seconds(2))) != nil else { return }
                }
            }
        }
    }

    /// Starts the background scan over.
    ///
    /// - Important: Workaround. In the background, iOS ignores the option to report duplicates, so a running scan announces each
    ///   neighbor only once. Without a new scan, someone who left and came back would stay invisible until Orbit is opened.
    ///
    /// - Parameter delay: Seconds to wait first, so a backoff that is about to end has passed.
    private func rescan(after delay: Double) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard let self, isRunning, isInBackground, central?.state == .poweredOn else { return }
            central?.stopScan()
            scan()
        }
    }

    private func scan() {
        guard isRunning, let central, central.state == .poweredOn else { return }
        guard peripherals.count < Self.maxOutgoing else { return central.stopScan() }
        central.scanForPeripherals(withServices: [Self.service])
    }

    private func publish() {
        guard isRunning, outbox == nil, let peripheral, peripheral.state == .poweredOn else { return }
        let characteristic = CBMutableCharacteristic(
            type: Self.characteristic, properties: [.notify, .writeWithoutResponse], value: nil, permissions: .writeable)
        let service = CBMutableService(type: Self.service, primary: true)
        service.characteristics = [characteristic]
        outbox = characteristic
        peripheral.add(service)
    }

    private var hasIncomingSlot: Bool {
        links.values.count { if case .incoming = $0.endpoint { true } else { false } } < Self.maxIncoming
    }

    /// Advertises while another phone can still connect.
    ///
    /// - Important: Workaround. A peripheral can't refuse a central. If Orbit advertised with every slot taken, the other phone
    ///   would connect, believe the link works and lose everything it sends.
    private func updateAdvertising() {
        guard isRunning, outbox != nil, let peripheral, peripheral.state == .poweredOn else { return }
        if !hasIncomingSlot {
            peripheral.stopAdvertising()
        } else if !peripheral.isAdvertising {
            // The service UUID is the only thing Orbit advertises.
            peripheral.startAdvertising([CBAdvertisementDataServiceUUIDsKey: [Self.service]])
        }
    }

    private func updateStatus() {
        guard let central else { return }
        status = switch central.state {
        case .poweredOn: .on
        case .poweredOff: .off
        case .unauthorized: .denied
        case .unsupported: .unsupported
        default: CBManager.authorization == .notDetermined ? .notAsked : .starting
        }
        onStatusChange?()
    }

    private func fail(_ neighbor: CBPeripheral) {
        var backoff = backoffs[neighbor.identifier] ?? Backoff()
        backoff.failures += 1
        let delay = min(300, 5 * pow(2, Double(backoff.failures - 1)))
        backoff.until = .now + delay
        if backoffs.count > 200 { backoffs = backoffs.filter { $0.value.until > .now } }
        backoffs[neighbor.identifier] = backoff
        if isInBackground { rescan(after: delay + 0.5) }
    }
}

// MARK: - Central role

extension BluetoothRadio: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManager(_ central: CBCentralManager, willRestoreState state: [String: Any]) {
        restored = state[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] ?? []
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        updateStatus()
        if central.state == .poweredOn {
            for neighbor in restored { central.cancelPeripheralConnection(neighbor) }
            restored = []
            scheduleScan()
        } else {
            scanTask?.cancel()
            peripherals = [:]
            dropAllLinks()
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover neighbor: CBPeripheral, advertisementData: [String: Any], rssi: NSNumber) {
        guard isRunning, peripherals[neighbor.identifier] == nil, peripherals.count < Self.maxOutgoing,
              (backoffs[neighbor.identifier]?.until ?? .distantPast) <= .now else { return }
        peripherals[neighbor.identifier] = neighbor
        neighbor.delegate = self
        central.connect(neighbor)
        // !!!: Workaround. Core Bluetooth connection attempts never time out. Without this limit, neighbors that walked away
        // would fill every outgoing slot.
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(12))
            guard let self, peripherals[neighbor.identifier] === neighbor, link(to: neighbor) == nil else { return }
            fail(neighbor)
            self.central?.cancelPeripheralConnection(neighbor)
            peripherals[neighbor.identifier] = nil
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect neighbor: CBPeripheral) {
        guard isRunning, peripherals[neighbor.identifier] != nil else { return central.cancelPeripheralConnection(neighbor) }
        neighbor.discoverServices([Self.service])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect neighbor: CBPeripheral, error: (any Error)?) {
        peripherals[neighbor.identifier] = nil
        fail(neighbor)
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral neighbor: CBPeripheral, error: (any Error)?) {
        guard peripherals.removeValue(forKey: neighbor.identifier) != nil else { return }
        if (backoffs[neighbor.identifier]?.until ?? .distantPast) <= .now { fail(neighbor) }
        remove(link(to: neighbor))
    }

    func peripheral(_ neighbor: CBPeripheral, didDiscoverServices error: (any Error)?) {
        guard let service = neighbor.services?.first(where: { $0.uuid == Self.service }) else { return giveUp(on: neighbor) }
        neighbor.discoverCharacteristics([Self.characteristic], for: service)
    }

    func peripheral(_ neighbor: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: (any Error)?) {
        guard let characteristic = service.characteristics?.first(where: { $0.uuid == Self.characteristic }) else {
            return giveUp(on: neighbor)
        }
        neighbor.setNotifyValue(true, for: characteristic)
    }

    func peripheral(_ neighbor: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: (any Error)?) {
        guard characteristic.isNotifying else { return giveUp(on: neighbor) }
        guard isRunning, peripherals[neighbor.identifier] != nil, link(to: neighbor) == nil else { return }
        backoffs[neighbor.identifier] = nil
        add(.outgoing(neighbor, characteristic), isOutgoing: true)
    }

    func peripheral(_ neighbor: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: (any Error)?) {
        guard error == nil, let value = characteristic.value, let link = link(to: neighbor) else { return }
        receive(value, on: link)
    }

    func peripheralIsReady(toSendWriteWithoutResponse neighbor: CBPeripheral) {
        if let link = link(to: neighbor) { flush(link) }
    }

    func peripheral(_ neighbor: CBPeripheral, didModifyServices invalidatedServices: [CBService]) {
        if invalidatedServices.contains(where: { $0.uuid == Self.service }) { giveUp(on: neighbor) }
    }

    private func giveUp(on neighbor: CBPeripheral) {
        central?.cancelPeripheralConnection(neighbor)
    }
}

// MARK: - Peripheral role

extension BluetoothRadio: CBPeripheralManagerDelegate {
    /// Intentionally empty. The service is published again once Bluetooth is ready.
    ///
    /// - Important: Don't remove this method. Core Bluetooth raises an exception when a restore identifier is set without it.
    func peripheralManager(_ peripheral: CBPeripheralManager, willRestoreState state: [String: Any]) {}

    func peripheralManagerDidUpdateState(_ peripheral: CBPeripheralManager) {
        outbox = nil
        if peripheral.state == .poweredOn {
            // !!!: Workaround. After a relaunch, iOS restores the service it had published. Adding it again without removing it
            // first would offer the same service twice.
            peripheral.removeAllServices()
            publish()
        }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didAdd service: CBService, error: (any Error)?) {
        if error == nil { updateAdvertising() }
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didSubscribeTo characteristic: CBCharacteristic) {
        guard isRunning, link(from: central) == nil, hasIncomingSlot else { return }
        peripheral.setDesiredConnectionLatency(.medium, for: central)
        add(.incoming(central), isOutgoing: false)
        updateAdvertising()
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, central: CBCentral, didUnsubscribeFrom characteristic: CBCharacteristic) {
        remove(link(from: central))
    }

    func peripheralManager(_ peripheral: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
        for request in requests {
            guard let value = request.value, let link = link(from: request.central) else { continue }
            receive(value, on: link)
        }
    }

    func peripheralManagerIsReady(toUpdateSubscribers peripheral: CBPeripheralManager) {
        for link in links.values {
            if case .incoming = link.endpoint { flush(link) }
        }
    }
}
