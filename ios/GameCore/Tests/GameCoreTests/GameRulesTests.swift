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
        // 5 nước thường như cũ, thêm nước Goblin thứ 6 sát bên.
        XCTAssertEqual(match.countries.prefix(5).map(\.code), ["DEU", "FRA", "GBR", "ESP", "ITA"])
        XCTAssertEqual(match.countries.count, 6)
        XCTAssertEqual(match.countries.map(\.goblin), [false, false, false, false, false, true])
        XCTAssertEqual(match.countries.last?.color, .goblin)
        XCTAssertNotEqual(match.viewer, match.goblin)
        XCTAssertTrue(match.countries.prefix(5).map(\.code).contains(match.viewer))

        let path = { (a: String, b: String) -> Int in
            m.findPath(from: m.info(a)!.capital, to: m.info(b)!.capital)?.count ?? 1
        }
        // Luật trận đã khác bản web (xây dựng, ra lính theo công trình): chỉ kiểm trận kết thúc đúng cách.
        let flow = MatchFlow(setup: match, travelTiles: path, rand: Mulberry32(seed: match.seed ^ 0x5EED))
        flow.setWar(true)  // Chiến tranh bật: nước máy đánh nhau như cũ.
        flow.botDiplomacy = false  // Không hòa hoãn / xây Kỳ quan: ván kết thúc bằng chinh phục.
        var ends = 0
        var i = 0
        var logged = 0
        var repelled = 0
        while i < 20000 && flow.phase != .over {
            for e in flow.advance(0.5) {
                guard case let .battleEnd(b, r) = e else { continue }
                if case .conquered = r, b.defender != match.goblin { ends += 1 }
                if case .repelled = r { repelled += 1 }
                // Nhật ký trận (xem bằng `gh run view --log`): bên đánh, bên thủ, kết quả, bước cuối, quân còn, nhà còn.
                if logged < 150 {
                    logged += 1
                    let left = flow.towns[b.defender]?.buildings.count ?? -1
                    print("BATTLE t=\(Int(flow.time)) \(b.attacker)->\(b.defender) \(b.kind) \(r) stage=\(b.stage) " +
                          "force=\(String(format: "%.1f", b.forceLeft))/\(Int(b.forceStart)) def=\(Int(b.defendStart)) " +
                          "king=\(Int(b.kingHP)) castle=\(Int(b.castleHP)) bLeft=\(left) fight=\(Int(b.elapsed - b.marchSeconds))s")
                }
            }
            i += 1
        }
        print("MATCH END i=\(i) t=\(Int(flow.time)) phase=\(flow.phase) conquered=\(ends) repelled=\(repelled) rivals=\(flow.rivals) goblinFalls=\(flow.goblinFalls)")
        XCTAssertEqual(flow.phase, .over)
        XCTAssertEqual(ends, 4)
        XCTAssertEqual(flow.rivals.count, 1)
        XCTAssertEqual(flow.rivals.first, flow.winner)
        // Nước Goblin không bao giờ bị loại.
        XCTAssertTrue(flow.alive.contains(match.goblin!))
        XCTAssertFalse(flow.eliminated.contains(match.goblin!))
    }

    func testPrepThenWarAndEconomyGrows() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 40 }, rand: Mulberry32(1))
        flow.advance(60)
        XCTAssertEqual(flow.phase, .prep)
        XCTAssertNil(flow.battle)
        let e = flow.economy[match.viewer]!
        XCTAssertGreaterThan(e.wood, 0)
        // Dân = tổng cấp nhà dân (2 nhà cấp 1 = 2 dân).
        XCTAssertEqual(e.workers, 2)
        flow.advance(Config.prepSeconds - 60 - 1)
        XCTAssertEqual(flow.phase, .prep)
        flow.advance(2)
        XCTAssertEqual(flow.phase, .war)
    }

    func testVillagerJobsAndYields() {
        var e = Economy()
        e.workers = 6
        // Tự động: đủ 6 dân, có người làm gỗ và thịt; thiếu gỗ thì dồn người sang gỗ.
        XCTAssertEqual(e.jobs().values.reduce(0, +), 6)
        XCTAssertGreaterThan(e.jobs()[.wood] ?? 0, 0)
        XCTAssertGreaterThan((e.jobs()[.farm] ?? 0) + (e.jobs()[.hunt] ?? 0), 0)
        var poor = e
        poor.wood = 0
        poor.meat = 2000
        poor.gold = 2000
        poor.stone = 2000
        XCTAssertGreaterThanOrEqual(poor.jobs()[.wood] ?? 0, 4)
        var rich = e
        rich.wood = 3000
        rich.meat = 3000
        rich.gold = 0
        rich.stone = 0
        XCTAssertGreaterThanOrEqual((rich.jobs()[.gold] ?? 0) + (rich.jobs()[.stone] ?? 0), 4)
        e.jobPlan = [.gold: 3, .stone: 3]
        XCTAssertEqual(e.jobs()[.gold], 3)
        XCTAssertEqual(e.jobs()[.wood] ?? 0, 0)
        e.workers = 7
        // Dân dư ngoài kế hoạch tự làm tài nguyên đang ít nhất (đầu ván: thịt).
        XCTAssertEqual(e.jobs()[.gold], 3)
        XCTAssertEqual(e.jobs().values.reduce(0, +), 7)
        XCTAssertEqual((e.jobs()[.farm] ?? 0) + (e.jobs()[.hunt] ?? 0), 1)
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 40 }, rand: Mulberry32(1))
        flow.setJobs(match.viewer, [.gold: 1, .stone: 1])
        let before = flow.economy[match.viewer]!
        flow.advance(30)
        let after = flow.economy[match.viewer]!
        XCTAssertGreaterThan(after.gold, before.gold)
        XCTAssertGreaterThan(after.stone, before.stone)
        XCTAssertEqual(after.wood, before.wood, accuracy: 0.001)
    }

    func testWarModeAttacksNearest() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let near = match.countries.map(\.code).first { $0 != me }!
        let flow = MatchFlow(setup: match, travelTiles: { a, b in (a == me && b == near) || (b == me && a == near) ? 5 : 60 }, rand: Mulberry32(1))
        flow.economy[me]!.warriors = 9
        flow.setWarMode(me, true)
        var started: Battle?
        for _ in 0..<40 {
            for e in flow.advance(0.25) { if case let .battle(b) = e { started = b } }
            if started != nil { break }
        }
        XCTAssertEqual(flow.phase, .war)
        XCTAssertEqual(started?.attacker, me)
        XCTAssertEqual(started?.defender, near)
        XCTAssertEqual(flow.stance(me), .attack)
        // Đi đánh: Vua dẫn đầu, kéo 100% lính (9 trên 9), ở nhà không còn ai.
        XCTAssertTrue(flow.kingAway(me))
        XCTAssertEqual(started?.force[.warrior], 9)
        XCTAssertEqual(flow.homeArmy(me)[.warrior], 0)
    }

    func testStanceTargetAndGuards() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let others = match.countries.map(\.code).filter { $0 != me }
        let far = others.last!, ally = others.first!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 20 }, rand: Mulberry32(1))
        flow.economy[me]!.warriors = 4
        flow.economy[me]!.archers = 5
        // Chọn Cung thủ rồi chạm công trình nước khác, chọn Tấn công: chỉ mang toàn bộ Cung thủ, đánh đúng nước đó.
        flow.setStance(me, .attack, target: far, types: [.archer])
        var started: Battle?
        for _ in 0..<40 {
            for e in flow.advance(0.25) { if case let .battle(b) = e { started = b } }
            if started != nil { break }
        }
        XCTAssertEqual(started?.defender, far)
        XCTAssertEqual(started?.force[.archer], 5)
        XCTAssertEqual(started?.force[.warrior], 0)
        // Bảo vệ: 1/3 lính nước bạn cộng vào bên thủ.
        let b = started!
        flow.economy[ally]!.warriors = 9
        let before = flow.battleStrength(b).defend
        flow.setGuard(ally, far)
        XCTAssertEqual(flow.battleStrength(b).defend, before + 3 * Kingdom.strengthPerSoldier, accuracy: 0.001)
        flow.setGuard(me, ally)
        XCTAssertEqual(flow.homeShare(me), 2.0 / 3, accuracy: 0.001)
        flow.setStance(me, .defend)
        XCTAssertFalse(flow.warMode.contains(me))
        XCTAssertEqual(Stance.defend.title, "Phòng thủ")
    }

    /// Thắng chỉ khi giết Vua và đánh sập nhà chính; đánh không lại thì bị đánh lui, không ai bị loại.
    func testConquerNeedsKingAndCastle() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let foe = match.countries.map(\.code).first { $0 != me }!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        flow.economy[me]!.warriors = 30
        flow.economy[foe]!.warriors = 3
        flow.setStance(me, .attack, target: foe)
        var result: BattleResult?
        var last: Battle?
        var sawKing = false, sawCastle = false
        for _ in 0..<4000 where result == nil {
            for e in flow.advance(0.25) { if case let .battleEnd(b, r) = e { result = r; last = b } }
            if let b = flow.battle {
                if b.stage == .king { sawKing = true; XCTAssertEqual(flow.homeArmy(foe).values.reduce(0, +), 0) }
                if b.stage == .castle { sawCastle = true; XCTAssertEqual(b.kingHP, 0) }
            }
        }
        XCTAssertEqual(result, .conquered)
        XCTAssertTrue(sawKing)
        XCTAssertTrue(sawCastle)
        XCTAssertFalse(flow.alive.contains(foe))
        // Bên đánh cũng bị bắn hạ bớt (kéo 100% 30 lính).
        XCTAssertEqual(last?.forceStart, 30)
        XCTAssertLessThan(last?.forceLeft ?? 99, 30)

        // Đánh nước mạnh hơn nhiều: bị đánh lui, hai nước vẫn còn.
        let match2 = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let f2 = MatchFlow(setup: match2, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        f2.economy[me]!.warriors = 2
        f2.economy[foe]!.warriors = 40
        f2.setStance(me, .attack, target: foe)
        var r2: BattleResult?
        for _ in 0..<4000 where r2 == nil { for e in f2.advance(0.25) { if case let .battleEnd(_, r) = e { r2 = r } } }
        XCTAssertEqual(r2, .repelled)
        XCTAssertTrue(f2.alive.contains(foe))
        XCTAssertTrue(f2.alive.contains(me))
    }

    /// Chọn lính rồi chạm một nhà nước khác: chỉ đánh sập đúng nhà đó rồi kéo quân về, nước kia vẫn còn.
    func testStrikeOnlyHitsChosenBuilding() throws {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let foe = match.countries.map(\.code).first { $0 != me && $0 != match.goblin }!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        let target = try XCTUnwrap(flow.towns[foe]?.buildings.first { $0.kind != .castle })
        let before = flow.towns[foe]!.buildings.count
        flow.economy[me]!.warriors = 30
        flow.economy[foe]!.warriors = 3
        XCTAssertEqual(flow.stance(me), .patrol)
        XCTAssertEqual(flow.stance(foe), .auto)
        flow.setStance(foe, .defend)
        flow.setStance(me, .attack, target: foe, building: target.id)
        var result: BattleResult?
        var kind: BattleKind?
        for _ in 0..<4000 where result == nil {
            for e in flow.advance(0.25) {
                if case let .battle(b) = e, b.attacker == me { kind = b.kind }
                if case let .battleEnd(b, r) = e, b.attacker == me { result = r }
            }
        }
        XCTAssertEqual(kind, .strike)
        XCTAssertEqual(result, .struck(target.kind))
        XCTAssertTrue(flow.alive.contains(foe))
        // Nhà bị đánh sập vẫn còn đó, chỉ ở trạng thái sập.
        XCTAssertGreaterThanOrEqual(flow.towns[foe]!.buildings.count, before)
        XCTAssertEqual(flow.towns[foe]!.buildings.first { $0.id == target.id }?.ruined, true)
        XCTAssertTrue(flow.towns[foe]!.buildings.contains { $0.kind == .castle })
        // Xong thì kéo quân về, thôi tấn công.
        XCTAssertEqual(flow.stance(me), .patrol)
        XCTAssertNil(flow.attackBuilding[me])
    }

    /// Thế Tự động: nước mạnh tấn công, nước yếu phòng thủ.
    func testAutoStanceFollowsStrength() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 400 }, rand: Mulberry32(1))
        flow.setWar(true)  // Chiến tranh bật: nước máy đánh nhau như cũ.
        let rivals = flow.rivals.filter { $0 != match.viewer }
        guard rivals.count >= 2 else { return }
        let strong = rivals[0], weak = rivals[1]
        flow.economy[strong]!.warriors = 200
        flow.economy[weak]!.warriors = 0
        _ = flow.advance(1)
        XCTAssertEqual(flow.posture(strong), .attack)
        XCTAssertEqual(flow.posture(weak), .defend)
    }

    /// Nước Goblin: đánh bại thì bên thắng nhận rất nhiều tài nguyên, Goblin xây lại từ đầu, không bị loại.
    func testGoblinFallsGivesRewardAndRebuilds() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let g = match.goblin!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        flow.grant(g, wood: 2000, meat: 2000)
        flow.perform(g, .build(.barracks))
        flow.economy[g]!.warriors = 2
        flow.economy[me]!.warriors = 40
        let before = flow.economy[me]!.wood
        flow.setStance(me, .attack, target: g)
        var result: BattleResult?
        var fell: Stock?
        for _ in 0..<4000 where fell == nil {
            for e in flow.advance(0.25) {
                if case let .battleEnd(b, r) = e, b.defender == g { result = r }
                if case let .goblinFell(by, reward) = e { XCTAssertEqual(by, me); fell = reward }
            }
        }
        XCTAssertEqual(result, .conquered)
        XCTAssertEqual(fell?.wood, Config.goblinRewardWood)
        XCTAssertTrue(flow.alive.contains(g))
        XCTAssertFalse(flow.eliminated.contains(g))
        XCTAssertEqual(flow.goblinFalls, 1)
        XCTAssertGreaterThanOrEqual(flow.economy[me]!.wood - before, Config.goblinRewardWood - 1)
        // Xây lại từ đầu: như lúc mới vào trận.
        XCTAssertEqual(flow.towns[g]!.buildings.count, Town().buildings.count)
        XCTAssertEqual(flow.economy[g]!.soldiers, 0)
        XCTAssertNotEqual(flow.phase, .over)
        // Đánh xong Goblin thì thôi tấn công.
        XCTAssertEqual(flow.stance(me), .patrol)
    }

    /// Đánh bại Goblin: đúng lúc có sự kiện, tài nguyên của nước thắng tăng đủ phần thưởng (kể cả khi có nhà kho, nước thắng là nước máy).
    func testGoblinRewardReachesWinner() {
        for viewerWins in [true, false] {
            let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
            let g = match.goblin!
            let me = match.viewer
            let winner = viewerWins ? me : match.countries.map(\.code).first { $0 != me && $0 != g }!
            let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
            flow.grant(winner, wood: 3000, meat: 3000, gold: 1000, stone: 1000)
            flow.perform(winner, .build(.storage))
            flow.economy[g]!.warriors = 2
            flow.economy[winner]!.warriors = 40
            flow.setStance(winner, .attack, target: g)
            var prev = flow.economy[winner]!
            var fellAt: (before: Economy, after: Economy)?
            for _ in 0..<4000 where fellAt == nil {
                for e in flow.advance(0.25) {
                    if case .goblinFell = e { fellAt = (prev, flow.economy[winner]!) }
                }
                prev = flow.economy[winner]!
            }
            guard let f = fellAt else { XCTFail("Goblin không bị đánh bại (viewerWins=\(viewerWins))"); continue }
            XCTAssertGreaterThanOrEqual(f.after.wood - f.before.wood, Config.goblinRewardWood - 200, "gỗ viewerWins=\(viewerWins)")
            XCTAssertGreaterThanOrEqual(f.after.meat - f.before.meat, Config.goblinRewardMeat - 200, "thịt viewerWins=\(viewerWins)")
            XCTAssertGreaterThanOrEqual(f.after.gold - f.before.gold, Config.goblinRewardGold - 200, "vàng viewerWins=\(viewerWins)")
            XCTAssertGreaterThanOrEqual(f.after.stone - f.before.stone, Config.goblinRewardStone - 200, "đá viewerWins=\(viewerWins)")
            // Nước của người chơi (không tự động): chạy tiếp vài giây, tài nguyên không biến mất. Nước máy tự tiêu nên bỏ qua.
            if viewerWins {
                let afterWood = flow.economy[winner]!.wood
                for _ in 0..<40 { flow.advance(0.25) }
                XCTAssertGreaterThanOrEqual(flow.economy[winner]!.wood, afterWood - 50, "gỗ sau đó")
            }
        }
    }

    /// Toán quái Goblin đi cướp phá: giết được lính nào thì nước Goblin thêm 1 quái.
    func testGoblinBandsKillAndGrow() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let g = match.goblin!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 400 }, rand: Mulberry32(1))
        flow.setWar(true)  // Chiến tranh bật: nước máy đánh nhau như cũ.
        flow.botDiplomacy = false
        flow.economy[g]!.warriors = 12
        for c in flow.rivals { flow.economy[c]!.warriors = 2 }
        var started: GoblinBand?
        var ended: GoblinBand?
        for _ in 0..<4000 where ended == nil {
            for e in flow.advance(0.25) {
                if case let .goblinBand(b) = e, started == nil { started = b }
                if case let .goblinBandEnd(b) = e, b.id == started?.id { ended = b }
            }
        }
        let s = try! XCTUnwrap(started)
        XCTAssertEqual(s.start, 6)
        XCTAssertNotEqual(s.target, g)
        let end = try! XCTUnwrap(ended)
        XCTAssertGreaterThan(end.kills, 0)
        // 6 ở nhà + quái mới từ lính giết được (+ quái còn sống rút về).
        XCTAssertGreaterThanOrEqual(flow.economy[g]!.soldiers, 6 + end.kills)
    }

    /// Nhà kho: dân bỏ tài nguyên vào kho trước, đầy mới vào nhà chính; tiêu thì rút ở nhà chính trước.
    func testStorageFillsFirstAndRaidStealsIt() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let foe = match.countries.map(\.code).first { $0 != me }!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        flow.grant(foe, wood: 1000, meat: 1000)
        let store = flow.perform(foe, .build(.storage))!
        XCTAssertEqual(store.kind, .storage)
        XCTAssertEqual(flow.towns[foe]!.storeCapacity(store.id), Double(Kingdom.storePerLevel))
        // Sau một lúc dân làm việc: tài nguyên mới nằm trong kho.
        flow.advance(20)
        let inStore = flow.towns[foe]!.stored(store.id).total
        XCTAssertGreaterThan(inStore, 0)
        XCTAssertLessThanOrEqual(inStore, Double(Kingdom.storePerLevel) + 0.001)
        // Kho không bao giờ chứa quá sức chứa; phần dư vào nhà chính.
        flow.advance(200)
        // (Máy có thể đã nâng cấp kho: sức chứa theo cấp.)
        XCTAssertLessThanOrEqual(flow.towns[foe]!.stored(store.id).total, flow.towns[foe]!.storeCapacity(store.id) + 0.01)
        var t = Town()
        var e = Economy()
        e.wood = 5000
        e.meat = 500
        let sid = t.perform(.build(.storage), &e)!.id
        e.wood = 2500
        t.deposit(Stock(wood: 2500))
        XCTAssertEqual(t.stored(sid).wood, Double(Kingdom.storePerLevel), accuracy: 0.001)
        // Tiêu: lấy ở nhà chính trước (500 ngoài kho), thiếu mới rút kho.
        e.wood -= 500
        t.reconcile(e)
        XCTAssertEqual(t.stored(sid).wood, Double(Kingdom.storePerLevel), accuracy: 0.001)
        e.wood -= 300
        t.reconcile(e)
        XCTAssertEqual(t.stored(sid).wood, e.wood, accuracy: 0.001)
        // Đi cướp: phá kho, lấy đúng số trong kho mang về.
        flow.economy[me]!.warriors = 25
        let loot = flow.towns[foe]!.stored(store.id).total
        let myBefore = flow.economy[me]!
        let foeBefore = flow.economy[foe]!
        // Đoàn cướp có thể phá nhiều kho liên tiếp: chặn trên là tổng sức chứa mọi kho của nước kia.
        let cap = flow.towns[foe]!.buildings.filter { $0.kind == .storage }
            .reduce(0.0) { $0 + flow.towns[foe]!.storeCapacity($1.id) }
        flow.setStance(me, .raid, target: foe)
        var result: BattleResult?
        for _ in 0..<4000 where result == nil { for e in flow.advance(0.25) { if case let .battleEnd(_, r) = e { result = r } } }
        guard case let .raided(got)? = result else { return XCTFail("không cướp được: \(String(describing: result))") }
        // Cướp được phần đang nằm trong kho (nước kia vẫn tiêu dần trong lúc quân hành quân).
        XCTAssertGreaterThan(got.total, 0)
        XCTAssertLessThanOrEqual(got.total, cap + 0.01)
        XCTAssertEqual(flow.towns[foe]!.buildings.first { $0.id == store.id }?.ruined, true)
        XCTAssertEqual(flow.towns[foe]!.storeCapacity(store.id), 0)
        XCTAssertTrue(flow.alive.contains(foe))
        let myGain = (flow.economy[me]!.wood + flow.economy[me]!.meat + flow.economy[me]!.gold + flow.economy[me]!.stone)
            - (myBefore.wood + myBefore.meat + myBefore.gold + myBefore.stone)
        XCTAssertGreaterThanOrEqual(myGain, got.total - 0.01)
        _ = foeBefore
    }

    func testDirectorFollowsViewerAndHonoursManual() {
        let match = createMatch(seed: 3, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 40 }, rand: Mulberry32(2))
        let d = CameraDirector()
        XCTAssertEqual(d.update(1, flow), .country(match.viewer))
        // Không tự lướt sang nước khác.
        for _ in 0..<200 { XCTAssertEqual(d.update(1, flow), .country(match.viewer)) }
        d.takeManual(.overview)
        XCTAssertEqual(d.update(1, flow), .overview)
        _ = d.update(CameraDirector.manualHold, flow)
        // Sau khi người chơi tự điều khiển: camera đứng yên ở chỗ đã chọn.
        XCTAssertNil(d.update(0.1, flow))
    }
}

