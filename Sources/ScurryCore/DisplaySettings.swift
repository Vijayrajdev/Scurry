import Foundation

/// A monitor's picture and sound, each from 0 to 1.
public struct DisplayLevels: Codable, Hashable, Sendable {
    public var brightness: Double?, contrast: Double?, volume: Double?
    /// Darkness added by Scurry on top of what the monitor can do.
    public var dimming: Double?
    public init(brightness: Double? = nil, contrast: Double? = nil, volume: Double? = nil, dimming: Double? = nil) {
        self.brightness = brightness; self.contrast = contrast; self.volume = volume; self.dimming = dimming
    }
    var fitted: DisplayLevels {
        func fit(_ v: Double?, _ most: Double = 1) -> Double? { v.flatMap { $0.isFinite ? min(max($0, 0), most) : nil } }
        return DisplayLevels(brightness: fit(brightness), contrast: fit(contrast), volume: fit(volume), dimming: fit(dimming, Dimming.most))
    }
}

public enum Dimming {
    /// Scurry never makes a screen darker than this on its own, so there's always something to see.
    public static let most = 0.9
    /// How dark to draw over a screen that can't change its own light.
    public static func cover(brightness: Double) -> Double { (1 - min(max(brightness.isFinite ? brightness : 1, 0), 1)) * most }
}

public enum DisplayInput: Int, CaseIterable, Codable, Sendable {
    case displayPort1, displayPort2, hdmi1, hdmi2, usbC
    /// What most monitors use. Some have numbers of their own.
    public var usualCode: Int { switch self { case .displayPort1: 15; case .displayPort2: 16; case .hdmi1: 17; case .hdmi2: 18; case .usbC: 27 } }
}

/// What Scurry remembers about one monitor.
public struct MonitorSettings: Codable, Equatable, Sendable {
    public var id: MonitorID, name: String
    public var levels = DisplayLevels()
    /// nil until someone matches it with the MacBook.
    public var match: BrightnessMatch?
    public var colours: WhiteTint.Colours?
    /// Path of the colour profile Scurry put in place, or nil when it hasn't.
    public var profile: String?
    /// Path of the one someone had chosen themselves before that. nil means the display's own.
    public var ownProfile: String?
    /// How the monitor was when Scurry first saw it, by control code.
    public var original: [Int: Int]?
    private var low: Double?, high: Double?
    public var lowest: Double { get { low ?? 0 } set { low = newValue > 0 ? min(newValue, 0.9) : nil; if highest < lowest + 0.1 { highest = lowest + 0.1 } } }
    public var highest: Double { get { high ?? 1 } set { high = newValue < 1 ? max(newValue, 0.1) : nil; if lowest > highest - 0.1 { lowest = highest - 0.1 } } }
    /// Part of "chosen displays".
    /// The sharp size Scurry draws for this monitor, as a width and height in points. nil leaves it to macOS.
    public var sharp: SharpSize?
    private var leftOut: Bool?
    public var isChosen: Bool { get { leftOut != true } set { leftOut = newValue ? nil : true } }
    private var inputCodes: [Int: Int]?
    private var hiddenInputs: [DisplayInput]?
    public init(id: MonitorID, name: String) { self.id = id; self.name = name }

    public func within(_ brightness: Double) -> Double { min(max(brightness, lowest), highest) }
    public func code(_ i: DisplayInput) -> Int { inputCodes?[i.rawValue] ?? i.usualCode }
    public mutating func setCode(_ c: Int, for i: DisplayInput) {
        var all = inputCodes ?? [:]
        all[i.rawValue] = c == i.usualCode || !(1...255).contains(c) ? nil : c
        inputCodes = all.isEmpty ? nil : all
    }
    public var inputs: [DisplayInput] { DisplayInput.allCases.filter { hiddenInputs?.contains($0) != true } }
    public mutating func setInput(_ i: DisplayInput, used: Bool) {
        var h = Set(hiddenInputs ?? []); if used { h.remove(i) } else { h.insert(i) }
        hiddenInputs = h.isEmpty ? nil : DisplayInput.allCases.filter(h.contains)
    }
    public func input(now code: Int) -> DisplayInput? { DisplayInput.allCases.first { self.code($0) == code } }
    public func input(after code: Int) -> DisplayInput? {
        let all = inputs
        guard let now = input(now: code), let i = all.firstIndex(of: now) else { return all.first { self.code($0) != code } }
        return all.count > 1 ? all[(i + 1) % all.count] : nil
    }
    func sanitized() -> MonitorSettings {
        var m = self
        m.levels = levels.fitted
        if let s = sharp, !s.isSensible { m.sharp = nil }
        m.low = low.map { $0.isFinite ? min(max($0, 0), 0.9) : 0 }; m.high = high.map { $0.isFinite ? min(max($0, m.lowest + 0.1), 1) : 1 }
        m.colours = colours.map { WhiteTint.Colours(red: min(max($0.red, 0), 65535), green: min(max($0.green, 0), 65535), blue: min(max($0.blue, 0), 65535)) }
        m.inputCodes = inputCodes?.filter { (1...255).contains($0.value) }
        return m
    }
}

