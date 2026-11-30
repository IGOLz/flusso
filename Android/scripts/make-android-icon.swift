#!/usr/bin/env swift
// Android adaptive icon for Flusso, drawn with the same design as the Mac
// icon (scripts/icon/make-icon.swift): glassy waveform bars flowing into a
// bright caret, on the blue→violet gradient.
//
// Usage (from the repo root):
//   swift Android/scripts/make-android-icon.swift
//
// Outputs (432×432 px = 108 dp at xxxhdpi), in Android/app/src/main/res/drawable-nodpi
// (FLUSSO_ICON_OUT=<dir> FLUSSO_ICON_PX=<size> render elsewhere, e.g. for store icons):
//   ic_launcher_bg.png   full-bleed gradient (the launcher masks it)
//   ic_launcher_fg.png   bars + caret, sized so the visible 72 dp matches the
//                        Mac icon body and everything stays in the 66 dp safe zone

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let scriptURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
let androidRoot = scriptURL.deletingLastPathComponent().deletingLastPathComponent()
// FLUSSO_ICON_OUT / FLUSSO_ICON_PX: render elsewhere and larger (store icons).
let env = ProcessInfo.processInfo.environment
let outDir = env["FLUSSO_ICON_OUT"].map { URL(fileURLWithPath: $0) }
    ?? androidRoot.appendingPathComponent("app/src/main/res/drawable-nodpi")

let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: srgb, components: [
        CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, a,
    ])!
}

func gradient(_ stops: [(CGFloat, CGColor)]) -> CGGradient {
    CGGradient(colorsSpace: srgb, colors: stops.map { $0.1 } as CFArray, locations: stops.map { $0.0 })!
}

func capsule(_ r: CGRect) -> CGPath {
    let rad = min(r.width, r.height) / 2
    return CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil)
}

let pixelSize = Int(env["FLUSSO_ICON_PX"] ?? "") ?? 432
/// The Mac icon body (824 of 1024) maps to the visible 72 of 108 dp.
let designScale: CGFloat = (72.0 / 108.0) / (824.0 / 1024.0)

