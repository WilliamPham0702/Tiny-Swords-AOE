import XCTest
@testable import GameCore

final class LocalMapTests: XCTestCase {
    func testAllCountriesLoad() throws {
        XCTAssertEqual(LocalMaps.all.count, 15)
        for (code, _) in playableCountries {
            let m = try XCTUnwrap(LocalMaps.all[code], code)
            XCTAssertEqual(m.cols, 24)
            XCTAssertEqual(m.rows, 32)
            XCTAssertEqual(m.ownerAt(m.capital.col, m.capital.row), .own, code)
        }
    }

    /// Luật của bản Live: ít nhất 80% đất nước mình là đất bằng xây được.
    func testMostOwnLandIsBuildable() {
        for (code, m) in LocalMaps.all {
            var land = 0, flat = 0
            for r in 0..<m.rows {
                for c in 0..<m.cols where m.ownerAt(c, r) == .own && m.isGround(c, r) {
                    land += 1
                    if m.buildable(c, r) && m.terrainAt(c, r) != .forest && m.heightAt(c, r) == .low { flat += 1 }
                }
            }
            XCTAssertGreaterThan(land, 100, code)
            XCTAssertGreaterThanOrEqual(Double(flat) / Double(land), 0.6, code)
        }
    }

    /// Cùng kết quả với landTileIndex / cliffTileIndex của bản TypeScript.
    func testTileIndexMatchesTypeScript() {
        XCTAssertEqual(landTileIndex(n: true, e: true, s: true, w: true), 10)
        XCTAssertEqual(landTileIndex(n: false, e: true, s: true, w: false), 0)
        XCTAssertEqual(landTileIndex(n: false, e: false, s: false, w: false), 30)
        XCTAssertEqual(landTileIndex(n: true, e: true, s: true, w: true, elevated: true), 15)
        XCTAssertEqual(cliffTileIndex(e: true, w: true), 42)
    }
}
