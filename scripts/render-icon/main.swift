// Иконка «Луны»: 3D-луна с текстурой NASA (SceneKit, офскрин) на ночном небе + кольцо фаз.
// Запуск из корня проекта: xcrun swiftc -O -o /tmp/lunaicon scripts/render-icon/main.swift && /tmp/lunaicon <a|b|c> out.png
import AppKit
import SceneKit
import CoreGraphics

let variant = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "a"
let out = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "icon.png"
let S: CGFloat = 1024

func rgb(_ h: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((h >> 16) & 255) / 255, green: CGFloat((h >> 8) & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a)
}
let coral = 0xFF7A90 as UInt32, peach = 0xF7B27A as UInt32, violet = 0xA68BFF as UInt32, lavender = 0xB7ADF0 as UInt32

// MARK: Луна (SceneKit)
func renderMoon(size: CGFloat, fraction f: Double, waxing: Bool, tint: NSColor) -> CGImage {
    let scene = SCNScene()
    let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera!.fieldOfView = 24; cam.position = SCNVector3(0, 0, 5.2)
    scene.rootNode.addChildNode(cam)
    let sphere = SCNSphere(radius: 1); sphere.segmentCount = 160
    let m = SCNMaterial(); m.lightingModel = .lambert
    m.diffuse.contents = NSImage(contentsOfFile: "Luna/Resources/moon_color.jpg")
    m.normal.contents = heightToNormal("Luna/Resources/moon_height.jpg"); m.normal.intensity = 1.0
    sphere.firstMaterial = m
    let moon = SCNNode(geometry: sphere); scene.rootNode.addChildNode(moon)
    let sun = SCNNode(); sun.light = SCNLight(); sun.light!.type = .directional; sun.light!.intensity = 2300
    sun.light!.color = tint
    let angle = CGFloat.pi * CGFloat(1 - f) * (waxing ? 1 : -1)
    sun.eulerAngles = SCNVector3(-0.12, angle, 0); scene.rootNode.addChildNode(sun)
    let amb = SCNNode(); amb.light = SCNLight(); amb.light!.type = .ambient; amb.light!.intensity = 70
    amb.light!.color = NSColor(red: 0.3, green: 0.33, blue: 0.5, alpha: 1); scene.rootNode.addChildNode(amb)
    let r = SCNRenderer(device: MTLCreateSystemDefaultDevice(), options: nil)
    r.scene = scene; r.pointOfView = cam
    scene.background.contents = NSColor.clear
    let img = r.snapshot(atTime: 0, with: CGSize(width: size, height: size), antialiasingMode: .multisampling4X)
    return img.cgImage(forProposedRect: nil, context: nil, hints: nil)!
}

func heightToNormal(_ path: String) -> NSImage {
    let src = NSImage(contentsOfFile: path)!.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    let w = src.width, h = src.height
    var g = [UInt8](repeating: 0, count: w * h)
    let ctx = CGContext(data: &g, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: 0)!
    ctx.draw(src, in: CGRect(x: 0, y: 0, width: w, height: h))
    var px = [UInt8](repeating: 255, count: w * h * 4)
    let k: Float = 3.2 / 255
    for y in 0..<h { for x in 0..<w {
        let l = Float(g[y * w + (x + w - 1) % w]), rr = Float(g[y * w + (x + 1) % w])
        let u = Float(g[max(y - 1, 0) * w + x]), d = Float(g[min(y + 1, h - 1) * w + x])
        var nx = (l - rr) * k, ny = (u - d) * k, nz: Float = 1
        let len = (nx * nx + ny * ny + nz * nz).squareRoot(); nx /= len; ny /= len; nz /= len
        let i = (y * w + x) * 4
        px[i] = UInt8((nx * 0.5 + 0.5) * 255); px[i + 1] = UInt8((ny * 0.5 + 0.5) * 255); px[i + 2] = UInt8((nz * 0.5 + 0.5) * 255)
    } }
    let prov = CGDataProvider(data: Data(px) as CFData)!
    let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                     bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: prov, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
    return NSImage(cgImage: cg, size: .zero)
}

