#!/usr/bin/env swift
import AppKit
import CoreGraphics
import Foundation

guard CommandLine.arguments.count >= 2 else {
    fputs("Usage: generate-icon.swift <output-iconset-dir>\n", stderr)
    exit(1)
}

let outputDir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: outputDir, withIntermediateDirectories: true)

struct IconSpec {
    let filename: String
    let pointSize: Int
    let scale: Int
    var pixelSize: Int { pointSize * scale }
}

let specs: [IconSpec] = [
    IconSpec(filename: "icon_16x16.png", pointSize: 16, scale: 1),
    IconSpec(filename: "icon_16x16@2x.png", pointSize: 16, scale: 2),
    IconSpec(filename: "icon_32x32.png", pointSize: 32, scale: 1),
    IconSpec(filename: "icon_32x32@2x.png", pointSize: 32, scale: 2),
    IconSpec(filename: "icon_128x128.png", pointSize: 128, scale: 1),
    IconSpec(filename: "icon_128x128@2x.png", pointSize: 128, scale: 2),
    IconSpec(filename: "icon_256x256.png", pointSize: 256, scale: 1),
    IconSpec(filename: "icon_256x256@2x.png", pointSize: 256, scale: 2),
    IconSpec(filename: "icon_512x512.png", pointSize: 512, scale: 1),
    IconSpec(filename: "icon_512x512@2x.png", pointSize: 512, scale: 2)
]

func renderIcon(spec: IconSpec) -> Data? {
    let pixelSize = spec.pixelSize
    let size = CGFloat(pixelSize)
    guard let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    ) else {
        return nil
    }
    rep.size = NSSize(width: CGFloat(spec.pointSize), height: CGFloat(spec.pointSize))

    guard let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    let invScale = 1.0 / CGFloat(spec.scale)
    cg.scaleBy(x: invScale, y: invScale)

    cg.clear(CGRect(x: 0, y: 0, width: size, height: size))

    // macOS squircle tile with standard inset
    let inset = size * 0.08
    let tileRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
    let cornerRadius = tileRect.width * 0.225
    let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: cornerRadius, yRadius: cornerRadius)

    cg.saveGState()
    tilePath.addClip()

    let colors = [
        NSColor(calibratedRed: 0.16, green: 0.21, blue: 0.30, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.10, green: 0.13, blue: 0.20, alpha: 1.0).cgColor
    ] as CFArray
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: colors, locations: [0.0, 1.0]) {
        cg.drawLinearGradient(
            gradient,
            start: CGPoint(x: tileRect.midX, y: tileRect.maxY),
            end: CGPoint(x: tileRect.midX, y: tileRect.minY),
            options: []
        )
    }

    // Subtle top rim sheen
    NSColor.white.withAlphaComponent(0.14).setStroke()
    tilePath.lineWidth = max(1, size * 0.015)
    tilePath.stroke()
    cg.restoreGState()

    // Draw crisp symmetrical paperclip loop centered in the tile
    let clipRect = tileRect.insetBy(dx: tileRect.width * 0.20, dy: tileRect.height * 0.15)
    let w = clipRect.width
    let h = clipRect.height
    let ox = clipRect.minX
    let oy = clipRect.minY

    let clipPath = NSBezierPath()
    clipPath.lineCapStyle = .round
    clipPath.lineJoinStyle = .round
    clipPath.lineWidth = max(1.4, size * 0.046)

    // Flip Y coordinates relative to SwiftUI path so the outer bottom curve sits at the bottom
    func pt(_ nx: CGFloat, _ ny: CGFloat) -> CGPoint {
        CGPoint(x: ox + w * nx, y: oy + h * (1.0 - ny))
    }

    clipPath.move(to: pt(0.24, 0.34))
    clipPath.line(to: pt(0.24, 0.72))
    clipPath.curve(to: pt(0.78, 0.72), controlPoint1: pt(0.24, 0.96), controlPoint2: pt(0.78, 0.96))
    clipPath.line(to: pt(0.78, 0.24))
    clipPath.curve(to: pt(0.39, 0.24), controlPoint1: pt(0.78, 0.04), controlPoint2: pt(0.39, 0.04))
    clipPath.line(to: pt(0.39, 0.65))
    clipPath.curve(to: pt(0.63, 0.65), controlPoint1: pt(0.39, 0.78), controlPoint2: pt(0.63, 0.78))
    clipPath.line(to: pt(0.63, 0.38))

    NSColor(calibratedWhite: 0.95, alpha: 1.0).setStroke()
    clipPath.stroke()

    // Crisp expressive eyes for icons >= 32px
    if pixelSize >= 32 {
        let eyeW = size * 0.068
        let eyeH = size * 0.092
        let eyeOffset = size * 0.068
        let eyeCenterY = oy + h * 0.60
        let centerX = ox + w * 0.52

        for sign in [-1.0, 1.0] {
            let ex = centerX + CGFloat(sign) * eyeOffset
            let scleraRect = CGRect(
                x: ex - eyeW * 0.65,
                y: eyeCenterY - eyeH * 0.65,
                width: eyeW * 1.30,
                height: eyeH * 1.30
            )
            NSColor(calibratedRed: 0.12, green: 0.16, blue: 0.24, alpha: 1.0).setFill()
            NSBezierPath(ovalIn: scleraRect.insetBy(dx: -size * 0.012, dy: -size * 0.012)).fill()

            NSColor.white.setFill()
            NSBezierPath(ovalIn: scleraRect).fill()

            let pupilW = eyeW * 0.62
            let pupilH = eyeH * 0.64
            let pupilRect = CGRect(
                x: ex - pupilW * 0.5 + size * 0.006,
                y: eyeCenterY - pupilH * 0.5 + size * 0.008,
                width: pupilW,
                height: pupilH
            )
            NSColor(calibratedRed: 0.14, green: 0.44, blue: 0.92, alpha: 1.0).setFill()
            NSBezierPath(ovalIn: pupilRect).fill()
        }
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

for spec in specs {
    guard let data = renderIcon(spec: spec) else {
        fputs("Failed to render \(spec.filename)\n", stderr)
        exit(1)
    }
    try data.write(to: outputDir.appendingPathComponent(spec.filename), options: .atomic)
}
