import Foundation
import CoreGraphics

public enum PanelPlacement {
    /// Retain reachable positions exactly, including windows spanning displays.
    /// Only recover onto a current display when the saved top bar is inaccessible.
    public static func frame(savedOrigin: CGPoint?, size: CGSize, visibleFrames: [CGRect], pointer: CGPoint, horizontal: Bool) -> CGRect? {
        guard size.width > 0, size.height > 0, size.width.isFinite, size.height.isFinite else { return nil }
        let screens = visibleFrames.filter { $0.width > 24 && $0.height > 24 && $0.origin.x.isFinite && $0.origin.y.isFinite && $0.width.isFinite && $0.height.isFinite }
        guard !screens.isEmpty else { return nil }
        if let origin = savedOrigin, origin.x.isFinite, origin.y.isFinite {
            let frame = CGRect(origin: origin, size: size)
            let side = max(0, (size.width - 270) / 2)
            let handles = [CGRect(x: frame.minX, y: frame.maxY - 36, width: side, height: 36),
                           CGRect(x: frame.maxX - side, y: frame.maxY - 36, width: max(0, side - 43), height: 36)]
            if screens.contains(where: { screen in
                handles.contains { handle in
                    let visible = handle.intersection(screen)
                    return !visible.isNull && visible.width >= 64 && visible.height >= 20
                }
            }) { return frame }
        }
        let area = screens.first(where: { $0.contains(pointer) }) ?? screens.min { distance(pointer, to: $0) < distance(pointer, to: $1) }!
        let fitted = CGSize(width: min(size.width, area.width - 24), height: min(size.height, area.height - 24))
        return CGRect(x: area.midX - fitted.width / 2, y: horizontal ? area.minY + 14 : area.midY - fitted.height / 2, width: fitted.width, height: fitted.height)
    }
    private static func distance(_ point: CGPoint, to rect: CGRect) -> CGFloat {
        let dx = max(rect.minX - point.x, 0, point.x - rect.maxX)
        let dy = max(rect.minY - point.y, 0, point.y - rect.maxY)
        return dx * dx + dy * dy
    }
}
