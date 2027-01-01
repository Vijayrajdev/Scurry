import AppKit
import ScurryCore

/// Intercepts wheel and extra-button events. All state lives on one dedicated thread, so
/// drawing the settings window can never delay the mouse. Left click, right click and the
/// keyboard are not in the event mask: this class never sees them.
final class InputEngine: NSObject, @unchecked Sendable {
    /// Marks events we post ourselves, so we do not process them again.
    static let ownEventMark: Int64 = 0x4D_4143_4D4F

    var onAction: ((Action, Int, Trigger) -> Void)?

    private var runLoop: CFRunLoop!
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var profile = ResolvedProfile()
    private var recognizers: [Int: ButtonRecognizer] = [:]
    private var deadlineTimer: CFRunLoopTimer?
    private var scroller = SmoothScroller()
    private var tuner = WheelTuner()
    private var tilt = TiltRecognizer()
    private var wheelIsFlipped = false
    private var phases = ScrollPhases()
    private var lastNotch = 0.0
    private var scrollFlags: CGEventFlags = []
    private var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var capture: ((Int) -> Void)?
    private let source: CGEventSource? = {
        let s = CGEventSource(stateID: .hidSystemState)
        s?.userData = InputEngine.ownEventMark
        s?.localEventsSuppressionInterval = 0
        return s
    }()

    override init() {
        super.init()
        let ready = DispatchSemaphore(value: 0)
        let thread = Thread { [unowned self] in
            runLoop = CFRunLoopGetCurrent()
            // Keeps the run loop alive while no tap is installed.
            CFRunLoopAddTimer(runLoop, CFRunLoopTimerCreateWithHandler(nil, .greatestFiniteMagnitude, 0, 0, 0) { _ in }, .commonModes)
            ready.signal()
            while true { autoreleasepool { _ = CFRunLoopRunInMode(.defaultMode, 3600, false) } }
        }
        thread.name = "Scurry input"
        thread.qualityOfService = .userInteractive
        thread.start()
        ready.wait()
    }

    private func perform(_ block: @escaping () -> Void) {
        CFRunLoopPerformBlock(runLoop, CFRunLoopMode.commonModes.rawValue, block)
        CFRunLoopWakeUp(runLoop)
    }

    // MARK: Control (any thread)

    /// `flipped` is macOS's own natural scrolling, which turns the wheel's numbers around.
    func setProfile(_ p: ResolvedProfile, flipped: Bool) {
        perform { [self] in
            profile = p; wheelIsFlipped = flipped
            // A glide from the last app shouldn't carry on into one that gets its wheel untouched.
            if p.buttons.isEmpty, !p.scroll.smooth, scroller.isActive { stopScrolling() }
        }
    }

    /// Reports the next extra button pressed instead of acting on it.
    func captureNextButton(_ handler: ((Int) -> Void)?) { perform { [self] in capture = handler } }

    func setRunning(_ run: Bool, result: @escaping (Bool) -> Void) {
        perform { [self] in
            if run, tap == nil { install() }
            if !run { uninstall() }
            result(tap != nil)
        }
    }

    /// Frames are paced by the fastest connected display.
    @MainActor func attachDisplayLink() {
        let screen = NSScreen.screens.max { $0.maximumFramesPerSecond < $1.maximumFramesPerSecond }
        let link = screen?.displayLink(target: self, selector: #selector(frame(_:)))
        link?.isPaused = true
        perform { [self] in
            displayLink?.invalidate()
            displayLink = link
            link?.add(to: .current, forMode: .common)
            if scroller.isActive { startFrames() }
        }
    }

    // MARK: Event tap (input thread)

    private func install() {
        let types: [CGEventType] = [.otherMouseDown, .otherMouseUp, .otherMouseDragged, .scrollWheel]
        let mask = types.reduce(CGEventMask(0)) { $0 | (1 << $1.rawValue) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            let engine = Unmanaged<InputEngine>.fromOpaque(info!).takeUnretainedValue()
            return engine.handle(type, event) ? Unmanaged.passUnretained(event) : nil
        }
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                eventsOfInterest: mask, callback: callback,
                                userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        tapSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(runLoop, tapSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func uninstall() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let tapSource { CFRunLoopRemoveSource(runLoop, tapSource, .commonModes) }
        tap = nil; tapSource = nil
        recognizers = [:]; capture = nil
        scheduleDeadline()
        stopScrolling()
    }

    private func stopScrolling() {
        scroller.stop(); displayLink?.isPaused = true
        for p in phases.cancel() { post(dx: 0, dy: 0, phase: p) }
    }

    /// Returns false to swallow the event.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        if event.getIntegerValueField(.eventSourceUserData) == Self.ownEventMark { return true }
        if type == .scrollWheel { return handleScroll(event) }

        let button = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .otherMouseDown:
            if let capture {
                self.capture = nil
                swallowPress(button)
                capture(button)
                return false
            }
            for held in Array(recognizers.keys) where held != button {
                guard let outputs = recognizers[held]!.joined(by: button) else { continue }
                swallowPress(button)
                apply(outputs, held)
                scheduleDeadline()
                return false
            }
            if recognizers[button] == nil {
                guard let triggers = profile.buttons[button] else { return true }
                recognizers[button] = ButtonRecognizer(actions: triggers, timing: profile.timing)
            }
            apply(recognizers[button]!.down(at: now), button)
        case .otherMouseUp:
            guard recognizers[button] != nil else { return true }
            apply(recognizers[button]!.up(at: now), button)
            if recognizers[button]!.isIdle { recognizers[button] = nil }
        case .otherMouseDragged:
            guard recognizers[button]?.isDown == true else { return true }
            let dx = event.getDoubleValueField(.mouseEventDeltaX), dy = event.getDoubleValueField(.mouseEventDeltaY)
            apply(recognizers[button]!.moved(dx: dx, dy: dy), button)
        default: return true
        }
        scheduleDeadline()
        return false
    }

