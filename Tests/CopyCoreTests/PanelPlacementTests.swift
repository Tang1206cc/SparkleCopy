import XCTest
import CoreGraphics
@testable import CopyCore

final class PanelPlacementTests: XCTestCase {
    let main = CGRect(x: 0, y: 0, width: 1440, height: 875)
    let left = CGRect(x: -1920, y: -120, width: 1920, height: 1055)
    let size = CGSize(width: 620, height: 430)

    func testCrossDisplayPositionIsRestoredWithoutSnappingToOneScreen() {
        let origin = CGPoint(x: -230, y: 220)
        let restored = PanelPlacement.frame(savedOrigin: origin, size: size, visibleFrames: [main, left], pointer: CGPoint(x: 1300, y: 700), horizontal: false)
        XCTAssertEqual(restored?.origin, origin)
        XCTAssertEqual(restored?.size, size)
    }
    func testLeftAndAboveDisplaysKeepTheirOwnCoordinateSpace() {
        let above = CGRect(x: 280, y: 900, width: 1800, height: 1000)
        for origin in [CGPoint(x: -1750, y: 100), CGPoint(x: 800, y: 1350)] {
            let restored = PanelPlacement.frame(savedOrigin: origin, size: size, visibleFrames: [main, left, above], pointer: .zero, horizontal: false)
            XCTAssertEqual(restored?.origin, origin)
        }
    }
    func testReachableRightDragAreaKeepsPositionEvenIfLeftSideIsOffscreen() {
        let origin = CGPoint(x: -400, y: 100)
        XCTAssertEqual(PanelPlacement.frame(savedOrigin: origin, size: size, visibleFrames: [main], pointer: .zero, horizontal: false)?.origin, origin)
    }
    func testDisconnectedDisplayRecoversToVisibleScreen() {
        let restored = PanelPlacement.frame(savedOrigin: CGPoint(x: -1750, y: 100), size: size, visibleFrames: [main], pointer: CGPoint(x: 600, y: 500), horizontal: false)
        XCTAssertNotNil(restored)
        XCTAssertTrue(main.contains(restored!))
    }
    func testHiddenTopBarAndInvalidCoordinatesAreRecovered() {
        for origin in [CGPoint(x: 400, y: 850), CGPoint(x: CGFloat.nan, y: 100)] {
            let restored = PanelPlacement.frame(savedOrigin: origin, size: size, visibleFrames: [main], pointer: CGPoint(x: 500, y: 500), horizontal: false)
            XCTAssertNotNil(restored)
            XCTAssertTrue(main.contains(restored!))
        }
    }
    func testHorizontalLayoutFitsSmallScreenAndEmptyDisplaysDoNotCrash() {
        let small = CGRect(x: -800, y: 0, width: 700, height: 500)
        let frame = PanelPlacement.frame(savedOrigin: nil, size: CGSize(width: 820, height: 294), visibleFrames: [small], pointer: CGPoint(x: -500, y: 250), horizontal: true)
        XCTAssertTrue(small.contains(frame!))
        XCTAssertEqual(frame?.width, 676)
        XCTAssertEqual(frame?.minY, 14)
        XCTAssertNil(PanelPlacement.frame(savedOrigin: .zero, size: size, visibleFrames: [], pointer: .zero, horizontal: false))
    }
}