/// A set of levels to go back to, such as Evening.
public struct DisplayPreset: Codable, Hashable, Identifiable, Sendable {
    public var id: String, name: String
    public var title: String { L(key: name) }
    /// For any monitor without levels of its own here.
    public var brightness: Double
    public struct Own: Codable, Hashable, Sendable { public var monitor: MonitorID, levels: DisplayLevels }
    public var own: [Own] = []
    public init(id: String, name: String, brightness: Double) { self.id = id; self.name = name; self.brightness = brightness }
    public func levels(for m: MonitorID) -> DisplayLevels { own.first { $0.monitor == m }?.levels ?? DisplayLevels(brightness: brightness) }
    public mutating func keep(_ l: DisplayLevels, for m: MonitorID) { own.removeAll { $0.monitor == m }; own.append(Own(monitor: m, levels: l)) }
    public static let usual = [DisplayPreset(id: "day", name: "Day", brightness: 0.8), DisplayPreset(id: "evening", name: "Evening", brightness: 0.5), DisplayPreset(id: "night", name: "Night", brightness: 0.2)]
}

/// When to switch to a preset.
public struct DisplayMoment: Codable, Hashable, Identifiable, Sendable {
    public enum Start: String, Codable, CaseIterable, Sendable { case time, sunrise, sunset }
    public var id = UUID()
    public var start: Start
    /// Minutes after midnight, or after sunrise or sunset.
    public var minutes: Int
    public var preset: String
    public init(_ start: Start, _ minutes: Int = 0, preset: String) { self.start = start; self.minutes = minutes; self.preset = preset }
    public static let usual = [DisplayMoment(.sunrise, preset: "day"), DisplayMoment(.sunset, preset: "evening"), DisplayMoment(.time, 22 * 60 + 30, preset: "night")]
}

public struct Sun: Equatable, Sendable {
    /// Minutes after midnight.
    public var rise: Int, set: Int
    public static let typical = Sun(rise: 6 * 60 + 30, set: 18 * 60 + 30)
    public init(rise: Int, set: Int) { self.rise = rise; self.set = set }

    /// Close to a few minutes. nil near the poles, on days the sun doesn't rise or set.
    public init?(latitude: Double, longitude: Double, day: Int, offsetMinutes: Int) {
        let g = 2 * Double.pi / 365 * (Double(day) - 0.5)
        let eq = 229.18 * (0.000075 + 0.001868 * cos(g) - 0.032077 * sin(g) - 0.014615 * cos(2 * g) - 0.040849 * sin(2 * g))
        let tilt = 0.006918 - 0.399912 * cos(g) + 0.070257 * sin(g) - 0.006758 * cos(2 * g) + 0.000907 * sin(2 * g) - 0.002697 * cos(3 * g) + 0.00148 * sin(3 * g)
        let lat = latitude * .pi / 180, c = cos(90.833 * .pi / 180) / (cos(lat) * cos(tilt)) - tan(lat) * tan(tilt)
        guard abs(c) <= 1 else { return nil }
        let half = acos(c) * 180 / .pi * 4, noon = 720 - 4 * longitude - eq + Double(offsetMinutes)
        func wrap(_ m: Double) -> Int { ((Int(m.rounded()) % 1440) + 1440) % 1440 }
        rise = wrap(noon - half); set = wrap(noon + half)
    }

    /// A time zone's main city, from the list macOS keeps. That's near enough, and needs no permission.
    public static func place(of zone: String, in table: String) -> (latitude: Double, longitude: Double)? {
        for line in table.split(separator: "\n") where !line.hasPrefix("#") {
            let f = line.split(separator: "\t")
            guard f.count >= 3, f[2] == zone else { continue }
            let s = String(f[1])
            guard let cut = s.dropFirst().firstIndex(where: { "+-".contains($0) }) else { return nil }
            func degrees(_ t: Substring, _ whole: Int) -> Double? {
                let digits = t.dropFirst(); guard digits.count >= whole + 2, let d = Double(digits.prefix(whole)), let m = Double(digits.dropFirst(whole).prefix(2)) else { return nil }
                return (t.hasPrefix("-") ? -1 : 1) * (d + m / 60)
            }
            guard let a = degrees(s[..<cut], 2), let b = degrees(s[cut...], 3) else { return nil }
            return (a, b)
        }
        return nil
    }
}