func makeContext() -> CGContext {
    let ctx = CGContext(data: nil, width: pixelSize, height: pixelSize, bitsPerComponent: 8, bytesPerRow: 0,
                        space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.setShouldAntialias(true)
    let k = CGFloat(pixelSize) / 1024
    ctx.scaleBy(x: k, y: k)
    // Mac design space, scaled around the centre.
    ctx.translateBy(x: 512, y: 512)
    ctx.scaleBy(x: designScale, y: designScale)
    ctx.translateBy(x: -512, y: -512)
    return ctx
}

/// Device-space shadow sizes ignore the CTM.
let shadowScale = CGFloat(pixelSize) / 1024 * designScale
let fullBleed = CGRect(x: -400, y: -400, width: 1824, height: 1824)

func background() -> CGImage {
    let ctx = makeContext()
    let extend: CGGradientDrawingOptions = [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    ctx.drawLinearGradient(
        gradient([(0.00, rgb(0x8A5CFF)), (0.45, rgb(0x4F46E5)), (1.00, rgb(0x0E7BD8))]),
        start: CGPoint(x: 230, y: 924), end: CGPoint(x: 800, y: 100), options: extend)
    ctx.drawRadialGradient(
        gradient([(0, rgb(0xFF7AC8, 0.55)), (1, rgb(0xFF7AC8, 0))]),
        startCenter: CGPoint(x: 220, y: 880), startRadius: 0,
        endCenter: CGPoint(x: 220, y: 880), endRadius: 520, options: [])
    ctx.drawRadialGradient(
        gradient([(0, rgb(0x3FE0FF, 0.45)), (1, rgb(0x3FE0FF, 0))]),
        startCenter: CGPoint(x: 860, y: 150), startRadius: 0,
        endCenter: CGPoint(x: 860, y: 150), endRadius: 520, options: [])
    ctx.saveGState()
    ctx.clip(to: fullBleed)
    ctx.drawLinearGradient(
        gradient([(0, rgb(0xFFFFFF, 0.16)), (1, rgb(0xFFFFFF, 0))]),
        start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 560), options: [.drawsBeforeStartLocation])
    ctx.restoreGState()
    return ctx.makeImage()!
}

func elements() -> (bars: [CGRect], caret: CGRect) {
    let barW: CGFloat = 96, gap: CGFloat = 50, caretW: CGFloat = 64, caretGap: CGFloat = 68
    let heights: [CGFloat] = [236, 432, 312]
    let caretH: CGFloat = 528
    let total = barW * 3 + gap * 2 + caretGap + caretW
    var x = 512 - total / 2
    var bars: [CGRect] = []
    for h in heights {
        bars.append(CGRect(x: x, y: 512 - h / 2, width: barW, height: h))
        x += barW + gap
    }
    return (bars, CGRect(x: x - gap + caretGap, y: 512 - caretH / 2, width: caretW, height: caretH))
}

func foreground() -> CGImage {
    let ctx = makeContext()
    let k = shadowScale
    let (bars, caret) = elements()

    // Contact shadows, outside the shapes only.
    ctx.saveGState()
    ctx.addRect(fullBleed)
    for r in bars + [caret] { ctx.addPath(capsule(r)) }
    ctx.clip(using: .evenOdd)
    ctx.setShadow(offset: CGSize(width: 0, height: -18 * k), blur: 40 * k, color: rgb(0x14105A, 0.45))
    for r in bars + [caret] { ctx.addPath(capsule(r)) }
    ctx.setFillColor(rgb(0x000000))
    ctx.fillPath()
    ctx.restoreGState()

    // Glass bars, more solid left→right. The foreground has no tinted
    // backdrop of its own, so they are a bit more opaque than on the Mac.
    let solidity: [CGFloat] = [0.70, 0.82, 0.93]
    for (i, r) in bars.enumerated() {
        let path = capsule(r)
        let f = solidity[i]
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(
            gradient([(0.0, rgb(0xFFFFFF, f)), (1.0, rgb(0xF2F4FF, f * 0.66))]),
            start: CGPoint(x: r.midX, y: r.maxY), end: CGPoint(x: r.midX, y: r.minY), options: [])
        ctx.drawLinearGradient(
            gradient([(0, rgb(0xB9D4FF, 0)), (0.6, rgb(0xB9D4FF, 0)), (1, rgb(0x9FC2FF, 0.35))]),
            start: CGPoint(x: r.minX, y: r.midY), end: CGPoint(x: r.maxX, y: r.midY), options: [])
        let streak = CGRect(x: r.minX + r.width * 0.2, y: r.maxY - r.width * 0.25 - min(r.height * 0.45, 170),
                            width: r.width * 0.16, height: min(r.height * 0.45, 170))
        ctx.addPath(capsule(streak))
        ctx.clip()
        ctx.drawLinearGradient(
            gradient([(0, rgb(0xFFFFFF, 0.9)), (1, rgb(0xFFFFFF, 0))]),
            start: CGPoint(x: streak.midX, y: streak.maxY), end: CGPoint(x: streak.midX, y: streak.minY), options: [])
        ctx.restoreGState()

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.addPath(path)
        ctx.setLineWidth(8)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        ctx.drawLinearGradient(
            gradient([(0, rgb(0xFFFFFF, 1)), (0.45, rgb(0xFFFFFF, 0.25)), (1, rgb(0xFFFFFF, 0.55))]),
            start: CGPoint(x: r.midX, y: r.maxY), end: CGPoint(x: r.midX, y: r.minY), options: [])
        ctx.restoreGState()
    }

    // Caret: solid and luminous.
    let path = capsule(caret)
    ctx.saveGState()
    ctx.setShadow(offset: .zero, blur: 50 * k, color: rgb(0xE6F0FF, 0.6))
    ctx.addPath(path)
    ctx.setFillColor(rgb(0xFFFFFF))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([(0, rgb(0xFFFFFF)), (0.6, rgb(0xFFFFFF)), (1, rgb(0xDCE8FF))]),
        start: CGPoint(x: caret.midX, y: caret.maxY), end: CGPoint(x: caret.midX, y: caret.minY), options: [])
    ctx.restoreGState()
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, _ name: String) {
    let url = outDir.appendingPathComponent(name)
    let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, image, nil)
    precondition(CGImageDestinationFinalize(dest), "failed to write \(url.path)")
    print(url.path)
}

try FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)
writePNG(background(), "ic_launcher_bg.png")
writePNG(foreground(), "ic_launcher_fg.png")