// MARK: Холст
let cs = CGColorSpaceCreateDeviceRGB()
let c = CGContext(data: nil, width: Int(S), height: Int(S), bitsPerComponent: 8, bytesPerRow: 0, space: cs, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!   // иконка iOS без прозрачности
let center = CGPoint(x: S / 2, y: S / 2)

// Небо: глубокий фиолетово-ночной градиент + тёплое свечение у луны.
c.drawLinearGradient(CGGradient(colorsSpace: cs, colors: [rgb(0x2A1D44), rgb(0x150F28), rgb(0x0B0816)] as CFArray, locations: [0, 0.55, 1])!,
                     start: CGPoint(x: 0, y: S), end: CGPoint(x: S, y: 0), options: [])
let glowColor: UInt32 = variant == "b" ? violet : coral
c.drawRadialGradient(CGGradient(colorsSpace: cs, colors: [rgb(glowColor, 0.42), rgb(glowColor, 0)] as CFArray, locations: [0, 1])!,
                     startCenter: center, startRadius: 0, endCenter: center, endRadius: S * 0.5, options: [])

// Звёзды (детерминированно).
var seed: UInt64 = 0x51A7
func rnd() -> CGFloat { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return CGFloat(Double(seed >> 11) / Double(1 << 53)) }
for _ in 0..<70 {
    let p = CGPoint(x: rnd() * S, y: rnd() * S)
    if hypot(p.x - center.x, p.y - center.y) < S * 0.36 { continue }
    let r = 1.2 + pow(rnd(), 3) * 3.8
    c.setFillColor(rgb(0xFFFFFF, 0.35 + rnd() * 0.6)); c.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
}
// Пара ярких звёзд-крестиков.
for (x, y, l) in [(0.80, 0.82, 22.0), (0.18, 0.24, 15.0)] as [(CGFloat, CGFloat, CGFloat)] {
    let p = CGPoint(x: x * S, y: y * S)
    c.setStrokeColor(rgb(0xFFF4E0, 0.9)); c.setLineWidth(2.4); c.setLineCap(.round)
    c.move(to: CGPoint(x: p.x - l, y: p.y)); c.addLine(to: CGPoint(x: p.x + l, y: p.y))
    c.move(to: CGPoint(x: p.x, y: p.y - l)); c.addLine(to: CGPoint(x: p.x, y: p.y + l)); c.strokePath()
    c.setFillColor(rgb(0xFFFFFF)); c.fillEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
}

// Кольцо фаз: сегменты с градиентом и свечением.
func arc(_ from: CGFloat, _ to: CGFloat, _ col: UInt32, radius: CGFloat, width: CGFloat) {
    c.saveGState()
    c.setShadow(offset: .zero, blur: 28, color: rgb(col, 0.75))
    c.setStrokeColor(rgb(col)); c.setLineWidth(width); c.setLineCap(.round)
    // 0 = верх, по часовой (в CG y вверх, поэтому углы обратные)
    c.addArc(center: center, radius: radius, startAngle: .pi / 2 - from * 2 * .pi, endAngle: .pi / 2 - to * 2 * .pi, clockwise: true)
    c.strokePath(); c.restoreGState()
}

let ringR = S * 0.355, ringW = S * 0.046
switch variant {
case "b":   // полная луна в полном кольце из четырёх фаз
    arc(0.012, 0.17, coral, radius: ringR, width: ringW)
    arc(0.20, 0.44, peach, radius: ringR, width: ringW)
    arc(0.47, 0.57, violet, radius: ringR, width: ringW)
    arc(0.60, 0.985, lavender, radius: ringR, width: ringW)
case "c":   // без кольца: крупный серп, близко к краю
    break
default:    // a: серп и незамкнутое кольцо, растущее до точки «сегодня»
    arc(0.02, 0.17, coral, radius: ringR, width: ringW)
    arc(0.20, 0.40, peach, radius: ringR, width: ringW)
    arc(0.43, 0.52, violet, radius: ringR, width: ringW)
    c.setStrokeColor(rgb(0xFFFFFF, 0.10)); c.setLineWidth(ringW)
    c.addArc(center: center, radius: ringR, startAngle: .pi / 2 - 0.55 * 2 * .pi, endAngle: .pi / 2 - 0.985 * 2 * .pi, clockwise: true); c.strokePath()
    // маркер «сегодня»
    let a = CGFloat.pi / 2 - 0.52 * 2 * .pi
    let mp = CGPoint(x: center.x + cos(a) * ringR, y: center.y + sin(a) * ringR)
    c.saveGState(); c.setShadow(offset: .zero, blur: 24, color: rgb(violet))
    c.setFillColor(rgb(0xFFFFFF)); c.fillEllipse(in: CGRect(x: mp.x - ringW * 0.75, y: mp.y - ringW * 0.75, width: ringW * 1.5, height: ringW * 1.5))
    c.restoreGState()
    c.setFillColor(rgb(violet)); c.fillEllipse(in: CGRect(x: mp.x - ringW * 0.35, y: mp.y - ringW * 0.35, width: ringW * 0.7, height: ringW * 0.7))
}

// Луна.
let moonSize: CGFloat = variant == "c" ? S * 0.98 : S * 0.60   // диск ≈ 0.9 кадра: внутри кольца
let (frac, tint): (Double, NSColor) = {
    switch variant {
    case "b": return (1.0, NSColor(red: 1, green: 0.97, blue: 0.94, alpha: 1))
    case "c": return (0.32, NSColor(red: 1, green: 0.88, blue: 0.82, alpha: 1))
    default: return (0.62, NSColor(red: 1, green: 0.93, blue: 0.88, alpha: 1))
    }
}()
let moon = renderMoon(size: moonSize, fraction: frac, waxing: true, tint: tint)
c.draw(moon, in: CGRect(x: center.x - moonSize / 2, y: center.y - moonSize / 2, width: moonSize, height: moonSize))

let img = c.makeImage()!
let rep = NSBitmapImageRep(cgImage: img)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print(out)
