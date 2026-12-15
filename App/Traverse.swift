import MapKit
import SwiftUI
import UniformTypeIdentifiers

@main struct TraverseApp: App {
  @StateObject var ride = Ride()
  var body: some Scene {
    WindowGroup { Home(ride: ride).onOpenURL { ride.receive($0) }.preferredColorScheme(.light) }
  }
}
private let paper = Color(red: 0.98, green: 0.965, blue: 0.935)
private let ink = Color(white: 0.075)
private let ocean = Color(red: 0.08, green: 0.26, blue: 0.88)
private let red = Color(red: 0.86, green: 0.22, blue: 0.09)
extension View {
  func panel() -> some View {
    padding(16).background(.white, in: RoundedRectangle(cornerRadius: 24)).shadow(
      color: .black.opacity(0.14), radius: 12, y: 4)
  }
  func roundTool(_ size: CGFloat = 48) -> some View {
    font(.title3.bold()).frame(width: size, height: size).background(.regularMaterial, in: Circle())
      .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
  }
  func primary() -> some View {
    font(.headline).foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 52).background(
      ocean, in: Capsule())
  }
}
struct Home: View {
  @ObservedObject var ride: Ride
  @State var files = false
  @Environment(\.scenePhase) var phase
  var body: some View {
    ZStack {
      StreetMap(ride: ride).ignoresSafeArea()
      if ride.picking != nil {
        Image(systemName: "plus.circle.fill").font(.largeTitle).symbolRenderingMode(.palette)
          .foregroundStyle(.white, ocean).shadow(radius: 3).ignoresSafeArea().allowsHitTesting(
            false)
      }
      VStack(spacing: 9) {
        if ride.navigating {
          guidance
        } else if ride.picking != nil {
          Text(ride.picking!.rawValue + " · déplace la carte").font(.headline).panel()
        }
        if !ride.message.isEmpty {
          Button {
            ride.message = ""
          } label: {
            HStack {
              Text(ride.message).multilineTextAlignment(.leading)
              Spacer()
              Image(systemName: "xmark")
            }.font(.subheadline.bold()).padding(12).background(
              .white, in: RoundedRectangle(cornerRadius: 16))
          }
        }
        if ride.loading || ride.importing || ride.calculating {
          HStack {
            ProgressView()
            Text(ride.calculating ? "Calcul du trajet…" : "Lecture du territoire…")
          }.panel()
        }
        Spacer()
        if ride.navigating { tools }
        if ride.navigating { controls } else { bottom }
        Text("© les contributeurs OpenStreetMap").font(.caption2).padding(.horizontal, 6)
          .background(.thinMaterial, in: Capsule()).allowsHitTesting(false)
      }.padding(.horizontal, 20).padding(.bottom, 12)
    }.foregroundStyle(ink).tint(ocean)
      .sheet(item: $ride.searching) { field in
        SearchView(ride: ride, field: field).presentationDetents([.medium, .large])
      }
      .fileImporter(
        isPresented: $files,
        allowedContentTypes: [UTType(filenameExtension: "traverse") ?? .data, .data]
      ) { result in
        do { ride.receive(try result.get()) } catch { ride.message = error.localizedDescription }
      }
      .onChange(of: phase) { _, p in
        UIApplication.shared.isIdleTimerDisabled = ride.navigating && p == .active
        if p == .active && ride.navigating && !ride.demo { ride.locate() }
      }
  }
  var territoryMenu: some View {
    Menu {
      Button("Modifier le départ", systemImage: "location") { ride.searching = .origin }
      Button("Modifier la destination", systemImage: "magnifyingglass") { ride.searching = .destination }
      Button("Recentrer", systemImage: "location.fill") {
        ride.locate()
        ride.recenter = UUID()
        ride.following = true
        ride.focus = UUID()
      }
      Button("Importer un territoire", systemImage: "square.and.arrow.down") { files = true }
      Toggle("Rues locales", isOn: $ride.offline)
      if let region = ride.graph?.region { Text(region.name + " · " + region.revision) }
      Button("Effacer le trajet") { ride.finish() }
    } label: {
      Image(systemName: "ellipsis").roundTool(44)
    }.accessibilityLabel("Territoire et options du trajet")
  }
  @ViewBuilder var bottom: some View {
    if let field = ride.picking {
      HStack {
        Button("Annuler") {
          ride.picking = nil
          ride.focus = UUID()
        }.padding(.horizontal, 6)
        Button {
          ride.choose(
            Stop(p: ride.mapCenter, label: field == .origin ? "Départ choisi" : "Épingle"), field)
        } label: {
          Text(field == .origin ? "Partir ici" : "Aller ici").primary()
        }
      }.panel()
    } else if !ride.accessOptions.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          Text(ride.accessField == .origin ? "Choisis le départ" : "Choisis l’arrivée").font(
            .headline)
          Spacer()
          Button("Déplacer") { ride.picking = ride.accessField }.font(.subheadline.bold())
        }
        ForEach(Array(ride.accessOptions.enumerated()), id: \.element.id) { idx, a in
          Button {
            if ride.accessField == .origin { ride.selected = a } else { ride.chosenEnd = a }
            ride.accessOptions = []
            ride.plan()
          } label: {
            HStack {
              Image(systemName: "\(idx+1).circle.fill").foregroundStyle(ocean)
              let name = ride.graph?.names[a.edge.way] ?? ""
              Text(name.isEmpty ? (a.edge.forward == 2 ? "À pied" : "Rue") : name).lineLimit(1)
              Spacer()
              Text(meters(a.distance))
            }
          }
        }
      }.panel()
    } else if let r = ride.route {
      VStack(spacing: 12) {
        HStack {
          territoryMenu
          Label(meters(r.ride), systemImage: "bicycle").foregroundStyle(ocean)
          Spacer()
          Label(meters(r.walk), systemImage: "figure.walk").foregroundStyle(Color.brown)
          Spacer()
          Text("\(r.crossings) passage" + (r.crossings > 1 ? "s" : ""))
        }.font(.subheadline.bold())
        if r.walk > 0 {
          Text("Pointillés · vélo à la main. Vérifie les passages sur place.").font(.caption).frame(
            maxWidth: .infinity, alignment: .leading)
        }
        HStack {
          Button {
            ride.finish()
          } label: {
            Image(systemName: "xmark").roundTool()
          }.accessibilityLabel("Effacer")
          Button {
            ride.begin()
          } label: {
            Text("Démarrer").primary()
          }
        }
      }.panel()
    } else {
      VStack(alignment: .leading, spacing: 5) {
        Button { ride.searching = .destination } label: {
          HStack(spacing: 14) {
            Image(systemName: "magnifyingglass")
            Text(ride.destination?.label ?? "Où vas-tu ?").lineLimit(1)
            Spacer()
          }.font(.title2.weight(.medium)).padding(.horizontal, 20).frame(minHeight: 58)
            .background(.regularMaterial, in: Capsule())
        }
        HStack {
          Button { ride.picking = .destination } label: {
            Label("Placer un point", systemImage: "mappin").padding(.horizontal, 16)
              .frame(minHeight: 44).background(.thinMaterial, in: Capsule())
          }
          Spacer()
          territoryMenu
        }
      }
    }
  }
  var tools: some View {
    HStack {
      Spacer()
      Button {
        ride.following = true
        ride.focus = UUID()
      } label: { Image(systemName: "location.fill").roundTool() }
        .accessibilityLabel("Recentrer")
      Button {
        ride.bell?.currentTime = 0
        ride.bell?.play()
      } label: { Image(systemName: "bell").roundTool(56) }
        .accessibilityLabel("Faire sonner la sonnette")
    }
  }
  @ViewBuilder var guidance: some View {
    if let cue = ride.cue, let g = ride.graph {
      let walking = ride.current?.walk == true
      let d = max(0, cue.at - ride.tracker.progress)
      let approaching = cue.icon == "figure.walk" && d < max(45, (ride.fix?.speed ?? 0) * 12)
      let title =
        walking ? (ride.current?.cross == true ? "Passage piéton" : "Vélo à la main") : cue.title
      let parts = meters(d).split(separator: " ")
      VStack(alignment: .leading, spacing: 3) {
        if ride.suspended {
          Text("Guidage suspendu").font(.title.bold())
        } else if walking {
          Image(systemName: "figure.walk").font(.largeTitle)
          Text("À pied").font(.system(size: 56, weight: .semibold))
          Text(cue.icon == "bicycle" ? "Reste à pied jusqu’à la sortie" : title)
            .font(.title3.weight(.medium))
        } else {
          HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(String(parts.first ?? "")).font(.system(size: 88, weight: .semibold))
              .monospacedDigit().tracking(-3)
            Text(String(parts.last ?? "")).font(.largeTitle.weight(.medium))
          }.lineLimit(1).minimumScaleFactor(0.65)
          Text(title).font(.largeTitle.bold())
          if approaching || ride.justResumed || cue.icon.contains("turn") || cue.icon.contains("left") || cue.icon.contains("right") {
            HStack(spacing: 9) {
              Rectangle().fill(red).frame(width: 3, height: 19)
              Text(approaching ? "Vélo à la main au passage" :
                ride.justResumed ? "Reprends le vélo · " + g.region.reminder : g.region.reminder + " en sortie")
                .font(.headline)
            }.padding(.top, 3)
          }
        }
        if ride.uncertain {
          Label("Position imprécise", systemImage: "location.slash").foregroundStyle(red).bold()
        }
      }.padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background { paper.padding(.horizontal, -20).ignoresSafeArea(edges: .top) }
    }
  }
  var controls: some View {
    HStack {
      if let id = ride.blocked {
        Button("Annuler") {
          ride.blocked = nil
          ride.focus = UUID()
        }
        Spacer()
        Button("Éviter en rouge") {
          ride.avoid.insert(id)
          ride.blocked = nil
          ride.focus = UUID()
          ride.plan()
        }.foregroundStyle(red)
      } else {
        Button("Terminer") { ride.finish() }.foregroundStyle(red)
        Spacer()
        Menu {
          Toggle("Nord en haut", isOn: $ride.north)
          Toggle("Vue de dessus", isOn: $ride.flat)
          Button("Éviter ce tronçon") {
            if let r = ride.route {
              let index = min(ride.tracker.index + 1, r.legs.count - 1)
              ride.blocked = r.legs[index].id
            }
          }
          Button("Recalculer") { ride.plan() }
          Toggle("Rues locales", isOn: $ride.offline)
        } label: {
          Label("Options", systemImage: "ellipsis.circle")
        }
      }
    }.font(.subheadline.weight(.medium)).padding(.horizontal, 16).frame(minHeight: 44)
      .background(.regularMaterial, in: Capsule())
  }
}
struct SearchView: View {
  @ObservedObject var ride: Ride
  let field: Field
  @State var query = ""
  @State var status = ""
  @State var results = [Stop]()
  @FocusState var active: Bool
  var body: some View {
    NavigationStack {
      List {
        if field == .origin {
          Button("Ma position", systemImage: "location.fill") {
            ride.finishOrigin()
          }
        }
        Button("Placer un point", systemImage: "mappin") {
          ride.searching = nil
          ride.picking = field
        }
        if !status.isEmpty { Text(status).font(.subheadline).foregroundStyle(.secondary) }
        ForEach(results) { stop in
          Button {
            ride.choose(stop, field)
          } label: {
            VStack(alignment: .leading) {
              Text(stop.label).bold()
              Text(stop.detail).font(.caption).foregroundStyle(.secondary)
            }
          }
        }
      }.navigationTitle(field.rawValue).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top) {
          TextField("Adresse, café, temple…", text: $query).textFieldStyle(.roundedBorder).focused(
            $active
          ).padding(.horizontal).submitLabel(.search)
        }
        .toolbar { Button("Fermer") { ride.searching = nil } }
        .onAppear { active = true }
        .task(id: query) {
          results = []
          status = ""
          guard let g = ride.graph, query.count >= 2 else { return }
          let q = query
          let local = g.places.filter { $0.0.localizedCaseInsensitiveContains(q) }.prefix(12).map {
            Stop(p: $0.1, label: $0.0, detail: "OSM · " + g.region.name)
          }
          results = local
          guard !ride.noNetwork else {
            status = "Hors ligne · lieux locaux ou épingle"
            return
          }
          do {
            try await Task.sleep(for: .milliseconds(380))
            let request = MKLocalSearch.Request()
            request.naturalLanguageQuery = q
            request.region = g.region.search
            let response = try await MKLocalSearch(request: request).start()
            try Task.checkCancellation()
            results =
              response.mapItems.compactMap { i in
                let p = P(i.placemark.coordinate)
                guard g.region.contains(p) else { return nil }
                return Stop(p: p, label: i.name ?? q, detail: i.placemark.title ?? "")
              } + local
            if results.isEmpty { status = "Aucun résultat dans la zone · place un point" }
          } catch {
            if !Task.isCancelled {
              status = "Recherche Apple indisponible · lieux locaux ou épingle"
            }
          }
        }
    }
  }
}
extension Ride {
  func finishOrigin() {
    cancel()
    searching = nil
    origin = nil
    selected = nil
    chosenEnd = nil
    accessOptions = []
    route = nil
    focus = UUID()
    fix = nil
    locate()
  }
}
