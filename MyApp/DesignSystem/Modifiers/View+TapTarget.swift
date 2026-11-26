import SwiftUI

// MARK: - Vùng chạm (luật DS-03 trong AGENTS.md)

extension View {

    /// Nới **vùng chạm** của control lên tối thiểu 44×44pt mà không đổi kích thước nhìn thấy.
    ///
    /// Gắn vào **label** của `Button`, không gắn vào `Button`:
    /// ```swift
    /// Button(action: onClose) {
    ///     Image("ic_close").tapTarget()
    /// }
    /// ```
    ///
    /// - Đủ chỗ: frame thật lớn lên tới `side`, icon vẫn đứng giữa đúng cỡ Figma.
    /// - Thiếu chỗ: co theo phần không gian view cha đề xuất, nhưng không bao giờ nhỏ
    ///   hơn chính control.
    /// - Vùng chạm là **frame trong layout**, không tràn ra ngoài — nên hai control
    ///   cạnh nhau không bao giờ lấn vùng chạm của nhau (khác `contentShape` âm inset).
    ///   Nút to ra làm lệch so với Figma thì trừ bớt spacing xung quanh để bù.
    func tapTarget(_ side: CGFloat = AppSize.minTapTarget) -> some View {
        TapTargetLayout(side: side) { self }
            .contentShape(Rectangle())
    }
}

/// Layout một con: lấy cỡ tự nhiên của control rồi nới mỗi chiều lên `side`,
/// chặn trên bởi đề xuất của view cha.
private struct TapTargetLayout: Layout {
    let side: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let natural = child.sizeThatFits(proposal)
        return CGSize(
            width: Self.expand(natural.width, to: side, limit: proposal.width),
            height: Self.expand(natural.height, to: side, limit: proposal.height)
        )
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        let natural = child.sizeThatFits(proposal)
        child.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: ProposedViewSize(natural))
    }

    /// `max(natural, min(side, limit))` — không nhỏ hơn control, không lớn hơn chỗ cha cấp.
    static func expand(_ natural: CGFloat, to side: CGFloat, limit: CGFloat?) -> CGFloat {
        let available = limit.map { $0.isFinite ? $0 : side } ?? side
        return max(natural, min(side, available))
    }
}

#Preview("tapTarget") {
    HStack(spacing: 0) {
        Button {} label: { Image(systemName: "xmark").tapTarget() }
            .border(Color.red.opacity(0.4))
        Button {} label: { Image(systemName: "heart").tapTarget() }
            .border(Color.blue.opacity(0.4))
    }
    .padding()
}
