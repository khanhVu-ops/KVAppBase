import SwiftUI

/// Bố cục theo **chỗ thật có**, không theo thiết bị — luật IPAD-01 trong `AGENTS.md`.
///
/// Một iPad trong Split View ⅓ hẹp như iPhone và phải nhận layout iPhone; một iPhone
/// Pro Max ngang thì vẫn là `compact`. Nên câu hỏi đúng không bao giờ là "có phải
/// iPad không" (`userInterfaceIdiom`) hay "màn rộng bao nhiêu" (`UIScreen.main.bounds`
/// — là màn, không phải cửa sổ), mà là "cửa sổ này đang cho mình bao nhiêu chỗ".
///
/// Gốc cây đo một lần bằng `.appLayoutRoot()`; view bên dưới chỉ đọc:
///
/// ```swift
/// @Environment(\.appLayout) private var layout
///
/// LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: layout.gutter),
///                          count: layout.columns(compact: 2, regular: 2, wide: 3)))
/// ```
///
/// App chỉ-iPhone vẫn dùng được: nó luôn là `.compact`, và code viết theo đây sẵn
/// sàng cho iPad mà không phải sửa lại.
struct AppLayout: Equatable, Sendable {

    enum Size: Equatable, Sendable, Comparable {
        /// iPhone, hoặc iPad Split View ⅓ / Slide Over.
        case compact
        /// iPad dọc, iPad Split View ½ / ⅔.
        case regular
        /// iPad ngang đủ rộng (11" ngang = 1194pt, 13" ngang = 1376pt).
        case wide
    }

    let size: Size
    /// Chiều rộng container lúc đo, pt.
    let containerWidth: CGFloat

    /// Từ chiều rộng này trở lên, cửa sổ `regular` được coi là `wide`. Mốc phải nằm
    /// giữa iPad **lớn nhất ở chiều dọc** (13" = 1032pt) và **nhỏ nhất ở chiều ngang**
    /// (11" = 1194pt), để xoay máy là đổi bậc. Mốc cũ 1000pt cho 13" dọc 3 cột — đã
    /// thấy trên simulator.
    static let wideThreshold: CGFloat = 1_100

    /// Trần chiều rộng cho text, form, list (IPAD-04). Dòng chữ dài hơn ~75 ký tự thì
    /// mắt mất dòng khi xuống hàng.
    static let readableWidth: CGFloat = 680

    /// Hàm thuần: test được không cần SwiftUI.
    ///
    /// `isRegularWidth` là `horizontalSizeClass == .regular`. Không tự suy size class
    /// từ chiều rộng: hệ thống quyết định nó (Split View ½ trên 13" là regular dù chỉ
    /// ~680pt), và layout phải khớp với thứ `TabView`/`NavigationSplitView` đang làm.
    static func resolve(isRegularWidth: Bool, containerWidth: CGFloat) -> AppLayout {
        let size: Size
        if !isRegularWidth {
            size = .compact
        } else if containerWidth >= wideThreshold {
            size = .wide
        } else {
            size = .regular
        }
        return AppLayout(size: size, containerWidth: containerWidth)
    }

    /// Giá trị mặc định trước lần đo đầu tiên, và trong preview không có root.
    static let compact = AppLayout(size: .compact, containerWidth: 390)

    var isCompact: Bool { size == .compact }

    /// Lề ngang của nội dung. Màn rộng lề rộng hơn, để nội dung không dính mép.
    var horizontalPadding: CGFloat {
        switch size {
        case .compact: Spacing.m
        case .regular: Spacing.l
        case .wide:    Spacing.xl
        }
    }

    /// Khoảng cách giữa các ô của lưới.
    var gutter: CGFloat { isCompact ? Spacing.s + Spacing.xs : Spacing.m }

    /// Số cột theo bậc. Lưới thêm cột khi rộng ra — không kéo giãn ô (IPAD-04).
    func columns(compact: Int, regular: Int, wide: Int? = nil) -> Int {
        switch size {
        case .compact: compact
        case .regular: regular
        case .wide:    wide ?? regular
        }
    }
}

extension EnvironmentValues {
    @Entry var appLayout: AppLayout = .compact
}

extension View {

    /// Đặt **một lần** ở gốc cây (quanh `RootView`). Đo chiều rộng cửa sổ và đẩy
    /// `appLayout` xuống mọi màn, kể cả màn push và sheet mở từ trong cây.
    ///
    /// Đo bằng `onGeometryChange`, không bọc `GeometryReader`: reader chiếm hết chỗ
    /// cha và đổi layout của cả cây chỉ để đọc một con số.
    func appLayoutRoot() -> some View {
        modifier(AppLayoutRootModifier())
    }

    /// Giới hạn chiều rộng nội dung rồi căn giữa (IPAD-04). Trên compact không làm gì.
    ///
    /// Đặt trên **nội dung** bên trong `ScrollView`/`List`, không phải trên chính
    /// `ScrollView` — để thanh cuộn và vùng kéo vẫn rộng hết cửa sổ.
    func readableWidth(_ maxWidth: CGFloat = AppLayout.readableWidth) -> some View {
        modifier(ReadableWidthModifier(maxWidth: maxWidth))
    }
}

private struct AppLayoutRootModifier: ViewModifier {

    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var width: CGFloat = AppLayout.compact.containerWidth

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
                // Bỏ dao động dưới 1pt: không có bậc nào đổi ở đó, mà mỗi lần ghi
                // environment là cả cây được đánh giá lại.
                if abs(newWidth - width) >= 1 { width = newWidth }
            }
            .environment(
                \.appLayout,
                AppLayout.resolve(isRegularWidth: sizeClass == .regular, containerWidth: width)
            )
    }
}

private struct ReadableWidthModifier: ViewModifier {

    let maxWidth: CGFloat
    @Environment(\.appLayout) private var layout

    func body(content: Content) -> some View {
        // Một view, một identity: không rẽ `if compact` — chỉ đổi tham số. Xoay máy
        // không làm mất `@State` hay vị trí cuộn của nội dung bên trong.
        content
            .frame(maxWidth: layout.isCompact ? .infinity : maxWidth)
            .frame(maxWidth: .infinity)
    }
}

#Preview("AppLayout · regular") {
    ScrollView {
        VStack(alignment: .leading, spacing: Spacing.m) {
            Text(verbatim: "Nội dung có chiều rộng đọc được")
                .font(AppFont.titleM)
            Text(verbatim: "Trên iPad đoạn này dừng ở 680pt và căn giữa; trên iPhone nó rộng hết màn.")
                .font(AppFont.body)
                .foregroundStyle(AppColor.Text.secondary)
        }
        .padding(Spacing.l)
        .readableWidth()
    }
    .environment(\.appLayout, AppLayout.resolve(isRegularWidth: true, containerWidth: 1194))
}
