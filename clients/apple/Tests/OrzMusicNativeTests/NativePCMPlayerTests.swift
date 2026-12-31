import Foundation
import Testing
@testable import OrzMusicNative

#if os(macOS)
import AudioToolbox
import CoreAudio

/// macOS 27 的默认输入若是 aggregate / 虚拟设备，AVAudioEngine 的输出硬件格式会变成
/// 0ch/0Hz 并抛 -10875；播放器必须在启动前显式绑定默认输出设备。
struct NativePCMPlayerTests {
    private var midiFixture: Data {
        let bytes: [UInt8] = [
            UInt8(ascii: "M"), UInt8(ascii: "T"), UInt8(ascii: "h"), UInt8(ascii: "d"),
            0, 0, 0, 6, 0, 0, 0, 1, 0, 96,
            UInt8(ascii: "M"), UInt8(ascii: "T"), UInt8(ascii: "r"), UInt8(ascii: "k"),
            0, 0, 0, 15,
            0, 0xC0, 0,
            0, 0x90, 60, 100,
            96, 0x80, 60, 0,
            0, 0xFF, 0x2F, 0,
        ]
        return Data(bytes)
    }

    private func hasDefaultOutputDevice() -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address, 0, nil, &size, &deviceID
        )
        return status == noErr && deviceID != kAudioObjectUnknown
    }

    @Test func `macOS player starts with default output device`() throws {
        guard hasDefaultOutputDevice() else { return }
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("orz-player-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent("fixture.mid")
        try midiFixture.write(to: url)
        defer { try? FileManager.default.removeItem(at: directory) }

        let player = NativePCMPlayer()
        player.volume = 0
        var errors: [String] = []
        player.onError = { errors.append($0) }
        player.play(source: .local(path: url.path, id: "fixture", format: "mid"))
        defer { player.stop() }

        #expect(errors.isEmpty)
        #expect(player.isPlaying)
    }
}
#endif
