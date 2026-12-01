// swift-tools-version: 6.0
import PackageDescription

// OrzMusic 的 Apple 客户端（iOS / macOS）。
//
// 分层与 OrzGeeker/OrzMusic 的 Android 客户端保持一致：
//   OrzMusicCore（平台无关：DTO / Transport 契约 / 队列 / 策略 / 清单）
//   OrzMusic（SwiftUI + URLSession + AVPlayer + AVAudioEngine）
//
// 解码核心 OrzAudioCore v1.6.0 full（ABI 1.1）已接入；原生格式走流式 PCM，见 README。
let package = Package(
    name: "OrzMusic",
    platforms: [
        // 使用 iOS/macOS 26 的 Liquid Glass 与 NavigationSplitView / sheet 布局（新应用，不背旧系统包袱）。
        .macOS("26.0"),
        .iOS("26.0"),
    ],
    products: [
        .library(name: "OrzMusicCore", targets: ["OrzMusicCore"]),
        .executable(name: "OrzMusic", targets: ["OrzMusic"]),
    ],
    targets: [
        .target(name: "OrzMusicCore"),

        // Apple full profile（23 格式）由 upstream 发布；zip 内含 modulemap + metadata + licenses。
        // 锁 v1.6.0 的 SHA-256；升级时同时更新版本、checksum 与 THIRD_PARTY_NOTICES。
        .binaryTarget(
            name: "OrzAudioCore",
            url: "https://github.com/OrzGeeker/OrzAudioCore/releases/download/v1.6.0/OrzAudioCore-1.6.0-apple-full.xcframework.zip",
            checksum: "1817d7453e1634b16a969c5e480930655548a4487820020a5bdafdd5c3876428"
        ),

        // Streaming wrapper vendored from the pinned OrzAudioCore artifact
        // (Sources/OrzAudioCoreStream there; sync with
        // scripts/update-orz-audio-core-stream.sh). It imports the C module.
        .target(
            name: "OrzAudioCoreStream",
            dependencies: ["OrzAudioCore"]
        ),

        .target(
            name: "OrzMusicNative",
            dependencies: ["OrzMusicCore", "OrzAudioCore", "OrzAudioCoreStream"]
        ),

        .executableTarget(
            name: "OrzMusic",
            dependencies: ["OrzMusicCore", "OrzMusicNative"],
            linkerSettings: [
                .linkedLibrary("z"),
                .linkedLibrary("c++"),
            ]
        ),

        .testTarget(
            name: "OrzMusicCoreTests",
            dependencies: ["OrzMusicCore"]
        ),

        .testTarget(
            name: "OrzMusicNativeTests",
            dependencies: ["OrzMusicNative"],
            linkerSettings: [
                .linkedLibrary("z"),
                .linkedLibrary("c++"),
            ]
        ),
    ],
    // 与仓库其他工程一致：Swift 5 语言模式，避免 UI/AVFoundation 适配层的严格并发摩擦。
    swiftLanguageModes: [.v5]
)
