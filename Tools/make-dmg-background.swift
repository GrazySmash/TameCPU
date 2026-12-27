// TameCPU, an unofficial fork of AppPolice
// Copyright (c) 2026 GrazySmash
// SPDX-License-Identifier: GPL-2.0-only
//
// Draws the background of the disk image window (600 x 400 points).
// Usage: swift Tools/make-dmg-background.swift <output.png> <scale>

import AppKit

let scale = CGFloat(Double(CommandLine.arguments[2])!)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let g = CGContext(data: nil, width: Int(600 * scale), height: Int(400 * scale), bitsPerComponent: 8, bytesPerRow: 0,
                  space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
g.scaleBy(x: scale, y: scale)

func color(_ r: CGFloat, _ gr: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
	CGColor(colorSpace: space, components: [r, gr, b, a])!
}
func gradient(_ a: CGColor, _ b: CGColor) -> CGGradient {
	CGGradient(colorsSpace: space, colors: [a, b] as CFArray, locations: [0, 1])!
}
func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ r: CGFloat, _ gr: CGFloat, _ b: CGFloat, _ a: CGFloat) {
	let c = CGPoint(x: x, y: y)
	g.drawRadialGradient(gradient(color(r, gr, b, a), color(r, gr, b, 0)), startCenter: c, startRadius: 0, endCenter: c, endRadius: radius, options: [])
}

// Light on purpose: Finder draws the icon names in black over a picture
g.drawLinearGradient(gradient(color(0.93, 0.91, 1), color(0.88, 0.94, 1)), start: CGPoint(x: 0, y: 400), end: CGPoint(x: 600, y: 0), options: [])
glow(560, 380, 300, 1, 0.55, 0.82, 0.38)
glow(40, 20, 300, 0.30, 0.80, 1, 0.38)
glow(80, 390, 260, 0.55, 0.38, 1, 0.28)

NSGraphicsContext.current = NSGraphicsContext(cgContext: g, flipped: false)
let title = NSAttributedString(string: "TameCPU", attributes: [
	.font: NSFont.systemFont(ofSize: 26, weight: .bold), .foregroundColor: NSColor(red: 0.20, green: 0.12, blue: 0.48, alpha: 1)])
title.draw(at: NSPoint(x: 300 - title.size().width / 2, y: 338))

// Arrow from the app to Applications; the icons are centred 190 points below the top
let y: CGFloat = 210
g.setLineCap(.round); g.setLineJoin(.round); g.setLineWidth(7)
g.move(to: CGPoint(x: 254, y: y)); g.addLine(to: CGPoint(x: 342, y: y))
g.move(to: CGPoint(x: 322, y: y + 21)); g.addLine(to: CGPoint(x: 343, y: y)); g.addLine(to: CGPoint(x: 322, y: y - 21))
g.replacePathWithStrokedPath(); g.clip()
g.drawLinearGradient(gradient(color(0.25, 0.75, 1), color(0.52, 0.30, 0.95)), start: CGPoint(x: 254, y: y), end: CGPoint(x: 343, y: y), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])

try! NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!
	.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
