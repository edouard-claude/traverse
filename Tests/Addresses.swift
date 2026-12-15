import XCTest

@testable import TraverseCore

final class Addresses: XCTestCase {
  func testAddressAudit() throws {
    let g = try Graph(city)
    let start = try g.accesses(P(98.9855, 18.78973))[0]
    let rows = try String(
      contentsOf: dir.appendingPathComponent("Audit/Search.tsv"), encoding: .utf8
    ).split(separator: "\n")
    // The English result at row 14 is a different place. Audit the Thai gate.
    XCTAssertEqual(rows.count, 20)
    var failures = Set<String>()
    for row in rows.enumerated() where (row.offset % 2 == 0 && row.offset != 14) || row.offset == 15
    {
      let parts = row.element.split(separator: "\t")
      guard parts.count >= 4, let x = Double(parts[2]), let y = Double(parts[3]) else { continue }
      let access =
        ((try? g.accesses(P(x, y), from: start)) ?? [])
        + ((try? g.accesses(P(x, y), radius: 240, from: start, streetChoice: true)) ?? [])
      var found = false
      for a in access {
        if let r = try? g.route(start, a) {
          print("Place", parts[0], a.edge.way, Int(a.distance), Int(r.total), Int(r.walk))
          found = true
          break
        }
      }
      if !found { failures.insert(String(parts[0])) }
    }
    // The gate is between excluded carriageways. Never snap across them.
    XCTAssertTrue(failures.contains("ประตูเชียงใหม่"))
    XCTAssertTrue(failures.isSubset(of: ["Chiang Mai Zoo", "Warorot Market", "ประตูเชียงใหม่"]))
  }
}
