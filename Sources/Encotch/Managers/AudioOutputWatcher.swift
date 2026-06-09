import CoreAudio
import AudioToolbox
import Foundation

/// Surveille le périphérique de SORTIE audio par défaut (CoreAudio). Quand la
/// sortie bascule vers un appareil Bluetooth (AirPods/casque), c'est qu'il vient
/// d'être MIS (détection intra-auriculaire d'Apple bascule l'audio dessus) →
/// signal bien plus pertinent que la simple connexion Bluetooth.
final class AudioOutputWatcher {
    /// (nom du périphérique, est-Bluetooth) à chaque changement de sortie par défaut.
    var onOutputChanged: ((String, Bool) -> Void)?

    private var lastDeviceID: AudioDeviceID = 0
    private var listenerBlock: AudioObjectPropertyListenerBlock?

    private var defaultOutputAddr = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain)

    func start() {
        // État initial : on mémorise la sortie courante SANS notifier (pas de
        // pilule au lancement).
        lastDeviceID = currentOutputDevice() ?? 0
        let block: AudioObjectPropertyListenerBlock = { [weak self] _, _ in
            self?.handleChange()
        }
        listenerBlock = block
        AudioObjectAddPropertyListenerBlock(
            AudioObjectID(kAudioObjectSystemObject), &defaultOutputAddr, DispatchQueue.main, block)
    }

    private func handleChange() {
        guard let dev = currentOutputDevice(), dev != lastDeviceID else { return }
        lastDeviceID = dev
        let name = deviceName(dev) ?? "Sortie audio"
        onOutputChanged?(name, isBluetooth(dev))
    }

    private func currentOutputDevice() -> AudioDeviceID? {
        var id = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let st = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject), &defaultOutputAddr, 0, nil, &size, &id)
        return st == noErr ? id : nil
    }

    private func deviceName(_ dev: AudioDeviceID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let st = withUnsafeMutablePointer(to: &name) {
            AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, $0)
        }
        guard st == noErr, let cf = name?.takeRetainedValue() else { return nil }
        return cf as String
    }

    private func isBluetooth(_ dev: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain)
        var transport = UInt32(0)
        var size = UInt32(MemoryLayout<UInt32>.size)
        let st = AudioObjectGetPropertyData(dev, &addr, 0, nil, &size, &transport)
        guard st == noErr else { return false }
        return transport == kAudioDeviceTransportTypeBluetooth
            || transport == kAudioDeviceTransportTypeBluetoothLE
    }
}
