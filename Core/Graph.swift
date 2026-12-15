import CryptoKit
import Foundation
import SQLite3

struct Problem: LocalizedError {
  let message: String
  init(_ m: String) { message = m }
  var errorDescription: String? { message }
}
struct P: Hashable {
  let x, y: Double
  init(_ x: Double, _ y: Double) {
    self.x = x
    self.y = y
  }
  var scale: Double { 111200 * cos(y * .pi / 180) }
  func distance(_ p: P) -> Double { hypot((p.x - x) * scale, (p.y - y) * 111200) }
  func bearing(_ p: P) -> Double { atan2((p.x - x) * scale, (p.y - y) * 111200) * 180 / .pi }
  func along(_ p: P, _ t: Double) -> P { P(x + (p.x - x) * t, y + (p.y - y) * t) }
  func project(_ a: P, _ b: P) -> Double {
    let dx = (b.x - a.x) * scale
    let dy = (b.y - a.y) * 111200
    return min(
      1,
      max(0, ((x - a.x) * scale * dx + (y - a.y) * 111200 * dy) / max(0.000001, dx * dx + dy * dy)))
  }
}
func delta(_ a: Double, _ b: Double) -> Double {
  (b - a + 540).truncatingRemainder(dividingBy: 360) - 180
}
struct Region: Decodable {
  let id, name, zone, revision, side, license, rules, country: String
  let bounds: [Double]
  let segments, points, movements: Int
  var center: P { P((bounds[0] + bounds[2]) / 2, (bounds[1] + bounds[3]) / 2) }
  func contains(_ p: P) -> Bool {
    p.x >= bounds[0] && p.y >= bounds[1] && p.x <= bounds[2] && p.y <= bounds[3]
  }
  var reminder: String { side == "left" ? "Garde la gauche" : "Garde la droite" }
}
struct Edge {
  let id, way, u, v: Int
  let a, b: P
  let forward, reverse: Int
  let cost: Double
  let crossing: Bool
  var length: Double { a.distance(b) }
}
struct Rule {
  let seq: [Int]
  let only: Bool
}
struct Cell: Hashable {
  let x, y: Int
  init(_ p: P) {
    x = Int(floor(p.x * 1000))
    y = Int(floor(p.y * 1000))
  }
  init(_ x: Int, _ y: Int) {
    self.x = x
    self.y = y
  }
}
struct Row {
  let stmt: OpaquePointer
  func i(_ n: Int32) -> Int { Int(sqlite3_column_int64(stmt, n)) }
  func d(_ n: Int32) -> Double { sqlite3_column_double(stmt, n) }
  func s(_ n: Int32) -> String {
    guard let str = sqlite3_column_text(stmt, n) else { return "" }
    return String(cString: str)
  }
}
final class Graph: @unchecked Sendable {
  private(set) var region: Region!
  private(set) var edges = [Int: Edge](), adj = [Int: [Int]](), flags = [Int: Int]()
  private(set) var names = [Int: String](), kinds = [Int: String]()
  private(set) var turns = [Int: [Rule]](), chains = [Int: [Rule]](), grid = [Cell: [Int]]()
  private(set) var places = [(String, P)]()
  private(set) var component = [Int: Int]()
  init(_ url: URL) throws {
    let bad = Problem("Territoire incomplet ou corrompu")
    let data = try Data(contentsOf: url, options: .mappedIfSafe)
    guard data.count > 512, data.count < 300_000_000,
      SHA256.hash(data: data.dropLast(32)).elementsEqual(data.suffix(32))
    else { throw bad }
    var handle: OpaquePointer?
    defer { sqlite3_close(handle) }
    guard
      sqlite3_open_v2(url.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil)
        == SQLITE_OK, let db = handle
    else { throw bad }
    sqlite3_limit(db, SQLITE_LIMIT_LENGTH, 2_000_000)
    sqlite3_exec(db, "pragma trusted_schema=off; pragma query_only=on", nil, nil, nil)
    func rows(_ sql: String, _ body: (Row) throws -> Void) throws {
      var ptr: OpaquePointer?
      defer { sqlite3_finalize(ptr) }
      guard sqlite3_prepare_v2(db, sql, -1, &ptr, nil) == SQLITE_OK, let stmt = ptr else {
        throw bad
      }
      while true {
        switch sqlite3_step(stmt) {
        case SQLITE_DONE: return
        case SQLITE_ROW: try body(Row(stmt: stmt))
        default: throw bad
        }
      }
    }
    try rows("pragma user_version") {
      if $0.i(0) != 1 { throw Problem("Format de territoire incompatible (v1 requis)") }
    }
    try rows("pragma quick_check") { if $0.s(0) != "ok" { throw bad } }
    try rows("select json from metadata") { r in
      guard region == nil, let m = try? JSONDecoder().decode(Region.self, from: Data(r.s(0).utf8)),
        m.bounds.count == 4, ["left", "right"].contains(m.side), m.bounds[0] < m.bounds[2],
        m.bounds[1] < m.bounds[3], abs(m.bounds[0]) <= 180, abs(m.bounds[2]) <= 180,
        abs(m.bounds[1]) <= 85, abs(m.bounds[3]) <= 85, TimeZone(identifier: m.zone) != nil,
        !m.id.isEmpty, !m.name.isEmpty, (1...2_000_000).contains(m.segments)
      else { throw bad }
      region = m
    }
    guard let m = region else { throw bad }
    var nodes = [Int: P]()
    try rows("select id,x,y,flags from point") { r in
      let p = P(r.d(1), r.d(2))
      guard m.contains(p), r.i(0) > 0, (0...15).contains(r.i(3)) else { throw bad }
      nodes[r.i(0)] = p
      flags[r.i(0)] = r.i(3)
    }
    guard nodes.count == m.points else { throw bad }
    try rows("select id,kind,name from way") { r in
      kinds[r.i(0)] = r.s(1)
      names[r.i(0)] = r.s(2)
    }
    try rows("select id,way,a,b,fwd,rev,cost,crossing from segment") { r in
      let id = r.i(0)
      let w = r.i(1)
      let u = r.i(2)
      let v = r.i(3)
      let f = r.i(4)
      let b = r.i(5)
      guard id > 0, kinds[w] != nil, let p = nodes[u], let q = nodes[v], p != q,
        (0...2).contains(f), (0...2).contains(b), (1...100).contains(r.d(6)), p.distance(q) < 20000
      else { throw bad }
      let e = Edge(
        id: id, way: w, u: u, v: v, a: p, b: q, forward: f, reverse: b, cost: r.d(6),
        crossing: r.i(7) == 1)
      edges[id] = e
      if f > 0 { adj[u, default: []].append(id) }
      if b > 0 { adj[v, default: []].append(-id) }
      do {
        let a = Cell(p)
        let z = Cell(q)
        for x in min(a.x, z.x)...max(a.x, z.x) {
          for y in min(a.y, z.y)...max(a.y, z.y) { grid[Cell(x, y), default: []].append(id) }
        }
      }
    }
    guard edges.count == m.segments, !adj.isEmpty else { throw bad }
    var movements = 0
    try rows("select via,sequence,exclusive from movement") { r in
      guard let seq = try? JSONDecoder().decode([Int].self, from: Data(r.s(1).utf8)),
        (2...64).contains(seq.count)
      else { throw bad }
      movements += 1
      let rule = Rule(seq: seq, only: r.i(2) == 1)
      if r.i(0) > 0 {
        turns[r.i(0), default: []].append(rule)
      } else {
        chains[seq[0], default: []].append(rule)
      }
    }
    guard movements == m.movements else { throw bad }
    // Weak components reject isolated courtyards before the directed search.
    var incident = [Int: [Int]]()
    for e in edges.values where e.forward > 0 || e.reverse > 0 {
      for n in [e.u, e.v] where (flags[n] ?? 0) & 1 == 0 || e.forward == 2 || e.reverse == 2 {
        incident[n, default: []].append(e.id)
      }
    }
    for e in edges.values where (e.forward > 0 || e.reverse > 0) && component[e.id] == nil {
      var stack = [e.id]
      component[e.id] = e.id
      while let id = stack.popLast(), let l = edges[id] {
        for n in [l.u, l.v] where (flags[n] ?? 0) & 1 == 0 || l.forward == 2 || l.reverse == 2 {
          for k in incident.removeValue(forKey: n) ?? [] where component[k] == nil {
            component[k] = e.id
            stack.append(k)
          }
        }
      }
    }
    try rows("select name,x,y from place") { r in
      let p = P(r.d(1), r.d(2))
      if m.contains(p) { places.append((r.s(0), p)) }
    }
  }
  func nearby(_ p: P, radius: Double) -> Set<Int> {
    guard region.contains(p) else { return [] }
    let c = Cell(p)
    let n = Int(ceil(radius * 1000 / p.scale))
    let m = Int(ceil(radius / 111.2))
    var ids = Set<Int>()
    for x in (c.x - n)...(c.x + n) {
      for y in (c.y - m)...(c.y + m) { if let a = grid[Cell(x, y)] { ids.formUnion(a) } }
    }
    return ids
  }
}
