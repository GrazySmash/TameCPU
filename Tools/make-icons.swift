// TameCPU, an unofficial fork of AppPolice
// Copyright (c) 2026 GrazySmash
// SPDX-License-Identifier: GPL-2.0-only
//
// Draws the app icon and the menu bar icon.
// Usage: swift Tools/make-icons.swift <output folder>

import AppKit

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Resources"
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
	CGColor(colorSpace: space, components: [CGFloat(hex >> 16 & 255) / 255, CGFloat(hex >> 8 & 255) / 255, CGFloat(hex & 255) / 255, alpha])!
}
func gradient(_ colors: [CGColor], _ stops: [CGFloat]) -> CGGradient {
	CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
}
func rounded(_ center: CGPoint, _ side: CGFloat, _ radius: CGFloat) -> CGPath {
	NSBezierPath.continuous(CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side), radius)
}
extension NSBezierPath {
	/// Superellipse-like corners: a longer, softer curve than a circular arc
	static func continuous(_ r: CGRect, _ radius: CGFloat) -> CGPath {
		let path = CGMutablePath()
		let k = min(radius * 1.45, r.width / 2), c = k * 0.30
		let (x0, x1, y0, y1) = (r.minX, r.maxX, r.minY, r.maxY)
		path.move(to: CGPoint(x: x0 + k, y: y0))
		path.addLine(to: CGPoint(x: x1 - k, y: y0))
		path.addCurve(to: CGPoint(x: x1, y: y0 + k), control1: CGPoint(x: x1 - c, y: y0), control2: CGPoint(x: x1, y: y0 + c))
		path.addLine(to: CGPoint(x: x1, y: y1 - k))
		path.addCurve(to: CGPoint(x: x1 - k, y: y1), control1: CGPoint(x: x1, y: y1 - c), control2: CGPoint(x: x1 - c, y: y1))
		path.addLine(to: CGPoint(x: x0 + k, y: y1))
		path.addCurve(to: CGPoint(x: x0, y: y1 - k), control1: CGPoint(x: x0 + c, y: y1), control2: CGPoint(x: x0, y: y1 - c))
		path.addLine(to: CGPoint(x: x0, y: y0 + k))
		path.addCurve(to: CGPoint(x: x0 + k, y: y0), control1: CGPoint(x: x0, y: y0 + c), control2: CGPoint(x: x0 + c, y: y0))
		path.closeSubpath()
		return path
	}
}

// The gauge is open at the bottom. Angles in degrees, counterclockwise from the right.
let gaugeStart: CGFloat = 225, gaugeEnd: CGFloat = -45, gaugeKnob: CGFloat = 62
func arc(_ c: CGPoint, _ r: CGFloat, _ from: CGFloat, _ to: CGFloat) -> CGPath {
	let p = CGMutablePath()
	p.addArc(center: c, radius: r, startAngle: from * .pi / 180, endAngle: to * .pi / 180, clockwise: true)
	return p
}
func point(_ c: CGPoint, _ r: CGFloat, _ angle: CGFloat) -> CGPoint {
	CGPoint(x: c.x + r * cos(angle * .pi / 180), y: c.y + r * sin(angle * .pi / 180))
}

func render(_ pixels: Int, _ units: CGFloat, _ file: String, _ draw: (CGContext) -> Void) {
	let g = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
	                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
	g.interpolationQuality = .high
	g.scaleBy(x: CGFloat(pixels) / units, y: CGFloat(pixels) / units)
	draw(g)
	let png = NSBitmapImageRep(cgImage: g.makeImage()!).representation(using: .png, properties: [:])!
	try! png.write(to: URL(fileURLWithPath: "\(out)/\(file)"))
}

