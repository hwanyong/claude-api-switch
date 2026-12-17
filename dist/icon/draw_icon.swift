// Draws the app icon into an .iconset folder: the ten PNGs iconutil -c icns reads.
// Usage: swift dist/icon/draw_icon.swift <path>/AppIcon.iconset
// dist/build_app.sh runs it on every build; the PNGs and the .icns are not committed.
//
// The picture is a rotary selector switch: a knob whose pointer picks one of three
// lamps. The lamps stand for the three kinds of backend the app switches a Claude Code
// session between, in the menu bar's own colors (UIApp.swift setIcon): official API
// (neutral), Console (blue), local model server (green). The pointer rests on the green
// lamp. No text, no SF Symbol, no third-party mark.
//
// Geometry follows the macOS app icon grid: a 1024 canvas, an 824 body centered on it,
// corner radius 185, a soft shadow under the body. Every size is drawn from the same
// vector paths scaled down, so the small sizes are not resampled bitmaps.

import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let canvas: CGFloat = 1024

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: alpha)
}

func linearGradient(_ top: UInt32, _ bottom: UInt32) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
               colors: [rgb(top), rgb(bottom)] as CFArray,
               locations: [0, 1])!
}

// Points are in the 1024 canvas, y up (CoreGraphics' own orientation).
let knobCenter = CGPoint(x: 512, y: 430)
let knobRadius: CGFloat = 210
let lampOrbit: CGFloat = 340
let lampRadius: CGFloat = 62

struct Lamp {
    let degrees: CGFloat
    let color: UInt32
}

let lamps = [
    Lamp(degrees: 150, color: 0xE4E7EC),  // official API
    Lamp(degrees: 90, color: 0x3B82F6),   // Console
    Lamp(degrees: 30, color: 0x34C759),   // local model server
]
let selectedLamp = lamps[2]

func point(degrees: CGFloat, distance: CGFloat) -> CGPoint {
    let radians = degrees * .pi / 180
    return CGPoint(x: knobCenter.x + cos(radians) * distance,
                   y: knobCenter.y + sin(radians) * distance)
}

func circle(_ center: CGPoint, _ radius: CGFloat) -> CGRect {
    CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
}

func drawIcon(in context: CGContext) {
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let bodyPath = CGPath(roundedRect: body, cornerWidth: 185, cornerHeight: 185, transform: nil)

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: rgb(0x000000, 0.35))
    context.addPath(bodyPath)
    context.setFillColor(rgb(0x262C38))
    context.fillPath()
    context.restoreGState()

    context.saveGState()
    context.addPath(bodyPath)
    context.clip()
    context.drawLinearGradient(linearGradient(0x3D4657, 0x1C212B),
                               start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
    context.restoreGState()

    // A halo behind the selected lamp marks which one the pointer picks.
    let selectedCenter = point(degrees: selectedLamp.degrees, distance: lampOrbit)
    context.setFillColor(rgb(selectedLamp.color, 0.30))
    context.fillEllipse(in: circle(selectedCenter, lampRadius + 26))
    for lamp in lamps {
        context.setFillColor(rgb(lamp.color))
        context.fillEllipse(in: circle(point(degrees: lamp.degrees, distance: lampOrbit), lampRadius))
    }

    context.saveGState()
    context.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(0x000000, 0.45))
    context.setFillColor(rgb(0xD5D9DF))
    context.fillEllipse(in: circle(knobCenter, knobRadius))
    context.restoreGState()

    context.saveGState()
    context.addEllipse(in: circle(knobCenter, knobRadius))
    context.clip()
    context.drawLinearGradient(linearGradient(0xF7F8FA, 0xBFC5CE),
                               start: CGPoint(x: knobCenter.x, y: knobCenter.y + knobRadius),
                               end: CGPoint(x: knobCenter.x, y: knobCenter.y - knobRadius), options: [])
    context.restoreGState()

    context.setStrokeColor(rgb(0x1C212B))
    context.setLineWidth(60)
    context.setLineCap(.round)
    context.move(to: point(degrees: selectedLamp.degrees, distance: 10))
    context.addLine(to: point(degrees: selectedLamp.degrees, distance: knobRadius - 52))
    context.strokePath()
}

func writePNG(pixels: Int, to url: URL) throws {
    guard let context = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.featureUnsupported) }
    let scale = CGFloat(pixels) / canvas
    context.scaleBy(x: scale, y: scale)
    drawIcon(in: context)
    guard let image = context.makeImage(),
          let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

let arguments = CommandLine.arguments
guard arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: swift draw_icon.swift <path>/AppIcon.iconset\n".utf8))
    exit(64)
}
let iconset = URL(fileURLWithPath: arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
// iconutil's names: icon_<points>x<points>.png and icon_<points>x<points>@2x.png.
for points in [16, 32, 128, 256, 512] {
    try writePNG(pixels: points, to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
    try writePNG(pixels: points * 2, to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
}
