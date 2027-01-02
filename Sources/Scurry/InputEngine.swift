import AppKit
import ScurryCore

/// Intercepts wheel and extra-button events. All state lives on one dedicated thread, so
/// drawing the settings window can never delay the mouse. Left click, right click and the
/// keyboard are not in the event mask: this class never sees them.
final class InputEngine: NSObject, @unchecked Sendable {
    /// Marks events we post ourselves, so we do not process them again.
    static let ownEventMark: Int64 = 0x4D_4143_4D4F

    var onAction: ((Action, Int, Trigger) -> Void)?
    /// The wheel turned with the zoom key held. True is closer.
    var onZoom: ((Bool) -> Void)?
    /// Letting go now would snap here. nil means no longer.
    var onAim: ((SnapPosition?) -> Void)?
    /// What to show while a button is held still. nil puts it away.
    var onGuide: ((GestureHint?) -> Void)?
    private var guide: GestureHint?
    /// Used instead of the real scrolling settings while the pointer is over a sample.
    private var trial: ScrollSettings?
    let mice = MouseFinder()

    private var runLoop: CFRunLoop!
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var settings = InputSettings()
    private let windows = WindowLocator()
    private var recognizers: [Int: ButtonRecognizer] = [:]
    /// What each held button does, settled when it's pressed so that changing app halfway makes no difference.
    private struct Press { var actions: [Trigger: Action], held: ModifierSet, holdsPointer = false }
    private var presses: [Int: Press] = [:]
    /// Buttons held down that macOS doesn't know about, so it can't say whether they still are.
    private var outside = Set<Int>()
    private var lost = LostButtons()
    private var pointerTimer: CFRunLoopTimer?
    private let pointer = PointerHold(lock: { point in
        CGWarpMouseCursorPosition(point)
        // Reconnecting first skips the pause macOS makes after moving the pointer.
        CGAssociateMouseAndMouseCursorPosition(1); CGAssociateMouseAndMouseCursorPosition(0)
    }, unlock: { point in
        CGWarpMouseCursorPosition(point)
        CGAssociateMouseAndMouseCursorPosition(1)
    })
    private var deadlineTimer: CFRunLoopTimer?
    private var scroller = SmoothScroller()
    private var tuner = WheelTuner()
    private var tilt = TiltRecognizer()
    private var zoomSteps = WheelSteps()
    /// The app being scrolled, kept until the wheel rests. nil if there's no window there.
    private var scrollApp: String?
    private var scrollWindow: Int?
    private var scrollPoint = CGPoint.zero
    private var scrollTurn = 0, lastWheel = -Double.infinity
    /// Waiting to hear which window that really was.
    private var isLooking = false
    /// What a glide was started with. If any of it changes, the glide ends.
    private var glide = (keys: ModifierSet(), point: CGPoint.zero, version: 0)
    private static let wheelRest = 0.25
    private var phases = ScrollPhases()
    private var lastNotch = 0.0
    private var stretches = true
    private var scrollFlags: CGEventFlags = []
    private var displayLink: CADisplayLink?
    private var lastFrame: CFTimeInterval = 0
    private var capture: ((Int) -> Void)?
    private lazy var swipe: SpaceSwipe = {
        let s = SpaceSwipe(source: source)
        s.jump = { [weak self] right in self?.onAction?(.system(right ? .spaceRight : .spaceLeft), -4, .click) }
        return s
    }()
    private var swiping: Int?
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

    func setSettings(_ s: InputSettings) {
        perform { [self] in
            settings = s
            if s.scrollingNeedsApp || s.buttonsNeedApp { windows.refresh() }
            // A glide from the last app shouldn't carry on into one that gets its wheel untouched.
            if s.front().isOff, scroller.isActive { stopScrolling() }
        }
    }

    /// Windows move without telling us, so look again now and then while the wheel is in use. Its first turn looks by itself.
    func refreshWindows() { perform { [self] in if tap != nil, settings.scrollingNeedsApp, ProcessInfo.processInfo.systemUptime - lastWheel < 30 { windows.refresh() } } }

