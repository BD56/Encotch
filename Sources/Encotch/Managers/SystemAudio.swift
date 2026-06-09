import CoreAudio
import AudioToolbox

/// Accès au volume de la sortie audio par défaut (CoreAudio). Réutilisé par le
/// HUD (touches) et par la molette sur la pochette.
enum SystemAudio {
    private static func device() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        let st = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &id)
        return st == noErr ? id : nil
    }

    private static func volumeAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
    }

    private static func muteAddress() -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyMute,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain)
    }

    static func volume() -> Float {
        guard let dev = device() else { return 0 }
        var vol = Float32(0)
        var size = UInt32(MemoryLayout<Float32>.size)
        var addr = volumeAddress()
        AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &vol)
        return vol
    }

    static func setVolume(_ v: Float) {
        guard let dev = device() else { return }
        var vol = Float32(max(0, min(1, v)))
        var addr = volumeAddress()
        AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &vol)
    }

    static func isMuted() -> Bool {
        guard let dev = device() else { return false }
        var addr = muteAddress()
        guard AudioObjectHasProperty(dev, &addr) else { return false }
        var m = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &m)
        return m != 0
    }

    static func setMuted(_ muted: Bool) {
        guard let dev = device() else { return }
        var addr = muteAddress()
        guard AudioObjectHasProperty(dev, &addr) else { return }
        var m = UInt32(muted ? 1 : 0)
        AudioObjectSetPropertyData(dev, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &m)
    }

    /// Ajuste le volume d'un delta (démute si on monte). Renvoie le nouveau volume.
    @discardableResult
    static func adjust(by delta: Float) -> Float {
        if delta > 0 && isMuted() { setMuted(false) }
        let v = max(0, min(1, volume() + delta))
        setVolume(v)
        return v
    }

    @discardableResult
    static func toggleMute() -> Bool {
        let m = !isMuted()
        setMuted(m)
        return m
    }
}
