import AudioToolbox
import CoreAudio
import Foundation
import os
import ScurryCore

/// Where sound is going, to tell if a monitor is playing it.
enum Speaker {
    struct Output: Equatable, Sendable { var name: String, isMonitor: Bool, macOSCanChangeIt: Bool }
    private static func address(_ s: AudioObjectPropertySelector, _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    private static func number(_ id: AudioObjectID, _ s: AudioObjectPropertySelector) -> UInt32? {
        var a = address(s), v: UInt32 = 0, size = UInt32(4)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? v : nil
    }
    static func current() -> Output? {
        guard let id = number(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice), id != 0 else { return nil }
        var a = address(kAudioObjectPropertyName), name: Unmanaged<CFString>?, size = UInt32(MemoryLayout<CFString?>.size)
        guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &name) == noErr else { return nil }
        let kind = number(id, kAudioDevicePropertyTransportType)
        return Output(name: name?.takeRetainedValue() as String? ?? "", isMonitor: kind == kAudioDeviceTransportTypeHDMI || kind == kAudioDeviceTransportTypeDisplayPort, macOSCanChangeIt: canSet(id, level))
    }

    // MARK: The Mac's own volume

    struct Change: Sendable { var name: String, level: Double, isMuted: Bool }
    /// The level macOS shows for a device, whatever channels it has.
    private static let level = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    private static let mute = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)
    private static func canSet(_ id: AudioObjectID, _ a: AudioObjectPropertyAddress) -> Bool {
        var a = a, yes = DarwinBoolean(false)
        return AudioObjectHasProperty(id, &a) && AudioObjectIsPropertySettable(id, &a, &yes) == noErr && yes.boolValue
    }
    private static func volume(_ id: AudioObjectID) -> Double? {
        var a = level, v: Float32 = 0, size = UInt32(4)
        return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr ? Double(v) : nil
    }
    private static func isMuted(_ id: AudioObjectID) -> Bool {
        var a = mute, v: UInt32 = 0, size = UInt32(4)
        return AudioObjectHasProperty(id, &a) && AudioObjectGetPropertyData(id, &a, 0, nil, &size, &v) == noErr && v == 1
    }
    private static func setMuted(_ on: Bool, _ id: AudioObjectID) -> Bool {
        var a = mute, v: UInt32 = on ? 1 : 0
        return canSet(id, a) && AudioObjectSetPropertyData(id, &a, 0, nil, 4, &v) == noErr
    }
    /// Some headphones round to levels of their own. Going on from what was asked for keeps small steps from getting stuck there.
    private static let last = OSAllocatedUnfairLock(initialState: (id: AudioObjectID(0), asked: 0.0, got: -1.0))

    /// Moves the volume a step, or switches mute for nil. Returns nil if macOS can't change this device. It can be slow, so not for the main or input thread.
    static func change(up: Bool?, percent: Int) -> Change? {
        guard let id = number(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice), id != 0, let now = volume(id), canSet(id, level) else { return nil }
        let name = current()?.name ?? ""
        guard let up else {
            let on = !isMuted(id)
            return setMuted(on, id) ? Change(name: name, level: now, isMuted: on) : nil
        }
        return last.withLock { last in
            let from = last.id == id && abs(last.got - now) < 0.001 ? last.asked : now, to = LevelStep.next(from, up: up, percent: percent)
            var a = level, v = Float32(to)
            guard AudioObjectSetPropertyData(id, &a, 0, nil, 4, &v) == noErr else { return nil }
            if isMuted(id) { _ = setMuted(false, id) }
            last = (id, to, volume(id) ?? to)
            return Change(name: name, level: to, isMuted: false)
        }
    }
    /// Sets the volume from what it is now. False if macOS can't change this device.
    static func set(_ new: (Double) -> Double) -> Bool {
        guard let id = number(AudioObjectID(kAudioObjectSystemObject), kAudioHardwarePropertyDefaultOutputDevice), id != 0, let now = volume(id), canSet(id, level) else { return false }
        var a = level, v = Float32(min(max(new(now), 0), 1))
        return AudioObjectSetPropertyData(id, &a, 0, nil, 4, &v) == noErr
    }
    /// Calls back on the main thread, for as long as the app runs.
    static func watch(_ changed: @escaping @Sendable () -> Void) {
        var a = address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &a, .main) { _, _ in changed() }
    }
}
