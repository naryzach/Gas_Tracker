import XCTest
@testable import GasTrackerKit

final class MonotoneCubicTests: XCTestCase {
    func testPrepareSortsAndMergesDuplicateX() {
        let pts = [
            Point2D(x: 3.0, y: 10.0),
            Point2D(x: 1.0, y: 4.0),
            Point2D(x: 1.0001, y: 6.0),
            Point2D(x: 2.0, y: 8.0)
        ]
        let prepared = MonotoneCubic.prepare(pts)
        XCTAssertEqual(prepared.count, 3)
        XCTAssertEqual(prepared[0].x, 1.0, accuracy: 1e-4)
        XCTAssertEqual(prepared[0].y, 5.0, accuracy: 1e-4)
        XCTAssertEqual(prepared[1].x, 2.0, accuracy: 1e-4)
        XCTAssertEqual(prepared[2].x, 3.0, accuracy: 1e-4)
    }

    func testMonotoneCubicNeverOvershootsStepData() {
        // Step function: 0, 0, 10, 10 — naive cubic splines overshoot below 0 and above 10
        let pts = [
            Point2D(x: 0, y: 0),
            Point2D(x: 1, y: 0),
            Point2D(x: 2, y: 10),
            Point2D(x: 3, y: 10)
        ]
        let segs = MonotoneCubic.segments(pts)
        XCTAssertEqual(segs.count, 3)

        for i in 0..<segs.count {
            for step in 0...20 {
                let u = Float(step) / 20.0
                let p = MonotoneCubic.evaluate(start: pts[i], segment: segs[i], u: u)
                XCTAssertGreaterThanOrEqual(p.y, -1e-4, "Monotone cubic must never undershoot below 0")
                XCTAssertLessThanOrEqual(p.y, 10.0 + 1e-4, "Monotone cubic must never overshoot above 10")
            }
        }
    }

    func testChartAxisAndHitTestingHelpers() {
        XCTAssertEqual(MonotoneCubic.niceStep(0.8), 1.0, accuracy: 1e-6)
        XCTAssertEqual(MonotoneCubic.niceStep(1.7), 2.0, accuracy: 1e-6)
        XCTAssertEqual(MonotoneCubic.niceStep(2.3), 2.5, accuracy: 1e-6)
        XCTAssertEqual(MonotoneCubic.niceStep(4.2), 5.0, accuracy: 1e-6)
        XCTAssertEqual(MonotoneCubic.niceStep(7.5), 10.0, accuracy: 1e-6)

        let grid = MonotoneCubic.gridValues(lo: 0, hi: 100, step: 25)
        XCTAssertEqual(grid, [0, 25, 50, 75, 100])

        let nearest = MonotoneCubic.nearestTipIndex(xs: [10, 50, 90], hasTip: [true, false, true], touchX: 45)
        XCTAssertEqual(nearest, 0) // index 1 has no tip, index 0 is closer than index 2

        XCTAssertEqual(MonotoneCubic.columnAt(touchX: 55, left: 20, slot: 20, count: 5), 1)
        XCTAssertEqual(MonotoneCubic.columnAt(touchX: 500, left: 20, slot: 20, count: 5), 4)
    }
}