/// Xây dựng, thăng cấp, ra lính.
final class KingdomTests: XCTestCase {
    private func flow(_ seed: UInt32 = 7) -> (MatchFlow, String) {
        let match = createMatch(seed: seed, playable: playableCountries.map(\.code))
        return (MatchFlow(setup: match, travelTiles: { _, _ in 40 }, rand: Mulberry32(1)), match.viewer)
    }

    func testStartTownAndCosts() {
        let (f, me) = flow()
        let t = f.towns[me]!
        XCTAssertEqual(t.castleLevel, 1)
        XCTAssertEqual(t.count(.house), 2)
        XCTAssertEqual(t.count(.barracks), 0)
        XCTAssertEqual(t.workerCap, 2)
        XCTAssertEqual(f.economy[me]!.soldiers, 0)
        // Vốn đầu ván đủ xây doanh trại, sau đó hết tiền.
        XCTAssertEqual(f.perform(me, .build(.barracks))?.level, 1)
        XCTAssertNil(f.perform(me, .build(.house)))
        let offers = f.offers(me)
        XCTAssertEqual(offers.first { $0.action == .build(.archery) }?.block, .needCastle(2))
        XCTAssertEqual(offers.first { $0.kind == .house && $0.level == 0 }?.block, .resources)
    }