    /// Hides this press from apps, including the button coming up again.
    private func swallowPress(_ button: Int) {
        var r = ButtonRecognizer(available: [])
        r.swallow()
        recognizers[button] = r
    }

    private func apply(_ outputs: [ButtonRecognizer.Output], _ button: Int) {
        for output in outputs {
            switch output {
            case .trigger(let t): if let action = profile.buttons[button]?[t] { onAction?(action, button, t) }
            case .replayClick: click(button)
            }
        }
    }

    /// Clicks an extra mouse button at the pointer, without Scurry catching it again. Any thread.
    func click(_ button: Int) {
        guard let position = CGEvent(source: nil)?.location, let b = CGMouseButton(rawValue: UInt32(button)) else { return }
        for type in [CGEventType.otherMouseDown, .otherMouseUp] {
            CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: position, mouseButton: b)?.post(tap: .cgSessionEventTap)
        }
    }

    private func scheduleDeadline() {
        if let deadlineTimer { CFRunLoopTimerInvalidate(deadlineTimer) }
        deadlineTimer = nil
        guard let next = recognizers.values.compactMap(\.deadline).min() else { return }
        let wait = max(0, next - ProcessInfo.processInfo.systemUptime)
        let timer = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + wait, 0, 0, 0) { [unowned self] _ in
            let now = ProcessInfo.processInfo.systemUptime
            for button in Array(recognizers.keys) {
                apply(recognizers[button]!.fire(at: now), button)
                if recognizers[button]!.isIdle { recognizers[button] = nil }
            }
            scheduleDeadline()
        }
        deadlineTimer = timer
        CFRunLoopAddTimer(runLoop, timer, .commonModes)
    }

    // MARK: Scrolling (input thread)

    private func handleScroll(_ event: CGEvent) -> Bool {
        // Trackpads and Magic Mouse send continuous events and are left alone.
        guard event.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return true }
        func lines(_ whole: CGEventField, _ exact: CGEventField) -> Double {
            let n = event.getIntegerValueField(whole)
            return n != 0 ? Double(n) : event.getDoubleValueField(exact)
        }
        var dy = lines(.scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1)
        var dx = lines(.scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2)
        if handleWheelGesture(dx: dx, dy: dy, shift: event.flags.contains(.maskShift)) { return false }
        let s = profile.scroll
        let sign = s.reverse ? -1.0 : 1.0

        // Control + wheel is the system zoom; it needs the original wheel events.
        guard s.smooth, displayLink != nil, !event.flags.contains(.maskControl) else {
            let factor = sign * (s.smooth ? 1 : s.speed)
            if factor != 1 { scale(event, by: factor) }
            return true
        }

        scrollFlags = event.flags
        // Apps only turn Shift + wheel sideways for real wheel events, so do it here.
        if scrollFlags.contains(.maskShift) {
            if dx == 0 { dx = dy; dy = 0 }
            scrollFlags.remove(.maskShift)
        }
        lastNotch = ProcessInfo.processInfo.systemUptime
        let tuned = tuner.notch(lines: dy != 0 ? dy : dx, at: lastNotch, settings: s)
        scroller.glide = tuned.glide
        scroller.add(dx: dx * tuned.pixelsPerLine * sign, dy: dy * tuned.pixelsPerLine * sign)
        startFrames()
        return false
    }

    /// Turning the wheel while a button is held, or tilting it. Returns true if that was a gesture and not scrolling.
    private func handleWheelGesture(dx: Double, dy: Double, shift: Bool) -> Bool {
        let now = ProcessInfo.processInfo.systemUptime, way = wheelIsFlipped ? -1.0 : 1.0
        if dy != 0 {
            for held in Array(recognizers.keys) {
                guard let outputs = recognizers[held]!.scrolled(dy * way, at: now) else { continue }
                if scroller.isActive { stopScrolling() }
                apply(outputs, held)
                scheduleDeadline()
                return true
            }
        } else if dx != 0, !shift, let action = tilt.tilted(dx * way, at: now, actions: profile.tilts) {
            if let action { onAction?(action, 2, dx * way > 0 ? .tiltLeft : .tiltRight) }
            return true
        }
        return false
    }

    private func scale(_ event: CGEvent, by factor: Double) {
        let axes: [(CGEventField, CGEventField, CGEventField)] = [
            (.scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventPointDeltaAxis1),
            (.scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventPointDeltaAxis2),
        ]
        for (line, fixed, point) in axes {
            // Writing the line delta resets the other two, so read all of them first.
            let l = event.getIntegerValueField(line), f = event.getDoubleValueField(fixed), p = event.getIntegerValueField(point)
            guard l != 0 || f != 0 || p != 0 else { continue }
            let scaled = (Double(l) * factor).rounded()
            event.setIntegerValueField(line, value: Int64(scaled == 0 && l != 0 ? (Double(l) * factor > 0 ? 1 : -1) : scaled))
            event.setDoubleValueField(fixed, value: f * factor)
            event.setIntegerValueField(point, value: Int64((Double(p) * factor).rounded()))
        }
    }

    private func startFrames() {
        guard let displayLink, displayLink.isPaused else { return }
        lastFrame = 0
        displayLink.isPaused = false
    }

    @objc private func frame(_ link: CADisplayLink) {
        let dt = lastFrame == 0 ? link.targetTimestamp - link.timestamp : link.targetTimestamp - lastFrame
        lastFrame = link.targetTimestamp
        let d = scroller.step(dt: min(max(dt, 1.0 / 500), 1.0 / 20))
        let moved = d.dx != 0 || d.dy != 0
        if profile.scroll.edgeBounce {
            let now = ProcessInfo.processInfo.systemUptime
            for p in phases.frame(moved: moved, active: scroller.isActive, sinceNotch: now - lastNotch) {
                post(dx: p.carriesMotion ? d.dx : 0, dy: p.carriesMotion ? d.dy : 0, phase: p)
            }
        } else {
            for p in phases.cancel() { post(dx: 0, dy: 0, phase: p) }
            if moved { post(dx: d.dx, dy: d.dy, phase: nil) }
        }
        if !scroller.isActive, phases.isIdle { link.isPaused = true }
    }

    /// With a phase, this is what a Magic Mouse sends: a scroll event and, while touching, a matching gesture event.
    private func post(dx: Int, dy: Int, phase: ScrollPhases.Phase?) {
        guard let e = CGEvent(scrollWheelEvent2Source: source, units: .pixel, wheelCount: 2,
                              wheel1: Int32(clamping: dy), wheel2: Int32(clamping: dx), wheel3: 0) else { return }
        e.flags = scrollFlags
        if let f = phase?.fields {
            e.setIntegerValueField(.scrollWheelEventScrollPhase, value: f.scroll)
            e.setIntegerValueField(.scrollWheelEventMomentumPhase, value: f.momentum)
        }
        e.post(tap: .cgSessionEventTap)
        guard let f = phase?.fields, f.scroll != 0, let g = CGEvent(source: source), let type = CGEventType(rawValue: 29) else { return }
        g.type = type
        g.flags = scrollFlags
        // Not in Apple's headers: gesture kind (6 is scrolling), its x and y movement, and its phase.
        func set(_ field: UInt32, _ value: Double) { if let k = CGEventField(rawValue: field) { g.setDoubleValueField(k, value: value) } }
        if let kind = CGEventField(rawValue: 110), let state = CGEventField(rawValue: 132) {
            g.setIntegerValueField(kind, value: 6); g.setIntegerValueField(state, value: f.scroll)
        }
        set(116, Double(dx)); set(119, Double(dy))
        g.post(tap: .cgSessionEventTap)
    }
}
