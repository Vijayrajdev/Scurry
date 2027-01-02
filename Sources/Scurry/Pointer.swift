import CoreBluetooth
import IOKit.hid
import IOKit.hidsystem
import ScurryCore
import SwiftUI

/// Sets how mice move the pointer. Trackpads keep their own settings.
@MainActor final class PointerSpeed {
    private let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    private var changed: Set<UInt64> = []
    /// Still set if Scurry didn't get to put things back, for example after a crash.
    private var mustRestore = UserDefaults.standard.bool(forKey: flag)
    private static let flag = "pointerChanged"
    private static let speedKey = "HIDMouseAcceleration" as CFString
    /// The property System Settings uses for its own Pointer acceleration switch.
    private static let evenKey = "HIDUseLinearScalingMouseAcceleration" as CFString

    private static var global: [String: Any] { UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain) ?? [:] }
    /// What System Settings is set to.
    static var system: Double { global["com.apple.mouse.scaling"] as? Double ?? 0.6875 }
    static var systemAcceleration: Bool { !(global["com.apple.mouse.linear"] as? Bool ?? false) }

    /// Cheap enough to repeat, which also covers mice that reconnect. nil hands control back to macOS.
    /// Returns the connected mice by the number macOS knows them by.
    @discardableResult func apply(_ choice: ((MouseID) -> PointerChoice)?) -> [UInt64: MouseID] {
        var mice: [UInt64: MouseID] = [:], stillChanged: Set<UInt64> = []
        for s in (IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient]) ?? []
        where IOHIDServiceClientConformsTo(s, 1, 2) != 0 && IOHIDServiceClientConformsTo(s, 0xD, 5) == 0 {
            func number(_ k: CFString) -> Int? { IOHIDServiceClientCopyProperty(s, k) as? Int }
            guard let id = (IOHIDServiceClientGetRegistryID(s) as? NSNumber)?.uint64Value else { continue }
            let mouse = MouseID(vendor: number("VendorID" as CFString) ?? 0, product: number("ProductID" as CFString) ?? 0)
            mice[id] = mouse
            let want = choice?(mouse) ?? PointerChoice(), isOurs = want != PointerChoice()
            guard isOurs || mustRestore || changed.contains(id) else { continue }
            if isOurs { stillChanged.insert(id); Self.setFlag(true) }
            let even = (want.acceleration ?? Self.systemAcceleration) ? 0 : 1, speed = Int((want.speed ?? Self.system) * 65_536)
            let switched = (number(Self.evenKey) ?? 0) != even
            if switched { _ = IOHIDServiceClientSetProperty(s, Self.evenKey, even as CFNumber) }
            // Setting the speed is what makes macOS work out the pointer's movement again.
            if let now = number(Self.speedKey), switched || now != speed { _ = IOHIDServiceClientSetProperty(s, Self.speedKey, speed as CFNumber) }
        }
        changed = stillChanged; mustRestore = false
        if changed.isEmpty { Self.setFlag(false) }
        return mice
    }
    private static func setFlag(_ on: Bool) {
        if UserDefaults.standard.bool(forKey: flag) != on { UserDefaults.standard.set(on, forKey: flag) }
    }
}

struct ConnectedMouse: Identifiable, Equatable {
    var id: String { "\(vendor)-\(product)-\(name)" }
    var name: String, maker: String, connection: String, vendor: Int, product: Int, version: Int, interval: Int, battery: Int?
    var mouse: MouseID { MouseID(vendor: vendor, product: product) }
    var isBluetooth: Bool { connection.hasPrefix("Bluetooth") }

    static func all() -> [ConnectedMouse] {
        let manager = IOHIDManagerCreate(nil, 0)
        IOHIDManagerSetDeviceMatching(manager, ["DeviceUsagePage": 1, "DeviceUsage": 2] as CFDictionary)
        var seen = Set<String>()
        return ((IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>) ?? []).compactMap { d in
            func value<T>(_ k: String) -> T? { IOHIDDeviceGetProperty(d, k as CFString) as? T }
            guard value("Built-In") != true, let name: String = value("Product"), !name.localizedCaseInsensitiveContains("trackpad") else { return nil }
            return ConnectedMouse(name: name, maker: value("Manufacturer") ?? "", connection: value("Transport") ?? "", vendor: value("VendorID") ?? 0,
                                  product: value("ProductID") ?? 0, version: value("VersionNumber") ?? 0, interval: value("ReportInterval") ?? 0, battery: value("BatteryPercent"))
        }.filter { seen.insert($0.id).inserted }.sorted { $0.name < $1.name }
    }
}