    func testBuildAndUpgradeSpendResources() {
        let (f, me) = flow()
        f.economy[me]!.wood += 1000
        f.economy[me]!.meat += 1000
        let before = f.economy[me]!
        let castle = f.towns[me]!.buildings.first { $0.kind == .castle }!
        XCTAssertNotNil(f.perform(me, .upgrade(castle.id)))
        XCTAssertEqual(f.towns[me]!.castleLevel, 2)
        XCTAssertEqual(f.economy[me]!.wood, before.wood - 300, accuracy: 0.001)
        XCTAssertEqual(f.economy[me]!.meat, before.meat - 200, accuracy: 0.001)
        // Nâng cấp từng nhà không phụ thuộc cấp thành; nhà mới xây luôn cấp 1.
        f.economy[me]!.wood += 3000
        f.economy[me]!.meat += 3000
        let barracks = f.perform(me, .build(.barracks))!
        XCTAssertNotNil(f.perform(me, .upgrade(barracks.id)))
        XCTAssertNotNil(f.perform(me, .upgrade(barracks.id)))
        XCTAssertEqual(f.towns[me]!.buildings.first { $0.id == barracks.id }?.level, 3)
        XCTAssertEqual(f.perform(me, .build(.archery))?.level, 1)
        XCTAssertEqual(f.towns[me]!.maxCount(.house), 4)
        // Phá dỡ trả lại đủ tiền mọi cấp; không phá được thành chính.
        let woodBefore = f.economy[me]!.wood
        XCTAssertEqual(f.demolish(me, barracks.id), Cost(150 + 300 + 500, 100 + 200 + 350))
        XCTAssertEqual(f.economy[me]!.wood, woodBefore + 950, accuracy: 0.001)
        XCTAssertNil(f.towns[me]!.buildings.first { $0.id == barracks.id })
        XCTAssertNil(f.demolish(me, castle.id))
        // Phá nhà dân thì bớt dân.
        let house = f.towns[me]!.buildings.first { $0.kind == .house }!
        XCTAssertNotNil(f.demolish(me, house.id))
        XCTAssertEqual(f.towns[me]!.workerCap, 1)
        XCTAssertLessThanOrEqual(f.economy[me]!.workers, 1)
    }

    func testEachCastleLevelUnlocksOneKindAndStars() {
        XCTAssertEqual(BuildingKind.unlocked(at: 2), [.archery, .wall])
        XCTAssertEqual(BuildingKind.unlocked(at: 3), [.tower, .gate])
        XCTAssertEqual(BuildingKind.unlocked(at: 4), [.monastery])
        XCTAssertEqual(BuildingKind.unlocked(at: 5), [.fort])
        XCTAssertEqual(BuildingKind.unlocked(at: 7), [.fortress])
        var t = Town()
        // Lính mới luôn cấp 1, không phụ thuộc cấp nhà.
        XCTAssertEqual(t.unitLevel(.warrior), 1)
        t.add(.barracks)
        let barracks = t.buildings.first { $0.kind == .barracks }!.id
        t.raise(barracks)
        t.raise(barracks)
        XCTAssertEqual(t.unitLevel(.warrior), 1)
        XCTAssertEqual(t.kingStars, 1)
        let castle = t.buildings.first { $0.kind == .castle }!.id
        for _ in 0..<4 { t.raise(castle) }
        XCTAssertEqual(t.castleLevel, 5)
        XCTAssertEqual(t.kingStars, 5)
    }

    func testCastleLevelAllowsMoreBuildings() {
        var t = Town()
        XCTAssertEqual(t.maxCount(.barracks), 1)
        XCTAssertEqual(t.maxCount(.archery), 0)
        let castle = t.buildings.first { $0.kind == .castle }!.id
        t.raise(castle)
        t.raise(castle)
        XCTAssertEqual(t.maxCount(.barracks), 3)
        XCTAssertEqual(t.maxCount(.archery), 3)
        XCTAssertEqual(t.maxCount(.tower), 3)
        XCTAssertEqual(BuildingKind.castle.maxLevel, 10)
        var e = Economy()
        e.wood = 5000
        e.meat = 5000
        XCTAssertNotNil(t.perform(.build(.barracks), &e))
        XCTAssertNotNil(t.perform(.build(.barracks), &e))
        XCTAssertNotNil(t.perform(.build(.barracks), &e))
        XCTAssertNil(t.perform(.build(.barracks), &e))
        XCTAssertEqual(t.count(.barracks), 3)
        // Loại chưa mở vẫn hiện, khoá.
        XCTAssertEqual(t.offers(e).first { $0.action == .build(.monastery) }?.block, .needCastle(4))
    }

    func testTrainQueueAndHigherLevelTrainsFaster() {
        var slow = Town(), fast = Town()
        slow.add(.barracks)
        fast.add(.barracks)
        let id = fast.buildings.first { $0.kind == .barracks }!.id
        fast.raise(id)
        fast.raise(id)
        var e1 = Economy(), e2 = Economy()
        e1.wood = 1000; e1.meat = 1000
        e2.wood = 1000; e2.meat = 1000
        XCTAssertEqual(slow.maxTrain(.lancer, e1), 0)
        XCTAssertEqual(slow.train(.warrior, 5, &e1), 5)
        XCTAssertEqual(fast.train(.warrior, 5, &e2), 5)
        XCTAssertEqual(e1.wood, 1000 - 5 * 30, accuracy: 0.001)
        XCTAssertEqual(slow.queued, 5)
        // 15 giây: cấp 1 (6 giây / lính) ra 2, cấp 3 (2,5 giây / lính) ra 5.
        for _ in 0..<60 {
            slow.step(0.25, 1, &e1)
            fast.step(0.25, 1, &e2)
        }
        XCTAssertEqual(e1.warriors, 2)
        XCTAssertEqual(e2.warriors, 5)
        XCTAssertEqual(fast.queued, 0)
        XCTAssertGreaterThan(fast.maxTrain(.lancer, e2), 0)
        // Phá nhà còn hàng chờ: hoàn tiền lính chưa ra.
        let woodBefore = e1.wood
        _ = slow.demolish(slow.buildings.first { $0.kind == .barracks }!.id, &e1)
        XCTAssertEqual(e1.wood, woodBefore + 150 + 3 * 30, accuracy: 0.001)
    }

    func testResearchRaisesWholeType() {
        let (f, me) = flow()
        f.economy[me]!.wood = 5000
        f.economy[me]!.meat = 5000
        XCTAssertNil(f.research(me, .warrior))
        f.perform(me, .build(.barracks))
        // Nâng cấp lính cần vàng và đá.
        XCTAssertNil(f.research(me, .warrior))
        f.grant(me, gold: 1000, stone: 1000)
        XCTAssertEqual(f.train(me, .warrior, count: 3), 3)
        let before = f.strength[me]!
        f.advance(40)
        let mid = f.strength[me]!
        XCTAssertEqual(f.research(me, .warrior), 2)
        XCTAssertEqual(f.towns[me]!.unitLevel(.warrior), 2)
        XCTAssertGreaterThan(f.strength[me]!, mid)
        XCTAssertGreaterThan(mid, before)
        XCTAssertEqual(f.research(me, .warrior), 3)
        XCTAssertNil(f.research(me, .warrior))
        let sim = LocalSim(grid: SimGrid(cols: 10, rows: 10, step: { _, _, _, _ in true }, own: { _, _ in true }), castle: (5, 3), rand: Mulberry32(1))
        let u = sim.addSoldier(.warrior)
        XCTAssertEqual(u.stars, 1)
        sim.setStars(.warrior, 3)
        XCTAssertEqual(u.stars, 3)
        XCTAssertGreaterThan(u.maxHp, SIM.soldierHp)
    }

