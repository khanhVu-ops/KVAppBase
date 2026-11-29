import SwiftUI

extension View {

    /// Tấm dán đáy màn — `.sheet` của hệ thống, cao vừa đúng nội dung, có nền.
    ///
    /// ### Vì sao là `.sheet` chứ không phải một `overlay` tự dựng
    ///
    /// `overlay { scrim + content }` *trông* đúng và thiếu hết những thứ UIKit làm
    /// sẵn cho một tấm dán đáy: gạt xuống để đóng, đà quán tính khi gạt, bàn phím
    /// đẩy sheet lên, VoiceOver coi phần dưới sheet là không chạm được, và
    /// `Reduce Motion`. Dựng lại từng cái đó là dựng lại
    /// `UISheetPresentationController` — và không ai dựng lại hết, nên cái thiếu
    /// sẽ là accessibility, thứ không lộ ra khi bấm thử.
    ///
    /// Ba lý do người ta thường viện ra để né `.sheet`, và lời giải có sẵn ở đây:
    ///
    /// | Lý do | Lời giải |
    /// |---|---|
    /// | "`.sheet` chiếm cả màn trên iOS 16" | `sheetFitHeight()` đo nội dung rồi đưa vào `presentationDetents` |
    /// | "design vẽ vạch kéo riêng" | `sheetDragIndicator()` — vạch hệ thống đã đúng vị trí, đúng dark mode, VoiceOver đọc được |
    /// | "cần lớp mờ phía sau" | hệ thống tự vẽ |
    ///
    /// Sheet vẫn là **state**: `isPresented` đọc từ `state` của ViewModel, nên nó
    /// sống sót qua rebuild và test đọc được mà không cần SwiftUI.
    ///
    /// ### Hai presentation trên cùng một view thì một cái biến mất
    ///
    /// Trên iOS 16, hai `.sheet` (hay `.sheet` + `.photosPicker`) gắn trên **cùng**
    /// một view thì cái gắn sau ăn cái trước, và cái kia không bao giờ hiện — im
    /// lặng, không log. Tách ra hai view khác nhau.
    ///
    /// Và đừng đợi `onDismiss` để mở cái thứ hai: `onDismiss` **không** chạy khi
    /// sheet đóng vì state tự đặt về `nil`.
    ///
    /// - Parameter onDismiss: người dùng tự đóng (gạt xuống, chạm ra ngoài) ⇒ dọn
    ///   state. **Không** gọi khi state tự đặt về `nil`.
    func bottomSheet<Content: View>(
        isPresented: Bool,
        onDismiss: @escaping () -> Void,
        background: Color = AppColor.Surface.card,
        cornerRadius: CGFloat = Radius.l,
        dragIndicator: Visibility = .visible,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(BottomSheetModifier(
            isPresented: isPresented,
            onDismiss: onDismiss,
            background: background,
            cornerRadius: cornerRadius,
            dragIndicator: dragIndicator,
            sheetContent: content
        ))
    }
}

/// Struct riêng chỉ để đọc `horizontalSizeClass` **của view mở sheet**.
///
/// ### iPad (IPAD-05)
///
/// Cửa sổ `regular` thì tấm dán đáy thành **form sheet giữa màn** — đó là thứ iPad
/// vẽ cho `.sheet` và là thứ người dùng iPad chờ. Ở đó detent bị hệ thống bỏ qua, nên
/// đo chiều cao (`fixedSize` + `sheetFitHeight`) là thừa, và tệ hơn: nội dung bị ép
/// về chiều cao tự nhiên rồi dính lên đỉnh một form sheet cao hơn nó. Nhánh regular
/// bỏ phần đo, cho nội dung lấp form sheet, và (iOS 18+) xin `.form` cho rõ ràng.
///
/// Size class đọc ở **view mở**, không ở trong sheet: bên trong một form sheet iPad
/// có thể báo `compact`, tức là đúng cái bẫy cần tránh.
///
/// iPad Split View ⅓ là `compact` → vẫn là tấm dán đáy như iPhone. Đúng ý.
private struct BottomSheetModifier<SheetContent: View>: ViewModifier {

    let isPresented: Bool
    let onDismiss: () -> Void
    let background: Color
    let cornerRadius: CGFloat
    let dragIndicator: Visibility
    let sheetContent: () -> SheetContent

    @Environment(\.horizontalSizeClass) private var sizeClass

    func body(content: Content) -> some View {
        let isRegular = sizeClass == .regular
        content.sheet(
            isPresented: Binding(
                get: { isPresented },
                set: { if !$0 { onDismiss() } }
            )
        ) {
            sheetContent()
                .modifier(BottomSheetSizing(isRegular: isRegular))
                .sheetDragIndicator(isRegular ? .hidden : dragIndicator)
                .sheetCornerRadius(cornerRadius)
                // Nền của **cả tấm sheet**, không chỉ của content.
                //
                // Detent cao bằng nội dung, nhưng tấm sheet còn dải safe area dưới
                // (home indicator) mà nội dung không với tới. Không đặt cái này thì dải
                // đó là màu mặc định của hệ thống, và nó lộ ra thành một vệt khác màu
                // dưới đáy — nhìn như card bị hụt.
                .sheetBackground(background)
        }
    }
}

private struct BottomSheetSizing: ViewModifier {

    let isRegular: Bool

    // Rẽ nhánh ở đây đổi identity của nội dung sheet khi size class đổi lúc sheet
    // đang mở (kéo Split View qua mốc ⅓). Hiếm, và hai nhánh vốn là hai kiểu trình
    // bày khác nhau — chấp nhận, thay vì giữ một bộ modifier sai cho một trong hai.
    @ViewBuilder
    func body(content: Content) -> some View {
        if isRegular {
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .formSheetSizing()
        } else {
            content
                // `fixedSize` **trước** `sheetFitHeight`, và nó không phải tuỳ chọn.
                //
                // Chiều cao sheet suy ra từ chiều cao nội dung, nên hai thứ đó là một
                // vòng: SwiftUI đề nghị chiều cao detent hiện tại, nội dung co vào cho
                // vừa, phép đo trả về con số đã co, detent chốt ở đó. Vòng này *đứng
                // yên ở chỗ sai* — một câu mô tả hai dòng bị cắt còn một dòng và ở lại
                // như vậy.
                //
                // `fixedSize(horizontal: false, vertical: true)` bắt nội dung báo chiều
                // cao **nó muốn**, không phải chiều cao được đề nghị, nên phép đo đúng.
                .fixedSize(horizontal: false, vertical: true)
                .sheetFitHeight()
        }
    }
}

private extension View {

    /// `presentationSizing` chỉ có từ iOS 18. Trước đó `.sheet` trên iPad regular vốn
    /// đã là form sheet, nên nhánh cũ không cần làm gì.
    @ViewBuilder
    func formSheetSizing() -> some View {
        if #available(iOS 18.0, *) {
            self.presentationSizing(.form)
        } else {
            self
        }
    }
}

#Preview("Bottom sheet") {
    AppColor.Surface.background
        .ignoresSafeArea()
        .bottomSheet(isPresented: true, onDismiss: {}) {
            VStack(spacing: Spacing.m) {
                Text(verbatim: "Tấm dán đáy")
                    .font(AppFont.titleM)
                Text(verbatim: "Cao vừa nội dung, có nền presentation, gạt xuống đóng được.")
                    .font(AppFont.body)
                    .foregroundStyle(AppColor.Text.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(Spacing.l)
            .frame(maxWidth: .infinity)
        }
}
