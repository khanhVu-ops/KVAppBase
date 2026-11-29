import SwiftUI
import UIKit

/// Token chuyển động — vai trò của nó giống `AppColor`: màn hình gọi **tên**, không
/// gọi số. Skill `ui-motion` trong KVAppKit nói khi nào dùng cái nào; luật 16 của
/// `check-arch.sh` chặn `.spring(...)` / `.easeInOut(...)` viết tay trong `Features/`.
///
/// Vì sao spring chứ không phải ease: spring tiếp tục từ vận tốc hiện tại khi bị
/// ngắt giữa chừng (bấm hai lần, kéo ngược), còn ease nhảy về đầu đường cong. Mọi
/// thứ người dùng chạm vào đều có thể bị ngắt, nên mặc định là spring.
///
/// Số ở đây viết theo `response` / `dampingFraction` để chạy được từ iOS 16 —
/// `.snappy` / `.smooth` / `.bouncy` chỉ có từ iOS 17.
enum AppMotion {

    /// Phản hồi tức thì: nhấn nút, chọn chip, bật toggle, đổi tab. ~0.25s, không nảy.
    static let quick = Animation.spring(response: 0.25, dampingFraction: 0.9)

    /// Đổi bố cục trong màn: mở rộng card, hiện/ẩn block, chèn/xoá item. ~0.35s.
    static let standard = Animation.spring(response: 0.35, dampingFraction: 0.86)

    /// Thứ đáng chú ý xuất hiện: bubble menu, sticker thả vào canvas, banner nổi,
    /// hero card. Nảy nhẹ — dùng ít, mỗi màn một chỗ là đủ.
    static let emphasized = Animation.spring(response: 0.45, dampingFraction: 0.72)

    /// Đổi nội dung tại chỗ không có chuyển động không gian: crossfade, đổi ảnh,
    /// loading → content. Cũng là thứ thay cho mọi animation khi bật Reduce Motion.
    static let fade = Animation.easeInOut(duration: 0.22)

    /// Độ trễ cho phần tử thứ `index` khi một danh sách xuất hiện lần đầu.
    /// Chặn ở `maxSteps`: phần tử thứ 30 mà chờ 1.2s là người dùng thấy app chậm.
    static func staggerDelay(_ index: Int, step: Double = 0.04, maxSteps: Int = 8) -> Double {
        Double(min(max(index, 0), maxSteps)) * step
    }

    /// Animation thật sự sẽ chạy: Reduce Motion thì mọi chuyển động không gian thành
    /// crossfade. Không trả `nil` — tắt hẳn animation làm nội dung nhảy cụt, khó theo
    /// hơn cả chuyển động.
    static func resolved(_ animation: Animation, reduceMotion: Bool) -> Animation {
        reduceMotion ? fade : animation
    }
}

/// `withAnimation` có tôn trọng Reduce Motion. Dùng cho thay đổi state xuất phát từ
/// action của View (bấm, kéo thả xong):
///
/// ```swift
/// Button { withAppAnimation(AppMotion.standard) { isExpanded.toggle() } } label: { … }
/// ```
///
/// ViewModel **không** gọi hàm này: animation là việc của View. ViewModel đổi
/// `state`, View chọn animate bằng `.animation(AppMotion…, value: state.x)`.
@MainActor
@discardableResult
func withAppAnimation<Result>(
    _ animation: Animation = AppMotion.standard,
    _ body: () throws -> Result
) rethrows -> Result {
    try withAnimation(
        AppMotion.resolved(animation, reduceMotion: UIAccessibility.isReduceMotionEnabled),
        body
    )
}

extension View {

    /// `.animation(_:value:)` có tôn trọng Reduce Motion — bản dùng trong View.
    func appAnimation<V: Equatable>(_ animation: Animation = AppMotion.standard, value: V) -> some View {
        modifier(AppAnimationModifier(animation: animation, value: value))
    }

    /// Xuất hiện lần đầu: mờ → rõ và trượt lên 8pt, trễ theo vị trí trong danh sách.
    /// Chỉ chạy **một lần** cho mỗi view (không chạy lại khi cuộn ra rồi vào).
    func appearAnimation(index: Int = 0) -> some View {
        modifier(AppearAnimationModifier(index: index))
    }
}

private struct AppAnimationModifier<V: Equatable>: ViewModifier {
    let animation: Animation
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(AppMotion.resolved(animation, reduceMotion: reduceMotion), value: value)
    }
}

private struct AppearAnimationModifier: ViewModifier {
    let index: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            // Reduce Motion: chỉ mờ → rõ, không trượt.
            .offset(y: isVisible || reduceMotion ? 0 : 8)
            .onAppear {
                guard !isVisible else { return }
                withAnimation(
                    AppMotion.resolved(AppMotion.standard, reduceMotion: reduceMotion)
                        .delay(AppMotion.staggerDelay(index))
                ) {
                    isVisible = true
                }
            }
    }
}

/// Nút co nhẹ khi nhấn — dùng cho card, tile, icon button không có style riêng.
/// Reduce Motion: chỉ mờ đi, không co.
struct PressableButtonStyle: ButtonStyle {

    var scale: CGFloat = 0.97
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(AppMotion.quick, value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PressableButtonStyle {
    static var pressable: PressableButtonStyle { PressableButtonStyle() }
}

#Preview("Motion") {
    MotionPreview()
}

private struct MotionPreview: View {
    @State private var isExpanded = false

    var body: some View {
        VStack(spacing: Spacing.m) {
            ForEach(0..<4, id: \.self) { index in
                RoundedRectangle(cornerRadius: Radius.m)
                    .fill(AppColor.Surface.card)
                    .frame(height: isExpanded && index == 0 ? 140 : 64)
                    .appearAnimation(index: index)
            }
            Button {
                withAppAnimation { isExpanded.toggle() }
            } label: {
                Text(verbatim: "Mở rộng card đầu")
            }
            .buttonStyle(.pressable)
        }
        .padding(Spacing.l)
    }
}