extension DisplayMoment {
    /// Minutes after midnight on a day with this sun.
    public func time(_ sun: Sun) -> Int {
        let base = switch start { case .time: 0; case .sunrise: sun.rise; case .sunset: sun.set }
        return ((base + minutes) % 1440 + 1440) % 1440
    }
    /// Names this start of this moment, so it acts only once. Before its time today, it began yesterday.
    public func mark(at now: Date, sun: Sun, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.hour, .minute], from: now), minute = (c.hour ?? 0) * 60 + (c.minute ?? 0)
        let began = time(sun) <= minute ? now : calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let d = calendar.dateComponents([.year, .month, .day], from: began)
        return "\(id) \(preset) \(d.year ?? 0)-\(d.month ?? 0)-\(d.day ?? 0)"
    }
    /// The one in effect now: the latest to have started, or yesterday's last.
    public static func current(_ all: [DisplayMoment], at minute: Int, sun: Sun) -> DisplayMoment? {
        let sorted = all.enumerated().sorted { ($0.element.time(sun), $0.offset) < ($1.element.time(sun), $1.offset) }.map(\.element)
        return sorted.last { $0.time(sun) <= minute } ?? sorted.last
    }
}

/// Moving a level in whole percents.
public enum LevelStep {
    public static let choices = [1, 2, 5, 10], usual = 2
    /// The next multiple of `percent`, so 43% goes up to 45% in steps of 5.
    public static func next(_ level: Double, up: Bool, percent: Int) -> Double {
        // Ignores differences too small to show, or a step could seem to do nothing.
        let step = Double(max(percent, 1)), now = ((level.isFinite ? min(max(level, 0), 1) : 0) * 100).rounded() / step
        let n = up ? (now + 0.0001).rounded(.down) + 1 : (now - 0.0001).rounded(.up) - 1
        return min(max(n * step / 100, 0), 1)
    }
}

/// Where a display sits beside the others.
public struct DisplaySpot: Codable, Hashable, Sendable {
    public var monitor: MonitorID, x: Int, y: Int
    public init(monitor: MonitorID, x: Int, y: Int) { self.monitor = monitor; self.x = x; self.y = y }
}

public struct DisplaySettings: Codable, Equatable, Sendable {
    public enum Target: String, Codable, CaseIterable, Sendable { case pointer, all, chosen }
    public enum Automatic: String, Codable, CaseIterable, Sendable { case off, follow, schedule }
    public var target = Target.pointer
    public var automatic = Automatic.off
    public var monitors: [MonitorSettings] = []
    public var presets = DisplayPreset.usual
    public var moments = DisplayMoment.usual
    private var off: Bool?
    /// Controls displays at all. The mouse doesn't depend on it.
    public var isOn: Bool { get { off != true } set { off = newValue ? nil : true } }
    /// The Mac's brightness and volume keys work on monitors.
    public var usesKeys = false
    private var step: Int?
    /// Percent for each turn of the wheel or press of a key.
    public var stepPercent: Int { get { step.flatMap { LevelStep.choices.contains($0) ? $0 : nil } ?? LevelStep.usual } set { step = newValue == LevelStep.usual ? nil : newValue } }
    /// Put the displays back where they were after sleep or reconnecting.
    public var keepsLayout = false
    public var layouts: [[DisplaySpot]] = []
    /// 0 is cool, 1 is warm.
    public var faceLightWarmth = 0.35
    public var hasSeenBlackout = false
    private var seenOff: Bool?
    /// Someone has already agreed to turn a display off once.
    public var hasSeenDisplayOff: Bool { get { seenOff == true } set { seenOff = newValue ? true : nil } }
    private var extra: Double?
    /// How much brighter than usual Apple's brightest screens may go, from 1. nil is off.
    public var extraBrightness: Double? { get { extra } set { extra = newValue.flatMap { $0.isFinite && $0 > 1.01 ? min($0, ExtraLight.most) : nil } } }
    public init() {}

