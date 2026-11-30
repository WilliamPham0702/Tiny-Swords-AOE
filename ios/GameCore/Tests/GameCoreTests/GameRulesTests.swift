import XCTest
@testable import GameCore

/// Luật game phải cho kết quả giống hệt bản web (số tham chiếu lấy từ src/game và src/map của bản web).
final class GameRulesTests: XCTestCase {
    func testRngMatchesWeb() {
        let r = Mulberry32(42)
        XCTAssertEqual(r.next(), 0.6011037519201636, accuracy: 1e-15)
        XCTAssertEqual(r.next(), 0.44829055899754167, accuracy: 1e-15)
        XCTAssertEqual(r.next(), 0.8524657934904099, accuracy: 1e-15)
    }

    func testEuropeMapMatchesWeb() throws {
        let m = try XCTUnwrap(EuropeMap.shared)
        XCTAssertEqual(m.playable.count, 15)
        let caps = Dictionary(uniqueKeysWithValues: m.playable.map { ($0.code, "\($0.capital.col),\($0.capital.row)") })
        XCTAssertEqual(caps["FRA"], "34,86")
        XCTAssertEqual(caps["ESP"], "15,122")
        XCTAssertEqual(caps["HUN"], "70,97")
        XCTAssertEqual(m.playableNeighbors()["FRA"], ["DEU", "ESP", "GBR", "ITA"])
        let fra = try XCTUnwrap(m.info("FRA")), deu = try XCTUnwrap(m.info("DEU"))
        XCTAssertEqual(m.findPath(from: fra.capital, to: deu.capital)?.count, 46)
    }

    func testMatchAndFlowMatchWeb() throws {
        let m = try XCTUnwrap(EuropeMap.shared)
        let match = createMatch(seed: 12345, playable: playableCountries.map(\.code), geo: EuropeGeo(m))
        XCTAssertEqual(match.countries.map(\.code), ["DEU", "FRA", "GBR", "ESP", "ITA"])
        XCTAssertEqual(match.countries.map(\.speed), [90, 95, 105, 100, 110])
        XCTAssertEqual(match.viewer, "ESP")

        let path = { (a: String, b: String) -> Int in
            m.findPath(from: m.info(a)!.capital, to: m.info(b)!.capital)?.count ?? 1
        }
        let flow = MatchFlow(setup: match, travelTiles: path, rand: Mulberry32(seed: match.seed ^ 0x5EED))
        var log: [String] = []
        var i = 0
        while i < 20000 && flow.phase != .over {
            for e in flow.advance(0.5) {
                switch e {
                case let .battleEnd(_, winner, loser): log.append("\(winner)>\(loser)")
                case let .over(winner, _): log.append("over:\(winner)")
                default: break
                }
            }
            i += 1
        }
        XCTAssertEqual(log.joined(separator: " "), "FRA>ITA ESP>DEU ESP>FRA GBR>ESP over:GBR")
        XCTAssertEqual(flow.time, 502, accuracy: 0.01)
    }

    func testPrepThenWarAndEconomyGrows() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 40 }, rand: Mulberry32(1))
        flow.advance(60)
        XCTAssertEqual(flow.phase, .prep)
        XCTAssertNil(flow.battle)
        let e = flow.economy[match.viewer]!
        XCTAssertGreaterThan(e.wood, 0)
        XCTAssertGreaterThan(e.workers, Config.startWorkers)
        flow.advance(250)
        XCTAssertEqual(flow.phase, .war)
    }

    func testDirectorFollowsViewerAndHonoursManual() {
        let match = createMatch(seed: 3, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 40 }, rand: Mulberry32(2))
        let d = CameraDirector()
        XCTAssertEqual(d.update(1, flow), .country(match.viewer))
        d.takeManual(.overview)
        XCTAssertEqual(d.update(1, flow), .overview)
        _ = d.update(CameraDirector.manualHold, flow)
        XCTAssertNotNil(d.update(0.1, flow))
    }
}

/// Lính, Vua, quái trên bản đồ riêng (giống tests/units.test.ts của bản web).
final class UnitsTests: XCTestCase {
    private func sim(_ code: String = "FRA") throws -> (LocalSim, LocalMap) {
        let m = try XCTUnwrap(LocalMaps.all[code])
        let grid = SimGrid(cols: m.cols, rows: m.rows,
                           step: { m.step($0, $1, $2, $3) },
                           own: { m.ownerAt($0, $1) == .own && m.walkable($0, $1) })
        return (LocalSim(grid: grid, castle: m.capital, rand: Mulberry32(9)), m)
    }

    func testSoldiersPatrolInsideTerritory() throws {
        let (s, m) = try sim()
        for t in SoldierType.allCases { s.addSoldier(t) }
        let start = s.soldiers.map(\.pos)
        for _ in 0..<600 { s.step(0.1, war: false) }
        let moved = zip(start, s.soldiers.map(\.pos)).filter { hypot($0.x - $1.x, $0.y - $1.y) > 1 }.count
        XCTAssertGreaterThan(moved, 0)
        for u in s.soldiers { XCTAssertTrue(m.walkable(Int(u.x), Int(u.y))) }
    }

    func testKingFollowsStrengthAndGetsEscort() throws {
        let (s, _) = try sim()
        let k = s.addKing(.warrior, strength: 150)
        XCTAssertEqual(k.maxHp, 1500)
        s.setKingStrength(300)
        XCTAssertEqual(s.king?.maxHp, 3000)
        for _ in 0..<4 { s.addSoldier(.archer) }
        var escorted = false
        for _ in 0..<1200 {
            s.step(0.1, war: false)
            if s.soldiers.contains(where: { $0.state == .escort }) { escorted = true }
        }
        XCTAssertTrue(escorted)
        s.removeKing()
        XCTAssertNil(s.king)
    }

    func testWarGathersSoldiersInFrontOfCastle() throws {
        let (s, m) = try sim()
        for _ in 0..<6 { s.addSoldier(.warrior) }
        for _ in 0..<300 { s.step(0.1, war: false) }
        for _ in 0..<400 { s.step(0.1, war: true) }
        let gate = Pt(Double(m.capital.col) + 0.5, Double(m.capital.row) + 1.5)
        for u in s.soldiers { XCTAssertLessThan(hypot(u.x - gate.x, u.y - gate.y), 5) }
    }
}
