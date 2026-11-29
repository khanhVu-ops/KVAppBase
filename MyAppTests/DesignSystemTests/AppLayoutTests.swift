import XCTest
@testable import MyApp

/// `AppLayout.resolve` quyết định layout iPad cho cả app (IPAD-01), và nó là hàm
/// thuần — nên ghim nó ở đây rẻ hơn chụp màn iPad ở ba kích thước.
final class AppLayoutTests: XCTestCase {

    // Size class do hệ thống quyết định: cửa sổ compact rộng tới đâu vẫn là compact.
    // iPhone Pro Max ngang (~932pt) không được nhận layout iPad.
    func test_compactSizeClass_isAlwaysCompact_whateverTheWidth() {
        XCTAssertEqual(AppLayout.resolve(isRegularWidth: false, containerWidth: 932).size, .compact)
        XCTAssertEqual(AppLayout.resolve(isRegularWidth: false, containerWidth: 1_376).size, .compact)
    }

    func test_regularSizeClass_splitsAtWideThreshold() {
        // iPad 11" dọc
        XCTAssertEqual(AppLayout.resolve(isRegularWidth: true, containerWidth: 834).size, .regular)
        // iPad 13" dọc — iPad lớn nhất ở chiều dọc vẫn chỉ là regular
        XCTAssertEqual(AppLayout.resolve(isRegularWidth: true, containerWidth: 1_032).size, .regular)
        // iPad 11" ngang
        XCTAssertEqual(AppLayout.resolve(isRegularWidth: true, containerWidth: 1_194).size, .wide)
        XCTAssertEqual(
            AppLayout.resolve(isRegularWidth: true, containerWidth: AppLayout.wideThreshold).size,
            .wide
        )
    }

    func test_columns_fallBackToRegular_whenWideIsNotGiven() {
        let wide = AppLayout.resolve(isRegularWidth: true, containerWidth: 1_376)
        XCTAssertEqual(wide.columns(compact: 1, regular: 2), 2)
        XCTAssertEqual(wide.columns(compact: 1, regular: 2, wide: 3), 3)
        XCTAssertEqual(AppLayout.compact.columns(compact: 1, regular: 2, wide: 3), 1)
    }

    // Màn rộng hơn thì lề không được hẹp hơn — nội dung dính mép trên iPad là bug.
    func test_padding_neverShrinksAsWindowGrows() {
        let sizes = [
            AppLayout.compact,
            AppLayout.resolve(isRegularWidth: true, containerWidth: 834),
            AppLayout.resolve(isRegularWidth: true, containerWidth: 1_194)
        ]
        let paddings = sizes.map(\.horizontalPadding)
        XCTAssertEqual(paddings, paddings.sorted())
    }
}