    /// For when a button may come up without Scurry hearing of it: the Mac sleeps, or a mouse is unplugged.
    func forgetButtons() { perform { [self] in forgetPresses() } }

    /// For quitting: hands the mouse back before returning, even if the input thread is busy.
    func shutDown() {
        let done = DispatchSemaphore(value: 0)
        perform { [self] in uninstall(); done.signal() }
        _ = done.wait(timeout: .now() + 0.3)
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    /// Scrolls everything with these settings until called with nil.
    func trySettings(_ s: ScrollSettings?) {
        perform { [self] in
            guard s != trial else { return }
            trial = s
            if scroller.isActive { stopScrolling() }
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
        forgetPresses()
        recognizers = [:]; presses = [:]; capture = nil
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
            // A button may have come up unseen.
            forgetPresses()
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return true
        }
        if event.getIntegerValueField(.eventSourceUserData) == Self.ownEventMark { return true }
        if type == .scrollWheel { return handleScroll(event) }

        let button = Int(event.getIntegerValueField(.mouseEventButtonNumber))
        let now = ProcessInfo.processInfo.systemUptime
        switch type {
        case .otherMouseDown:
            checkPresses()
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
            let keys = ModifierSet(flags: event.flags.rawValue)
            // With other keys held it's a different press, not the second half of a double-click.
            if let r = recognizers[button], !r.isDown, presses[button]?.held != keys {
                apply(recognizers[button]!.fire(at: .infinity), button)
                recognizers[button] = nil
            }
            if recognizers[button] == nil {
                let mouse = mice.mouse(for: event), under = settings.buttonsNeedApp ? windows.window(at: event.location)?.app : nil
                if settings.buttonsNeedApp { windows.refresh() }
                guard let actions = settings.actions(for: button, held: keys, over: under, mouse: mouse) else { scheduleDeadline(); return true }
                presses[button] = Press(actions: actions, held: keys)
                recognizers[button] = ButtonRecognizer(actions: actions, timing: settings.front(mouse).timing)
            }
            pointer.pressed(at: event.location)
            apply(recognizers[button]!.down(at: now), button)
            checkPresses()
        case .otherMouseUp:
            guard recognizers[button] != nil else { return true }
            presses[button]?.holdsPointer = false
            freePointer()
            if swiping == button { swiping = nil; swipe.end(at: now) }
            apply(recognizers[button]!.up(at: now), button)
            if recognizers[button]!.isIdle { recognizers[button] = nil }
        case .otherMouseDragged:
            guard recognizers[button]?.isDown == true else { return true }
            let dx = event.getDoubleValueField(.mouseEventDeltaX), dy = event.getDoubleValueField(.mouseEventDeltaY)
            let outputs = recognizers[button]!.moved(dx: dx, dy: dy)
            holdPointer(button, outputs, at: event.location, now)
            if swiping == button { swipe.move(dx: dx, at: now) } else { apply(slides(outputs, button, dx, now), button) }
        default: return true
        }
        scheduleDeadline()
        return false
    }

    /// Lets go of every button held down, without doing anything. A click waiting to become a double-click still counts.
    private func forgetPresses() {
        for (button, r) in recognizers where r.isDown { forget(button) }
        if swiping != nil { swiping = nil; swipe.cancel() }
        freePointer()
        scheduleDeadline()
    }
    private func forget(_ button: Int) {
        if swiping == button { swiping = nil; swipe.cancel() }
        if recognizers[button]?.isDragging == true { onAim?(nil) }
        recognizers[button] = nil; presses[button] = nil
    }

    /// Forgets buttons that came up unseen, which would otherwise keep the wheel for themselves.
    private func checkPresses() {
        let held = Set(recognizers.filter { $0.value.isDown }.keys).subtracting(outside)
        let gone = lost.check(held) { CGMouseButton(rawValue: UInt32($0)).map { CGEventSource.buttonState(.hidSystemState, button: $0) } ?? false }
        guard !gone.isEmpty else { return }
        gone.forEach(forget)
        freePointer()
        scheduleDeadline()
    }

    /// A drag that would jump to another Space starts to move there with the hand instead.
    private func slides(_ outputs: [ButtonRecognizer.Output], _ button: Int, _ dx: Double, _ now: Double) -> [ButtonRecognizer.Output] {
        guard settings.spacesFollow, swiping == nil, let press = presses[button], SpaceSwipe.works else { return outputs }
        for case .trigger(let t) in outputs where t == .dragLeft || t == .dragRight {
            let wants: SystemAction = t == .dragLeft ? .spaceRight : .spaceLeft
            guard press.actions[t] == .system(wants) else { continue }
            swiping = button
            swipe.begin(dx: dx, at: now)
            return outputs.filter { $0 != .trigger(t) }
        }
        return outputs
    }

    /// Presses a button that macOS doesn't know about, such as the gesture button on a Logitech mouse. Any thread.
    func press(_ button: Int, isDown: Bool) {
        perform { [self] in
            guard tap != nil, let here = CGEvent(source: nil) else { return }
            let now = ProcessInfo.processInfo.systemUptime, keys = ModifierSet(flags: here.flags.rawValue)
            if isDown {
                if let capture { self.capture = nil; capture(button); return }
                if let r = recognizers[button], !r.isDown, presses[button]?.held != keys { apply(recognizers[button]!.fire(at: .infinity), button); recognizers[button] = nil }
                if recognizers[button] == nil {
                    guard let actions = settings.actions(for: button, held: keys, over: nil, mouse: nil) else { return }
                    presses[button] = Press(actions: actions, held: keys)
                    recognizers[button] = ButtonRecognizer(actions: actions, timing: settings.front(nil).timing)
                }
                outside.insert(button)
                apply(recognizers[button]!.down(at: now), button)
            } else {
                outside.remove(button)
                guard recognizers[button]?.isDown == true else { return }
                if swiping == button { swiping = nil; swipe.end(at: now) }
                apply(recognizers[button]!.up(at: now), button)
                if recognizers[button]!.isIdle { recognizers[button] = nil }
            }
            scheduleDeadline()
        }
    }
    /// The hand moved while that button was down. The mouse sends this to Scurry and not to the pointer.
    func move(_ button: Int, dx: Double, dy: Double) {
        perform { [self] in
            guard recognizers[button]?.isDown == true else { return }
            let now = ProcessInfo.processInfo.systemUptime, outputs = recognizers[button]!.moved(dx: dx, dy: dy)
            if swiping == button { swipe.move(dx: dx, at: now) } else { apply(slides(outputs, button, dx, now), button) }
            scheduleDeadline()
        }
    }

    /// Hides this press from apps, including the button coming up again.
    private func swallowPress(_ button: Int) {
        var r = ButtonRecognizer(available: [])
        r.swallow()
        recognizers[button] = r
        presses[button] = nil
    }

    /// Keeps the pointer still from the moment a drag does something.
    private func holdPointer(_ button: Int, _ outputs: [ButtonRecognizer.Output], at point: CGPoint, _ now: Double) {
        guard settings.holdsPointer, recognizers[button]!.isDragging, let press = presses[button] else { return }
        if !press.holdsPointer {
            guard outputs.contains(where: {
                switch $0 {
                case .trigger(let t): (press.actions[t] ?? .disabled) != .disabled
                case .aim(let t): t != nil
                case .replayClick: false
                }
            }) else { return }
            presses[button]!.holdsPointer = true
        }
        pointer.dragged(to: point, at: now)
        guard pointer.isHeld, pointerTimer == nil else { return }
        // Lets go even if the button never comes up, for example because the mouse was unplugged.
        let timer = CFRunLoopTimerCreateWithHandler(nil, CFAbsoluteTimeGetCurrent() + 0.5, 0.5, 0, 0) { [unowned self] _ in
            pointer.check(at: ProcessInfo.processInfo.systemUptime)
            if !pointer.isHeld { freePointer() }
        }
        pointerTimer = timer
        CFRunLoopAddTimer(runLoop, timer, .commonModes)
    }
    private func freePointer() {
        pointer.release()
        if let pointerTimer { CFRunLoopTimerInvalidate(pointerTimer) }
        pointerTimer = nil
    }

    private func apply(_ outputs: [ButtonRecognizer.Output], _ button: Int) {
        for output in outputs {
            switch output {
            case .trigger(let t): if let action = presses[button]?.actions[t] { onAction?(action, button, t) }
            case .replayClick: click(button)
            case .aim(let t):
                if let t, case .snap(let p) = presses[button]?.actions[t] { onAim?(p) } else { onAim?(nil) }
            }
        }
    }

    /// Clicks an extra mouse button at the pointer, without Scurry catching it again. Any thread.
    /// `flags` replaces the keys being held.
    func click(_ button: Int, flags: CGEventFlags? = nil) {
        // Not one macOS has.
        guard button != LogitechSettings.button else { return }
        guard let position = CGEvent(source: nil)?.location, let b = CGMouseButton(rawValue: UInt32(button)) else { return }
        for type in [CGEventType.otherMouseDown, .otherMouseUp] {
            let e = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: position, mouseButton: b)
            if let flags { e?.flags = flags }
            e?.post(tap: .cgSessionEventTap)
        }
    }

