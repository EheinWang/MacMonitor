import CoreGraphics
import Foundation

/// Compare horizontally. A status window can extend one point below the safe strip.
public func fitsMenuBar(_ item: CGRect, screen: CGRect, left: CGRect?, right: CGRect?) -> Bool {
    guard item.width > 0, item.height > 0, item.intersects(screen) else { return false }
    let strips = [left, right].compactMap { $0 }
    return (strips.isEmpty ? [screen] : strips).contains {
        item.minX >= $0.minX && item.maxX <= $0.maxX && item.intersects($0)
    }
}
