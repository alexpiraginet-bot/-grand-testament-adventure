// Port of test/save.test.ts.
import XCTest
@testable import GTACore

final class SaveTests: XCTestCase {
    let id = "mc-pescadores"

    func testRoundTrip() {
        let kv = MemoryStore(), store = LocalSaveStore(kv)
        var s = store.load(now: 1000).recording(id, mission: 0, total: 3, now: 2000)
        s.current = SavedPlace(episode: id, mission: 1, pos: Vec2(-12, 330), heading: 1.2)
        s.playSeconds = 42
        XCTAssertTrue(store.write(s))
        XCTAssertEqual(LocalSaveStore(kv).load(now: 3000), s)
    }

    func testBrokenDataIsKeptAside() {
        let broken = ["{", "[]", #"{"v":1}"#,
            #"{"v":1,"id":"x","createdAt":1,"updatedAt":1,"playSeconds":-5,"episodes":{},"current":null}"#,
            #"{"v":1,"id":"x","createdAt":1,"updatedAt":1,"playSeconds":0,"episodes":{"a":{"missionsDone":1.5,"completions":0,"firstCompletedAt":null,"lastCompletedAt":null}},"current":null}"#]
        for text in broken {
            guard case .corrupt = parseSave(text) else { XCTFail(text); continue }
            let kv = MemoryStore()
            kv.items[saveKey] = text
            XCTAssertTrue(LocalSaveStore(kv).load(now: 5000).episodes.isEmpty)
            XCTAssertEqual(kv.items["\(saveKey):corrupt:5000"], text)
        }
    }

    func testCorruptFallsBackToThePreviousCopy() {
        let kv = MemoryStore(), store = LocalSaveStore(kv)
        let a = Save(now: 1).recording(id, mission: 0, total: 3, now: 2)
        store.write(a)
        store.write(a.recording(id, mission: 1, total: 3, now: 3))
        kv.items[saveKey] = "{garbage"
        XCTAssertEqual(LocalSaveStore(kv).load(now: 9).episodes[id]?.missionsDone, 1)
    }

    func testNewerBuildIsNeitherReadNorOverwritten() {
        let kv = MemoryStore(), text = #"{"v":99,"anything":true}"#
        kv.items[saveKey] = text
        let store = LocalSaveStore(kv)
        _ = store.load(now: 1)
        XCTAssertEqual(store.status, .newer)
        XCTAssertFalse(store.write(Save(now: 2)))
        XCTAssertEqual(kv.items[saveKey], text)
    }

    func testRefusedStorage() {
        let kv = MemoryStore()
        kv.failWrites = true
        let store = LocalSaveStore(kv)
        XCTAssertFalse(store.write(Save(now: 1)))
        XCTAssertEqual(store.status, .unavailable)
        XCTAssertEqual(LocalSaveStore(nil).status, .unavailable)
    }

    func testReplayKeepsTheRecord() {
        var s = Save(now: 0)
        for m in 0..<3 { s = s.recording(id, mission: m, total: 3, now: Double(10 + m)) }
        XCTAssertEqual(s.episodes[id], EpisodeProgress(missionsDone: 3, completions: 1, firstCompletedAt: 12, lastCompletedAt: 12))
        s = s.restarting(id, now: 20)
        XCTAssertEqual(s.episodes[id]?.missionsDone, 0)
        XCTAssertEqual(s.episodes[id]?.completions, 1)
        for m in 0..<3 { s = s.recording(id, mission: m, total: 3, now: Double(30 + m)) }
        XCTAssertEqual(s.episodes[id], EpisodeProgress(missionsDone: 3, completions: 2, firstCompletedAt: 12, lastCompletedAt: 32))
    }

    func testMerge() {
        var phone = Save(now: 100).recording(id, mission: 1, total: 3, now: 200)
        phone.current = SavedPlace(episode: id, mission: 2, pos: Vec2(1, 2), heading: 0)
        var pc = Save(now: 50).recording(id, mission: 0, total: 3, now: 300)
        pc.current = SavedPlace(episode: id, mission: 1, pos: Vec2(9, 9), heading: 1)
        pc.playSeconds = 500
        let m = Save.merge(phone, pc)
        XCTAssertEqual(m.episodes[id]?.missionsDone, 2)
        XCTAssertEqual(m.current?.pos, Vec2(9, 9))
        XCTAssertEqual(m.playSeconds, 500)
        XCTAssertEqual(m.createdAt, 50)
        XCTAssertEqual(m.id, phone.id)
        XCTAssertEqual(Save.merge(m, m), m)
    }

    func testFirstVisitWithAbsentOrDamagedProfile() {
        for raw in [nil, "", "{", #"{"v": 1}"#] as [String?] {
            let kv = MemoryStore()
            kv.items[saveKey] = raw
            let store = LocalSaveStore(kv), visit = store.load(now: 11)
            XCTAssertTrue(store.ensureProfile(visit))
            XCTAssertEqual(LocalSaveStore(kv).load(now: 12), visit)
            if let raw, !raw.isEmpty { XCTAssertEqual(kv.items[saveKey + ":corrupt:11"], raw) }
        }
    }

    func testRecoveredCampaignStaysIntact() {
        let kv = MemoryStore(), campaign = LocalSaveStore(kv)
        var good = Save(now: 10)
        good.playSeconds = 124
        good.current = SavedPlace(episode: id, mission: 1, pos: Vec2(-12, 330), heading: 1.2)
        XCTAssertTrue(campaign.write(good))
        var later = good
        later.playSeconds = 286
        XCTAssertTrue(campaign.write(later))
        kv.items[saveKey] = "{"
        let store = LocalSaveStore(kv), recovered = store.load(now: 42)
        XCTAssertEqual(recovered, good)
        XCTAssertTrue(store.ensureProfile(recovered))
        XCTAssertEqual(LocalSaveStore(kv).load(now: 43), good)
        XCTAssertEqual(kv.items[saveKey + ":corrupt:42"], "{")
    }

    func testVisitCannotReplaceAnotherProfile() throws {
        let kv = MemoryStore(), store = LocalSaveStore(kv), s = store.load(now: 1)
        kv.items[saveKey] = try Save(now: 2).text()
        XCTAssertFalse(store.ensureProfile(s))
        kv.items[saveKey] = #"{"v":99}"#
        XCTAssertFalse(store.ensureProfile(s))
        XCTAssertEqual(store.status, .newer)
        XCTAssertEqual(kv.items[saveKey], #"{"v":99}"#)
        kv.items[saveKey] = "{"
        kv.failWrites = true
        let bad = LocalSaveStore(kv), attempt = bad.load(now: 99)
        XCTAssertFalse(bad.ensureProfile(attempt))
        XCTAssertEqual(kv.items[saveKey], "{")
    }
}
