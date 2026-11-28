import CoreGraphics
import Testing
@testable import Slide

struct IslandGeometryTests {
    /// The values a MacBook Pro (Mac17,13, PROLED XDR) reported on 2026-11-28.
    @Test func macBookProCutout() throws {
        let geometry = try #require(IslandGeometry.from(
            screenFrame: CGRect(x: 0, y: 0, width: 1512, height: 993),
            topLeft: CGRect(x: 0, y: 953, width: 726.5, height: 40),
            topRight: CGRect(x: 785.5, y: 953, width: 726.5, height: 40)))
        #expect(geometry.cutout.width == 59)
        #expect(geometry.cutout.midX == 756)
        #expect(geometry.cutout.height == 34)
        #expect(geometry.cutout.maxY == 990)
        #expect(geometry.topInset == 3)
    }

    @Test func screenWithoutCutout() {
        #expect(IslandGeometry.from(screenFrame: CGRect(x: 0, y: 0, width: 1920, height: 1080), topLeft: nil, topRight: nil) == nil)
    }

    @Test func secondScreenOffsetsCarryThrough() throws {
        // A screen placed to the right of the main one: its areas come in global coordinates.
        let geometry = try #require(IslandGeometry.from(
            screenFrame: CGRect(x: 1512, y: 0, width: 1512, height: 993),
            topLeft: CGRect(x: 1512, y: 953, width: 726.5, height: 40),
            topRight: CGRect(x: 2297.5, y: 953, width: 726.5, height: 40)))
        #expect(geometry.cutout.midX == 2268)
    }
}
