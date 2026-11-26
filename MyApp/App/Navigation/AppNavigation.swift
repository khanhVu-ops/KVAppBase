import CoreGraphics

/// Hằng số điều hướng dùng chung cho `KVRouterHost` — luật NAV-03 trong `AGENTS.md`.
enum AppNavigation {

    /// Vùng bắt back swipe cho màn dùng transition **riêng** của router (zoom, pageTurn, custom).
    ///
    /// - iOS 26+: hệ thống cho vuốt back từ **bất kỳ vị trí nào** trên màn
    ///   (`interactiveContentPopGestureRecognizer`). Màn `.system` đã có sẵn nhờ KVRouterKit ≥ 3.6.1
    ///   (kể cả khi ẩn navigation bar); màn transition riêng do recognizer của router điều khiển,
    ///   nên vùng bắt phải mở cả màn thì mới cùng một cảm giác.
    /// - iOS < 26: hệ thống chỉ có edge swipe, giữ mặc định 44pt của router.
    static var popEdgeWidth: CGFloat {
        if #available(iOS 26.0, *) { return .greatestFiniteMagnitude }
        return 44
    }
}
