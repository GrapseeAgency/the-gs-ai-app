import XCTest
import CoreGraphics
@testable import GSApp

final class ArgentOverlayTests: XCTestCase {
    func testInlineMetadataUsesQuietGlassWithoutBlurOrShadow() {
        let role = GsGlassRole.inlineLabel
        XCTAssertEqual(role.elevation, 0)
        XCTAssertNil(role.material)
        XCTAssertGreaterThan(role.fillAlpha, 0)
        XCTAssertLessThan(role.fillAlpha, 1)
        XCTAssertGreaterThan(role.veilingAlpha, 0)
    }

    func testCompactGlassUsesNoPerIconBackdropBlur() {
        let compact = GsGlassRole.compactControl
        XCTAssertNil(compact.material)
        XCTAssertLessThan(compact.elevation, GsGlassRole.elevated.elevation)
        XCTAssertLessThan(compact.elevation, GsGlassRole.floatingControl.elevation)
        XCTAssertGreaterThan(compact.fillAlpha, GsGlassRole.floatingControl.fillAlpha)
        XCTAssertGreaterThanOrEqual(compact.rimStrength, GsGlassRole.elevated.rimStrength)
    }

    func testOnlyExplicitTransientSurfacesExtendTheComponentLimit() {
        XCTAssertTrue(gsArgentComponentSize(CGSize(width: 36, height: 36)))
        XCTAssertFalse(gsArgentComponentSize(CGSize(width: 248, height: 540)))
        XCTAssertTrue(gsArgentComponentSize(CGSize(width: 248, height: 540), overlayPanel: true))
        XCTAssertTrue(gsArgentComponentSize(CGSize(width: 360, height: 780), overlayPanel: true))
        XCTAssertTrue(gsArgentComponentSize(CGSize(width: 780, height: 360), overlayPanel: true))
        XCTAssertTrue(gsArgentComponentSize(CGSize(width: 360, height: 1200), overlayPanel: true))
        XCTAssertTrue(gsArgentComponentSize(CGSize(width: 1366, height: 1024), overlayPanel: true))
        XCTAssertFalse(gsArgentComponentSize(CGSize(width: 1366, height: 1024)))
        XCTAssertFalse(gsArgentComponentSize(CGSize(width: 2049, height: 500), overlayPanel: true))
        XCTAssertFalse(gsArgentComponentSize(CGSize(width: CGFloat.nan, height: 40), overlayPanel: true))
    }
}