    func testMachinesBuildByThemselves() {
        let (f, me) = flow()
        f.advance(400)
        let others = f.setup.countries.map(\.code).filter { $0 != me }
        for c in others {
            let t = f.towns[c]!
            XCTAssertGreaterThan(t.buildings.reduce(0) { $0 + $1.level }, 3 + 3, c)
        }
        // Người chơi không tự xây.
        XCTAssertEqual(f.towns[me]!.buildings.count, 3)
        XCTAssertEqual(f.towns[me]!.castleLevel, 1)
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
        s.setKingStars(3)
        XCTAssertEqual(s.auraRadius, 2.8, accuracy: 0.001)
        for _ in 0..<4 { s.addSoldier(.archer) }
        for _ in 0..<2 { s.addSoldier(.warrior) }
        // Tuần tra (mặc định): không ai tự thành cận vệ.
        for _ in 0..<300 { s.step(0.1, war: false) }
        XCTAssertFalse(s.soldiers.contains { $0.state == .escort })
        // Bảo vệ Vua: cả loại Cung thủ đi vòng quanh Vua, Kiếm sĩ vẫn tuần tra.
        s.modes[.archer] = .guardKing
        for _ in 0..<300 { s.step(0.1, war: false) }
        let guards = s.soldiers.filter { $0.state == .escort }
        XCTAssertEqual(guards.count, 4)
        XCTAssertTrue(guards.allSatisfy { $0.type == .archer })
        if let k = s.king {
            let c = k.onWall ? s.gate : k.pos
            XCTAssertTrue(guards.allSatisfy { hypot($0.x - c.x, $0.y - c.y) < 4 })
        }
        s.modes[.archer] = .fight
        s.step(0.1, war: false)
        XCTAssertFalse(s.soldiers.contains { $0.state == .escort })
        XCTAssertEqual(UnitMode.guardKing.title, "Bảo vệ Vua")
        // Dời thành: lính lấy cổng mới làm nhà.
        s.moveCastle(to: (s.castle.col + 1, s.castle.row))
        XCTAssertTrue(s.soldiers.allSatisfy { $0.home == s.gate })
        s.removeKing()
        XCTAssertNil(s.king)
    }

    /// Phù thuỷ gọi tuyết: quái trong vùng đứng yên trong lúc bị băng, hết băng thì mất một phần máu.
    func testWitchFreezesThenChills() throws {
        let (s, _) = try sim()
        let witch = s.addSoldier(.witch)
        let c = (Int(witch.x) + 2, Int(witch.y))
        let gobs = (0..<3).map { _ in s.addGoblin(c.0, c.1) }
        var snowed = false
        for _ in 0..<30 {
            s.step(0.1, war: false)
            if s.takeSpells().contains(where: { $0.frost }) { snowed = true }
            if gobs.contains(where: { $0.frozen > 0 }) { break }
        }
        XCTAssertTrue(snowed)
        let frozen = gobs.filter { $0.frozen > 0 }
        XCTAssertFalse(frozen.isEmpty)
        // Phù thuỷ gọi tuyết lại mỗi 3 giây, nên gỡ nó đi để băng tan đúng hạn.
        s.removeSoldier(.witch)
        let spots = frozen.map { ($0, $0.x, $0.y) }
        for _ in 0..<10 { s.step(0.1, war: false) }
        for (g, x, y) in spots where g.frozen > 0 {
            XCTAssertEqual(g.x, x, accuracy: 1e-9)
            XCTAssertEqual(g.y, y, accuracy: 1e-9)
        }
        let full = frozen.map(\.maxHp)
        for _ in 0..<60 { s.step(0.1, war: false) }
        for (g, m) in zip(frozen, full) where g.state != .dead {
            XCTAssertEqual(g.frozen, 0)
            XCTAssertLessThan(g.hp, m)
        }
    }

    /// Tu sĩ không đánh, hồi máu cho lính bị thương đứng gần; Pháp sư gọi lửa trúng nhiều quái một lúc.
    func testMonkHealsAndMageHitsArea() throws {
        let (s, _) = try sim()
        let w = s.addSoldier(.warrior)
        let monk = s.addSoldier(.monk)
        monk.x = w.x + 0.8
        monk.y = w.y
        w.hp = 30
        w.calm = 0
        var healed = false
        for _ in 0..<20 {
            s.step(0.1, war: false)
            w.calm = 0
            if s.takeSpells().contains(where: { $0.heal }) { healed = true }
        }
        XCTAssertTrue(healed)
        XCTAssertGreaterThan(w.hp, 30 + SIM.soldierHp * SIM.monkHeal * 0.9)
        XCTAssertNil(monk.target)

        let (s2, _) = try sim()
        let mage = s2.addSoldier(.mage)
        let c = (Int(mage.x) + 2, Int(mage.y))
        let gobs = (0..<3).map { _ in s2.addGoblin(c.0, c.1) }
        var fire = false
        for _ in 0..<40 {
            s2.step(0.1, war: false)
            if s2.takeSpells().contains(where: { !$0.heal }) { fire = true; break }
        }
        XCTAssertTrue(fire)
        XCTAssertGreaterThanOrEqual(gobs.filter { $0.hp < $0.maxHp }.count, 2)
    }

    /// Tu viện luyện Tu sĩ; Pháp sư cần Tu viện cấp 2.
    func testMonasteryTrainsMonkThenMage() {
        var t = Town()
        var e = Economy()
        e.wood = 99999
        e.meat = 99999
        e.gold = 99999
        e.stone = 99999
        for _ in 0..<3 { t.perform(.upgrade(t.buildings.first { $0.kind == .castle }!.id), &e) }
        XCTAssertNotNil(t.perform(.build(.monastery), &e))
        XCTAssertEqual(SoldierType.monk.trainedAt, .monastery)
        XCTAssertEqual(t.train(.monk, 2, &e), 2)
        XCTAssertEqual(t.train(.mage, 1, &e), 0)
        let id = t.buildings.first { $0.kind == .monastery }!.id
        t.perform(.upgrade(id), &e)
        XCTAssertEqual(t.train(.mage, 1, &e), 1)
        for _ in 0..<100 { t.step(0.5, 1, &e) }
        XCTAssertEqual(e.monks, 2)
        XCTAssertEqual(e.mages, 1)
        XCTAssertEqual(e.soldiers, 3)
        // File lưu cũ (chưa có Tu sĩ, Pháp sư) vẫn đọc được.
        let old = #"{"wood":1,"meat":2,"gold":3,"stone":4,"workers":2,"houses":2,"warriors":5,"archers":0,"lancers":1}"#
        let d = try? JSONDecoder().decode(Economy.self, from: Data(old.utf8))
        XCTAssertEqual(d?.warriors, 5)
        XCTAssertEqual(d?.monks, 0)
    }

    /// Tiên Tri chỉ mở khi thành đạt 10 sao; dưới đó tu viện không luyện được.
    func testProphetNeedsTenCastleStars() {
        XCTAssertEqual(SoldierType.prophet.needsCastleStars, Kingdom.kingMaxStars)
        XCTAssertEqual(SoldierType.prophet.trainedAt, .monastery)
        XCTAssertEqual(SoldierType.monk.needsCastleStars, 1)
        var t = Town()
        var e = Economy()
        e.wood = 99999
        e.meat = 99999
        e.gold = 99999
        e.stone = 99999
        for _ in 0..<3 { t.perform(.upgrade(t.buildings.first { $0.kind == .castle }!.id), &e) }
        XCTAssertNotNil(t.perform(.build(.monastery), &e))
        XCTAssertTrue(t.trainers(.prophet).isEmpty)
        XCTAssertEqual(t.train(.prophet, 1, &e), 0)
        XCTAssertEqual(t.train(.monk, 1, &e), 1)
    }

    func testWarGathersSoldiersInFrontOfCastle() throws {
        let (s, m) = try sim()
        for _ in 0..<6 { s.addSoldier(.warrior) }
        for _ in 0..<300 { s.step(0.1, war: false) }
        for _ in 0..<400 { s.step(0.1, war: true) }
        let gate = Pt(Double(m.capital.col) + 0.5, Double(m.capital.row) + 1.5)
        for u in s.soldiers { XCTAssertLessThan(hypot(u.x - gate.x, u.y - gate.y), 5) }
    }

    func testOrderedSoldiersGoToTappedSpotAndStay() throws {
        let (s, m) = try sim()
        // Kịch bản cũ (5 loại gốc): Phù thuỷ và Tiên Tri (không đánh, đứng yên) làm đám lính chen quanh ô đích, không phải lỗi lệnh.
        for t in SoldierType.allCases where t != .witch && t != .prophet { s.addSoldier(t); s.addSoldier(t) }
        let cap = m.capital
        // Ô đi được cách thành vài ô.
        var goal = (c: cap.col, r: cap.row + 4)
        search: for d in 4...10 {
            for (dc, dr) in [(d, 0), (-d, 0), (0, d), (0, -d)] where m.walkable(cap.col + dc, cap.row + dr) && m.ownerAt(cap.col + dc, cap.row + dr) == .own {
                goal = (cap.col + dc, cap.row + dr)
                break search
            }
        }
        XCTAssertEqual(s.command(.archer, to: goal), 2)
        for _ in 0..<400 { s.step(0.1, war: true) }
        let g = Pt(Double(goal.c) + 0.5, Double(goal.r) + 0.5)
        for u in s.soldiers where u.type == .archer && u.state != .dead { XCTAssertLessThan(hypot(u.x - g.x, u.y - g.y), 2.5) }
        // Lệnh tất cả.
        XCTAssertEqual(s.command(nil, to: goal), s.soldiers.filter { $0.state != .dead }.count)
        s.release(nil)
        XCTAssertTrue(s.soldiers.allSatisfy { $0.order == nil })
        // Vua cũng nhận lệnh đi tới chỗ chạm.
        s.addKing(.warrior, strength: 100)
        XCTAssertTrue(s.commandKing(to: goal))
        for _ in 0..<600 { s.step(0.1, war: false) }
        let k = try XCTUnwrap(s.king)
        XCTAssertLessThan(hypot(k.x - g.x, k.y - g.y), 2)
        s.releaseKing()
        XCTAssertNil(s.king?.order)
    }

