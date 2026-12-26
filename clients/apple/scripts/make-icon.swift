#!/usr/bin/env swift
// 生成 Apple 客户端图标（PNG + macOS icns）。
//
//   xcrun swift scripts/make-icon.swift
//
// 产物提交在 Resources/Assets.xcassets/AppIcon.appiconset/（PNG）与 Resources/AppIcon/（icns），
// bundle.sh 只做编译/拷贝，
// 所以构建机不需要跑这个脚本（也就不用把渲染依赖带进 CI）。
//
// 设计要求（对齐 Resources/Public/brand/orz-logo.svg）：
//   · 满幅近黑底（#0B0D0C），不透明、不带圆角 —— iOS/macOS 自己会裁；
//   · 中间暖白圆环 + 薄荷五柱，环内一段很淡的薄荷径向光。
import AppKit
import CoreGraphics
import Foundation

// PNG 进 asset catalog（iOS 需要 Assets.car），.icns 仍留在 Resources/AppIcon（macOS）。
let resourcesDir = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    .appendingPathComponent("Resources")
let outputDir = resourcesDir.appendingPathComponent("AppIcon")
let catalogIconDir = resourcesDir
    .appendingPathComponent("Assets.xcassets/AppIcon.appiconset")
try? FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)
try? FileManager.default.createDirectory(at: catalogIconDir, withIntermediateDirectories: true)

let background = CGColor(srgbRed: 0x0B / 255, green: 0x0D / 255, blue: 0x0C / 255, alpha: 1)
let warmWhite = CGColor(srgbRed: 0xF4 / 255, green: 0xF2 / 255, blue: 0xEA / 255, alpha: 1)
let mint = CGColor(srgbRed: 0x39 / 255, green: 0xE5 / 255, blue: 0x8C / 255, alpha: 1)

/// 五根柱子相对环直径的高度（与 OrzMark 的比例一致）。
let barHeights: [CGFloat] = [0.34, 0.62, 0.46, 0.74, 0.30]

func renderIcon(size: Int) -> CGImage? {
    let side = CGFloat(size)
    let space = CGColorSpaceCreateDeviceRGB()
    guard let context = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
    ) else { return nil }

    // 背景
    context.setFillColor(background)
    context.fill(CGRect(x: 0, y: 0, width: side, height: side))

    // 环内薄荷光晕（很淡，避免小尺寸下糊成一团）
    if let glow = CGGradient(
        colorsSpace: space,
        colors: [
            CGColor(srgbRed: 0x39 / 255, green: 0xE5 / 255, blue: 0x8C / 255, alpha: 0.16),
            CGColor(srgbRed: 0x39 / 255, green: 0xE5 / 255, blue: 0x8C / 255, alpha: 0.0)
        ] as CFArray,
        locations: [0, 1]
    ) {
        context.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: side * 0.5, y: side * 0.54), startRadius: 0,
            endCenter: CGPoint(x: side * 0.5, y: side * 0.54), endRadius: side * 0.52,
            options: []
        )
    }

    // 圆环
    let ringSide = side * 0.60
    let ringRect = CGRect(
        x: (side - ringSide) / 2,
        y: (side - ringSide) / 2,
        width: ringSide,
        height: ringSide
    )
    context.setStrokeColor(warmWhite)
    context.setLineWidth(ringSide * 0.085)
    context.strokeEllipse(in: ringRect.insetBy(dx: ringSide * 0.0425, dy: ringSide * 0.0425))

    // 五根薄荷柱（在环内居中排布）
    let barWidth = ringSide * 0.075
    let gap = ringSide * 0.055
    let totalWidth = barWidth * CGFloat(barHeights.count) + gap * CGFloat(barHeights.count - 1)
    var x = (side - totalWidth) / 2
    for height in barHeights {
        let barHeight = ringSide * height
        let rect = CGRect(x: x, y: (side - barHeight) / 2, width: barWidth, height: barHeight)
        context.setFillColor(mint)
        context.addPath(CGPath(roundedRect: rect, cornerWidth: barWidth / 2, cornerHeight: barWidth / 2, transform: nil))
        context.fillPath()
        x += barWidth + gap
    }

    return context.makeImage()
}

func writePNG(_ image: CGImage, to url: URL) throws {
    let rep = NSBitmapImageRep(cgImage: image)
    guard let data = rep.representation(using: .png, properties: [:]) else {
        throw NSError(domain: "icon", code: 1)
    }
    try data.write(to: url)
}

// iOS 需要的尺寸（name, pixels）：文件名后缀与 Info.plist 里的 base name 对应。
let variants: [(String, Int)] = [
    ("AppIcon60x60@2x", 120),
    ("AppIcon60x60@3x", 180),
    ("AppIcon40x40@2x", 80),
    ("AppIcon40x40@3x", 120),
    ("AppIcon29x29@2x", 58),
    ("AppIcon29x29@3x", 87),
    ("AppIcon76x76@2x~ipad", 152),
    ("AppIcon83.5x83.5@2x~ipad", 167),
    ("AppIcon-1024", 1024)
]

for (name, size) in variants {
    guard let image = renderIcon(size: size) else { fatalError("render failed: \(name)") }
    try writePNG(image, to: catalogIconDir.appendingPathComponent("\(name).png"))
    print("wrote \(name).png (\(size)px)")
}

// macOS .icns（含 16…1024，iconutil 要求 iconset 目录结构）
let iconset = outputDir.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
let macSizes: [(Int, Int)] = [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)]
for (points, scale) in macSizes {
    let pixels = points * scale
    let suffix = scale == 1 ? "" : "@2x"
    guard let image = renderIcon(size: pixels) else { fatalError("render failed: \(pixels)") }
    try writePNG(image, to: iconset.appendingPathComponent("icon_\(points)x\(points)\(suffix).png"))
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", outputDir.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print("wrote AppIcon.icns")
