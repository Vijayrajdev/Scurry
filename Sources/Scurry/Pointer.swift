import CoreBluetooth
import IOKit.hid
import IOKit.hidsystem
import ScurryCore
import SwiftUI

/// Sets the tracking speed of mice only. Trackpads keep their own speed.
@MainActor final class PointerSpeed {
    private let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    private var changed = false
    private static let key = "HIDMouseAcceleration" as CFString

    /// What System Settings is set to.
    static var system: Double { UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["com.apple.mouse.scaling"] as? Double ?? 0.6875 }

    /// Cheap enough to repeat, which also covers mice that reconnect. nil hands control back to macOS.
    func apply(_ speed: Double?) {
        guard speed != nil || changed else { return }
        let value = Int((speed ?? Self.system) * 65_536)
        for s in (IOHIDEventSystemClientCopyServices(client) as? [IOHIDServiceClient]) ?? []
        where IOHIDServiceClientConformsTo(s, 1, 2) != 0 && IOHIDServiceClientConformsTo(s, 0xD, 5) == 0 {
            guard let now = IOHIDServiceClientCopyProperty(s, Self.key) as? Int, now != value else { continue }
            _ = IOHIDServiceClientSetProperty(s, Self.key, value as CFNumber)
        }
        changed = speed != nil
    }
}

struct ConnectedMouse: Identifiable, Equatable {
    var id: String { "\(vendor)-\(product)-\(name)" }
    var name: String, maker: String, connection: String, vendor: Int, product: Int, version: Int, interval: Int, battery: Int?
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
    @Namespace private var chosen
    @Environment(\.uiScale) private var scale
    static let presets: [(String, String, String, Double)] = [
        ("Steady", "Half speed", "tortoise.fill", PointerGain.speed(0.5)), ("Quick", "Fastest in macOS", "hare.fill", PointerGain.speed(1)),
        ("Extra", "Twice as fast", "bolt.fill", PointerGain.speed(2)), ("Ultra", "Three times as fast", "bolt.horizontal.fill", PointerGain.speed(3))]

    var body: some View {
        let speed = Binding(get: { PointerGain.multiple(model.config.pointerSpeed ?? PointerSpeed.system) }, set: { model.config.pointerSpeed = PointerGain.speed(($0 * 20).rounded() / 20) })
        let isOn = model.config.pointerSpeed != nil
        PageStack {
            PageHeader(title: "Pointer", subtitle: "Your mouse, and how far the pointer travels.")
            if mice.isEmpty {
                Label("No mouse is connected.", systemImage: "computermouse").face(.title3).card().reveal(1)
            }
            ForEach(mice) { m in MouseCard(mouse: m, details: bluetooth.details[m.name], bluetooth: bluetooth).reveal(1) }
            HStack(spacing: 14) {
                ForEach(Self.presets, id: \.0) { p in
                    ChoiceTile(title: p.0, detail: p.1, symbol: p.2, isOn: model.config.pointerSpeed == p.3, namespace: chosen) { model.config.pointerSpeed = p.3 }
                }
            }.reveal(2)
            VStack(alignment: .leading, spacing: 18 * scale.layout) {
                Toggle(isOn: Binding(get: { isOn }, set: { on in withAnimation(.smooth) { model.config.pointerSpeed = on ? PointerSpeed.system : nil } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Set my own pointer speed").face(.title3.bold())
                        Text(isOn ? "\(speed.wrappedValue.formatted(.number.precision(.fractionLength(0...2))))× the fastest setting in macOS." : "Using the speed from System Settings.")
                            .foregroundStyle(Color.secondaryText).monospacedDigit()
                    }
                }.toggleStyle(TrailingSwitchStyle())
                SliderRow(title: "Pointer speed", low: "Slower", high: "Faster", value: speed, range: PointerGain.range).disabled(!isOn)
                Text("This works like changing DPI. The sensor's own DPI is stored inside the mouse, so only its DPI button or its maker's app can change that number.")
                    .face(.callout).foregroundStyle(Color.secondaryText).fixedSize(horizontal: false, vertical: true)
            }.card().reveal(3)
        }
        .task {
            bluetooth.start(asking: false)
            while !Task.isCancelled { let new = ConnectedMouse.all(); if new != mice { withAnimation(.smooth) { mice = new } }; try? await Task.sleep(for: .seconds(4)) }
        }
        .onDisappear { bluetooth.stop() }
    }
}

struct MouseCard: View {
    var mouse: ConnectedMouse
    var details: BluetoothDetails.Details?
    @ObservedObject var bluetooth: BluetoothDetails
    @Environment(\.uiScale) private var scale
    private var battery: Int? { details?.battery ?? mouse.battery }

    var body: some View {
        HStack(alignment: .center, spacing: 28 * scale.layout) {
            VStack(alignment: .leading, spacing: 16 * scale.layout) {
                Text(mouse.name).face(.poster(54)).lineLimit(1).minimumScaleFactor(0.5).sized(height: 46)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3), alignment: .leading, spacing: 12 * scale.layout) {
                    fact("Maker", mouse.maker)
                    fact("Connection", mouse.isBluetooth ? "Bluetooth" : mouse.connection)
                    fact("Updates", mouse.interval > 0 ? "\(1_000_000 / mouse.interval) times a second" : "")
                    fact("Model", details?.model ?? "")
                    fact("Firmware", details?.firmware ?? (mouse.version > 0 ? String(format: "%X.%02X", mouse.version >> 8, mouse.version & 0xFF) : ""))
                    fact("Device ID", String(format: "%04X:%04X", mouse.vendor, mouse.product))
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
            batteryView
        }.card()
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
                Circle().stroke(.white.opacity(0.14), lineWidth: 9 * scale.layout)
                Circle().trim(from: 0, to: Double(battery) / 100).stroke(battery <= 20 ? .yellow : Theme.accent, style: StrokeStyle(lineWidth: 9 * scale.layout, lineCap: .round)).rotationEffect(.degrees(-90))
                VStack(spacing: 0) { Text("\(battery)%").face(.poster(34)).contentTransition(.numericText()); Text("battery").face(.callout).foregroundStyle(Color.secondaryText) }
            }.sized(width: 112, height: 112).padding(6).accessibilityElement(children: .ignore).accessibilityLabel("Battery \(battery) percent")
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
