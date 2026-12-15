import Foundation

struct Fix {
  let p: P, accuracy, time, speed: Double
  var course: Double? = nil
  func reliable(_ now: Double) -> Bool {
    accuracy >= 0 && accuracy <= 20 && now - time < 8 && now >= time - 1
  }
}
struct Tracker {
  private(set) var index = 0, progress = 0.0, misses = 0, arrival = 0
  private var confirm = 0, last = 0.0, off: P?, pendingPosition: Double?
  enum Status { case uncertain, tracking, reroute, arrived }
  mutating func update(_ fix: Fix, on r: Route, now: Double) -> Status {
    guard fix.reliable(now), fix.time > last else {
      confirm = 0
      misses = 0
      arrival = 0
      return .uncertain
    }
    let elapsed = last == 0 ? 2 : min(20, fix.time - last)
    last = fix.time
    var nearest = Double.infinity
    var pos = progress
    var idx = index
    for i in max(0, index - 4)..<r.legs.count {
      if r.offset[i] > progress + max(70, elapsed * 12) { break }
      let l = r.legs[i]
      let t = fix.p.project(l.a, l.b)
      let d = fix.p.distance(l.a.along(l.b, t))
      let at = r.offset[i] + t * l.length
      if at < progress - 25 { continue }
      if d < nearest {
        nearest = d
        pos = at
        idx = i
      }
    }
    if nearest > max(19, fix.accuracy * 1.65) {
      confirm = 0
      arrival = 0
      if let off, off.distance(fix.p) > max(45, elapsed * 14) { misses = 0 }
      off = fix.p
      misses += 1
      if misses >= 3 {
        misses = 0
        return .reroute
      }
      return .uncertain
    }
    misses = 0
    off = nil
    let exit = r.legs[index].walk && !r.legs[idx].walk
    // A stopped phone can drift across a refuge. Require motion and two
    // compatible fixes beyond the end of the entire walking section.
    if exit {
      var first = idx
      while first > index && !r.legs[first - 1].walk { first -= 1 }
      if (fix.speed >= 0 && fix.speed < 0.45) || pos - r.offset[first] < min(5, fix.accuracy * 0.5)
      {
        confirm = 0
        return .uncertain
      }
    }
    if exit || pos > progress + max(16, elapsed * 10) {
      if let pendingPosition, abs(pendingPosition - pos) > max(12, elapsed * 10) { confirm = 0 }
      pendingPosition = pos
      confirm += 1
      if confirm < 2 { return .uncertain }
    }
    confirm = 0
    if pos >= progress && (fix.speed > 0.45 || fix.speed < 0 || (progress == 0 && !exit)) {
      progress = pos
      index = idx
    }
    if r.total - pos < 12 && fix.p.distance(r.legs.last!.b) < 12 {
      arrival += 1
    } else {
      arrival = 0
    }
    return arrival >= 2 ? .arrived : .tracking
  }
}
