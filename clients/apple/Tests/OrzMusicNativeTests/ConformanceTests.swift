#if os(macOS)
import CryptoKit
import Foundation
import Testing
@testable import OrzMusicNative

/// 手动跨端 conformance 门禁：用 upstream v1.4.0 的 macOS 报告比对 Apple 二进制的
/// **逐字节 PCM 哈希**。fixture 不提交仓库；默认跳过，见 `tools/conformance-apple.sh`。
struct ConformanceTests {
    private static let fixtures = ProcessInfo.processInfo.environment["ORZ_CONFORMANCE_FIXTURES"]
    private static let expected = ProcessInfo.processInfo.environment["ORZ_CONFORMANCE_EXPECTED"]

    @Test(.enabled(if: fixtures != nil && expected != nil))
    func `Apple PCM matches upstream v1.4.0 report`() throws {
        let fixtureRoot = URL(fileURLWithPath: try #require(Self.fixtures))
        let expectedRoot = URL(fileURLWithPath: try #require(Self.expected))
        var reports = try FileManager.default.contentsOfDirectory(
            at: expectedRoot,
            includingPropertiesForKeys: nil
        )
        .filter { $0.pathExtension == "json" && $0.lastPathComponent != "index.json" }
        .sorted { $0.lastPathComponent < $1.lastPathComponent }
        if let only = ProcessInfo.processInfo.environment["ORZ_CONFORMANCE_FORMAT"] {
            reports = reports.filter { $0.deletingPathExtension().lastPathComponent == only }
        }

        #expect(!reports.isEmpty)
        for reportURL in reports {
            let report = try JSONSerialization.jsonObject(with: Data(contentsOf: reportURL)) as? [String: Any]
            let format = try #require(report?["format"] as? String)
            guard let expectedPCM = report?["pcm"] as? [String: Any],
                  let expectedFrames = (expectedPCM["frames"] as? NSNumber)?.uint64Value else {
                // thx 在 pinned corpus 里没有 fixture；upstream 也是 skipped。
                continue
            }

            let directory = fixtureRoot.appendingPathComponent(format)
            guard let fixture = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil
            ).first else {
                // thx 在 pinned corpus 里没有 fixture；upstream 也是 skipped。
                continue
            }

            let decoder = try OrzNativeDecoder(data: Data(contentsOf: fixture), format: format)
            let pcm = try Self.render(decoder, frames: Int(expectedFrames))
            let actual = try Self.summarize(pcm, channels: decoder.info.channels)

            #expect(actual.frames == Int(expectedFrames), "\(format): frames")

            // SID 的 sidplayfp 在源码构建与 XCFramework 之间有 FP 漂移；
            // upstream manifest 给 sid 的 tolerance 是 0.001，比较 checkpoint 而不是哈希。
            if format == "sid" {
                let expectedCheckpoints = expectedPCM["checkpoints"] as? [[NSNumber]] ?? []
                let actualCheckpoints = actual.checkpoints
                #expect(actualCheckpoints.count >= expectedCheckpoints.count, "\(format): checkpoints")
                for (index, expectedPoint) in expectedCheckpoints.enumerated() where index < actualCheckpoints.count {
                    let actualPoint = actualCheckpoints[index]
                    let maxDelta = zip(actualPoint, expectedPoint)
                        .map { abs(Double($0) - $1.doubleValue) }
                        .max() ?? 0
                    #expect(maxDelta <= 0.001, "\(format): checkpoint \(index) drift \(maxDelta)")
                }
            } else {
                #expect(actual.floatSHA == expectedPCM["floatSha256"] as? String, "\(format): float SHA-256")
                #expect(actual.int16SHA == expectedPCM["int16Sha256"] as? String, "\(format): int16 SHA-256")
            }

            if let expectedSeek = report?["seek"] as? [String: Any],
               (expectedSeek["status"] as? NSNumber)?.intValue == 0,
               let seekPCM = expectedSeek["pcm"] as? [String: Any],
               let seekFrames = (seekPCM["frames"] as? NSNumber)?.uint64Value,
               let position = (expectedSeek["positionMs"] as? NSNumber)?.uint64Value {
                try decoder.seek(toMilliseconds: position)
                let after = try Self.render(decoder, frames: Int(seekFrames))
                let seekActual = try Self.summarize(after, channels: decoder.info.channels)
                if format != "mo3" {
                    #expect(seekActual.floatSHA == seekPCM["floatSha256"] as? String, "\(format): seek float SHA-256")
                    #expect(seekActual.int16SHA == seekPCM["int16Sha256"] as? String, "\(format): seek int16 SHA-256")
                }
            }
        }
    }

    private static func render(_ decoder: OrzNativeDecoder, frames: Int) throws -> [Float] {
        var output: [Float] = []
        output.reserveCapacity(frames * decoder.info.channels)
        while output.count / decoder.info.channels < frames {
            let remaining = frames - output.count / decoder.info.channels
            let chunk = try decoder.render(maxFrames: min(2048, remaining))
            if chunk.isEmpty { break }
            output.append(contentsOf: chunk)
        }
        return output
    }

    private static func summarize(
        _ pcm: [Float],
        channels: Int
    ) throws -> (frames: Int, floatSHA: String, int16SHA: String, checkpoints: [[Float]]) {
        var floatBytes = Data()
        var int16Bytes = Data()
        floatBytes.reserveCapacity(pcm.count * 4)
        int16Bytes.reserveCapacity(pcm.count * 2)

        for value in pcm {
            var bits = value.bitPattern.littleEndian
            withUnsafeBytes(of: &bits) { floatBytes.append(contentsOf: $0) }

            let clamped = min(max(value, -1.0), 1.0)
            let rounded = (clamped * 32767.0).rounded(.toNearestOrEven)
            let sample = Int16(clamping: Int32(rounded))
            var little = sample.littleEndian
            withUnsafeBytes(of: &little) { int16Bytes.append(contentsOf: $0) }
        }

        let frames = pcm.count / max(1, channels)
        var checkpoints: [[Float]] = []
        var offset = 0
        while offset + 4 <= pcm.count, checkpoints.count < 8 {
            checkpoints.append(Array(pcm[offset..<(offset + 4)]))
            offset += 4096 * channels
        }

        return (
            frames,
            SHA256.hash(data: floatBytes).map { String(format: "%02x", $0) }.joined(),
            SHA256.hash(data: int16Bytes).map { String(format: "%02x", $0) }.joined(),
            checkpoints
        )
    }
}
#endif