/// Reads the standard battery and device-information services of a connected Bluetooth mouse.
/// Nothing starts until the person asks for it, because macOS then asks for Bluetooth permission.
@MainActor final class BluetoothDetails: NSObject, ObservableObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    struct Details: Equatable { var battery: Int?, model: String?, firmware: String? }
    @Published private(set) var details: [String: Details] = [:]
    @Published private(set) var authorization = CBCentralManager.authorization
    @Published private(set) var searched = false
    private var central: CBCentralManager?
    private var peripherals: [CBPeripheral] = []
    private static let battery = CBUUID(string: "180F"), info = CBUUID(string: "180A"), level = CBUUID(string: "2A19"), model = CBUUID(string: "2A24"), firmware = CBUUID(string: "2A26")

    func start(asking: Bool) {
        guard central == nil else { find(); return }
        guard asking || authorization == .allowedAlways else { return }
        central = CBCentralManager(delegate: self, queue: .main, options: [CBCentralManagerOptionShowPowerAlertKey: false])
    }
    func stop() {
        for p in peripherals { central?.cancelPeripheralConnection(p) }
        peripherals = []; central = nil
    }
    private func find() {
        guard let central, central.state == .poweredOn else { return }
        // Only devices already connected to this Mac. It never scans for others.
        for p in central.retrieveConnectedPeripherals(withServices: [Self.battery]) where !peripherals.contains(p) {
            peripherals.append(p); p.delegate = self; central.connect(p)
        }
        for p in peripherals where p.state == .connected { p.discoverServices([Self.battery, Self.info]) }
        Task { try? await Task.sleep(for: .seconds(4)); searched = true }
    }
    func centralManagerDidUpdateState(_ central: CBCentralManager) { authorization = CBCentralManager.authorization; find() }
    func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) { p.discoverServices([Self.battery, Self.info]) }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) { for s in p.services ?? [] { p.discoverCharacteristics([Self.level, Self.model, Self.firmware], for: s) } }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) { for c in s.characteristics ?? [] { p.readValue(for: c) } }
    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let name = p.name, let data = c.value, !data.isEmpty else { return }
        var d = details[name] ?? Details()
        // Text from the device: shown as plain text, kept short.
        let text = String(decoding: data.prefix(40), as: UTF8.self).trimmingCharacters(in: .controlCharacters.union(.whitespaces))
        switch c.uuid {
        case Self.level: d.battery = min(Int(data[0]), 100)
        case Self.model: d.model = text
        case Self.firmware: d.firmware = text
        default: return
        }
        withAnimation(.smooth) { details[name] = d }
    }
}

struct PointerPage: View {
    @EnvironmentObject var model: AppModel
    @StateObject private var bluetooth = BluetoothDetails()
    @Local var mice: [ConnectedMouse] = []
    @Local var lastUsed: MouseID? = nil
    @Local var isBlind = false
    @Namespace private var chosen
    @Environment(\.uiScale) private var scale
    static let presets: [(String, String, String, Double)] = [
        (L("Steady"), L("Half speed"), "tortoise.fill", PointerGain.speed(0.5)), (L("Quick"), L("Fastest in macOS"), "hare.fill", PointerGain.speed(1)),
        (L("Extra"), L("Twice as fast"), "bolt.fill", PointerGain.speed(2)), (L("Ultra"), L("Three times as fast"), "bolt.horizontal.fill", PointerGain.speed(3))]

    /// Speed and acceleration for the mouse being edited, or for every mouse.
    private var own: Binding<PointerChoice> {
        let mouse = model.editedMouse
        return Binding(
            get: {
                guard let mouse else { return PointerChoice(speed: model.config.pointerSpeed, acceleration: model.config.acceleration) }
                let m = model.config.mice.first { $0.mouse == mouse }
                return PointerChoice(speed: m?.pointerSpeed, acceleration: m?.acceleration)
            },
            set: { new in
                if let mouse {
                    guard let i = model.config.mice.firstIndex(where: { $0.mouse == mouse }) else { return }
                    model.config.mice[i].pointerSpeed = new.speed; model.config.mice[i].acceleration = new.acceleration
                } else if (model.config.pointerSpeed, model.config.acceleration) != (new.speed, new.acceleration) {
                    var c = model.config; c.pointerSpeed = new.speed; c.acceleration = new.acceleration; model.config = c
                }
            })
    }

