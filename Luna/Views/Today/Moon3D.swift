import SwiftUI
import SceneKit
import UIKit

/// Настоящая 3D-луна: сфера со снимком NASA, освещённая по фазе цикла.
/// fraction 0...1 — доля освещённого диска, waxing — растёт (свет справа) или убывает (слева).
struct Moon3DView: UIViewRepresentable {
    let fraction: Double
    let waxing: Bool
    let tint: UIColor
    var interactive = true
    var paused = false          // не рисовать, пока луна за пределами экрана
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView(frame: .zero)
        v.backgroundColor = .clear
        v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.rendersContinuously = false
        v.scene = context.coordinator.scene
        v.pointOfView = context.coordinator.camera
        v.isUserInteractionEnabled = interactive
        if interactive {
            let g = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pan(_:)))
            g.delegate = context.coordinator
            v.addGestureRecognizer(g)
        }
        context.coordinator.setSpin(!reduceMotion)
        context.coordinator.apply(fraction: fraction, waxing: waxing, tint: tint, animated: false)
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {
        context.coordinator.setSpin(!reduceMotion)
        context.coordinator.scene.isPaused = paused
        // плавность даёт сам SwiftUI: при вращении кольца сюда приходит каждый кадр
        context.coordinator.apply(fraction: fraction, waxing: waxing, tint: tint, animated: false)
        v.setNeedsDisplay()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        let scene = SCNScene()
        let camera = SCNNode()
        let moon = SCNNode()
        let sun = SCNNode()
        let ambient = SCNNode()
        private var spinning = false

        override init() {
            super.init()
            let cam = SCNCamera()
            cam.fieldOfView = 24
            camera.camera = cam
            camera.position = SCNVector3(0, 0, 5.2)
            scene.rootNode.addChildNode(camera)

            let sphere = SCNSphere(radius: 1)
            sphere.segmentCount = 96
            let m = SCNMaterial()
            m.lightingModel = .lambert   // чёткий терминатор, без PBR-окружения
            m.diffuse.contents = MoonTexture.color
            m.normal.contents = MoonTexture.normal
            m.normal.intensity = 1.0
            sphere.firstMaterial = m
            moon.geometry = sphere
            moon.eulerAngles = SCNVector3(0, MoonTexture.nearSideYaw, 0)   // к нам обращена видимая сторона, как на настоящем небе
            scene.rootNode.addChildNode(moon)

            let l = SCNLight()
            l.type = .directional
            l.intensity = 2100
            sun.light = l
            scene.rootNode.addChildNode(sun)

            let a = SCNLight()
            a.type = .ambient
            a.intensity = 330         // «земной свет»: тёмная сторона видна, а не чёрная дыра
            a.color = UIColor(red: 0.42, green: 0.42, blue: 0.66, alpha: 1)
            ambient.light = a
            scene.rootNode.addChildNode(ambient)
        }

        func setSpin(_ on: Bool) {
            guard on != spinning else { return }
            spinning = on
            if on {
                // либрация: настоящая Луна не вращается для нас, а слегка покачивается
                let a = SCNAction.rotateBy(x: 0.05, y: 0.09, z: 0, duration: 7); a.timingMode = .easeInEaseOut
                moon.runAction(.repeatForever(.sequence([a, a.reversed()])), forKey: "spin")
            } else {
                moon.removeAction(forKey: "spin")
            }
        }

        /// Свет падает с той стороны, которая должна быть освещена: f=1 — из-за камеры (полнолуние), f=0 — из-за луны.
        func apply(fraction: Double, waxing: Bool, tint: UIColor, animated: Bool) {
            let f = min(max(fraction, 0), 1)
            let angle = Float.pi * Float(1 - f) * (waxing ? 1 : -1)
            SCNTransaction.begin()
            SCNTransaction.animationDuration = animated ? 1.2 : 0
            sun.eulerAngles = SCNVector3(-0.12, angle, 0)
            sun.light?.color = tint.blended(with: UIColor(red: 1, green: 0.97, blue: 0.92, alpha: 1), amount: 0.88)
            SCNTransaction.commit()
        }

        /// Луну крутят вбок; вертикальное движение отдаём прокрутке экрана.
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let p = g as? UIPanGestureRecognizer else { return true }
            let v = p.velocity(in: p.view); return abs(v.x) > abs(v.y)
        }

        @objc func pan(_ g: UIPanGestureRecognizer) {
            switch g.state {
            case .began:
                moon.removeAction(forKey: "back"); setSpin(false)
                UISelectionFeedbackGenerator().selectionChanged()
            case .changed:
                let t = g.translation(in: g.view)
                g.setTranslation(.zero, in: g.view)
                moon.eulerAngles.y += Float(t.x) * 0.01
                moon.eulerAngles.x = min(max(moon.eulerAngles.x + Float(t.y) * 0.01, -1.2), 1.2)
            default:   // отпустили: возвращается видимой стороной
                let a = SCNAction.rotateTo(x: 0, y: CGFloat(MoonTexture.nearSideYaw), z: 0, duration: 1.1, usesShortestUnitArc: true)
                a.timingMode = .easeOut
                moon.runAction(a, forKey: "back") { [weak self] in DispatchQueue.main.async { self?.setSpin(!UIAccessibility.isReduceMotionEnabled) } }
            }
        }
    }
}

