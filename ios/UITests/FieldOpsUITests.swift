import Foundation
import XCTest

final class FieldOpsUITests: XCTestCase {
  private struct State: Decodable {
    let task: Value
    struct Value: Decodable {
      let revision: Int
      let note: String
      let reading: Int?
      let digest: String?
      let author: String?
    }
  }

  private enum LabFailure: Error { case control, unavailable }

  @MainActor
  private func application() -> XCUIApplication {
    continueAfterFailure = false
    let app = XCUIApplication()
    app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    app.launchEnvironment["FIELDOPS_TEST_RUN"] = UUID().uuidString
    return app
  }

  @discardableResult
  @MainActor private func control(_ route: String) async throws -> Data {
    guard let url = URL(string: "http://127.0.0.1:6519/" + route) else { throw LabFailure.control }
    var req = URLRequest(url: url, timeoutInterval: 10)
    req.httpMethod = "POST"
    req.setValue("simulator", forHTTPHeaderField: "X-FieldOps-Test")
    let (data, response) = try await URLSession.shared.data(for: req)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw LabFailure.control }
    return data
  }

  @MainActor private func state() async throws -> State.Value {
    let data = try await control("task")
    return try JSONDecoder().decode(State.self, from: data).task
  }

  @MainActor
  private func capture(_ name: String) async throws {
    let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
    shot.name = name
    shot.lifetime = .keepAlways
    add(shot)
    try await control("mark/" + name)
  }

  @MainActor
  private func tap(
    _ item: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
  ) throws {
    guard item.exists || item.waitForExistence(timeout: 12) else {
      XCTFail("Missing control: " + item.description, file: file, line: line)
      throw LabFailure.unavailable
    }
    for _ in 0..<3 where !item.isHittable {
      if item.frame.midY < app.frame.midY { app.swipeDown() } else { app.swipeUp() }
    }
    XCTAssertTrue(item.isHittable, file: file, line: line)
    item.tap()
  }
  @MainActor
  private func wait(
    _ item: XCUIElement, timeout: TimeInterval = 12, file: StaticString = #filePath,
    line: UInt = #line
  ) throws {
    guard item.exists || item.waitForExistence(timeout: timeout) else {
      XCTFail("Missing element: " + item.description, file: file, line: line)
      throw LabFailure.unavailable
    }
  }
  @MainActor
  private func route(_ app: XCUIApplication, record: Bool = false) async throws {
    app.launch()
    try wait(app.buttons["signIn.ines"])
    XCTAssertEqual(app.buttons["signIn.ines"].label, "Sign in as Inés Vega, Quarry Bay")
    if record { try await capture("login") }
    try tap(app.buttons["signIn.ines"], in: app)
    try wait(app.buttons["task.qb-01"])
    if record { try await capture("route") }
  }

  @MainActor
  private func addSample(_ app: XCUIApplication, withPhoto: Bool) async throws {
    try tap(app.buttons["task.qb-01"], in: app)
    try tap(app.buttons["report.sample"], in: app)
    if withPhoto {
      try tap(app.buttons["report.photo"], in: app)
      try wait(app.buttons["camera.capture"])
      try await capture("camera")
      try tap(app.buttons["camera.capture"], in: app)
      try wait(app.buttons["camera.use"])
      try await capture("image")
      try tap(app.buttons["camera.use"], in: app)
      try wait(app.images["photo.preview"])
      if !app.buttons["report.save"].isHittable { app.swipeUp() }
      try await capture("draft")
    }
    try tap(app.buttons["report.save"], in: app)
  }

  @MainActor
  func test01OfflineConflictWithPhoto() async throws {
    try await control("connect")
    let initial = try await state()
    let app = application()
    try await route(app, record: true)
    try await control("cut")
    try await addSample(app, withPhoto: true)
    try wait(app.buttons["route.outbox"])
    try await capture("offline")
    try tap(app.buttons["route.outbox"], in: app)
    try wait(app.buttons["pending.qb-01"])
    try await capture("pending")
    try await control("mark/before-relaunch")
    app.terminate()
    app.launch()
    try wait(app.buttons["route.outbox"])
    try tap(app.buttons["route.outbox"], in: app)
    try wait(app.buttons["pending.qb-01"])
    try await capture("reopened")
    let pendingState = try await state()
    XCTAssertEqual(pendingState.revision, initial.revision)
    try await control("compete")
    let other = try await state()
    XCTAssertEqual(other.revision, initial.revision + 1)
    XCTAssertEqual(other.reading, 48)
    try await control("connect")
    let changed = app.buttons["pending.qb-01"]
    let resolve = NSPredicate(format: "label CONTAINS %@", "Compare changes")
    let comparison = XCTNSPredicateExpectation(predicate: resolve, object: changed)
    let result = await XCTWaiter.fulfillment(of: [comparison], timeout: 26)
    XCTAssertEqual(result, .completed)
    try await capture("conflict")
    try tap(changed, in: app)
    try wait(app.staticTexts["compare.title"])
    try wait(app.staticTexts["Seal replaced during the shift."])
    try wait(app.staticTexts["Gauge clear. Test reading verified."])
    try wait(app.images["photo.preview"].firstMatch)
    try await capture("compare")
    try tap(app.buttons["compare.mine"], in: app)
    try tap(app.buttons["Apply as a new revision"], in: app)
    try wait(app.staticTexts["outbox.empty"])
    let final = try await state()
    XCTAssertEqual(final.revision, initial.revision + 2)
    XCTAssertEqual(final.reading, 50)
    XCTAssertEqual(final.digest?.count, 64)
    XCTAssertEqual(final.author, "Inés Vega")
    try await capture("synced")
    try tap(app.tabBars.buttons["Route"], in: app)
    try wait(app.buttons["task.qb-01"])
    try await capture("complete")
    try tap(app.buttons["task.qb-01"], in: app)
    try wait(app.images["photo.preview"])
    app.swipeUp()
    try await capture("evidence")
  }
  @MainActor
  func test02LostResponseCommitsOnlyOneRevision() async throws {
    try await control("connect")
    let before = try await state()
    let app = application()
    try await route(app)
    try await control("drop-reply")
    try await addSample(app, withPhoto: false)
    try wait(app.buttons["route.outbox"])
    let saved = try await state()
    XCTAssertEqual(saved.revision, before.revision + 1)
    try await control("connect")
    XCTAssertTrue(app.buttons["route.outbox"].waitForNonExistence(timeout: 24))
    let latest = try await state()
    XCTAssertEqual(latest.revision, saved.revision)
    XCTAssertEqual(latest.reading, 50)
  }

  @MainActor
  func test03SignOutWhileOfflineIsolatesDraftAndRecoversIt() async throws {
    try await control("connect")
    let app = application()
    try await route(app)
    try await control("cut")
    try await addSample(app, withPhoto: false)
    try wait(app.buttons["route.outbox"])
    try tap(app.tabBars.buttons["Account"], in: app)
    try tap(app.buttons["account.signOut"], in: app)
    try tap(
      app.buttons.matching(
        NSPredicate(format: "label == %@ AND identifier != %@", "Sign out", "account.signOut")
      ).firstMatch, in: app)
    try wait(app.buttons["Retry local connection"])
    try await control("connect")
    try tap(app.buttons["Retry local connection"], in: app)
    try tap(app.buttons["signIn.jules"], in: app)
    try wait(app.buttons["task.pa-01"])
    XCTAssertFalse(app.buttons["task.qb-01"].exists)
    XCTAssertFalse(app.buttons["route.outbox"].exists)
    try tap(app.tabBars.buttons["Account"], in: app)
    try tap(app.buttons["account.signOut"], in: app)
    try tap(
      app.buttons.matching(
        NSPredicate(format: "label == %@ AND identifier != %@", "Sign out", "account.signOut")
      ).firstMatch, in: app)
    let before = try await state()
    try tap(app.buttons["signIn.ines"], in: app)
    try wait(app.buttons["task.qb-01"])
    XCTAssertTrue(app.buttons["route.outbox"].waitForNonExistence(timeout: 12))
    let after = try await state()
    XCTAssertEqual(after.revision, before.revision + 1)
    XCTAssertEqual(after.author, "Inés Vega")
  }

  @MainActor
  func test04RouteAccessibility() async throws {
    try await control("connect")
    let app = application()
    app.launch()
    try wait(app.buttons["signIn.ines"])
    let prompt = app.staticTexts["Select a profile"]
    try wait(prompt)
    XCTAssertTrue(app.frame.contains(prompt.frame))
    continueAfterFailure = true
    try app.performAccessibilityAudit()
    try tap(app.buttons["signIn.ines"], in: app)
    try wait(app.buttons["task.qb-01"])
    // The data disclaimer must stay above the content, outside the floating tab bar.
    let disclosure = app.staticTexts["route.disclosure"]
    let heading = app.staticTexts["route.name"]
    let tab = app.tabBars.buttons["Route"]
    try wait(disclosure)
    try wait(heading)
    try wait(tab)
    XCTAssertEqual(disclosure.label, "Simulated equipment and readings")
    XCTAssertTrue(app.frame.contains(disclosure.frame))
    XCTAssertLessThanOrEqual(disclosure.frame.maxY, heading.frame.minY)
    XCTAssertLessThan(disclosure.frame.maxY, tab.frame.minY)
    try app.performAccessibilityAudit()
    let lastJob = app.buttons["task.qb-04"]
    try wait(lastJob)
    if !lastJob.isHittable || lastJob.frame.maxY > tab.frame.minY {
      app.swipeUp()
      XCTAssertTrue(lastJob.isHittable)
      XCTAssertLessThanOrEqual(lastJob.frame.maxY, tab.frame.minY)
      app.swipeDown()
    }
    try tap(app.buttons["task.qb-01"], in: app)
    try tap(app.buttons["report.sample"], in: app)
    try app.performAccessibilityAudit()
  }

  @MainActor
  func test05ChangedValueRequiresFreshEvidence() async throws {
    try await control("connect")
    let app = application()
    try await route(app)
    try tap(app.buttons["task.qb-01"], in: app)
    try tap(app.buttons["report.sample"], in: app)
    try tap(app.buttons["report.photo"], in: app)
    try tap(app.buttons["camera.capture"], in: app)
    try tap(app.buttons["camera.use"], in: app)
    XCTAssertTrue(app.buttons["camera.use"].waitForNonExistence(timeout: 5))
    try wait(app.images["photo.preview"])
    let field = app.textFields["report.reading"]
    // A prior synced photo makes this form taller. A hittable edge can
    // still be covered by the navigation bar after dismissing the camera.
    // Put the entire field in the central viewport and wait for scrolling
    // to finish before requiring real keyboard focus.
    if field.frame.minY < app.frame.height * 0.24 { app.swipeDown() }
    var stable = 0
    var previous = field.frame
    for _ in 0..<32 {
      try await Task.sleep(for: .milliseconds(100))
      let rect = field.frame
      let central = rect.minY > app.frame.height * 0.22 && rect.maxY < app.frame.height * 0.75
      stable = central && rect.equalTo(previous) && field.isHittable ? stable + 1 : 0
      previous = rect
      if stable >= 3 { break }
    }
    XCTAssertGreaterThanOrEqual(stable, 3)
    try tap(field, in: app)
    let keyboardDone = app.buttons["report.finish"]
    try wait(keyboardDone, timeout: 5)
    try await capture("keyboard")
    field.typeText("1")
    XCTAssertNotEqual(field.value as? String, "50")
    try tap(keyboardDone, in: app)
    try wait(app.descendants(matching: .any)["photo.mismatch"])
    XCTAssertFalse(app.buttons["report.save"].isEnabled)
    try tap(app.buttons["report.remove"], in: app)
    XCTAssertTrue(app.buttons["report.save"].isEnabled)
    let note = app.descendants(matching: .any)["report.note"]
    XCTAssertEqual(note.value as? String, "Gauge clear. Test reading verified.")
  }
}
