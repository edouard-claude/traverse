import MapKit
import SwiftUI

private let blue = UIColor(red: 0.07, green: 0.25, blue: 0.90, alpha: 1)
private let amber = UIColor(red: 0.88, green: 0.42, blue: 0, alpha: 1)
private func line(_ points: [P], _ style: String) -> MKPolyline {
  let c = points.map(\.coordinate)
  let l = MKPolyline(coordinates: c, count: c.count)
  l.title = style
  return l
}
class Marker: MKPointAnnotation {
  var symbol: String
  init(_ p: P, _ symbol: String, _ name: String) {
    self.symbol = symbol
    super.init()
    coordinate = p.coordinate
    title = name
  }
}
struct StreetMap: UIViewRepresentable {
  @ObservedObject var ride: Ride
  func makeCoordinator() -> Coordinator { Coordinator(ride) }
  func makeUIView(context: Context) -> MKMapView {
    let map = MKMapView()
    let config = MKStandardMapConfiguration(elevationStyle: .realistic, emphasisStyle: .muted)
    config.showsTraffic = false
    map.preferredConfiguration = config
    map.delegate = context.coordinator
    map.showsCompass = false
    map.isRotateEnabled = false
    let hold = UILongPressGestureRecognizer(
      target: context.coordinator, action: #selector(Coordinator.hold(_:)))
    map.addGestureRecognizer(hold)
    return map
  }
  func updateUIView(_ map: MKMapView, context: Context) { context.coordinator.refresh(map) }
  @MainActor final class Coordinator: NSObject, MKMapViewDelegate {
    let ride: Ride
    init(_ ride: Ride) { self.ride = ride }
    var recenter: UUID?, focus: UUID?, region: Graph?, routeID: UUID?, block: Int?, local = false
    var streets = [MKOverlay](), path = [MKOverlay](), boundary: MKOverlay?
    var cursor: Marker?, halo: MKCircle?, previous: P?, lastHeading = 0.0, lastArea: Cell?
    var lastZoom = 0.0
    var lastWalk: Range<Int>?, lastMode = false, lastNorth = false
    @objc func hold(_ gesture: UILongPressGestureRecognizer) {
      guard gesture.state == .began, let map = gesture.view as? MKMapView, !ride.navigating else {
        return
      }
      let p = P(map.convert(gesture.location(in: map), toCoordinateFrom: map))
      ride.choose(Stop(p: p, label: "Épingle"), ride.picking ?? .destination)
    }
    func mapView(_ map: MKMapView, regionWillChangeAnimated animated: Bool) {
      guard ride.navigating else { return }
      for view in map.subviews {
        for gesture in view.gestureRecognizers ?? [] {
          if gesture.state == .began || gesture.state == .changed { ride.following = false }
        }
      }
    }
    func mapView(_ map: MKMapView, regionDidChangeAnimated animated: Bool) {
      ride.mapCenter = P(map.centerCoordinate)
      background(map)
    }
    // A network path can be up even when MapKit tiles do not arrive.
    private var tileTimer: Task<Void, Never>?
    private var missingTiles = false
    func mapViewWillStartLoadingMap(_ mapView: MKMapView) {
      guard tileTimer == nil else { return }
      tileTimer = Task { [weak self, weak mapView] in
        try? await Task.sleep(for: .seconds(3))
        guard !Task.isCancelled, let self, let mapView else { return }
        self.missingTiles = true
        self.background(mapView)
        self.tileTimer = nil
      }
    }
    func mapViewDidFinishRenderingMap(_ mapView: MKMapView, fullyRendered: Bool) {
      guard fullyRendered else { return }
      tileTimer?.cancel()
      tileTimer = nil
      if missingTiles {
        missingTiles = false
        background(mapView)
      }
    }
    func mapViewDidFailLoadingMap(_ mapView: MKMapView, withError error: Error) {
      missingTiles = true
      background(mapView)
    }
    func background(_ map: MKMapView) {
      guard let g = ride.graph else { return }
      let raw = P(map.centerCoordinate)
      let b = g.region.bounds
      let center = P(max(b[0], min(b[2], raw.x)), max(b[1], min(b[3], raw.y)))
      if !ride.local && !missingTiles {
        if !streets.isEmpty {
          map.removeOverlays(streets)
          streets = []
          lastArea = nil
        }
        return
      }
      let dist = map.camera.centerCoordinateDistance
      if lastArea == Cell(center) && !streets.isEmpty && dist < 1300 && lastZoom < 1300 { return }
      lastArea = Cell(center)
      lastZoom = dist
      map.removeOverlays(streets)
      streets = []
      var groups = [String: [MKPolyline]]()
      for id in g.nearby(center, radius: min(9500, max(900, dist))) {
        guard let e = g.edges[id], let k = g.kinds[e.way], k != "_wall" else { continue }
        let major = ["secondary", "primary", "trunk", "tertiary"].contains(k)
        if dist > 3500 && !major && k != "_water" { continue }
        let style = k == "_water" ? "water" : major ? "major" : "minor"
        groups[style, default: []].append(line([e.a, e.b], style))
      }
      for (key, lines) in groups {
        let m = MKMultiPolyline(lines)
        m.title = key
        streets.append(m)
        map.insertOverlay(m, at: 0, level: .aboveRoads)
      }
    }
    func refresh(_ map: MKMapView) {
      guard let g = ride.graph else { return }
      let changed = focus != ride.focus
      if region !== g {
        region = g
        lastArea = nil
        if let boundary { map.removeOverlay(boundary) }
        let b = g.region.bounds
        let frame = line(
          [P(b[0], b[1]), P(b[2], b[1]), P(b[2], b[3]), P(b[0], b[3]), P(b[0], b[1])], "border")
        boundary = frame
        map.addOverlay(frame)
      }
      if changed || routeID != ride.route?.id || block != ride.blocked {
        focus = ride.focus
        routeID = ride.route?.id
        block = ride.blocked
        map.removeOverlays(path)
        path = []
        map.removeAnnotations(map.annotations.filter { ($0 as? Marker) !== cursor })
        if let r = ride.route {
          var i = 0
          while i < r.legs.count {
            let walk = r.legs[i].walk
            var points = [r.legs[i].a]
            while i < r.legs.count && r.legs[i].walk == walk {
              points.append(r.legs[i].b)
              i += 1
            }
            path.append(line(points, "outline"))
            path.append(line(points, walk ? "walk" : "ride"))
            if walk { map.addAnnotation(Marker(points[0], "figure.walk", "Vélo à la main")) }
          }
          if let id = ride.blocked, let e = g.edges[id] {
            path.append(line([e.a, e.b], "closed"))
            rideMapClosure(map, e)
          }
          map.addOverlays(path, level: .aboveLabels)
          map.addAnnotation(Marker(r.legs.last!.b, "flag.fill", "Arrivée"))
          if !ride.navigating {
            map.addAnnotation(Marker(r.legs[0].a, "bicycle", "Départ"))
            if let dest = ride.destination, dest.p.distance(r.legs.last!.b) > 12 {
              map.addAnnotation(Marker(dest.p, "mappin", dest.label))
            }
          }
          if !ride.navigating && ride.picking == nil { fit(map, r.legs, top: 135, bottom: 240) }
        } else if ride.picking == nil {
          if !ride.accessOptions.isEmpty {
            for (idx, a) in ride.accessOptions.enumerated() {
              map.addAnnotation(Marker(a.point, "\(idx+1).circle.fill", "Accès \(idx+1)"))
            }
            let pins = ride.accessOptions.map(\.point)
            let anchor =
              (ride.accessField == .destination
                ? ride.destination?.p : ride.origin?.p ?? ride.fix?.p) ?? pins[0]
            map.addAnnotation(Marker(anchor, "mappin", "Épingle"))
            let rect = line(pins + [anchor], "").boundingMapRect
            let pad = MKMapPointsPerMeterAtLatitude(anchor.y) * 32
            map.setVisibleMapRect(
              rect.insetBy(dx: -pad, dy: -pad),
              edgePadding: UIEdgeInsets(top: 205, left: 42, bottom: 295, right: 42), animated: false
            )
          } else {
            let p = ride.destination?.p ?? ride.origin?.p ?? ride.fix?.p
            if let d = ride.destination { map.addAnnotation(Marker(d.p, "mappin", "Destination")) }
            if let o = ride.origin { map.addAnnotation(Marker(o.p, "bicycle", "Départ")) }
            if let p, g.region.contains(p) {
              center(map, p, 1100)
            } else {
              map.setRegion(g.region.search, animated: false)
            }
          }
        }
      }
      if let p = ride.fix?.p, !ride.navigating, recenter != nil, recenter != ride.recenter,
        g.region.contains(p)
      {
        center(map, p, 850)
      }
      recenter = ride.recenter
      if local != ride.local {
        local = ride.local
        background(map)
      }
      guard let f = ride.fix, g.region.contains(f.p) else {
        if let cursor {
          map.removeAnnotation(cursor)
          self.cursor = nil
        }
        if let halo {
          map.removeOverlay(halo)
          self.halo = nil
        }
        return
      }
      if cursor?.coordinate.latitude != f.p.y || cursor?.coordinate.longitude != f.p.x
        || halo?.radius != f.accuracy
      {
        if cursor == nil {
          cursor = Marker(f.p, "location.north.fill", "Position GPS")
          map.addAnnotation(cursor!)
        }
        cursor?.coordinate = f.p.coordinate
        if let halo { map.removeOverlay(halo) }
        let circle = MKCircle(center: f.p.coordinate, radius: max(1, f.accuracy))
        halo = circle
        map.addOverlay(circle)
      }
      guard ride.blocked == nil, ride.navigating, ride.following, let r = ride.route else { return }
      let walk = ride.walkRange
      let flat = ride.flat || ride.economical
      let h = ride.north ? 0 : ride.bearing
      if !changed && lastWalk == walk && lastMode == flat && lastNorth == ride.north {
        if walk != nil || ride.uncertain { return }
        if let previous, previous.distance(f.p) < 3 && abs(delta(lastHeading, h)) < 10 { return }
      }
      previous = f.p
      lastHeading = h
      lastWalk = walk
      lastMode = flat
      lastNorth = ride.north
      if let walk {
        var legs = Array(r.legs[walk])
        let a = legs[0].a
        legs.insert(Leg(id: 0, way: 0, a: f.p, b: a, walk: false, cross: false), at: 0)
        fit(map, legs, top: 205, bottom: 155)
      } else {
        let rad = h * .pi / 180
        let p = P(f.p.x + sin(rad) * 42 / f.p.scale, f.p.y + cos(rad) * 42 / 111200)
        let camera = MKMapCamera(
          lookingAtCenter: p.coordinate, fromDistance: flat ? 420 : 370, pitch: flat ? 0 : 40,
          heading: h)
        map.setCamera(camera, animated: !ride.economical && !changed)
      }
    }
    func rideMapClosure(_ map: MKMapView, _ e: Edge) {
      center(map, e.a.along(e.b, 0.5), max(180, e.length * 6))
      previous = nil
    }
    func center(_ map: MKMapView, _ p: P, _ distance: Double) {
      map.setCamera(
        MKMapCamera(lookingAtCenter: p.coordinate, fromDistance: distance, pitch: 0, heading: 0),
        animated: false)
    }
    func fit(_ map: MKMapView, _ legs: [Leg], top: CGFloat, bottom: CGFloat) {
      guard let first = legs.first else { return }
      let rect = line([first.a] + legs.map(\.b), "").boundingMapRect
      let pad = MKMapPointsPerMeterAtLatitude(first.a.y) * 25
      let camera = map.camera.copy() as! MKMapCamera
      camera.pitch = 0
      camera.heading = 0
      map.setCamera(camera, animated: false)
      map.setVisibleMapRect(
        rect.insetBy(dx: -pad, dy: -pad),
        edgePadding: UIEdgeInsets(top: top, left: 42, bottom: bottom, right: 42), animated: false)
    }
    func mapView(_ map: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
      guard let m = annotation as? Marker else { return nil }
      let view = MKMarkerAnnotationView(annotation: m, reuseIdentifier: nil)
      view.glyphImage = UIImage(systemName: m.symbol)
      view.markerTintColor =
        m.symbol == "figure.walk" ? amber : m.symbol == "flag.fill" ? .black : blue
      view.titleVisibility = .hidden
      view.canShowCallout = true
      view.displayPriority = .required
      if m === cursor {
        let dot = MKAnnotationView(annotation: m, reuseIdentifier: nil)
        dot.image = UIImage(
          systemName: "circle.fill", withConfiguration: UIImage.SymbolConfiguration(pointSize: 23))?
          .withTintColor(blue, renderingMode: .alwaysOriginal)
        dot.layer.borderWidth = 3
        dot.layer.borderColor = UIColor.white.cgColor
        dot.tintColor = blue
        dot.backgroundColor = .white
        dot.layer.cornerRadius = dot.image!.size.height / 2
        dot.zPriority = .max
        return dot
      }
      return view
    }
    func mapView(_ map: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
      if let c = overlay as? MKCircle {
        let r = MKCircleRenderer(circle: c)
        r.fillColor = blue.withAlphaComponent(0.15)
        return r
      }
      if let m = overlay as? MKMultiPolyline {
        let r = MKMultiPolylineRenderer(multiPolyline: m)
        r.strokeColor =
          m.title == "water"
          ? .systemCyan : UIColor.darkGray.withAlphaComponent(m.title == "major" ? 0.65 : 0.45)
        r.lineWidth = m.title == "minor" ? 1.5 : 3
        return r
      }
      guard let l = overlay as? MKPolyline else { return MKOverlayRenderer(overlay: overlay) }
      let r = MKPolylineRenderer(polyline: l)
      r.lineCap = .round
      r.lineJoin = .round
      r.lineWidth = 7
      switch l.title {
      case "walk":
        r.strokeColor = amber
        r.lineDashPattern = [6, 10]
      case "outline":
        r.strokeColor = .white
        r.lineWidth = 11
      case "closed":
        r.strokeColor = .systemRed
        r.lineWidth = 12
      case "border":
        r.strokeColor = .systemRed
        r.lineWidth = 2
        r.lineDashPattern = [8, 6]
      default: r.strokeColor = blue
      }
      return r
    }
  }
}
