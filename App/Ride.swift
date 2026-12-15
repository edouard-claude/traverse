import AVFoundation
import MapKit
import Network
import SwiftUI

extension P {
  init(_ c: CLLocationCoordinate2D) { self.init(c.longitude, c.latitude) }
  var coordinate: CLLocationCoordinate2D { .init(latitude: y, longitude: x) }
}
extension Region {
  var search: MKCoordinateRegion {
    .init(
      center: center.coordinate,
      span: .init(latitudeDelta: bounds[3] - bounds[1], longitudeDelta: bounds[2] - bounds[0]))
  }
}
func meters(_ d: Double) -> String {
  d < 1000 ? "\(Int(d.rounded())) m" : String(format: "%.1f km", d / 1000)
}
struct Stop: Identifiable {
  let id = UUID()
  let p: P, label: String
  var detail = ""
}
enum Field: String, Identifiable {
  case origin = "Départ"
  case destination = "Où vas-tu ?"
  var id: String { rawValue }
}
@MainActor final class Ride: NSObject, ObservableObject, @preconcurrency CLLocationManagerDelegate {
  @Published var graph: Graph?
  @Published var origin: Stop?
  @Published var destination: Stop?
  @Published var route: Route?
  @Published var fix: Fix?
  @Published var picking: Field?
  @Published var searching: Field?
  @Published var navigating = false
  @Published var calculating = false
  @Published var uncertain = false
  @Published var following = true
  @Published var flat = false
  @Published var north = false
  @Published var offline = false
  @Published var noNetwork = false
  @Published var importing = false
  @Published var loading = true
  @Published var message = ""
  @Published var bearing = 0.0
  @Published var tracker = Tracker()
  @Published var focus = UUID()
  @Published var recenter = UUID()
  @Published var accessOptions = [Access]()
  @Published var blocked: Int?
  @Published var suspended = false
  @Published var accessField: Field = .origin
  var chosenEnd: Access?
  var selected: Access?, avoid = Set<Int>(), mapCenter = P(0, 0)
  var pending: (URL, Graph)?
  var work: Task<Route, Error>?, generation = UUID()
  let gps = CLLocationManager(), network = NWPathMonitor()
  let store = Territories(
    folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Territories"))
  var bell: AVAudioPlayer?
  #if targetEnvironment(simulator)
    let demo = CommandLine.arguments.contains("-demo")
  #else
    let demo = false
  #endif
  var lastAttempt = 0.0
  var stale: Task<Void, Never>?
  @Published var resumedAt: Double?
  var justResumed: Bool {
    if let resumedAt { return tracker.progress - resumedAt < 12 }
    return false
  }
  var economical: Bool {
    ProcessInfo.processInfo.isLowPowerModeEnabled
      || ProcessInfo.processInfo.thermalState.rawValue >= 2
  }
  var local: Bool { offline || noNetwork }
  var current: Leg? {
    guard let r = route, r.legs.indices.contains(tracker.index) else { return nil }
    return r.legs[tracker.index]
  }
  var walkRange: Range<Int>? {
    guard let r = route else { return nil }
    var i = tracker.index
    while i < r.legs.count && !r.legs[i].walk { i += 1 }
    guard i < r.legs.count, r.offset[i] - tracker.progress < max(55, (fix?.speed ?? 0) * 12) else {
      return nil
    }
    var j = i
    while i > 0 && r.legs[i - 1].walk { i -= 1 }
    while j < r.legs.count && r.legs[j].walk { j += 1 }
    return i..<j
  }
  var cue: Cue? {
    guard let r = route else { return nil }
    if let range = walkRange, !r.legs[tracker.index].walk, range.lowerBound > tracker.index {
      let at = r.offset[range.lowerBound]
      if at - tracker.progress <= max(40, (fix?.speed ?? 0) * 10) {
        return Cue(at: at, title: "Descends du vélo", icon: "figure.walk")
      }
    }
    return r.cues.first { $0.at > tracker.progress + 0.2 || $0.icon == "flag.checkered" }
  }
  override init() {
    super.init()
    gps.delegate = self
    gps.desiredAccuracy = kCLLocationAccuracyBest
    gps.activityType = .fitness
    gps.headingFilter = 6
    network.pathUpdateHandler = { [weak self] p in
      Task { @MainActor in self?.noNetwork = p.status != .satisfied }
    }
    network.start(queue: DispatchQueue(label: "connectivity"))
    if let url = Bundle.main.url(forResource: "bell", withExtension: "wav") {
      bell = try? AVAudioPlayer(contentsOf: url)
      bell?.prepareToPlay()
    }
    Task {
      let file = store.active
      let bundled = Bundle.main.url(forResource: "ChiangMai", withExtension: "traverse")!
      do {
        let g = try await Task.detached(priority: .userInitiated) {
          try Graph(FileManager.default.fileExists(atPath: file.path) ? file : bundled)
        }.value
        if graph == nil { install(g) }
      } catch {
        message = error.localizedDescription
        if graph == nil, let g = try? await Task.detached(operation: { try Graph(bundled) }).value {
          install(g)
        }
      }
      loading = false
      if demo { simulate() } else { locate() }
      #if targetEnvironment(simulator)
        if CommandLine.arguments.contains("-offline") { offline = true }
        if CommandLine.arguments.contains("-importTest") {
          let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
          receive(documents.appendingPathComponent("test.traverse"))
        }
      #endif
    }
  }
  func install(_ g: Graph) {
    cancel()
    graph = g
    origin = nil
    destination = nil
    route = nil
    selected = nil
    chosenEnd = nil
    accessOptions = []
    avoid = []
    picking = nil
    searching = nil
    mapCenter = g.region.center
    focus = UUID()
  }
  func receive(_ url: URL) {
    guard !importing else {
      message = "Import déjà en cours"
      return
    }
    importing = true
    Task {
      defer { importing = false }
      let scoped = url.startAccessingSecurityScopedResource()
      defer { if scoped { url.stopAccessingSecurityScopedResource() } }
      do {
        let s = store
        let ready = try await Task.detached(priority: .userInitiated) { try s.stage(url) }.value
        if let old = pending { try? FileManager.default.removeItem(at: old.0) }
        pending = ready
        if navigating { message = "Territoire prêt après le trajet" } else { activate() }
      } catch { message = "Import refusé · " + error.localizedDescription }
    }
  }
  func activate() {
    guard let (url, g) = pending else { return }
    do {
      try store.activate(url)
      pending = nil
      install(g)
      message = g.region.name + " installé"
    } catch { message = error.localizedDescription }
  }
  func locate() {
    switch gps.authorizationStatus {
    case .notDetermined: gps.requestWhenInUseAuthorization()
    case .authorizedAlways, .authorizedWhenInUse:
      if navigating {
        gps.pausesLocationUpdatesAutomatically = false
        gps.startUpdatingLocation()
        gps.startUpdatingHeading()
      } else {
        gps.requestLocation()
      }
    default: message = "GPS indisponible · choisis le départ sur la carte"
    }
  }
  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    if graph != nil && !demo { locate() }
  }
  func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    uncertain = true
    if !navigating { message = "Position indisponible · place le départ" }
  }
  func locationManager(_ manager: CLLocationManager, didUpdateHeading h: CLHeading) {
    if (fix?.speed ?? 0) < 1.5 && h.headingAccuracy >= 0 && h.headingAccuracy < 20
      && h.trueHeading >= 0 && (fix?.speed ?? 0) > 0.3
    {
      bearing = h.trueHeading
    }
  }
  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    guard let l = locations.last else { return }
    let f = Fix(
      p: P(l.coordinate), accuracy: l.horizontalAccuracy, time: l.timestamp.timeIntervalSince1970,
      speed: l.speed,
      course: l.speed > 1.5 && l.courseAccuracy >= 0 && l.courseAccuracy < 35 && l.course >= 0
        ? l.course : nil)
    update(f)
  }
  func update(_ f: Fix) {
    let now = Date().timeIntervalSince1970
    guard f.reliable(now) else {
      uncertain = true
      if !navigating { message = "Position imprécise · choisis un départ" }
      return
    }
    let initial = fix == nil
    if navigating {
      stale?.cancel()
      stale = Task { [weak self] in
        try? await Task.sleep(for: .seconds(8))
        if !Task.isCancelled { self?.uncertain = true }
      }
    }
    fix = f
    uncertain = false
    if let h = f.course, !navigating || !uncertain { bearing = h }
    guard navigating, let r = route else {
      if initial && origin == nil && route == nil && picking == nil { focus = UUID() }
      if destination != nil && origin == nil && route == nil && !calculating
        && accessOptions.isEmpty
      {
        plan()
      }
      return
    }
    guard !calculating && blocked == nil else { return }
    let wasWalking = current?.walk == true
    switch tracker.update(f, on: r, now: now) {
    case .arrived:
      finish()
      message = "Arrivée"
    case .uncertain: uncertain = true
    case .tracking:
      if wasWalking && current?.walk == false { resumedAt = tracker.progress }
      if suspended && avoid.isEmpty {
        suspended = false
        message = ""
      }
    case .reroute:
      suspended = true
      if now - lastAttempt > 6 { plan() }
    }
  }
  func choose(_ stop: Stop, _ field: Field) {
    guard graph?.region.contains(stop.p) == true else {
      message = "Point hors couverture"
      return
    }
    cancel()
    picking = nil
    searching = nil
    route = nil
    selected = nil
    chosenEnd = nil
    accessOptions = []
    message = ""
    avoid = []
    if field == .origin { origin = stop } else { destination = stop }
    focus = UUID()
    if destination != nil { plan() }
  }
  func cancel() {
    work?.cancel()
    work = nil
    generation = UUID()
    calculating = false
  }
  func plan() {
    guard let g = graph, let dest = destination else { return }
    cancel()
    let now = Date().timeIntervalSince1970
    let position =
      (!navigating ? (selected?.point ?? origin?.p) : nil)
      ?? (fix?.reliable(now) == true ? fix?.p : nil)
    guard let position else {
      if navigating { suspended = true }
      message = "En attente du GPS · ou choisis un départ"
      locate()
      return
    }
    lastAttempt = now
    if navigating { suspended = true }
    let token = generation
    let exclude = avoid
    do {
      let options: [Access]
      if let selected {
        options = [selected]
      } else {
        do {
          options = try g.accesses(
            position, avoid: exclude, course: navigating ? fix?.course : nil,
            radius: navigating ? 32 : 120)
        } catch {
          guard !navigating, g.region.contains(position),
            let choices = try? g.accesses(position, radius: 160, streetChoice: true)
          else { throw error }
          accessField = .origin
          accessOptions = choices
          focus = UUID()
          message = "Départ inaccessible · rejoins la rue choisie avant de démarrer"
          return
        }
      }
      let start = selected ?? options[0]
      if !navigating && selected == nil
        && (start.distance > 15
          || (options.count > 1 && options[1].distance < start.distance + 5
            && options[1].point.distance(start.point) > 6))
      {
        accessField = .origin
        accessOptions = options
        focus = UUID()
        return
      }
      if navigating && options.count > 1
        && options[1].distance < start.distance + max(3, (fix?.accuracy ?? 0) * 0.5)
        && options[1].point.distance(start.point) > 9
      {
        message = "Accès ambigu · avance sur la rue"
        return
      }
      let direct = chosenEnd == nil ? try? g.accesses(dest.p, avoid: exclude, from: start) : nil
      let ends: [Access]
      if let chosenEnd {
        ends = [chosenEnd]
      } else if let direct {
        ends = direct
      } else {
        ends = try g.accesses(dest.p, avoid: exclude, radius: 240, from: start, streetChoice: true)
      }
      let end = chosenEnd ?? ends[0]
      if avoid.contains(end.id) { throw Problem("Accès d’arrivée bloqué") }
      if !navigating && chosenEnd == nil
        && (direct == nil || end.distance > 20
          || (ends.count > 1 && ends[1].distance < end.distance + 5
            && ends[1].point.distance(end.point) > 6))
      {
        if direct == nil {
          message = "Accès inconnu · choisis une rue proche. Derniers mètres non guidés."
        }
        selected = start
        accessField = .destination
        accessOptions = ends
        focus = UUID()
        return
      }
      chosenEnd = end
      calculating = true
      message = ""
      let job = Task.detached(priority: .userInitiated) { try g.route(start, end, avoid: exclude) }
      work = job
      Task {
        defer {
          if generation == token {
            calculating = false
            work = nil
          }
        }
        do {
          let result = try await job.value
          guard generation == token else { return }
          tracker = Tracker()
          resumedAt = nil
          route = result
          following = true
          focus = UUID()
          suspended = false
          if !navigating && end.distance > 12 {
            message =
              "Fin du guidage à " + meters(end.distance) + " de l’épingle · accès à vérifier"
          }
        } catch {
          if generation == token {
            message = error.localizedDescription
            if !navigating,
              let more = try? g.accesses(dest.p, radius: 240, from: start, streetChoice: true)
            {
              selected = start
              chosenEnd = nil
              accessField = .destination
              accessOptions = more.filter { $0.id != end.id }
              focus = UUID()
            }
          }
        }
      }
    } catch { message = error.localizedDescription }
  }
  func begin() {
    guard let r = route else { return }
    navigating = true
    following = true
    focus = UUID()
    message = ""
    selected = nil
    bearing = r.legs[0].heading
    UIApplication.shared.isIdleTimerDisabled = true
    if !demo {
      uncertain = fix?.reliable(Date().timeIntervalSince1970) != true
      locate()
    }
    try? AVAudioSession.sharedInstance().setCategory(.playback, options: .mixWithOthers)
    bell?.prepareToPlay()
  }
  func finish() {
    cancel()
    stale?.cancel()
    resumedAt = nil
    gps.stopUpdatingHeading()
    gps.stopUpdatingLocation()
    UIApplication.shared.isIdleTimerDisabled = false
    bell?.stop()
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    navigating = false
    route = nil
    origin = nil
    destination = nil
    avoid = []
    tracker = Tracker()
    selected = nil
    blocked = nil
    accessOptions = []
    suspended = false
    uncertain = false
    message = ""
    focus = UUID()
    activate()
  }
  func simulate() {
    #if targetEnvironment(simulator)
      guard let g = graph, g.region.id == "chiang-mai" else { return }
      do {
        let a = P(98.9855, 18.78973)
        let b = P(98.9773556, 18.7887983)
        origin = Stop(p: a, label: "Vieille ville")
        destination = Stop(p: b, label: "Suan Dok")
        let r = try g.route(g.accesses(a)[0], g.accesses(b)[0])
        route = r
        focus = UUID()
        if CommandLine.arguments.contains("-preview") { return }
        begin()
        let target =
          CommandLine.arguments.contains("-walk")
          ? r.legs.firstIndex(where: { $0.walk })!
          : r.legs.indices.first(where: { r.offset[$0] > 100 })!
        var t = Date().timeIntervalSince1970 - Double(target) * 100
        for i in 0..<target {
          let l = r.legs[i]
          let steps = max(2, Int(ceil(l.length / 5)))
          for j in 1...steps {
            t += 1
            let f = Fix(
              p: l.a.along(l.b, Double(j) / Double(steps + 1)), accuracy: 5, time: t, speed: 4,
              course: l.heading)
            _ = tracker.update(f, on: r, now: t)
            fix = f
            bearing = l.heading
          }
        }
      } catch { message = error.localizedDescription }
    #endif
  }
}