    public subscript(_ id: MonitorID) -> MonitorSettings? {
        get { monitors.first { $0.id == id } }
        set {
            if let i = monitors.firstIndex(where: { $0.id == id }) { if let newValue { monitors[i] = newValue } else { monitors.remove(at: i) } }
            else if let newValue { monitors.append(newValue) }
        }
    }
    public func layout(for connected: Set<MonitorID>) -> [DisplaySpot]? { layouts.first { Set($0.map(\.monitor)) == connected } }
    public mutating func keep(_ layout: [DisplaySpot]) {
        let who = Set(layout.map(\.monitor))
        // Without serial numbers, two of the same monitor can't be told apart, so leave those alone.
        guard who.count == layout.count else { return }
        layouts.removeAll { Set($0.map(\.monitor)) == who }
        layouts.append(layout); if layouts.count > 10 { layouts.removeFirst() }
    }
    public func preset(after id: String?) -> DisplayPreset? {
        guard !presets.isEmpty else { return nil }
        return presets[((presets.firstIndex { $0.id == id } ?? -1) + 1) % presets.count]
    }
    /// A monitor's first state can't be found out again, so it outlives a reset or an import.
    public mutating func keepOriginals(from old: DisplaySettings) {
        // Colour profiles say what this Mac is using now, so another copy of the settings can't know them.
        for m in monitors { var mine = m; mine.profile = nil; mine.ownProfile = nil; self[m.id] = mine }
        for m in old.monitors where m.original != nil || m.profile != nil {
            var mine = self[m.id] ?? MonitorSettings(id: m.id, name: m.name)
            mine.original = m.original ?? mine.original; mine.profile = m.profile; mine.ownProfile = m.ownProfile
            self[m.id] = mine
        }
    }
    func sanitized() -> DisplaySettings {
        var d = self
        d.monitors = monitors.map { $0.sanitized() }
        d.extraBrightness = extra
        d.faceLightWarmth = faceLightWarmth.isFinite ? min(max(faceLightWarmth, 0), 1) : 0.35
        for i in d.presets.indices {
            d.presets[i].brightness = d.presets[i].brightness.isFinite ? min(max(d.presets[i].brightness, 0), 1) : 0.5
            d.presets[i].own = d.presets[i].own.map { .init(monitor: $0.monitor, levels: $0.levels.fitted) }
        }
        for i in d.moments.indices { d.moments[i].minutes = min(max(d.moments[i].minutes, -720), 1439) }
        return d
    }
}

/// What the keys and the mouse should change, worked out beforehand.
public struct DisplayTargets: Equatable, Sendable {
    public struct Spot: Equatable, Sendable {
        public var id: MonitorID, frame: CGRect, isBuiltIn: Bool, isChosen: Bool
        public init(id: MonitorID, frame: CGRect, isBuiltIn: Bool, isChosen: Bool) { self.id = id; self.frame = frame; self.isBuiltIn = isBuiltIn; self.isChosen = isChosen }
    }
    public var target = DisplaySettings.Target.pointer
    /// Only displays Scurry can change.
    public var spots: [Spot] = []
    /// The monitor sound is going to.
    public var speaker: MonitorID?
    public init() {}
    /// Empty means the MacBook's own screen or nothing, which macOS looks after.
    public func screens(at point: CGPoint) -> [MonitorID] {
        let outside = spots.filter { !$0.isBuiltIn }
        guard !outside.isEmpty else { return [] }
        switch target {
        case .all: return spots.map(\.id)
        case .chosen: return spots.filter(\.isChosen).map(\.id)
        // Mirrored displays cover the same area, and then the monitor counts.
        case .pointer: return outside.first { $0.frame.contains(point) }.map { [$0.id] } ?? []
        }
    }
}

/// A plain look at how a display is running.
public struct DisplayCheck: Equatable, Sendable {
    public var width = 0, height = 0, pixelWidth = 0, pixelHeight = 0, nativeWidth = 0, nativeHeight = 0
    public var hertz = 0.0, mostHertz = 0.0, inches = 0.0
    public var isMirrored = false, answers = true, isBuiltIn = false
    public init() {}
    public var isSharp: Bool { width > 0 && pixelWidth > width }
    public var isNative: Bool { nativeWidth == 0 || (pixelWidth >= nativeWidth && pixelHeight >= nativeHeight) }
    public var pixelsPerInch: Int { inches > 0 ? Int((hypot(Double(nativeWidth), Double(nativeHeight)) / inches).rounded()) : 0 }
    public enum Advice: Equatable, Sendable { case mirrored, belowNative, fasterRate(Int), softText, noAnswer }
    public var advice: [Advice] {
        var a: [Advice] = []
        if isMirrored { a.append(.mirrored) } else if !isNative { a.append(.belowNative) }
        if mostHertz >= hertz + 5, hertz > 0 { a.append(.fasterRate(Int(mostHertz.rounded()))) }
        if !isBuiltIn, !isMirrored, isNative, !isSharp, pixelsPerInch >= 105 { a.append(.softText) }
        if !answers, !isBuiltIn { a.append(.noAnswer) }
        return a
    }
}
