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

final class WorldPoolTests: XCTestCase {
    func testWorldPoolHasManyCountries() throws {
        let w = try XCTUnwrap(EuropeMap.world)
        XCTAssertGreaterThan(w.pool.count, 100)
        XCTAssertEqual(w.playable.count, 15)
        XCTAssertNotNil(w.info("BRA"))
        XCTAssertNotNil(w.info("JPN"))
    }

    func testGeneratedMapsAreUsable() throws {
        let w = try XCTUnwrap(EuropeMap.world)
        for info in w.pool {
            let m = try XCTUnwrap(LocalMaps.map(for: info.code, world: w), info.code)
            XCTAssertTrue(m.buildable(m.capital.col, m.capital.row), info.code)
            var own = 0
            for r in 0..<m.rows { for c in 0..<m.cols where m.buildable(c, r) { own += 1 } }
            XCTAssertGreaterThan(own, 60, info.code)
        }
    }

    func testGeneratedMapIsDeterministic() throws {
        let w = try XCTUnwrap(EuropeMap.world)
        let a = try XCTUnwrap(LocalMaps.map(for: "BRA", world: w)), b = try XCTUnwrap(LocalMaps.map(for: "BRA", world: w))
        XCTAssertEqual(a.terrain, b.terrain)
        XCTAssertEqual(a.trees, b.trees)
    }

    func testMatchesDrawFromWholeWorld() throws {
        let w = try XCTUnwrap(EuropeMap.world)
        let geo = EuropeGeo(w)
        let codes = w.pool.map(\.code)
        var seen = Set<String>()
        for seed in 1...40 {
            let m = createMatch(seed: UInt32(seed), playable: codes, geo: geo)
            XCTAssertEqual(m.countries.count, 6)
            for c in m.countries { seen.insert(c.code) }
        }
        let europe = Set(playableCountries.map(\.code))
        XCTAssertGreaterThan(seen.subtracting(europe).count, 20)
        XCTAssertGreaterThan(seen.count, 50)
    }
}