    /// Ô làm việc đi được gần thành (dùng cho test cạn kiệt).
    private func workSite(_ m: LocalMap) -> Pt {
        let cap = m.capital
        for d in 4...8 where m.walkable(cap.col, cap.row + d) && m.ownerAt(cap.col, cap.row + d) == .own {
            return Pt(Double(cap.col) + 0.5, Double(cap.row + d) + 0.5)
        }
        return Pt(Double(cap.col) + 0.5, Double(cap.row) + 5.5)
    }

    /// Cây đổ sau `treeHits` lần đốn: ô đó rời danh sách rừng và báo về để dọn hình.
    func testTreeFallsAfterFourChops() throws {
        let (s, m) = try sim()
        let site = workSite(m)
        s.sites[.wood] = [site]
        s.houses = [s.gate]
        s.setVillagers([.wood: 2])
        var felled: [(c: Int, r: Int)] = []
        for _ in 0..<12000 where felled.isEmpty { s.step(0.1, war: false); felled += s.takeFelled() }
        XCTAssertEqual(felled.count, 1)
        XCTAssertEqual(felled.first?.c, Int(site.x))
        XCTAssertEqual(felled.first?.r, Int(site.y))
        XCTAssertTrue(s.sites[.wood]?.isEmpty ?? true)
    }

    /// Mỏ vàng, mỏ đá cạn sau `mineHits` lượt, ruộng sau `farmHits` lượt: chỗ đó biến mất và báo về.
    func testMinesAndFarmsRunOut() throws {
        for job in [Job.gold, .stone, .farm] {
            let (s, m) = try sim()
            let site = workSite(m)
            s.sites[job] = [site]
            s.houses = [s.gate]
            s.setVillagers([job: 2])
            var gone: [(job: Job, x: Double, y: Double)] = []
            var steps = 0
            while gone.isEmpty && steps < 60000 {
                s.step(0.1, war: false)
                gone += s.takeExhausted()
                steps += 1
            }
            XCTAssertEqual(gone.count, 1, "\(job) phải cạn")
            XCTAssertEqual(gone.first?.job, job)
            XCTAssertEqual(gone.first?.x, site.x)
            XCTAssertEqual(gone.first?.y, site.y)
            XCTAssertTrue(s.sites[job]?.isEmpty ?? true, "\(job) cạn rồi phải rời danh sách chỗ làm")
        }
        XCTAssertGreaterThan(LocalSim.mineHits, LocalSim.farmHits)
    }

    /// Đàn cừu săn hết thì cả đàn biến mất, không sống lại.
    func testSheepHerdRunsOut() throws {
        let (s, m) = try sim()
        let site = workSite(m)
        s.addHerd(Int(site.x), Int(site.y), count: 3)
        XCTAssertEqual(s.units.filter { $0.kind == .sheep }.count, 3)
        s.houses = [s.gate]
        s.setVillagers([.hunt: 2])
        var steps = 0
        while !s.units.filter({ $0.kind == .sheep }).isEmpty && steps < 30000 {
            s.step(0.1, war: false)
            steps += 1
        }
        XCTAssertTrue(s.units.filter { $0.kind == .sheep }.isEmpty, "săn hết đàn thì đàn mất")
        // Chờ lâu hơn thời gian cừu hồi sinh: đàn không quay lại.
        for _ in 0..<1200 { s.step(0.1, war: false) }
        XCTAssertTrue(s.units.filter { $0.kind == .sheep }.isEmpty)
    }

    func testVillagersWorkCarryAndHeal() throws {
        let (s, m) = try sim()
        let cap = m.capital
        var site = Pt(Double(cap.col) + 0.5, Double(cap.row) + 5.5)
        for d in 4...8 where m.walkable(cap.col, cap.row + d) && m.ownerAt(cap.col, cap.row + d) == .own {
            site = Pt(Double(cap.col) + 0.5, Double(cap.row + d) + 0.5)
            break
        }
        s.sites[.wood] = [site]
        s.houses = [s.gate]
        s.setVillagers([.wood: 2])
        XCTAssertEqual(s.villagers.count, 2)
        var carried = false, worked = false
        for _ in 0..<900 {
            s.step(0.1, war: false)
            if s.villagers.contains(where: { $0.working > 0 }) { worked = true }
            if s.villagers.contains(where: { $0.carry == .wood }) { carried = true }
        }
        XCTAssertTrue(worked)
        XCTAssertTrue(carried)
        // Bị thương nặng: về nhà hồi máu.
        let v = s.villagers[0]
        v.hp = 5
        v.calm = 0
        var healed = false
        for _ in 0..<600 {
            s.step(0.1, war: false)
            if v.inside { healed = true }
        }
        XCTAssertTrue(healed)
        XCTAssertGreaterThan(v.hp, 40)
        s.setVillagers([.gold: 1])
        XCTAssertEqual(s.villagers.count, 1)
        XCTAssertEqual(s.villagers[0].job, .gold)
    }

    func testSoldierHealsWhenOutOfCombat() throws {
        let (s, _) = try sim()
        let u = s.addSoldier(.warrior)
        u.hp = 10
        u.calm = 0
        s.step(0.1, war: false)
        XCTAssertLessThan(u.hp, 12)
        for _ in 0..<200 { s.step(0.1, war: false) }
        XCTAssertEqual(u.hp, u.maxHp, accuracy: 0.001)
    }
}

/// Bản đồ thế giới: dựng như bản đồ châu Âu, châu Âu trùng khít từng ô.
final class WorldMapTests: XCTestCase {
    func testWorldGridHasRealCountriesAndMatchesEurope() throws {
        let w = try XCTUnwrap(EuropeMap.world)
        let e = try XCTUnwrap(EuropeMap.shared)
        XCTAssertEqual(w.cols, 888)
        XCTAssertEqual(w.rows, 569)
        func at(_ lon: Double, _ lat: Double) -> (String?, Terrain) {
            let p = w.point(lon: lon, lat: lat)
            return (w.code(at: Int(p.x), Int(p.y)), w.terrainAt(Int(p.x), Int(p.y)))
        }
        XCTAssertEqual(at(2.35, 48.86).0, "FRA")
        XCTAssertEqual(at(139.7, 35.7).0, "JPN")
        XCTAssertEqual(at(-100, 40).0, "USA")
        XCTAssertEqual(at(105.8, 21.0).0, "VNM")
        XCTAssertEqual(at(-30, 30).1, .sea)
        XCTAssertEqual(at(10, 25).1, .dry)
        XCTAssertEqual(at(-40, 75).1, .ice)
        // Châu Âu trùng khít: mọi ô đất của nước châu Âu cùng mã nước ở ô lệch europeOffset.
        let off = w.europeOffset
        var same = 0, total = 0
        for r in 0..<e.rows {
            for c in 0..<e.cols {
                guard let code = e.code(at: c, r) else { continue }
                total += 1
                if w.code(at: c + off.col, r + off.row) == code { same += 1 }
            }
        }
        XCTAssertEqual(same, total)
        // Thủ đô các nước chơi được, đường hành quân vẫn có trên bản đồ thế giới.
        XCTAssertEqual(w.playable.count, 15)
        let fra = try XCTUnwrap(w.info("FRA")), deu = try XCTUnwrap(w.info("DEU"))
        XCTAssertNotNil(w.findPath(from: fra.capital, to: deu.capital))
        XCTAssertEqual(Continent.of(lon: 2.35, lat: 48.86).name, "Châu Âu")
        XCTAssertEqual(Continent.of(lon: 105.8, lat: 21).name, "Châu Á")
    }