/// 1024-unit canvas with the standard 824-unit icon body. Small sizes get bolder shapes.
func appIcon(_ g: CGContext, small: Bool) {
	let scale = CGFloat(g.width) / 1024		// shadows ignore the transform
	let c = CGPoint(x: 512, y: 512)
	let body = rounded(c, 824, 186)

	g.saveGState()
	g.setShadow(offset: CGSize(width: 0, height: -10 * scale), blur: 24 * scale, color: color(0x000000, 0.35))
	g.addPath(body); g.setFillColor(color(0x2A1B6B)); g.fillPath()
	g.restoreGState()

	g.saveGState()
	g.addPath(body); g.clip()
	g.drawLinearGradient(gradient([color(0x8E5BFF), color(0x5A35E0), color(0x25157A)], [0, 0.45, 1]),
	                     start: CGPoint(x: 330, y: 924), end: CGPoint(x: 700, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
	g.drawRadialGradient(gradient([color(0xFF6FC8, 0.75), color(0xFF6FC8, 0)], [0, 1]),
	                     startCenter: CGPoint(x: 850, y: 860), startRadius: 0, endCenter: CGPoint(x: 850, y: 860), endRadius: 560, options: [])
	g.drawRadialGradient(gradient([color(0x35C8FF, 0.55), color(0x35C8FF, 0)], [0, 1]),
	                     startCenter: CGPoint(x: 170, y: 180), startRadius: 0, endCenter: CGPoint(x: 170, y: 180), endRadius: 520, options: [])
	g.restoreGState()

	let radius: CGFloat = 262, width: CGFloat = small ? 96 : 78
	let center = CGPoint(x: 512, y: 488)
	g.setLineCap(.round)

	// Glass track
	g.setLineWidth(width)
	g.addPath(arc(center, radius, gaugeStart, gaugeEnd)); g.setStrokeColor(color(0xFFFFFF, small ? 0.30 : 0.20)); g.strokePath()
	if !small {
		g.saveGState()
		g.addPath(arc(center, radius, gaugeStart, gaugeEnd).copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1))
		g.clip()
		g.addPath(arc(center, radius, gaugeStart, gaugeEnd).copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1))
		g.setLineWidth(5); g.setStrokeColor(color(0xFFFFFF, 0.28)); g.strokePath()
		g.restoreGState()
	}

	// Allowed load, up to the limiter
	g.saveGState()
	g.addPath(arc(center, radius, gaugeStart, gaugeKnob).copy(strokingWithWidth: width, lineCap: .round, lineJoin: .round, miterLimit: 1))
	g.clip()
	g.drawLinearGradient(gradient([color(0x4FE3FF), color(0xB9F5FF), color(0xFFFFFF)], [0, 0.6, 1]),
	                     start: CGPoint(x: 270, y: 300), end: CGPoint(x: 640, y: 760), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
	g.restoreGState()

	// Limiter knob, the same as the slider knob in the panel
	let knob = point(center, radius, gaugeKnob), kr: CGFloat = small ? 88 : 76
	let knobRect = CGRect(x: knob.x - kr, y: knob.y - kr, width: kr * 2, height: kr * 2)
	g.saveGState()
	g.setShadow(offset: CGSize(width: 0, height: -8 * scale), blur: 26 * scale, color: color(0x14084D, 0.6))
	g.addEllipse(in: knobRect); g.setFillColor(color(0xFFFFFF)); g.fillPath()
	g.restoreGState()
	g.saveGState()
	g.addEllipse(in: knobRect); g.clip()
	g.drawLinearGradient(gradient([color(0xFFFFFF), color(0xDCD8FF)], [0, 1]),
	                     start: CGPoint(x: knob.x, y: knobRect.maxY), end: CGPoint(x: knob.x, y: knobRect.minY), options: [])
	g.restoreGState()

	// Processor core
	let side: CGFloat = small ? 210 : 188
	let core = rounded(center, side, 46)
	if !small {
		g.setLineWidth(22); g.setStrokeColor(color(0xFFFFFF, 0.92))
		for offset in [-46, 0, 46] as [CGFloat] {
			for (dx, dy) in [(0, 1), (0, -1), (1, 0), (-1, 0)] as [(CGFloat, CGFloat)] {
				let base = CGPoint(x: center.x + dx * 100 + (dx == 0 ? offset : 0), y: center.y + dy * 100 + (dy == 0 ? offset : 0))
				g.move(to: base); g.addLine(to: CGPoint(x: base.x + dx * 28, y: base.y + dy * 28))
			}
		}
		g.strokePath()
	}
	g.saveGState()
	g.setShadow(offset: CGSize(width: 0, height: -6 * scale), blur: 20 * scale, color: color(0x14084D, 0.45))
	g.addPath(core); g.setFillColor(color(0xFFFFFF)); g.fillPath()
	g.restoreGState()
	if !small {
		g.addPath(rounded(center, 92, 24)); g.setFillColor(color(0x5A35E0)); g.fillPath()
	}

	// Light edge of the glass body
	g.saveGState()
	g.addPath(body); g.clip()
	g.addPath(body.copy(strokingWithWidth: 12, lineCap: .round, lineJoin: .round, miterLimit: 1)); g.clip()
	g.drawLinearGradient(gradient([color(0xFFFFFF, 0.65), color(0xFFFFFF, 0.08), color(0xFFFFFF, 0.30)], [0, 0.55, 1]),
	                     start: CGPoint(x: 300, y: 924), end: CGPoint(x: 720, y: 100), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
	g.restoreGState()
}

/// 18-point template image: only the alpha channel matters
func menuIcon(_ g: CGContext) {
	let c = CGPoint(x: 9, y: 8.3), radius: CGFloat = 6.4
	g.setLineCap(.round)
	g.setLineWidth(1.8)
	g.setStrokeColor(color(0, 1)); g.addPath(arc(c, radius, gaugeStart, gaugeEnd)); g.strokePath()
	// A gap around the knob keeps it readable
	let k = point(c, radius, gaugeKnob)
	g.setBlendMode(.clear); g.fillEllipse(in: CGRect(x: k.x - 3.5, y: k.y - 3.5, width: 7, height: 7))
	g.setBlendMode(.normal); g.setFillColor(color(0, 1))
	g.fillEllipse(in: CGRect(x: k.x - 2.4, y: k.y - 2.4, width: 4.8, height: 4.8))
	g.addPath(rounded(c, 4.6, 1.2)); g.fillPath()
}

try! FileManager.default.createDirectory(atPath: "\(out)/AppIcon.iconset", withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
	for factor in [1, 2] {
		let pixels = size * factor
		render(pixels, 1024, "AppIcon.iconset/icon_\(size)x\(size)\(factor == 2 ? "@2x" : "").png") { appIcon($0, small: pixels <= 32) }
	}
}
render(18, 18, "status_icon.png", menuIcon)
render(36, 18, "status_icon@2x.png", menuIcon)
