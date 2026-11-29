import SwiftUI

extension View {

    /// Kiểu tab bar thích nghi cho `TabView` gốc của app — luật IPAD-03.
    ///
    /// | Chỗ | iOS 18+ | iOS 16–17 |
    /// |---|---|---|
    /// | iPhone, iPad Split View ⅓ | tab bar dưới | tab bar dưới |
    /// | iPad dọc | tab bar nổi trên cùng | tab bar dưới |
    /// | iPad ngang | tab bar nổi, người dùng mở được thành sidebar | tab bar dưới |
    ///
    /// Đó là `.sidebarAdaptable` của hệ thống: một dòng, không rẽ size class bằng tay,
    /// không dựng sidebar riêng. Route và stack của từng tab giữ nguyên — chỉ khung đổi.
    ///
    /// Muốn sidebar có nhóm/section thì dựng tab bằng `Tab(...)` / `TabSection` (iOS 18)
    /// thay vì `.tabItem`. App iOS 16–17 cần sidebar thật trên iPad thì dùng
    /// `NavigationSplitView` khi `horizontalSizeClass == .regular` — ở root, một chỗ.
    ///
    /// Rẽ theo `#available` nên identity không đổi lúc chạy (xem `View+Availability`).
    @ViewBuilder
    func adaptiveTabStyle() -> some View {
        if #available(iOS 18.0, *) {
            self.tabViewStyle(.sidebarAdaptable)
        } else {
            self
        }
    }
}

#Preview("Tab thích nghi") {
    TabView {
        Text(verbatim: "Trang chủ")
            .tabItem { Label { Text(verbatim: "Trang chủ") } icon: { Image(systemName: "house") } }
        Text(verbatim: "Cài đặt")
            .tabItem { Label { Text(verbatim: "Cài đặt") } icon: { Image(systemName: "gearshape") } }
    }
    .adaptiveTabStyle()
}
