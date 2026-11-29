import XCTest
@testable import MyApp

final class AppMotionTests: XCTestCase {

    // Danh sách dài không được bắt phần tử cuối chờ lâu: độ trễ có trần.
    func test_staggerDelay_isCapped() {
        XCTAssertEqual(AppMotion.staggerDelay(0), 0)
        XCTAssertEqual(AppMotion.staggerDelay(2), 0.08, accuracy: 0.0001)
        XCTAssertEqual(AppMotion.staggerDelay(30), AppMotion.staggerDelay(8))
        XCTAssertEqual(AppMotion.staggerDelay(-1), 0)
    }

    // Reduce Motion biến mọi chuyển động không gian thành crossfade, không tắt hẳn.
    func test_resolved_reduceMotion_fallsBackToFade() {
        XCTAssertEqual(AppMotion.resolved(AppMotion.emphasized, reduceMotion: true), AppMotion.fade)
        XCTAssertEqual(AppMotion.resolved(AppMotion.emphasized, reduceMotion: false), AppMotion.emphasized)
    }
}