private extension UIColor {
    func blended(with c: UIColor, amount: CGFloat) -> UIColor {
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        getRed(&r1, green: &g1, blue: &b1, alpha: &a1); c.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        return UIColor(red: r1 + (r2 - r1) * amount, green: g1 + (g2 - g1) * amount, blue: b1 + (b2 - b1) * amount, alpha: 1)
    }
}

/// Текстуры луны. Основной вариант: снимки NASA LRO (CGI Moon Kit, svs.gsfc.nasa.gov/4720, общественное достояние)
/// и карта нормалей из их карты высот. Запасной: процедурная текстура, если ресурсов нет в бандле.
enum MoonTexture {
    static let size = CGSize(width: 1024, height: 512)
    /// Подобрано по картинке: при yaw 0 к камере обращена видимая сторона (моря, Тихо внизу).
    static let nearSideYaw: Float = 0
    private static let data: (color: UIImage, normal: UIImage) = nasa() ?? make()

    private static func nasa() -> (UIImage, UIImage)? {
        guard let cu = Bundle.main.url(forResource: "moon_color", withExtension: "jpg"),
              let hu = Bundle.main.url(forResource: "moon_height", withExtension: "jpg"),
              let color = UIImage(contentsOfFile: cu.path),
              let hImg = UIImage(contentsOfFile: hu.path)?.cgImage else { return nil }
        let w = hImg.width, h = hImg.height
        var gray = [UInt8](repeating: 0, count: w * h)
        guard let ctx = CGContext(data: &gray, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
        ctx.draw(hImg, in: CGRect(x: 0, y: 0, width: w, height: h))
        var px = [UInt8](repeating: 255, count: w * h * 4)
        let k: Float = 3.2 / 255   // сила рельефа
        for y in 0..<h {
            for x in 0..<w {
                let l = Float(gray[y * w + (x + w - 1) % w]), r = Float(gray[y * w + (x + 1) % w])
                let u = Float(gray[max(y - 1, 0) * w + x]), d = Float(gray[min(y + 1, h - 1) * w + x])
                var nx = (l - r) * k, ny = (u - d) * k, nz: Float = 1
                let len = (nx * nx + ny * ny + nz * nz).squareRoot(); nx /= len; ny /= len; nz /= len
                let i = (y * w + x) * 4
                px[i] = UInt8((nx * 0.5 + 0.5) * 255); px[i + 1] = UInt8((ny * 0.5 + 0.5) * 255); px[i + 2] = UInt8((nz * 0.5 + 0.5) * 255)
            }
        }
        return (color, image(px, w, h))
    }
    static var color: UIImage { data.color }
    static var normal: UIImage { data.normal }

    private struct RNG { var s: UInt64; mutating func next() -> Double { s = s &* 6364136223846793005 &+ 1442695040888963407; return Double(s >> 11) / Double(1 << 53) } }

    private static func make() -> (UIImage, UIImage) {
        let w = Int(size.width), h = Int(size.height)
        var height = [Float](repeating: 0, count: w * h)
        var albedo = [Float](repeating: 0.86, count: w * h)
        var rng = RNG(s: 0x5EED_1A2B)

        // Моря: крупные мягкие тёмные пятна (только альбедо).
        for _ in 0..<18 {
            let cx = rng.next() * Double(w), cy = (0.25 + rng.next() * 0.5) * Double(h)
            let r = (0.05 + rng.next() * 0.11) * Double(w)
            stamp(&albedo, w, h, cx, cy, r) { d in -0.30 * Float(pow(max(0, 1 - d * d), 0.7)) }
        }
        // Кратеры: углубление + приподнятый вал; мелких много, крупных мало.
        for i in 0..<340 {
            let cx = rng.next() * Double(w), cy = (0.06 + rng.next() * 0.88) * Double(h)
            let big = i < 26
            let r = big ? 10 + rng.next() * 26 : 1.5 + pow(rng.next(), 2.2) * 10
            let depth = Float(big ? 0.9 : 0.35)
            stamp(&height, w, h, cx, cy, r * 1.35) { d in
                let x = d * 1.35
                if x < 1 { return -depth * Float(1 - x * x) * 0.9 + 0.12 }
                return depth * 0.35 * Float(max(0, 1 - (x - 1) / 0.35))
            }
            if big { stamp(&albedo, w, h, cx, cy, r * 1.1) { d in 0.09 * Float(max(0, 1 - d)) } }
        }
        // Мелкий шум поверхности.
        for i in 0..<(w * h) { height[i] += Float(rng.next() - 0.5) * 0.08; albedo[i] += Float(rng.next() - 0.5) * 0.035 }

        var colorPx = [UInt8](repeating: 255, count: w * h * 4)
        var normalPx = [UInt8](repeating: 255, count: w * h * 4)
        for y in 0..<h {
            for x in 0..<w {
                let i = y * w + x
                let a = min(max(albedo[i], 0.32), 1.0)
                colorPx[i * 4] = UInt8(a * 255); colorPx[i * 4 + 1] = UInt8(a * 0.96 * 255); colorPx[i * 4 + 2] = UInt8(a * 0.88 * 255)
                let l = height[y * w + (x + w - 1) % w], r = height[y * w + (x + 1) % w]
                let u = height[max(y - 1, 0) * w + x], dn = height[min(y + 1, h - 1) * w + x]
                var nx = (l - r) * 2.2, ny = (u - dn) * 2.2, nz: Float = 1
                let len = (nx * nx + ny * ny + nz * nz).squareRoot(); nx /= len; ny /= len; nz /= len
                normalPx[i * 4] = UInt8((nx * 0.5 + 0.5) * 255); normalPx[i * 4 + 1] = UInt8((ny * 0.5 + 0.5) * 255); normalPx[i * 4 + 2] = UInt8((nz * 0.5 + 0.5) * 255)
            }
        }
        return (image(colorPx, w, h), image(normalPx, w, h))
    }

    /// Накладывает радиальную функцию f(d), d = расстояние/r в 0...1; по X заворачивает (сфера).
    private static func stamp(_ buf: inout [Float], _ w: Int, _ h: Int, _ cx: Double, _ cy: Double, _ r: Double, _ f: (Double) -> Float) {
        let ri = Int(r.rounded(.up))
        for dy in -ri...ri {
            let y = Int(cy) + dy
            guard y >= 0, y < h else { continue }
            // у полюсов текстура растянута по X: компенсируем, чтобы кратеры оставались круглыми
            let lat = (Double(y) / Double(h) - 0.5) * Double.pi
            let sx = 1 / max(cos(lat), 0.25)
            let rx = Int((r * sx).rounded(.up))
            for dx in -rx...rx {
                let d = ((Double(dx) / sx) * (Double(dx) / sx) + Double(dy * dy)).squareRoot() / r
                guard d <= 1 else { continue }
                let x = ((Int(cx) + dx) % w + w) % w
                buf[y * w + x] += f(d)
            }
        }
    }

    private static func image(_ px: [UInt8], _ w: Int, _ h: Int) -> UIImage {
        let cs = CGColorSpaceCreateDeviceRGB()
        let provider = CGDataProvider(data: Data(px) as CFData)!
        let cg = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4, space: cs,
                         bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue), provider: provider,
                         decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
        return UIImage(cgImage: cg)
    }
}