    /// Thắng 1 nước: phải đánh sập hết mọi nhà trong menu xây dựng (kể cả nhà luyện lính) rồi mới tới thành chính.
    func testConquerSweepsEveryBuildingBeforeCastle() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let foe = match.countries.map(\.code).first { $0 != me }!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        flow.economy[me]!.warriors = 60
        flow.economy[foe]!.warriors = 3
        flow.perform(foe, .build(.barracks))
        flow.setStance(me, .attack, target: foe)
        var result: BattleResult?
        var blocked = false
        for _ in 0..<8000 where result == nil {
            for e in flow.advance(0.25) { if case let .battleEnd(_, r) = e { result = r } }
            // Vua bên thủ đã chết: nước vẫn xây và luyện lính bình thường (từ v0.18.0).
            if let b = flow.battle, b.kingHP <= 0, b.fighting {
                XCTAssertTrue(flow.canBuild(foe))
                blocked = true
            }
        }
        XCTAssertTrue(blocked)
        XCTAssertEqual(result, .conquered)
        // Thuộc địa: nhà cũ giữ nguyên nhưng sập hết (chỉ thành chính được dựng lại), thêm 2 nhà dân mới.
        let col = flow.towns[foe]!
        XCTAssertTrue(col.buildings.contains { $0.ruined })
        XCTAssertEqual(col.buildings.filter { !$0.ruined }.map(\.kind), [.castle, .house, .house])
        XCTAssertEqual(flow.colonyOf[foe], me)
    }

    /// Thuộc địa luyện lính xong thì lính thuộc về nước thắng (không nằm trong kho thuộc địa).
    func testColonySoldiersBelongToConqueror() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let foe = match.countries.map(\.code).first { $0 != me }!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        flow.colonyAuto = false
        flow.economy[me]!.warriors = 60
        flow.economy[foe]!.warriors = 3
        flow.setStance(me, .attack, target: foe)
        var result: BattleResult?
        for _ in 0..<8000 where result == nil {
            for e in flow.advance(0.25) { if case let .battleEnd(_, r) = e { result = r } }
        }
        XCTAssertEqual(result, .conquered)
        XCTAssertEqual(flow.colonyOf[foe], me)
        // Thuộc địa dùng kho của nước thắng: xây và luyện tiêu tiền của me.
        XCTAssertEqual(flow.economy[foe]?.soldiers, 0)
        flow.grant(me, wood: 5000, meat: 5000)
        // Thuộc địa tự vận hành nên có thể đã tự xây Trại lính rồi: cần có Trại lính để luyện.
        if flow.towns[foe]!.activeCount(.barracks) == 0 {
            // Trại lính cũ đã sập: sửa (hoặc xây mới) qua bảng xây của thuộc địa.
            let o = flow.offers(foe).first { $0.kind == .barracks && $0.block == nil }
            XCTAssertNotNil(o)
            if let o { XCTAssertNotNil(flow.perform(foe, o.action)) }
        }
        // Bảng xây của thuộc địa tính theo kho nước chính (có gỗ, không báo thiếu tài nguyên).
        XCTAssertNotEqual(flow.offers(foe).first { $0.action == .build(.barracks) }?.block, .resources)
        let trained = flow.train(foe, .warrior, count: 3)
        XCTAssertGreaterThan(trained, 0)
        let before = flow.economy[me]?.soldiers ?? 0
        for _ in 0..<400 { _ = flow.advance(0.25) }
        XCTAssertEqual(flow.economy[foe]?.soldiers, 0)
        XCTAssertGreaterThan(flow.economy[me]?.soldiers ?? 0, before - 3)
        // Lính đứng ở thủ đô + ở thuộc địa đúng bằng kho nước chính (không đếm trùng, không mất).
        for t in SoldierType.allCases {
            let stood = (flow.stationed(me)[t] ?? 0) + (flow.stationed(foe)[t] ?? 0)
            XCTAssertEqual(stood, flow.economy[me]?.count(t) ?? 0)
        }
        // Lưu rồi mở lại: lính đóng ở thuộc địa vẫn ở đó.
        let snap = flow.snapshot()
        let back = MatchFlow(restoring: snap, travelTiles: { _, _ in 4 })
        XCTAssertEqual(back.stationed(foe), flow.stationed(foe))
        // Gọi lính thuộc địa về thủ đô: thuộc địa trống, thủ đô đứng đủ cả kho, tổng không đổi.
        let total = flow.economy[me]?.soldiers ?? 0
        let away = flow.stationed(foe).values.reduce(0, +)
        let moved = flow.recallGarrison(foe)
        XCTAssertEqual(moved.values.reduce(0, +), away)
        XCTAssertEqual(flow.stationed(foe).values.reduce(0, +), 0)
        XCTAssertEqual(flow.stationed(me).values.reduce(0, +), total)
        XCTAssertEqual(flow.economy[me]?.soldiers, total)
        XCTAssertTrue(flow.recallGarrison(me).isEmpty, "thủ đô không phải thuộc địa")
        // Cắm cờ ở thuộc địa: kiếm sĩ ở thủ đô sang đóng ở thuộc địa, loại khác ở lại; tổng không đổi.
        let swords = flow.stationed(me)[.warrior] ?? 0
        let sent = flow.stationGarrison(foe, types: [.warrior])
        XCTAssertEqual(sent[.warrior] ?? 0, swords)
        XCTAssertEqual(flow.stationed(foe)[.warrior] ?? 0, swords)
        XCTAssertEqual(flow.stationed(me)[.warrior] ?? 0, 0)
        XCTAssertEqual(flow.economy[me]?.soldiers, total)
        XCTAssertTrue(flow.stationGarrison(me, types: [.warrior]).isEmpty, "thủ đô không phải thuộc địa")
    }

    /// Tiên Tri đi trong đoàn quân đánh thôi miên lính thủ: lính thủ chuyển sang đoàn quân bên đánh, tốn dân bên đánh.
    func testAttackingProphetsConvertDefenders() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let foe = match.countries.map(\.code).first { $0 != me }!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        flow.economy[me]!.warriors = 30
        flow.economy[me]!.prophets = 5
        flow.economy[me]!.workers = 30
        flow.economy[foe]!.warriors = 40
        flow.setStance(me, .attack, target: foe)
        var taken = 0
        var fromDefender = 0
        for _ in 0..<4000 {
            let workers = flow.economy[me]!.workers
            for e in flow.advance(0.25) {
                if case let .mindControl(by, at, count) = e {
                    if by == me {
                        XCTAssertEqual(at, foe)
                        taken += count
                        // Bên đánh trả một dân cho mỗi lính bị thôi miên.
                        XCTAssertLessThan(flow.economy[me]!.workers, workers)
                    }
                    if by == foe { fromDefender += count }
                }
            }
            if flow.battle == nil && taken > 0 { break }
        }
        XCTAssertGreaterThanOrEqual(taken, 3)
        XCTAssertEqual(fromDefender, 0)
    }

    /// Tiên Tri bên thủ thôi miên lính đánh: lính đó rời kho bên đánh (không bị đếm ở cả hai nước).
    func testDefendingProphetsTakeSoldiersOutOfAttacker() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let foe = match.countries.map(\.code).first { $0 != me }!
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        flow.economy[me]!.warriors = 40
        flow.economy[foe]!.warriors = 3
        flow.economy[foe]!.prophets = 10
        flow.economy[foe]!.workers = 30
        flow.setStance(me, .attack, target: foe)
        var converted = 0
        var maxHome = 0
        for _ in 0..<4000 {
            for e in flow.advance(0.25) {
                if case let .mindControl(by, at, count) = e, by == foe {
                    XCTAssertEqual(at, foe)
                    converted += count
                }
            }
            if let b = flow.battle, b.attacker == me, b.fighting {
                maxHome = max(maxHome, flow.homeArmy(me).values.reduce(0, +))
            }
            if flow.battle == nil && converted > 0 { break }
        }
        XCTAssertGreaterThanOrEqual(converted, 5)
        // Toàn bộ lính bên đánh đi trận; chỉ còn sai số làm tròn, không có lính "về nhà" do bị thôi miên.
        XCTAssertLessThanOrEqual(maxHome, SoldierType.allCases.count)
    }

    /// Lưu ván rồi mở lại: trạng thái phải khớp, và chạy tiếp hai bên ra cùng kết quả.
    func testSnapshotRestoresAndContinuesIdentically() throws {
        let match = createMatch(seed: 99, playable: playableCountries.map(\.code))
        let travel: (String, String) -> Int = { _, _ in 4 }
        let a = MatchFlow(setup: match, travelTiles: travel, rand: Mulberry32(5))
        for _ in 0..<800 { _ = a.advance(0.25) }
        let data = try JSONEncoder().encode(a.snapshot())
        let snap = try JSONDecoder().decode(MatchSnapshot.self, from: data)
        let b = MatchFlow(restoring: snap, travelTiles: travel)
        XCTAssertEqual(b.time, a.time)
        XCTAssertEqual(b.economy, a.economy)
        XCTAssertEqual(b.towns, a.towns)
        XCTAssertEqual(b.alive, a.alive)
        for _ in 0..<800 {
            _ = a.advance(0.25)
            _ = b.advance(0.25)
        }
        XCTAssertEqual(b.economy, a.economy)
        XCTAssertEqual(b.alive, a.alive)
        XCTAssertEqual(b.time, a.time)
    }
}

final class CombatStatsTests: XCTestCase {
    /// Phòng thủ giảm dần: kiếm sĩ > kỵ thương > cung > pháp sư > phù thuỷ > tu sĩ (hệ số nhận sát thương tăng dần).
    func testArmorOrder() {
        let order: [SoldierType] = [.warrior, .lancer, .archer, .mage, .witch, .monk]
        for (a, b) in zip(order, order.dropFirst()) {
            XCTAssertLessThan(a.armor, b.armor, "\(a) phải trâu hơn \(b)")
        }
    }

    /// Sát thương giảm dần: cung thủ > pháp sư > kỵ thương > phù thuỷ > kiếm sĩ > tu sĩ.
    func testPowerOrder() {
        let order: [SoldierType] = [.archer, .mage, .lancer, .witch, .warrior, .monk]
        for (a, b) in zip(order, order.dropFirst()) {
            XCTAssertGreaterThan(a.power, b.power, "\(a) phải đánh mạnh hơn \(b)")
        }
    }

    /// Nhà bị phá chuyển sang trạng thái sập: còn nguyên chỗ, mất chức năng, sửa được bằng nửa giá.
    func testRuinedBuildingStaysAndCanBeRepaired() throws {
        var t = Town()
        var e = Economy()
        e.wood = 100000; e.meat = 100000; e.gold = 100000; e.stone = 100000
        for _ in 0..<3 { t.perform(.upgrade(t.buildings.first { $0.kind == .castle }!.id), &e) }
        t.perform(.build(.barracks), &e)
        let id = try XCTUnwrap(t.buildings.first { $0.kind == .barracks }?.id)
        let n = t.buildings.count
        let trainersBefore = t.trainers(.warrior).count
        XCTAssertNotNil(t.destroy(id))
        XCTAssertEqual(t.buildings.count, n)
        XCTAssertEqual(t.buildings.first { $0.id == id }?.ruined, true)
        XCTAssertEqual(t.trainers(.warrior).count, trainersBefore - 1)
        XCTAssertNil(t.destroy(id))
        XCTAssertNil(t.destroy(t.buildings.first { $0.kind == .castle }!.id))
        let offer = try XCTUnwrap(t.offers(e).first { $0.action == .upgrade(id) })
        XCTAssertTrue(offer.ruined)
        let wood = e.wood
        XCTAssertNotNil(t.perform(.upgrade(id), &e))
        XCTAssertLessThan(e.wood, wood)
        XCTAssertEqual(t.buildings.first { $0.id == id }?.ruined, false)
        XCTAssertEqual(t.trainers(.warrior).count, trainersBefore)
    }

    /// Bản lưu cũ (không có trường ruined) vẫn đọc được, nhà coi như lành.
    func testOldBuildingSaveDecodes() throws {
        let json = #"{"id":3,"kind":"house","level":2}"#
        let b = try JSONDecoder().decode(Building.self, from: Data(json.utf8))
        XCTAssertFalse(b.ruined)
        XCTAssertEqual(b.level, 2)
    }

    /// Vòng khắc chế: Kỵ thương > Cung thủ > Kiếm sĩ > Kỵ thương; loại khác trung tính.
    func testCounterCycle() {
        XCTAssertEqual(SoldierType.lancer.counterFactor(vs: .archer), SoldierType.counterBonus)
        XCTAssertEqual(SoldierType.archer.counterFactor(vs: .warrior), SoldierType.counterBonus)
        XCTAssertEqual(SoldierType.warrior.counterFactor(vs: .lancer), SoldierType.counterBonus)
        XCTAssertEqual(SoldierType.archer.counterFactor(vs: .lancer), SoldierType.counterPenalty)
        XCTAssertEqual(SoldierType.monk.counterFactor(vs: .warrior), 1)
        XCTAssertEqual(SoldierType.counterMultiplier([.lancer: 10], vs: [.archer: 10]), SoldierType.counterBonus, accuracy: 1e-9)
        XCTAssertEqual(SoldierType.counterMultiplier([.lancer: 10], vs: [:]), 1)
        // Nửa khắc, nửa bị khắc: trung bình.
        XCTAssertEqual(SoldierType.counterMultiplier([.lancer: 5], vs: [.archer: 1, .warrior: 1]),
                       (SoldierType.counterBonus + SoldierType.counterPenalty) / 2, accuracy: 1e-9)
    }