    private func scheduleDeadline() {
        if let deadlineTimer { CFRunLoopTimerInvalidate(deadlineTimer) }
        deadlineTimer = nil
        updateGuide()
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

    /// Every change to a button ends up here, so the guide can't be left behind.
    private func updateGuide() {
        var now: GestureHint?
        if let (button, r) = recognizers.first(where: { $0.value.isGuiding }), let press = presses[button] {
            now = GestureHint(button: button, actions: press.actions, leaning: r.leaning)
        }
        guard now != guide else { return }
        guide = now
        onGuide?(now)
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
        let now = ProcessInfo.processInfo.systemUptime, keys = ModifierSet(flags: event.flags.rawValue)
        let mouse = mice.mouse(for: event)
        findScrolledApp(at: event.location, now)
        if handleWheelGesture(dx: dx, dy: dy, keys: keys, mouse, now) { return false }
        var profile = settings.scrolling(over: scrollApp, mouse: mouse)
        if profile.isOff {
            if scroller.isActive { stopScrolling() }
            return true
        }
        if let trial { profile.scroll = trial }
        // Control + wheel is the system zoom; it needs the original wheel events.
        guard var plan = settings.wheelKeys.plan(held: keys, settings: profile.scroll) else {
            func factor(_ s: ScrollSettings) -> Double { (s.reverse ? -1 : 1) * (s.smooth ? 1 : s.speed) }
            scale(event, x: factor(profile.scroll.going(sideways: true)), y: factor(profile.scroll))
            return true
        }
        if plan.zooms {
            if canZoom {
                if scroller.isActive || !phases.isIdle { stopScrolling() }
                let turn = (dy != 0 ? dy : dx) * (settings.flipped ? -1 : 1)
                if turn != 0, zoomSteps.turn(turn, at: now, repeats: true) { onZoom?(turn > 0) }
                return false
            }
            // Zooming would happen in the app in front instead, so scroll this one.
            if let key = settings.wheelKeys[.zoom] { plan.used.subtract(key.set) }
        }
        let s = plan.settings
        var flags = event.flags
        flags.remove(CGEventFlags(rawValue: plan.used.flags))

        guard s.smooth, displayLink != nil else {
            // For a real wheel event, apps turn Shift + wheel sideways themselves.
            if plan.sideways { flags.insert(.maskShift) }
            if flags != event.flags { event.flags = flags }
            func factor(sideways: Bool) -> Double { let d = s.going(sideways: sideways); return (d.reverse ? -1 : 1) * d.speed }
            scale(event, x: factor(sideways: true), y: factor(sideways: plan.sideways))
            return true
        }

        scrollFlags = flags
        // Ours aren't real wheel events, so do it here.
        if plan.sideways, dx == 0 { dx = dy; dy = 0 }
        lastNotch = now
        stretches = s.edgeBounce
        let across = s.going(sideways: true), main = dy != 0 ? s : across
        let tuned = tuner.notch(lines: dy != 0 ? dy : dx, at: lastNotch, settings: main)
        if dy != 0 { scroller.glide = tuned.glide } else { scroller.glideX = tuned.glide }
        func pixels(_ d: ScrollSettings) -> Double { tuned.pixelsPerLine / max(main.speed, 0.01) * d.speed * (d.reverse ? -1 : 1) }
        scroller.add(dx: dx * pixels(across), dy: dy * pixels(s))
        let state = CGEvent(source: nil)
        glide = (ModifierSet(flags: state?.flags.rawValue ?? 0), event.location, windows.version)
        startFrames()
        return false
    }

    /// Settles which app is being scrolled when the wheel starts turning. The first notch uses the latest known windows,
    /// and a fresh look, which takes about a millisecond, puts it right before the next.
    private func findScrolledApp(at point: CGPoint, _ now: Double) {
        defer { lastWheel = now }
        let rested = now - lastWheel > Self.wheelRest
        guard rested || (point != scrollPoint && !isLooking) else { return }
        scrollPoint = point
        let found = windows.window(at: point)
        guard rested || found?.id != scrollWindow else { return }
        // Whatever was left over belongs to the window it started in.
        if scroller.isActive, found?.id != scrollWindow { stopScrolling() }
        scrollApp = found?.app; scrollWindow = found?.id
        scrollTurn += 1; isLooking = true
        windows.refresh { [self, turn = scrollTurn] in
            perform { [self] in
                guard turn == scrollTurn else { return }
                let found = windows.window(at: point)
                scrollApp = found?.app; scrollWindow = found?.id
                isLooking = false; glide.version = windows.version
            }
        }
    }

    /// A glide stays in its own window, and ends if a key goes down or up, which would change what it means.
    private var glideIsOver: Bool {
        guard let now = CGEvent(source: nil) else { return false }
        if ModifierSet(flags: now.flags.rawValue) != glide.keys { return true }
        let point = now.location, version = windows.version
        guard !isLooking, point != glide.point || version != glide.version else { return false }
        glide.point = point; glide.version = version
        return windows.window(at: point)?.id != scrollWindow
    }

    /// Zooming presses a shortcut, which only the app in front gets. Scurry's own window has nothing to zoom.
    private var canZoom: Bool {
        settings.frontApp != Bundle.main.bundleIdentifier && (scrollApp == nil || scrollApp == settings.frontApp)
    }

    /// Turning the wheel while a button is held, or tilting it. Returns true if that was a gesture and not scrolling.
    private func handleWheelGesture(dx: Double, dy: Double, keys: ModifierSet, _ mouse: MouseID?, _ now: Double) -> Bool {
        let way = settings.flipped ? -1.0 : 1.0
        if !recognizers.isEmpty { checkPresses() }
        if dy != 0 {
            for held in Array(recognizers.keys) {
                guard let outputs = recognizers[held]!.scrolled(dy * way, at: now) else { continue }
                if scroller.isActive { stopScrolling() }
                apply(outputs, held)
                scheduleDeadline()
                return true
            }
        } else if dx != 0, !keys.contains(.shift), let action = tilt.tilted(dx * way, at: now, actions: settings.tilts(held: keys, over: scrollApp, mouse: mouse)) {
            if let action { onAction?(action, 2, dx * way > 0 ? .tiltLeft : .tiltRight) }
            return true
        }
        return false
    }

    private func scale(_ event: CGEvent, x: Double, y: Double) {
        let axes: [(CGEventField, CGEventField, CGEventField, Double)] = [
            (.scrollWheelEventDeltaAxis1, .scrollWheelEventFixedPtDeltaAxis1, .scrollWheelEventPointDeltaAxis1, y),
            (.scrollWheelEventDeltaAxis2, .scrollWheelEventFixedPtDeltaAxis2, .scrollWheelEventPointDeltaAxis2, x),
        ]
        for (line, fixed, point, factor) in axes where factor != 1 {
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
        if scroller.isActive, glideIsOver { stopScrolling(); return }
        let dt = lastFrame == 0 ? link.targetTimestamp - link.timestamp : link.targetTimestamp - lastFrame
        lastFrame = link.targetTimestamp
        let d = scroller.step(dt: min(max(dt, 1.0 / 500), 1.0 / 20))
        let moved = d.dx != 0 || d.dy != 0
        if stretches {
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
