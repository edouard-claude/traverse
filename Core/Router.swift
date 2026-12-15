import Foundation

struct Access: Identifiable {
  let edge: Edge, t: Double, distance: Double
  var id: Int { edge.id }
  var point: P { edge.a.along(edge.b, t) }
}
struct Leg {
  let id, way: Int
  let a, b: P
  let walk, cross: Bool
  var length: Double { a.distance(b) }
  var heading: Double { a.bearing(b) }
}
struct Cue {
  let at: Double, title, icon: String
}
struct Route: Identifiable {
  let id = UUID()
  let legs: [Leg], offset: [Double], cues: [Cue]
  let ride, walk: Double, crossings: Int
  var total: Double { ride + walk }
  init(_ legs: [Leg]) {
    self.legs = legs
    var ride = 0.0
    var walk = 0.0
    var count = 0
    var offset = [Double]()
    var cues = [Cue]()
    for (i, l) in legs.enumerated() {
      let before = i == 0 ? nil : legs[i - 1]
      let at = ride + walk
      offset.append(at)
      if l.cross && before?.cross != true { count += 1 }
      if l.walk { walk += l.length } else { ride += l.length }
      if l.walk && before?.walk != true {
        cues.append(Cue(at: at, title: "Descends du vélo", icon: "figure.walk"))
      } else if !l.walk && before?.walk == true {
        cues.append(Cue(at: at, title: "Reprends le vélo", icon: "bicycle"))
      } else if let prev = before {
        let angle = delta(prev.heading, l.heading)
        if abs(angle) > (prev.way == l.way ? 57 : 30) {
          cues.append(
            Cue(
              at: at, title: angle > 0 ? "À droite" : "À gauche",
              icon: angle > 0 ? "arrow.turn.up.right" : "arrow.turn.up.left"))
        }
      }
    }
    self.ride = ride
    self.walk = walk
    crossings = count
    self.offset = offset
    cues.append(Cue(at: ride + walk, title: "Arrivée", icon: "flag.checkered"))
    self.cues = cues
  }
}
private struct State: Hashable {
  let arc: Int
  let history: [Int]
}
private struct Entry {
  let state: State, score, g: Double
}
private struct Heap {
  var data = [Entry]()
  mutating func push(_ e: Entry) {
    var i = data.count
    data.append(e)
    while i > 0 && data[(i - 1) / 2].score > e.score {
      data[i] = data[(i - 1) / 2]
      i = (i - 1) / 2
    }
    data[i] = e
  }
  mutating func pop() -> Entry? {
    guard let first = data.first else { return nil }
    let last = data.removeLast()
    if !data.isEmpty {
      var i = 0
      while i * 2 + 1 < data.count {
        var j = i * 2 + 1
        if j + 1 < data.count && data[j + 1].score < data[j].score { j += 1 }
        if data[j].score >= last.score { break }
        data[i] = data[j]
        i = j
      }
      data[i] = last
    }
    return first
  }
}
extension Graph {
  func accesses(
    _ p: P, avoid: Set<Int> = [], course: Double? = nil, radius: Double = 120, from: Access? = nil,
    streetChoice: Bool = false
  ) throws -> [Access] {
    guard region.contains(p) else { throw Problem("Point hors couverture · " + region.name) }
    let candidates = nearby(p, radius: radius).compactMap { edges[$0] }
    func side(_ a: P, _ b: P, _ c: P) -> Double {
      (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
    }
    let barriers = candidates.filter { e in
      let k = kinds[e.way] ?? ""
      return k.hasPrefix("_") || (e.forward == 0 && e.reverse == 0 && !avoid.contains(e.id))
    }
    var list = [(Double, Access)]()
    for e in candidates
    where !avoid.contains(e.id) && (e.forward > 0 || e.reverse > 0) && !e.crossing {
      let t = p.project(e.a, e.b)
      let q = e.a.along(e.b, t)
      let d = p.distance(q)
      if d > radius { continue }
      if let from, component[from.id] != component[e.id] { continue }
      if streetChoice && e.forward != 1 && e.reverse != 1 { continue }
      if (t == 0 && (flags[e.u] ?? 0) & 1 == 1) || (t == 1 && (flags[e.v] ?? 0) & 1 == 1) {
        continue
      }
      if d > 1
        && barriers.contains(where: { b in
          if streetChoice {
            let kind = kinds[b.way] ?? ""
            if ![
              "_water", "primary", "secondary", "trunk", "motorway", "primary_link",
              "secondary_link", "trunk_link", "motorway_link",
            ].contains(kind) {
              return false
            }
          }
          return side(p, q, b.a) * side(p, q, b.b) < 0 && side(b.a, b.b, p) * side(b.a, b.b, q) < 0
        })
      {
        continue
      }
      var score = d
      if from != nil
        && ((t == 0 && (flags[e.u] ?? 0) & 8 != 0) || (t == 1 && (flags[e.v] ?? 0) & 8 != 0))
      {
        score -= 12
      }
      if let h = course {
        let f = abs(delta(h, e.a.bearing(e.b)))
        let diff = min(e.forward > 0 ? f : 180, e.reverse > 0 ? 180 - f : 180)
        if diff > 110 { continue }
        score += diff / 12
      }
      list.append((score, Access(edge: e, t: t, distance: d)))
    }
    var result = [Access]()
    for (_, s) in list.sorted(by: { $0.0 == $1.0 ? $0.1.id < $1.1.id : $0.0 < $1.0 }) {
      if !result.contains(where: { $0.point.distance(s.point) < 2 || $0.edge.way == s.edge.way }) {
        result.append(s)
      }
      if result.count == 5 { break }
    }
    if result.isEmpty {
      throw Problem("Aucun accès public proche. Déplace l’épingle sur une rue accessible.")
    }
    return result
  }
  func route(_ start: Access, _ end: Access, avoid: Set<Int> = []) throws -> Route {
    guard !avoid.contains(start.id), !avoid.contains(end.id),
      component[start.id] == component[end.id]
    else { throw Problem("Aucun trajet trouvé avec ces contraintes") }
    var heap = Heap()
    var dist = [State: Double]()
    var parent = [State: State]()
    var best = Double.infinity
    var winner: State?
    var last: Leg?
    func leg(_ arc: Int, from: P? = nil, to: P? = nil) -> Leg {
      let e = edges[abs(arc)]!
      return Leg(
        id: e.id, way: e.way, a: from ?? (arc > 0 ? e.a : e.b), b: to ?? (arc > 0 ? e.b : e.a),
        walk: (arc > 0 ? e.forward : e.reverse) == 2, cross: e.crossing)
    }
    func add(_ arc: Int, _ prev: State?, _ g: Double, _ history: [Int]) {
      let e = edges[abs(arc)]!
      if avoid.contains(e.id) { return }
      let l = leg(arc, from: prev == nil ? start.point : nil)
      let weight = l.walk ? 6.0 : e.cost
      if e.id == end.id && (prev != nil || (arc > 0 ? start.t <= end.t : start.t >= end.t)) {
        let finish = g + l.a.distance(end.point) * weight
        if finish < best {
          best = finish
          winner = prev
          last = leg(arc, from: l.a, to: end.point)
        }
      }
      let state = State(arc: arc, history: history)
      let cost = g + l.length * weight
      if cost < (dist[state] ?? .infinity) {
        dist[state] = cost
        parent[state] = prev
        heap.push(Entry(state: state, score: cost + l.b.distance(end.point), g: cost))
      }
    }
    for arc in [start.id, -start.id] where (arc > 0 ? start.edge.forward : start.edge.reverse) > 0 {
      add(arc, nil, 0, chains[start.edge.way] == nil ? [] : [start.edge.way])
    }
    var steps = 0
    while let item = heap.pop() {
      if item.score >= best { break }
      steps += 1
      if steps % 256 == 0 { try Task.checkCancellation() }
      let s = item.state
      if item.g != dist[s] { continue }
      let incoming = edges[abs(s.arc)]!
      let via = s.arc > 0 ? incoming.v : incoming.u
      let prev = leg(s.arc)
      if via == end.edge.u && end.t == 0 || via == end.edge.v && end.t == 1 {
        best = item.g
        winner = s
        last = nil
        break
      }
      next: for arc in adj[via] ?? [] where arc != -s.arc && !avoid.contains(abs(arc)) {
        let out = leg(arc)
        let signal = flags[via] ?? 0
        if signal & 1 != 0 {
          guard
            prev.walk && out.walk
              && (prev.cross && out.cross || (signal & 2 != 0 && (prev.cross || out.cross)))
          else { continue }
        }
        if let rules = turns[via] {
          for r in rules where r.seq.first == prev.way {
            if (r.seq.last == out.way) != r.only { continue next }
          }
        }
        var history = s.history
        if prev.way != out.way {
          if !chains.isEmpty {
            for idx in history.indices {
              for r in chains[history[idx]] ?? [] {
                let n = history.count - idx
                if n < r.seq.count && history[idx...].elementsEqual(r.seq.prefix(n)) {
                  if r.only && r.seq[n] != out.way
                    || !r.only && n == r.seq.count - 1 && r.seq[n] == out.way
                  {
                    continue next
                  }
                }
              }
            }
          }
          // Keep only a suffix that can still complete a via-way restriction.
          if !history.isEmpty || chains[out.way] != nil {
            history.append(out.way)
            while let first = history.first,
              !(chains[first] ?? []).contains(where: {
                $0.seq.count > history.count && $0.seq.starts(with: history)
              })
            { history.removeFirst() }
          }
        }
        let turn = delta(prev.heading, out.heading)
        var cost = item.g
        if prev.walk != out.walk { cost += 48 }
        if !prev.cross && out.cross { cost += 25 }
        if abs(turn) > 32 && !out.walk { cost += (turn > 0) == (region.side == "left") ? 38 : 10 }
        if abs(turn) > 145 { cost += 100 }
        add(arc, s, cost, history)
      }
    }
    guard best.isFinite else { throw Problem("Aucun trajet trouvé avec ces contraintes") }
    var result = [Leg]()
    if let last { result.append(last) }
    while let s = winner {
      winner = parent[s]
      result.append(leg(s.arc, from: winner == nil ? start.point : nil))
    }
    result = result.reversed().filter { $0.length > 0.01 }
    guard !result.isEmpty else { throw Problem("Départ et arrivée confondus") }
    return Route(result)
  }
}
