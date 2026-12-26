// Draws the app icon: a meadow from above with one strip freshly mown. usage: swift scripts/make-icon.swift <out.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let s: CGFloat = 1024
let c = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
func fill(_ path: CGPath, _ colors: [CGColor]) {
    c.saveGState(); c.addPath(path); c.clip()
    c.drawLinearGradient(CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil)!, start: CGPoint(x: 0, y: s), end: .zero, options: [])
    c.restoreGState()
}
fill(CGPath(rect: CGRect(x: 0, y: 0, width: s, height: s), transform: nil), [color(0.17, 0.56, 0.35), color(0.08, 0.36, 0.22)])
// Unmown rows.
var x = -s
while x < s {
    let p = CGMutablePath()
    p.addLines(between: [CGPoint(x: x, y: 0), CGPoint(x: x + s, y: s), CGPoint(x: x + s + 92, y: s), CGPoint(x: x + 92, y: 0)])
    c.addPath(p); c.setFillColor(color(0, 0.1, 0.04, 0.13)); c.fillPath()
    x += 184
}
// The swath: a wide S through the field, with a soft edge where the grass still stands.
let line = CGMutablePath()
line.move(to: CGPoint(x: 150, y: -140))
line.addCurve(to: CGPoint(x: 874, y: 1164), control1: CGPoint(x: 1080, y: 330), control2: CGPoint(x: -60, y: 690))
let strip = line.copy(strokingWithWidth: 300, lineCap: .butt, lineJoin: .round, miterLimit: 1)
c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -14), blur: 44, color: color(0, 0.13, 0.05, 0.55))
c.addPath(strip); c.setFillColor(color(0.8, 0.9, 0.55)); c.fillPath(); c.restoreGState()
fill(strip, [color(0.93, 0.97, 0.72), color(0.72, 0.86, 0.47)])
// Two passes of the mower.
c.addPath(line.copy(strokingWithWidth: 100, lineCap: .butt, lineJoin: .round, miterLimit: 1)); c.setFillColor(color(1, 1, 0.9, 0.38)); c.fillPath()

let out = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(out, c.makeImage()!, nil); CGImageDestinationFinalize(out)
