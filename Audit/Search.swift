import MapKit

@main struct Queries {
  static func main() async {
    for q in [
      "Tha Phae Gate", "ประตูท่าแพ", "Wat Phra Singh", "วัดพระสิงห์", "Wat Chedi Luang", "วัดเจดีย์หลวง",
      "MAYA Lifestyle Shopping Center", "เมญ่า", "Chiang Mai Zoo", "สวนสัตว์เชียงใหม่", "Warorot Market",
      "ตลาดวโรรส", "Three Kings Monument", "อนุสาวรีย์สามกษัตริย์", "Chiang Mai Gate", "ประตูเชียงใหม่",
      "Wat Chiang Man", "วัดเชียงมั่น", "One Nimman", "วันนิมมาน",
    ] {
      let req = MKLocalSearch.Request()
      req.region = MKCoordinateRegion(
        center: .init(latitude: 18.79, longitude: 98.985), latitudinalMeters: 11000,
        longitudinalMeters: 11000)
      req.naturalLanguageQuery = q
      do {
        let items = try await MKLocalSearch(request: req).start().mapItems
        if let i = items.first(where: {
          let c = $0.placemark.coordinate
          return (18.74...18.84).contains(c.latitude) && (98.93...99.04).contains(c.longitude)
        }) {
          let c = i.placemark.coordinate
          print(q, i.name ?? "?", c.longitude, c.latitude, separator: "\t")
        } else {
          print(q, "absent", separator: "\t")
        }
      } catch { print(q, error.localizedDescription, separator: "\t") }
      try? await Task.sleep(for: .milliseconds(850))
    }
  }
}