    private func diploFlow() -> (MatchFlow, String, String) {
        let match = createMatch(seed: 11, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 20 }, rand: Mulberry32(3))
        let other = flow.rivals.first { $0 != match.viewer }!
        return (flow, match.viewer, other)
    }

    func testScoutCostsGoldAndReportsArmy() {
        let (flow, me, foe) = diploFlow()
        flow.economy[foe]!.warriors = 7
        flow.grant(me, gold: 500)
        let before = flow.economy[me]!.gold
        let intel = flow.scout(by: me, target: foe)
        XCTAssertNotNil(intel)
        XCTAssertEqual(intel?.army[.warrior], 7)
        XCTAssertEqual(flow.economy[me]!.gold, before - Config.scoutGold, accuracy: 0.001)
        XCTAssertEqual(flow.scouted[foe], intel)
        flow.economy[me]!.gold = 5
        XCTAssertNil(flow.scout(by: me, target: foe))
    }

    func testTruceStopsAttacksAndExpires() {
        let (flow, me, foe) = diploFlow()
        flow.economy[me]!.warriors = 30
        XCTAssertEqual(flow.propose(from: me, to: foe, kind: .truce), .accepted)
        XCTAssertTrue(flow.isFriendly(me, foe))
        XCTAssertEqual(flow.propose(from: me, to: foe, kind: .truce), .refused("Đang hòa hoãn"))
        flow.setStance(me, .attack, target: foe)
        for _ in 0..<400 {
            for e in flow.advance(0.25) { if case let .battle(b) = e { XCTAssertFalse(b.attacker == me && b.defender == foe) } }
        }
        // Hết hạn sau 300 giây game.
        for _ in 0..<(Int(Config.truceSeconds) * 4) { flow.advance(0.25) }
        XCTAssertFalse(flow.isFriendly(me, foe))
    }

    func testTributeMovesResourcesAndNeedsWeakerNation() {
        let (flow, me, foe) = diploFlow()
        flow.economy[me]!.warriors = 200
        flow.updateStrengthForTests(me)
        flow.economy[foe]!.warriors = 0
        flow.updateStrengthForTests(foe)
        XCTAssertEqual(flow.demandTribute(from: me, to: foe), .accepted)
        let before = flow.economy[me]!.wood
        flow.economy[foe]!.wood = 4000
        for _ in 0..<80 { flow.advance(0.25) }
        XCTAssertGreaterThan(flow.economy[me]!.wood, before)
        // Mạnh hơn mình thì không chịu nộp.
        XCTAssertNotEqual(flow.demandTribute(from: foe, to: me), .accepted)
    }

    func testBreakTreatyAndAllianceNeedsTrust() {
        let (flow, me, foe) = diploFlow()
        XCTAssertEqual(flow.propose(from: me, to: foe, kind: .truce), .accepted)
        XCTAssertEqual(flow.propose(from: me, to: foe, kind: .alliance), .accepted)
        XCTAssertEqual(flow.treaty(me, foe)?.kind, .alliance)
        XCTAssertTrue(flow.breakTreaty(me, foe))
        XCTAssertFalse(flow.isFriendly(me, foe))
        XCTAssertNotEqual(flow.propose(from: me, to: foe, kind: .truce), .accepted)
    }

    func testTreatiesSurviveSaveAndLoad() throws {
        let (flow, me, foe) = diploFlow()
        flow.propose(from: me, to: foe, kind: .truce)
        let data = try JSONEncoder().encode(flow.snapshot())
        let snap = try JSONDecoder().decode(MatchSnapshot.self, from: data)
        let back = MatchFlow(restoring: snap, travelTiles: { _, _ in 20 })
        XCTAssertTrue(back.isFriendly(me, foe))
    }

    func testTechNeedsCastleAndMoneyAndBoostsYield() {
        let (flow, me, _) = diploFlow()
        flow.grant(me, wood: 100000, meat: 100000, gold: 100000, stone: 100000)
        // Cấp 1 cần thành chính cấp 2.
        XCTAssertEqual(flow.towns[me]!.castleLevel, 1)
        XCTAssertNil(flow.researchTech(me, .forging))
        for _ in 0..<2 { flow.perform(me, .upgrade(flow.towns[me]!.buildings.first { $0.kind == .castle }!.id)) }
        XCTAssertEqual(flow.towns[me]!.castleLevel, 3)
        let before = flow.economy[me]!.gold
        XCTAssertEqual(flow.researchTech(me, .forging), 1)
        XCTAssertLessThan(flow.economy[me]!.gold, before)
        XCTAssertEqual(flow.techLevel(me, .forging), 1)
        // Cấp 2 cần thành cấp 4 (đang cấp 3).
        XCTAssertNil(flow.researchTech(me, .forging))
        // Không đủ tiền.
        flow.economy[me]!.wood = 0
        XCTAssertNil(flow.researchTech(me, .logging))
    }

    func testTechSurvivesSaveAndLoad() throws {
        let (flow, me, _) = diploFlow()
        flow.grant(me, wood: 100000, meat: 100000, gold: 100000, stone: 100000)
        for _ in 0..<3 { flow.perform(me, .upgrade(flow.towns[me]!.buildings.first { $0.kind == .castle }!.id)) }
        flow.researchTech(me, .walls)
        let snap = try JSONDecoder().decode(MatchSnapshot.self, from: JSONEncoder().encode(flow.snapshot()))
        let back = MatchFlow(restoring: snap, travelTiles: { _, _ in 20 })
        XCTAssertEqual(back.techLevel(me, .walls), 1)
    }

    func testWonderWinsAfterTimeAndFallsWithCapital() {
        let (flow, me, foe) = diploFlow()
        flow.grant(me, wood: 100000, meat: 100000, gold: 100000, stone: 100000)
        XCTAssertFalse(flow.startWonder(me), "chưa đủ cấp thành")
        for _ in 0..<7 { flow.perform(me, .upgrade(flow.towns[me]!.buildings.first { $0.kind == .castle }!.id)) }
        XCTAssertGreaterThanOrEqual(flow.towns[me]!.castleLevel, Config.wonderCastle)
        flow.botDiplomacy = false
        let before = flow.economy[me]!.wood
        XCTAssertTrue(flow.startWonder(me))
        XCTAssertEqual(flow.economy[me]!.wood, before - Double(Config.wonderCost.wood), accuracy: 0.001)
        XCTAssertFalse(flow.startWonder(me), "chỉ một Kỳ quan")
        XCTAssertEqual(flow.wonderBuilder, me)
        _ = foe
        var winner: String?
        for _ in 0..<(Int(Config.prepSeconds + Config.wonderSeconds + 60) * 4) where winner == nil {
            for e in flow.advance(0.25) { if case let .over(w, _) = e { winner = w } }
        }
        XCTAssertEqual(winner ?? flow.winner, me)
    }

    func testMissionsPayOnceAndStatsCount() {
        let (flow, me, foe) = diploFlow()
        flow.botDiplomacy = false
        flow.addSoldiers(me, .warrior, 25)
        let before = flow.economy[me]!.wood
        var notices = 0
        for _ in 0..<40 { for e in flow.advance(0.25) { if case .diplomacy = e { notices += 1 } } }
        XCTAssertGreaterThanOrEqual(notices, 1)
        XCTAssertTrue(flow.missionsDone.contains("army20"))
        XCTAssertGreaterThan(flow.economy[me]!.wood, before + 200)
        // Chỉ thưởng một lần.
        var again = 0
        for _ in 0..<80 { for e in flow.advance(0.25) { if case let .diplomacy(m) = e, m.contains("Có 20 lính") { again += 1 } } }
        XCTAssertEqual(again, 0)
        _ = foe
        XCTAssertGreaterThan(flow.nationStats(me).gathered, 0)
    }

    func testConquestOnlyKeepsPartOfLoserResources() {
        XCTAssertLessThan(Config.conquestLootShare, 1)
        XCTAssertGreaterThan(Config.conquestLootShare, 0)
    }
}

final class KingTripTests: XCTestCase {
    private func tripFlow() -> (MatchFlow, String, String) {
        let match = createMatch(seed: 11, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 24 }, rand: Mulberry32(3))
        flow.botDiplomacy = false
        let other = flow.rivals.first { $0 != match.viewer }!
        return (flow, match.viewer, other)
    }

    func testKingMarchesAndStandsAtFriendlyCountry() {
        let (flow, me, foe) = tripFlow()
        _ = flow.sendKing(to: foe)
        XCTAssertTrue(flow.kingAway(me))
        XCTAssertEqual(flow.kingTrip?.phase, .out)
        XCTAssertEqual(flow.kingTrip?.travel ?? 0, 4, accuracy: 0.01)
        flow.advance(5, unscaled: true)
        XCTAssertEqual(flow.kingTrip?.phase, .there)
        _ = flow.recallKing()
        flow.advance(5, unscaled: true)
        XCTAssertNil(flow.kingTrip)
        XCTAssertFalse(flow.kingAway(me))
    }

    func testRingMakesLoneKingKillMoreEnemies() {
        func run(ring: Bool) -> Int {
            let (flow, _, foe) = tripFlow()
            flow.economy[foe]!.warriors = 10
            flow.ringOn = ring
            flow.sendKing(to: foe)
            for _ in 0..<40 { flow.advance(1, unscaled: true) }
            return 10 - (flow.economy[foe]?.warriors ?? 10)
        }
        XCTAssertGreaterThan(run(ring: true), run(ring: false))
    }

    func testKingRetreatsWhenHurtAndRests() {
        let (flow, me, foe) = tripFlow()
        flow.economy[foe]!.warriors = 400
        flow.sendKing(to: foe)
        for _ in 0..<200 { flow.advance(1, unscaled: true); if flow.kingTrip?.phase == .back { break } }
        XCTAssertEqual(flow.kingTrip?.phase, .back)
        XCTAssertGreaterThan(flow.kingRest, 0)
        for _ in 0..<30 { flow.advance(1, unscaled: true) }
        XCTAssertNil(flow.kingTrip)
        XCTAssertTrue(flow.sendKing(to: foe).contains("dưỡng thương"))
        XCTAssertFalse(flow.kingAway(me))
    }

    func testKingTripSnapshotRoundTrip() {
        let (flow, _, foe) = tripFlow()
        flow.sendKing(to: foe)
        flow.advance(2, unscaled: true)
        let snap = flow.snapshot()
        let back = MatchFlow(restoring: snap, travelTiles: { _, _ in 24 })
        XCTAssertEqual(back.kingTrip, flow.kingTrip)
    }

    func testNoKingStillTrainsUnderSiege() {
        let (flow, me, _) = tripFlow()
        XCTAssertTrue(flow.canBuild(me))
    }

    func testRingFollowsFightModeAndGrowsWithStars() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let map = LocalMaps.all[match.viewer]!
        let sim = LocalSim(grid: SimGrid(cols: map.cols, rows: map.rows, step: { map.step($0, $1, $2, $3) }, own: { map.ownerAt($0, $1) == .own && map.walkable($0, $1) }),
                           castle: map.capital, rand: Mulberry32(5))
        let k = sim.addKing(.warrior, strength: 5)
        sim.modes[.warrior] = .patrol
        XCTAssertFalse(sim.ringOn)
        sim.modes[.warrior] = .fight
        XCTAssertTrue(sim.ringOn)
        sim.kingAway = true
        XCTAssertFalse(sim.ringOn)
        sim.kingAway = false
        k.stars = 1
        let small = sim.ringRadius
        sim.setKingStars(10)
        XCTAssertGreaterThan(sim.ringRadius, small)
        XCTAssertEqual(small, 2.0, accuracy: 0.001)
        XCTAssertEqual(sim.ringRadius, 5.6, accuracy: 0.001)
    }
}