    var body: some View {
        let own = own, used = model.config.pointer(for: model.editedMouse)
        let speed = Binding(get: { PointerGain.multiple(used.speed ?? PointerSpeed.system) }, set: { own.wrappedValue.speed = PointerGain.speed(($0 * 20).rounded() / 20) })
        let isOn = own.wrappedValue.speed != nil, accelerates = used.acceleration ?? PointerSpeed.systemAcceleration
        // What a mouse falls back on when it has no choice of its own.
        let usual = model.editedMouse == nil ? PointerChoice() : model.config.pointer(for: nil)
        PageStack {
            PageHeader(title: L("Pointer"), subtitle: model.editedMouseName.map { L("Only with \($0).") } ?? L("Your mouse, and how far the pointer travels."))
            if mice.isEmpty {
                Label("No mouse is connected.", systemImage: "computermouse").face(.title3).card().reveal(1)
            }
            ForEach(mice) { m in MouseCard(mouse: m, details: bluetooth.details[m.name], isInUse: mice.count > 1 && lastUsed == m.mouse, bluetooth: bluetooth).reveal(1) }
            LogitechCard(logitech: model.logitech)
            if isBlind, !model.config.mice.isEmpty {
                Label("macOS isn't saying which mouse is being used, so buttons and scrolling follow Every mouse while more than one is connected. Pointer settings still work for each.", systemImage: "questionmark.circle")
                    .fixedSize(horizontal: false, vertical: true).card()
            }
            MousePicker()
            ChoiceGrid(items: Self.presets.map(\.3)) { v in
                let p = Self.presets.first { $0.3 == v }!
                ChoiceTile(title: p.0, detail: p.1, symbol: p.2, isOn: own.wrappedValue.speed == v, namespace: chosen) { own.wrappedValue.speed = v }
            }.reveal(2)
            VStack(alignment: .leading, spacing: 18 * scale.layout) {
                Toggle(isOn: Binding(get: { isOn }, set: { on in withAnimation(.smooth) { own.wrappedValue.speed = on ? used.speed ?? PointerSpeed.system : nil } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Set my own pointer speed").face(.system(size: 15, weight: .semibold))
                        Text(isOn ? "\(speed.wrappedValue.formatted(.number.precision(.fractionLength(0...2))))× the fastest setting in macOS." : usual.speed == nil ? "Using the speed from System Settings." : "Using the speed for every mouse.")
                            .foregroundStyle(Color.secondaryText).monospacedDigit()
                    }
                }.toggleStyle(TrailingSwitchStyle())
                SliderRow(title: L("Pointer speed"), low: L("Slower"), high: L("Faster"), value: speed, range: PointerGain.range, spoken: timesSpoken).disabled(!isOn)
                option(L("Pointer acceleration"), accelerates ? L("Faster movements travel further. Turn this off for design work and games.") : L("Off. The same hand movement always moves the pointer the same distance."),
                       Binding(get: { accelerates }, set: { on in withAnimation(.smooth) { own.wrappedValue.acceleration = on == (usual.acceleration ?? PointerSpeed.systemAcceleration) ? nil : on } }))
                    .toggleStyle(TrailingSwitchStyle())
                Text("This works like changing DPI. The sensor's own DPI is stored inside the mouse, so only its DPI button, its maker's app or Logitech extras can change that number.")
                    .face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }.card().reveal(3)
        }
        .task {
            bluetooth.start(asking: false)
            var turn = 0
            while !Task.isCancelled {
                if turn % 4 == 0 { let new = ConnectedMouse.all(); if new != mice { withAnimation(.smooth) { mice = new } } }
                turn += 1
                let last = model.engine.mice.last
                if last.mouse != lastUsed || last.isBlind != isBlind { withAnimation(.smooth) { lastUsed = last.mouse; isBlind = last.isBlind } }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onDisappear { bluetooth.stop() }
    }
}

struct MouseCard: View {
    var mouse: ConnectedMouse
    var details: BluetoothDetails.Details?
    /// Its button or wheel was the last one used.
    var isInUse = false
    @ObservedObject var bluetooth: BluetoothDetails
    @EnvironmentObject var model: AppModel
    @Local var confirmsRemoval = false
    @Environment(\.uiScale) private var scale
    private var battery: Int? { details?.battery ?? mouse.battery }

    var body: some View {
        VStack(alignment: .leading, spacing: 18 * scale.layout) {
        HStack(alignment: .center, spacing: 28 * scale.layout) {
            VStack(alignment: .leading, spacing: 16 * scale.layout) {
                HStack(alignment: .center, spacing: 12) {
                    Text(mouse.name).face(.system(size: 18, weight: .semibold)).lineLimit(1)
                    if isInUse { Text("In use").face(.callout.bold()).padding(.horizontal, 10).padding(.vertical, 4).foregroundStyle(.white).background(Theme.fill, in: Capsule()).transition(.opacity) }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: 12 * scale.layout) {
                    fact(L("Maker"), mouse.maker)
                    fact(L("Connection"), mouse.isBluetooth ? L("Bluetooth") : mouse.connection)
                    fact(L("Updates"), mouse.interval > 0 ? L("\(1_000_000 / mouse.interval) times a second") : "")
                    fact(L("Model"), details?.model ?? "")
                    fact(L("Firmware"), details?.firmware ?? (mouse.version > 0 ? String(format: "%X.%02X", mouse.version >> 8, mouse.version & 0xFF) : ""))
                    fact(L("Device ID"), String(format: "%04X:%04X", mouse.vendor, mouse.product))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            batteryView
        }
            if mouse.vendor != 0 || mouse.product != 0 {
                option(L("Give this mouse its own settings"), L("Its own pointer, buttons and scrolling. Anything you don't change follows every mouse."), Binding(
                    get: { model.config.hasOwnSettings(mouse.mouse) },
                    set: { on in
                        if on { withAnimation(.smooth) { model.config.addMouse(mouse.mouse, name: mouse.name); model.editedMouse = mouse.mouse } }
                        else if hasChanges { confirmsRemoval = true } else { remove() }
                    })).toggleStyle(TrailingSwitchStyle())
            }
        }.card()
        .alert("Remove the settings for \(mouse.name)?", isPresented: $confirmsRemoval) {
            Button("Remove", role: .destructive) { remove() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It will use the same pointer, buttons and scrolling as every other mouse.") }
    }
    private var hasChanges: Bool {
        model.config.mouseProfiles.contains { $0.mouse == mouse.mouse } || model.config.mice.contains { $0.mouse == mouse.mouse && ($0.pointerSpeed != nil || $0.acceleration != nil) }
    }
    private func remove() {
        withAnimation(.smooth) {
            if model.editedMouse == mouse.mouse { model.editedMouse = nil }
            model.config.removeMouse(mouse.mouse)
        }
    }
    @ViewBuilder private func fact(_ title: String, _ value: String) -> some View {
        if !value.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).face(.callout).foregroundStyle(Color.secondaryText)
                Text(value).face(.headline).lineLimit(1).textSelection(.enabled)
            }.accessibilityElement(children: .combine)
        }
    }
    @ViewBuilder private var batteryView: some View {
        if let battery {
            ZStack {
                Circle().stroke(Theme.raised, lineWidth: 6 * scale.layout)
                Circle().trim(from: 0, to: Double(battery) / 100).stroke(battery <= 20 ? .yellow : Theme.accent, style: StrokeStyle(lineWidth: 6 * scale.layout, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 0) { Text("\(battery)%").face(.system(size: 20, weight: .semibold)).contentTransition(.numericText()); Text("battery").face(.callout).foregroundStyle(Color.secondaryText) }
            }.sized(width: 92, height: 92).padding(6).accessibilityElement(children: .ignore).accessibilityLabel("Battery \(battery) percent")
        } else if mouse.isBluetooth {
            VStack(spacing: 8) {
                switch bluetooth.authorization {
                case .notDetermined:
                    Button("Show battery", systemImage: "battery.75percent") { bluetooth.start(asking: true) }.buttonStyle(PillButtonStyle(prominent: true))
                    Text("macOS will ask for Bluetooth access.").face(.callout).foregroundStyle(Color.secondaryText)
                case .allowedAlways: Label(bluetooth.searched ? "Battery not shared by this mouse" : "Reading battery…", systemImage: "battery.0percent").foregroundStyle(Color.secondaryText)
                default: Label("To see the battery, allow Bluetooth in System Settings", systemImage: "battery.0percent").foregroundStyle(Color.secondaryText)
                }
            }.multilineTextAlignment(.center).frame(maxWidth: 210 * scale.layout)
        }
    }
}
