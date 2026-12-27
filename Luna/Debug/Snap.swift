#if DEBUG
import SwiftUI
import UIKit
import SceneKit

/// Проверка вёрстки без симулятора: LUNA_SNAP=/путь.png снимает окно изнутри (работает и при заблокированном Mac).
/// LUNA_W / LUNA_H - размер окна, LUNA_SCROLL - прокрутка главного списка, LUNA_WAIT - пауза перед снимком.
@MainActor enum Snap {
    static func env(_ k: String) -> String? { ProcessInfo.processInfo.environment[k].flatMap { $0.isEmpty ? nil : $0 } }
    static func num(_ k: String, _ d: Double) -> Double { env(k).flatMap(Double.init) ?? d }

    static func run() async {
        guard let path = env("LUNA_SNAP") else { return }
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        let size = CGSize(width: num("LUNA_W", 393), height: num("LUNA_H", 852))
        scene?.sizeRestrictions?.minimumSize = size
        scene?.sizeRestrictions?.maximumSize = size
        try? await Task.sleep(for: .seconds(num("LUNA_WAIT", 2.5)))
        guard let root = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first else { exit(2) }
        let y = num("LUNA_SCROLL", 0)
        if y > 0 {
            var top = root.rootViewController
            while let p = top?.presentedViewController { top = p }
            let sv = scrolls(top?.view ?? root).filter { $0.contentSize.height > $0.bounds.height + 1 && $0.window != nil }
                .max { $0.bounds.width * $0.bounds.height < $1.bounds.width * $1.bounds.height }
            sv?.setContentOffset(CGPoint(x: 0, y: min(y, sv!.contentSize.height - sv!.bounds.height + sv!.adjustedContentInset.bottom)), animated: false)
            try? await Task.sleep(for: .seconds(0.8))
        }
        let img = UIGraphicsImageRenderer(bounds: root.bounds).image { _ in
            for w in (scene?.windows ?? [root]) where !w.isHidden {
                w.drawHierarchy(in: w.frame, afterScreenUpdates: true)
                var p = w.rootViewController?.presentedViewController      // листы на заблокированном Mac в общий снимок не попадают
                while let c = p { c.view.drawHierarchy(in: c.view.convert(c.view.bounds, to: w), afterScreenUpdates: true); p = c.presentedViewController }
            }
        }
        if let h = env("LUNA_HIT") {      // куда попадёт палец: "x,y;x,y"
            for p in h.split(separator: ";").map({ $0.split(separator: ",").compactMap { Double($0) } }) { print("HIT", p, type(of: root.hitTest(CGPoint(x: p[0], y: p[1]), with: nil) ?? root)) }
        }
        for v in all(root).compactMap({ $0 as? SCNView }) {
            let n = v.scene?.rootNode.childNodes.first { $0.light?.type == .directional }
            print("SUN", n?.eulerAngles.y ?? 9, "presentation", n?.presentation.eulerAngles.y ?? 9, "paused", v.scene?.isPaused ?? false)
        }
        try? img.pngData()?.write(to: URL(fileURLWithPath: path))
        exit(0)
    }

    private static func all(_ v: UIView) -> [UIView] { [v] + v.subviews.flatMap(all) }
    private static func scrolls(_ v: UIView) -> [UIScrollView] { ((v as? UIScrollView).map { [$0] } ?? []) + v.subviews.flatMap(scrolls) }
}
#endif
