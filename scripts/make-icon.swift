// Renders the Contrail app icon (1024×1024 PNG) with Core Graphics.
// Original artwork, not an SF Symbol: Apple's SF Symbols license forbids their use in app icons.
// Usage: swift scripts/make-icon.swift Assets/AppIcon.png
import AppKit

let S: CGFloat = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.png"
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0,
                    space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
// Work top-left origin, y down.
ctx.translateBy(x: 0, y: S); ctx.scaleBy(x: 1, y: -1)

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(colorSpace: cs, components: [r / 255, g / 255, b / 255, a])!
}

// macOS icon grid: 824pt rounded square centred on a 1024 canvas, with a soft drop shadow.
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = CGPath(roundedRect: tile, cornerWidth: 185, cornerHeight: 185, transform: nil)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 12), blur: 28, color: rgb(0, 0, 0, 0.35))
ctx.addPath(tilePath); ctx.setFillColor(rgb(20, 60, 140)); ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(tilePath); ctx.clip()

// High-altitude sky: deep navy at the top fading to bright cerulean near the horizon.
let sky = CGGradient(colorsSpace: cs, colors: [rgb(10, 32, 92), rgb(28, 92, 190), rgb(110, 180, 240)] as CFArray,
                     locations: [0, 0.55, 1])!
ctx.drawLinearGradient(sky, start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])

// Faint sun glow in the lower right, where the contrails come from.
let glow = CGGradient(colorsSpace: cs, colors: [rgb(255, 236, 200, 0.45), rgb(255, 236, 200, 0)] as CFArray,
                      locations: [0, 1])!
ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 880, y: 900), startRadius: 0,
                       endCenter: CGPoint(x: 880, y: 900), endRadius: 520, options: [])

// Pointer geometry (classic arrow, tip at origin, unit ≈ 1/20 of its height).
let unit: CGFloat = 21
let tip = CGPoint(x: 300, y: 250)
let arrowPts: [(CGFloat, CGFloat)] = [(0, 0), (0, 17), (4, 13.2), (6.8, 19.6), (9.6, 18.4), (6.9, 12.1), (12.2, 12.1)]
let arrow = CGMutablePath()
for (i, p) in arrowPts.enumerated() {
    let pt = CGPoint(x: tip.x + p.0 * unit, y: tip.y + p.1 * unit)
    i == 0 ? arrow.move(to: pt) : arrow.addLine(to: pt)
}
arrow.closeSubpath()

// Contrails: three streaks trailing down-right from behind the pointer, widening and
// dissipating with distance, the way real vapour trails spread out.
let dir = CGPoint(x: 0.62, y: 0.78)                     // direction away from the tip
let normal = CGPoint(x: -dir.y, y: dir.x)
let origin = CGPoint(x: tip.x + 6.5 * unit, y: tip.y + 15 * unit)
for (offset, lengthScale) in [(-66.0, 0.8), (0.0, 1.0), (66.0, 0.88)] as [(CGFloat, CGFloat)] {
    let start = CGPoint(x: origin.x + normal.x * offset, y: origin.y + normal.y * offset)
    let length: CGFloat = 680 * lengthScale
    let end = CGPoint(x: start.x + dir.x * length, y: start.y + dir.y * length)
    let w0: CGFloat = 12, w1: CGFloat = 28                 // half-widths: spreads with distance
    let streak = CGMutablePath()
    streak.addArc(center: start, radius: w0, startAngle: atan2(normal.y, normal.x),
                  endAngle: atan2(-normal.y, -normal.x), clockwise: false)
    streak.addLine(to: CGPoint(x: end.x - normal.x * w1, y: end.y - normal.y * w1))
    streak.addLine(to: CGPoint(x: end.x + normal.x * w1, y: end.y + normal.y * w1))
    streak.closeSubpath()
    ctx.saveGState()
    ctx.addPath(streak); ctx.clip()
    let fade = CGGradient(colorsSpace: cs, colors: [rgb(255, 255, 255, 0.95), rgb(255, 255, 255, 0.55),
                                                    rgb(255, 255, 255, 0)] as CFArray,
                          locations: [0, 0.35, 1])!
    ctx.drawLinearGradient(fade, start: CGPoint(x: start.x - dir.x * w0, y: start.y - dir.y * w0), end: end, options: [])
    ctx.restoreGState()
}

// Pointer: white body with a navy outline and a gentle shadow, sitting above the trails.
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 22, color: rgb(0, 10, 40, 0.45))
ctx.addPath(arrow); ctx.setFillColor(rgb(255, 255, 255)); ctx.fillPath()
ctx.restoreGState()
ctx.addPath(arrow)
ctx.setLineJoin(.round)
ctx.setLineWidth(22)
ctx.setStrokeColor(rgb(12, 30, 80))
ctx.strokePath()
ctx.addPath(arrow); ctx.setFillColor(rgb(255, 255, 255)); ctx.fillPath()
ctx.restoreGState()

let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print("Wrote \(out)")
