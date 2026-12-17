#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

let args = CommandLine.arguments
let outDir = args.count > 1 ? args[1] : "."
let pngPath = "\(outDir)/AppIcon_1024.png"
let iconsetPath = "\(outDir)/AppIcon.iconset"
let icnsPath = "\(outDir)/AppIcon.icns"

func renderMiroIcon(size: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    let nsCtx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = nsCtx
    let ctx = nsCtx.cgContext

    let scale = CGFloat(size) / 1024.0
    ctx.scaleBy(x: scale, y: scale)
    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    let cs = CGColorSpaceCreateDeviceRGB()

    // 1. macOS 标准 Squircle 底板 (824x824 居中, r=186)
    let cardRect = CGRect(x: 100, y: 100, width: 824, height: 824)
    let cardPath = CGPath(roundedRect: cardRect, cornerWidth: 186, cornerHeight: 186, transform: nil)

    // 柔和环境投影
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 0, height: -20),
        blur: 40,
        color: CGColor(red: 0.08, green: 0.14, blue: 0.28, alpha: 0.24)
    )
    ctx.addPath(cardPath)
    ctx.setFillColor(CGColor(red: 0.94, green: 0.96, blue: 0.99, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    // 2. 裁剪进底板，绘制通透银白冷玻璃渐变底
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.clip()

    let baseGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.97, green: 0.985, blue: 1.0, alpha: 1.0),
            CGColor(red: 0.90, green: 0.935, blue: 0.985, alpha: 1.0),
            CGColor(red: 0.83, green: 0.885, blue: 0.965, alpha: 1.0)
        ] as CFArray,
        locations: [0.0, 0.56, 1.0]
    )!
    ctx.drawLinearGradient(baseGrad, start: CGPoint(x: 240, y: 924), end: CGPoint(x: 784, y: 100), options: [])

    // 左侧柔和冰川蓝底光漫射
    let leftAmbient = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.30, green: 0.72, blue: 1.0, alpha: 0.24),
            CGColor(red: 0.30, green: 0.72, blue: 1.0, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        leftAmbient,
        startCenter: CGPoint(x: 350, y: 530), startRadius: 0,
        endCenter: CGPoint(x: 350, y: 530), endRadius: 430,
        options: [.drawsBeforeStartLocation]
    )

    // 右侧柔和淡紫银光漫射
    let rightAmbient = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.64, green: 0.56, blue: 1.0, alpha: 0.16),
            CGColor(red: 0.64, green: 0.56, blue: 1.0, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        rightAmbient,
        startCenter: CGPoint(x: 700, y: 480), startRadius: 0,
        endCenter: CGPoint(x: 700, y: 480), endRadius: 380,
        options: [.drawsBeforeStartLocation]
    )

    // 3. 定义水平交叠的两枚液态圆镜
    let radius: CGFloat = 224
    let leftCenter = CGPoint(x: 416, y: 512)
    let rightCenter = CGPoint(x: 608, y: 512)

    let leftCircle = CGPath(
        ellipseIn: CGRect(x: leftCenter.x - radius, y: leftCenter.y - radius, width: radius * 2, height: radius * 2),
        transform: nil
    )
    let rightCircle = CGPath(
        ellipseIn: CGRect(x: rightCenter.x - radius, y: rightCenter.y - radius, width: radius * 2, height: radius * 2),
        transform: nil
    )

    // 左圆镜：柔和染色液态蓝宝石圆镜
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: -6, height: -22),
        blur: 42,
        color: CGColor(red: 0.12, green: 0.44, blue: 0.90, alpha: 0.34)
    )
    ctx.addPath(leftCircle)
    ctx.setFillColor(CGColor(red: 0.18, green: 0.56, blue: 0.98, alpha: 1.0))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(leftCircle)
    ctx.clip()
    let leftLensGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 0.28, green: 0.84, blue: 1.0, alpha: 1.0),
            CGColor(red: 0.16, green: 0.54, blue: 0.98, alpha: 1.0),
            CGColor(red: 0.32, green: 0.38, blue: 0.92, alpha: 1.0)
        ] as CFArray,
        locations: [0.0, 0.52, 1.0]
    )!
    ctx.drawLinearGradient(
        leftLensGrad,
        start: CGPoint(x: leftCenter.x - 160, y: leftCenter.y + 210),
        end: CGPoint(x: leftCenter.x + 170, y: leftCenter.y - 210),
        options: []
    )
    // 左圆顶部弧形镜面高光
    let leftSheen = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.45),
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawRadialGradient(
        leftSheen,
        startCenter: CGPoint(x: leftCenter.x - 75, y: leftCenter.y + 135), startRadius: 0,
        endCenter: CGPoint(x: leftCenter.x - 50, y: leftCenter.y + 95), endRadius: 210,
        options: [.drawsBeforeStartLocation]
    )
    ctx.restoreGState()

    // 左圆边缘柔白描边
    ctx.saveGState()
    ctx.addPath(leftCircle)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.52))
    ctx.setLineWidth(4.5)
    ctx.strokePath()
    ctx.restoreGState()

    // 右圆镜：高通透液态玻璃透镜（增加细微冷银厚度与折射投影，亮底上轮廓同样立体）
    ctx.saveGState()
    ctx.setShadow(
        offset: CGSize(width: 10, height: -22),
        blur: 38,
        color: CGColor(red: 0.16, green: 0.28, blue: 0.52, alpha: 0.24)
    )
    ctx.addPath(rightCircle)
    ctx.setFillColor(CGColor(red: 0.90, green: 0.94, blue: 1.0, alpha: 0.56))
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.addPath(rightCircle)
    ctx.clip()

    let rightLensGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.88),
            CGColor(red: 0.89, green: 0.94, blue: 1.0, alpha: 0.58),
            CGColor(red: 0.72, green: 0.82, blue: 0.96, alpha: 0.46)
        ] as CFArray,
        locations: [0.0, 0.52, 1.0]
    )!
    ctx.drawLinearGradient(
        rightLensGrad,
        start: CGPoint(x: rightCenter.x - 100, y: rightCenter.y + 220),
        end: CGPoint(x: rightCenter.x + 150, y: rightCenter.y - 210),
        options: []
    )

    // 4. 交叠月牙光核：双透镜交集区域呈现清冽明亮的液态折射聚焦光
    ctx.saveGState()
    ctx.addPath(leftCircle)
    ctx.clip()

    let intersectionGrad = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.94),
            CGColor(red: 0.72, green: 0.95, blue: 1.0, alpha: 0.78),
            CGColor(red: 0.42, green: 0.78, blue: 1.0, alpha: 0.52)
        ] as CFArray,
        locations: [0.0, 0.52, 1.0]
    )!
    ctx.drawRadialGradient(
        intersectionGrad,
        startCenter: CGPoint(x: 512, y: 540), startRadius: 0,
        endCenter: CGPoint(x: 512, y: 512), endRadius: 215,
        options: [.drawsBeforeStartLocation]
    )

    // 交汇区域内缘一抹清冽高光带
    let arcGlow = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.65),
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(
        arcGlow,
        start: CGPoint(x: 470, y: 710),
        end: CGPoint(x: 550, y: 420),
        options: []
    )
    ctx.restoreGState()
    ctx.restoreGState()

    // 右圆镜外圈锐利液态玻璃亮边
    ctx.saveGState()
    ctx.addPath(rightCircle)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.92))
    ctx.setLineWidth(5.5)
    ctx.strokePath()
    ctx.restoreGState()

    // 顶部整板轻微镜面反光
    let topSheen = CGGradient(
        colorsSpace: cs,
        colors: [
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.36),
            CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
        ] as CFArray,
        locations: [0.0, 1.0]
    )!
    ctx.drawLinearGradient(topSheen, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 690), options: [])

    ctx.restoreGState()

    // 5. 底板外圈玻璃高光内描边
    ctx.saveGState()
    ctx.addPath(cardPath)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.82))
    ctx.setLineWidth(5.0)
    ctx.strokePath()
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

let fm = FileManager.default
try? fm.removeItem(atPath: iconsetPath)
try fm.createDirectory(atPath: iconsetPath, withIntermediateDirectories: true)

let fullRep = renderMiroIcon(size: 1024)
try fullRep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: pngPath))

let sizes: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (filename, px) in sizes {
    let rep = renderMiroIcon(size: px)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: URL(fileURLWithPath: "\(iconsetPath)/\(filename)"))
}

let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", iconsetPath, "-o", icnsPath]
try proc.run()
proc.waitUntilExit()

if proc.terminationStatus == 0 {
    try? fm.removeItem(atPath: iconsetPath)
    print("Generated \(icnsPath)")
} else {
    fputs("iconutil failed with status \(proc.terminationStatus)\n", stderr)
    exit(1)
}
