import XCTest
@testable import HushHoard

/// Метка build_type: по ней статистика отсекает TestFlight, Xcode и ревьюеров Apple.
final class BuildTypeLabelTests: XCTestCase {
    func testDebugAndSimulatorAreDebug() {
        XCTAssertEqual(BuildTypeLabel.make(isDebug: true, isSimulator: false, isSandbox: false), .debug)
        XCTAssertEqual(BuildTypeLabel.make(isDebug: false, isSimulator: true, isSandbox: true), .debug)
    }

    func testSandboxReleaseIsTestFlight() {
        XCTAssertEqual(BuildTypeLabel.make(isDebug: false, isSimulator: false, isSandbox: true), .testflight)
    }

    func testProductionReleaseIsAppStore() {
        XCTAssertEqual(BuildTypeLabel.make(isDebug: false, isSimulator: false, isSandbox: false), .appstore)
        XCTAssertEqual(BuildTypeLabel.appstore.rawValue, "appstore")
    }
}
