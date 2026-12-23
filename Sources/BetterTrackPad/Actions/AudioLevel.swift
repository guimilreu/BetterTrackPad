import CoreAudio
import AudioToolbox

/// Volume da saída de som ou do microfone em uso.
struct AudioLevel {
    let selector: AudioObjectPropertySelector
    let scope: AudioObjectPropertyScope

    static let output = AudioLevel(selector: kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioDevicePropertyScopeOutput)
    static let input = AudioLevel(selector: kAudioHardwarePropertyDefaultInputDevice, scope: kAudioDevicePropertyScopeInput)

    private var device: AudioDeviceID? {
        var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var id = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return id
    }

    private func read<T: BitwiseCopyable>(_ property: AudioObjectPropertySelector, _ initial: T) -> T? {
        guard let device else { return nil }
        var address = AudioObjectPropertyAddress(mSelector: property, mScope: scope, mElement: kAudioObjectPropertyElementMain)
        var value = initial, size = UInt32(MemoryLayout<T>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    @discardableResult private func write<T: BitwiseCopyable>(_ property: AudioObjectPropertySelector, _ value: T) -> Bool {
        guard let device else { return false }
        var address = AudioObjectPropertyAddress(mSelector: property, mScope: scope, mElement: kAudioObjectPropertyElementMain), value = value
        var settable = DarwinBoolean(false)
        guard AudioObjectIsPropertySettable(device, &address, &settable) == noErr, settable.boolValue else { return false }
        return AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    /// `nil` em saídas sem controle de volume, como alguns monitores.
    var volume: Double? {
        read(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float32(0)).map(Double.init)
    }

    var isMuted: Bool { read(kAudioDevicePropertyMute, UInt32(0)) == 1 }

    func set(_ volume: Double) {
        write(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float32(volume))
        if isMuted, volume > 0 { write(kAudioDevicePropertyMute, UInt32(0)) }
    }

    func toggleMute() { write(kAudioDevicePropertyMute, UInt32(isMuted ? 0 : 1)) }
}
