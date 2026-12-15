import CoreLocation
import XCTest

final class Flow: XCTestCase {
  func testRide() {
    let app = XCUIApplication()
    app.launchArguments = ["-demo", "-preview"]
    app.launch()
    let go = app.buttons["Démarrer"]
    XCTAssertTrue(go.waitForExistence(timeout: 12))
    go.tap()
    let bell = app.buttons["Faire sonner la sonnette"]
    XCTAssertTrue(bell.waitForExistence(timeout: 4))
    bell.tap()
    bell.tap()
    app.buttons["Terminer"].tap()
    let pin = app.buttons["Placer un point"]
    XCTAssertTrue(pin.waitForExistence(timeout: 5))
    pin.tap()
    XCTAssertTrue(app.buttons["Aller ici"].waitForExistence(timeout: 3))
    app.buttons["Annuler"].tap()
    app.buttons["Où vas-tu ?"].tap()
    let query = app.textFields.firstMatch
    XCTAssertTrue(query.waitForExistence(timeout: 4))
    query.tap()
    query.typeText("Tha Phae")
    XCTAssertTrue(
      app.buttons.containing(NSPredicate(format: "label CONTAINS[c] 'Tha Phae'")).firstMatch
        .waitForExistence(timeout: 10))
  }
}

extension Flow {
  func testFromGPS() {
    let app = XCUIApplication()
    XCUIDevice.shared.location = XCUILocation(
      location: CLLocation(latitude: 18.78973, longitude: 98.9855))
    app.launch()
    let search = app.buttons["Où vas-tu ?"]
    XCTAssertTrue(search.waitForExistence(timeout: 8))
    sleep(2)
    search.tap()
    let query = app.textFields.firstMatch
    XCTAssertTrue(query.waitForExistence(timeout: 4))
    query.tap()
    query.typeText("Tha Phae Gate")
    let result = app.buttons.containing(NSPredicate(format: "label CONTAINS[c] 'Tha Phae Gate'"))
      .firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 10))
    sleep(2)
    result.tap()
    let start = app.buttons["Démarrer"]
    for _ in 0..<2 {
      if start.waitForExistence(timeout: 3) { break }
      let choice = app.buttons.matching(NSPredicate(format: "label ENDSWITH ' m'")).firstMatch
      if choice.exists { choice.tap() }
    }
    guard start.waitForExistence(timeout: 4) else {
      XCTFail(String(app.debugDescription.suffix(3500)))
      return
    }
    start.tap()
    let end = app.buttons["Terminer"]
    XCTAssertTrue(end.waitForExistence(timeout: 5))
    app.buttons["Options"].tap()
    app.buttons["Éviter ce tronçon"].tap()
    app.buttons["Éviter en rouge"].tap()
    sleep(1)
    end.tap()
    XCTAssertTrue(search.waitForExistence(timeout: 5))
    XCUIDevice.shared.location = nil
  }
}