final class BotAggressionTests: XCTestCase {
    func testTraitsDifferAndAreFixedPerSeed() {
        var seenPowers = Set<Double>()
        for seed in 1...6 as ClosedRange<UInt32> {
            let m = createMatch(seed: seed, playable: playableCountries.map(\.code))
            let a = MatchFlow(setup: m, travelTiles: { _, _ in 8 }, rand: Mulberry32(1))
            let b = MatchFlow(setup: m, travelTiles: { _, _ in 8 }, rand: Mulberry32(2))
            XCTAssertEqual(a.traits, b.traits)
            XCTAssertEqual(a.traits.count, 4)
            XCTAssertEqual(Set(a.traits.values.map(\.power)).count, 4)
            XCTAssertNil(a.traits[m.viewer])
            for t in a.traits.values { seenPowers.insert(t.power) }
        }
        XCTAssertEqual(seenPowers.count, Config.botPowerLevels.count)
    }

    func testBotsAttackWithoutWarSwitch() {
        let m = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let flow = MatchFlow(setup: m, travelTiles: { _, _ in 6 }, rand: Mulberry32(4))
        flow.botDiplomacy = false
        flow.botAggression = true
        var battles = 0
        for _ in 0..<(Int(Config.prepSeconds) + 1500) {
            for e in flow.advance(1, unscaled: true) { if case .battle = e { battles += 1 } }
            if battles >= 2 { break }
        }
        XCTAssertGreaterThanOrEqual(battles, 2)
    }

    func testColonyCanBeRetaken() {
        let match = createMatch(seed: 7, playable: playableCountries.map(\.code))
        let me = match.viewer
        let others = match.countries.map(\.code).filter { $0 != me && $0 != match.goblin }
        let foe = others[0], third = others[1]
        let flow = MatchFlow(setup: match, travelTiles: { _, _ in 4 }, rand: Mulberry32(1))
        flow.botDiplomacy = false
        flow.economy[me]!.warriors = 60
        flow.economy[foe]!.warriors = 3
        flow.setStance(me, .attack, target: foe)
        var done = false
        for _ in 0..<8000 where !done {
            for e in flow.advance(0.25) { if case let .battleEnd(_, r) = e, r == .conquered { done = true } }
        }
        XCTAssertEqual(flow.colonyOf[foe], me)
        // Nước thứ ba đánh thuộc địa đó: đổi chủ.
        flow.setStance(me, .patrol)
        flow.economy[third]!.warriors = 120
        flow.economy[me]!.warriors = 0
        flow.setStance(third, .attack, target: foe)
        var taken = false
        for _ in 0..<8000 where !taken {
            for e in flow.advance(0.25) { if case let .battleEnd(b, r) = e, r == .conquered, b.defender == foe { taken = true } }
        }
        XCTAssertTrue(taken)
        XCTAssertEqual(flow.colonyOf[foe], third)
        XCTAssertFalse(flow.alive.contains(foe))
    }
}

final class RandomEventTests: XCTestCase {
    private func makeFlow() -> MatchFlow {
        let m = createMatch(seed: 9, playable: playableCountries.map(\.code))
        let f = MatchFlow(setup: m, travelTiles: { _, _ in 8 }, rand: Mulberry32(3))
        f.botDiplomacy = false
        return f
    }

    func testNoRandomEventsByDefault() {
        let f = makeFlow()
        for _ in 0..<(Int(Config.prepSeconds) + 700) { f.advance(1, unscaled: true) }
        XCTAssertEqual(f.frenzyCount, 0)
    }

    func testFrenzyAppearsAtRandomTimeAndHurtsSoldiers() {
        let f = makeFlow()
        f.randomEvents = true
        let me = f.setup.viewer
        f.addSoldiers(me, .warrior, 40)
        var started: Frenzy?
        var ended: Frenzy?
        for _ in 0..<(Int(Config.prepSeconds) + 900) {
            for e in f.advance(1, unscaled: true) {
                if case let .frenzyStart(x) = e { started = x }
                if case let .frenzyEnd(x) = e { ended = x }
            }
            if ended != nil { break }
        }
        XCTAssertNotNil(started)
        XCTAssertTrue(Config.frenzyMult.contains(started!.mult))
        XCTAssertNotNil(ended)
        XCTAssertGreaterThan(ended!.lost.values.reduce(0, +), 0)
    }

    func testFrenzyKillsPayTenToHundred() {
        let f = makeFlow()
        let me = f.setup.viewer
        f.addSoldiers(me, .warrior, 3000)
        f.randomEvents = true
        _ = f.advance(Config.prepSeconds + 1, unscaled: true)
        var ev: [FlowEvent] = []
        f.startFrenzy(mult: 10, &ev)
        let before = f.economy[me]!
        var slain = 0
        for _ in 0..<(Int(Config.frenzySeconds) + 2) {
            for e in f.advance(1, unscaled: true) { if case let .frenzyEnd(x) = e { slain = x.slain[me] ?? 0 } }
        }
        let after = f.economy[me]!
        if slain > 0 {
            let gain = (after.wood - before.wood) + (after.meat - before.meat) + (after.gold - before.gold) + (after.stone - before.stone)
            XCTAssertGreaterThanOrEqual(gain, Double(slain * Config.frenzyLoot.lowerBound) - 1)
        }
        XCTAssertGreaterThan(slain, 0)
    }
}

final class WallTests: XCTestCase {
    func testWallGateFortressCountsAndBonuses() {
        var t = Town()
        XCTAssertEqual(t.maxCount(.wall), 0)
        let castle = t.buildings.first { $0.kind == .castle }!.id
        for _ in 0..<6 { t.raise(castle) }
        XCTAssertEqual(t.maxCount(.wall), 56)
        XCTAssertEqual(t.maxCount(.gate), 2)
        XCTAssertEqual(t.maxCount(.fortress), 2)
        let base = t.bonusStrength
        for _ in 0..<10 { t.add(.wall) }
        t.add(.gate)
        t.add(.fortress)
        XCTAssertEqual(t.bonusStrength - base, 10 * Kingdom.wallBonus + Kingdom.gateBonus + Kingdom.fortressBonus, accuracy: 0.001)
        XCTAssertEqual(t.wallHPFactor, 0.10, accuracy: 0.001)
        for _ in 0..<60 { t.add(.wall) }
        XCTAssertEqual(t.wallHPFactor, Kingdom.wallHPCap / 100, accuracy: 0.001)
    }

    func testWallsAreCheapAndKeptOnConquest() {
        XCTAssertLessThan(BuildingKind.wall.cost(level: 1)!.wood, BuildingKind.house.cost(level: 1)!.wood)
        XCTAssertTrue(Kingdom.keptOnWin.contains(.wall))
        XCTAssertTrue(Kingdom.keptOnWin.contains(.gate))
    }

    func testOwnLandIsGreenAndMostlyBuildable() {
        for code in ["FR", "DE", "ES", "BR", "VN"] {
            guard let m = LocalMaps.map(for: code) else { continue }
            var own = 0, build = 0
            for r in 0..<m.rows {
                for c in 0..<m.cols where m.ownerAt(c, r) == .own {
                    let t = m.terrainAt(c, r)
                    XCTAssertFalse(t == .mountain || t == .dry || t == .steppe || t == .ice, code)
                    XCTAssertEqual(m.heightAt(c, r), .low)
                    if !t.isWater { own += 1; if m.buildable(c, r) { build += 1 } }
                }
            }
            XCTAssertGreaterThan(own, 0, code)
            XCTAssertGreaterThan(Double(build) / Double(own), 0.6, code)
        }
    }
}


final class ArrivalTests: XCTestCase {
    func testArmyLandsBeforeFightingStarts() {
        let b = Battle(attacker: "A", defender: "B", kind: .conquer, tiles: 10, marchSeconds: 30, fightSeconds: 100, elapsed: 0,
                       force: [.warrior: 5], forceStart: 5, kingLeads: false, kingHP: 10, kingMax: 10, castleHP: 10, castleMax: 10)
        XCTAssertEqual(b.landing, 30 - Config.arrivalSeconds, accuracy: 0.001)
        XCTAssertLessThan(b.landing, b.marchSeconds)
        var c = b
        c.elapsed = b.landing + 1
        XCTAssertFalse(c.fighting)
        c.elapsed = b.marchSeconds
        XCTAssertTrue(c.fighting)
    }

    func testColonyDefendOnlyForColonies() {
        let m = createMatch(seed: 4, playable: playableCountries.map(\.code))
        let f = MatchFlow(setup: m, travelTiles: { _, _ in 8 }, rand: Mulberry32(1))
        let any = m.countries[1].code
        f.setColonyDefend(any, true)
        XCTAssertFalse(f.colonyDefend.contains(any))
        XCTAssertEqual(f.colonyWorkers(any), 0)
    }
}
