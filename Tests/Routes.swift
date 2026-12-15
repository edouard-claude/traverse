import XCTest

@testable import TraverseCore

let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let sample = dir.appendingPathComponent("Tests/Fixture/test.traverse")
let city = dir.appendingPathComponent("Delivery/ChiangMai.traverse")
final class Routes: XCTestCase {
  func testCity() throws {
    let g = try Graph(city)
    XCTAssertEqual(g.region.reminder, "Garde la gauche")
    let center = P(98.9855, 18.78973)
    let ring =
      try JSONSerialization.jsonObject(
        with: Data(contentsOf: dir.appendingPathComponent("regions/moat.json"))) as! [[String: Any]]
    let closed = Set(ring[0]["ids"] as! [Int])
    for (a, b, walk) in [
      (center, P(98.99029, 18.787975), false), (P(98.968, 18.797), P(98.9682, 18.794), false),
      (center, P(98.9773556, 18.7887983), true), (P(98.9773556, 18.7887983), center, true),
      (P(98.9816053, 18.7816662), P(98.9815243, 18.7811301), true),
    ] {
      let from = try g.accesses(a)[0]
      let to = try g.accesses(b)[0]
      let st = Date()
      let r = try g.route(from, to)
      print(
        "Chiang Mai", from.edge.way, to.edge.way, r.total, r.walk, r.crossings,
        Date().timeIntervalSince(st))
      XCTAssertEqual(r.walk > 0, walk)
      XCTAssertTrue(closed.isDisjoint(with: r.legs.map(\.way)))
      if walk { XCTAssertGreaterThanOrEqual(r.crossings, 2) }
      for (l, n) in zip(r.legs, r.legs.dropFirst()) { XCTAssertLessThan(l.b.distance(n.a), 0.02) }
    }
  }
  func testFixture() throws {
    let g = try Graph(sample)
    XCTAssertEqual(g.region.reminder, "Garde la droite")
    XCTAssertThrowsError(try g.accesses(P(0, 0)))
    let start = try g.accesses(P(1.9971, 48))[0]
    let end = try g.accesses(P(2.001, 48))[0]
    let r = try g.route(start, end)
    XCTAssertFalse(r.legs.contains { $0.way == 102 })
    XCTAssertTrue(r.legs.contains { $0.way == 103 })
    XCTAssertEqual(r.legs.filter(\.walk).count, 4)
    XCTAssertTrue(try g.route(end, start).legs.contains { $0.way == 102 })
    let cut: Set<Int> = [r.legs.first { $0.way == 105 }!.id]
    XCTAssertThrowsError(try g.route(start, end, avoid: cut))
    XCTAssertThrowsError(try g.route(end, start, avoid: cut))
    let a = try g.accesses(P(1.9971, 48.0001))[0]
    let b = try g.accesses(P(1.9979, 48.0001))[0]
    XCTAssertThrowsError(try g.route(a, b))
    XCTAssertNoThrow(try g.route(b, a))
    XCTAssertThrowsError(try g.route(a, end))
  }
  func testViaWays() throws {
    let g = try Graph(sample)
    let start = try g.accesses(P(2.0001, 48.005))[0]
    let mid = try g.accesses(P(2.0011, 48.005))[0]
    let end = try g.accesses(P(2.0039, 48.005))[0]
    XCTAssertThrowsError(try g.route(start, end))
    XCTAssertNoThrow(try g.route(end, start))
    XCTAssertNoThrow(try g.route(mid, end))
  }
  func testDetour() throws {
    let g = try Graph(city)
    let start = try g.accesses(P(98.9855, 18.78973))[0]
    let end = try g.accesses(P(98.99029, 18.787975))[0]
    let original = try g.route(start, end)
    let cut = original.legs[original.legs.count / 2].id
    let replacement = try g.route(start, end, avoid: [cut])
    XCTAssertFalse(replacement.legs.contains { $0.id == cut })
    XCTAssertFalse(try g.route(end, start, avoid: [cut]).legs.contains { $0.id == cut })
    XCTAssertTrue(try g.route(start, end).legs.contains { $0.id == cut })
  }
  func testAtomic() throws {
    let s = Territories(
      folder: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: s.folder) }
    try s.activate(s.stage(sample).0)
    XCTAssertThrowsError(try s.stage(dir.appendingPathComponent("Package.swift")))
    var corrupt = try Data(contentsOf: sample)
    corrupt[512] ^= 1
    let bad = s.folder.appendingPathComponent("bad.traverse")
    try corrupt.write(to: bad)
    XCTAssertThrowsError(try s.stage(bad))
    XCTAssertEqual(try Graph(s.active).region.id, "fixture")
  }
  func testRefugeStop() {
    let a = P(2, 48)
    let b = P(2.0005, 48)
    let c = P(2.001, 48)
    let r = Route([
      Leg(id: 1, way: 1, a: a, b: b, walk: true, cross: true),
      Leg(id: 2, way: 2, a: b, b: c, walk: false, cross: false),
    ])
    var t = Tracker()
    for i in 1...8 {
      let f = Fix(p: b.along(c, 0.2), accuracy: 9, time: Double(i), speed: i > 6 ? 2 : 0)
      _ = t.update(f, on: r, now: f.time)
      XCTAssertEqual(t.index, i == 8 ? 1 : 0)
    }
    for i in 9...11 {
      let f = Fix(p: c, accuracy: 5, time: Double(i), speed: 3)
      let result = t.update(f, on: r, now: f.time)
      if i == 11 { XCTAssertEqual(result, .arrived) }
    }
  }
  func testTracking() {
    let a = P(2, 48)
    let b = P(2.0005, 48)
    let c = P(2.001, 48)
    let r = Route([
      Leg(id: 1, way: 1, a: a, b: b, walk: true, cross: true),
      Leg(id: 2, way: 2, a: b, b: c, walk: false, cross: false),
    ])
    var t = Tracker()
    func tick(_ p: P, _ time: Double, _ accuracy: Double = 5) -> Tracker.Status {
      t.update(Fix(p: p, accuracy: accuracy, time: time, speed: 3), on: r, now: time)
    }
    XCTAssertEqual(tick(a, 1, -1), .uncertain)
    XCTAssertEqual(tick(a.along(b, 0.5), 3), .tracking)
    XCTAssertEqual(tick(b.along(c, 0.3), 8), .uncertain)
    XCTAssertEqual(t.index, 0)
    XCTAssertEqual(tick(a.along(b, 0.6), 9), .tracking)
    let far = P(2, 48.001)
    XCTAssertEqual(tick(far, 10), .uncertain)
    XCTAssertEqual(tick(far, 11), .uncertain)
    XCTAssertEqual(tick(far, 12), .reroute)
  }
}
