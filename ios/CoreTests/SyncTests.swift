import Foundation
import Testing

@testable import FieldOpsCore

private let inspector = Profile(
  id: "ines", name: "Inés Vega", team: "Quarry Bay", title: "Field inspector")
private let colleague = Profile(
  id: "marco", name: "Marco Cruz", team: "Quarry Bay", title: "Shift lead")
private func login(_ person: Profile = inspector) -> Credential {
  Credential(
    profile: person, token: UUID().uuidString,
    expires: Int64(Date().addingTimeInterval(3600).timeIntervalSince1970 * 1000))
}
private func record(
  _ rev: Int = 1, note: String = "", value: Int? = nil, hash: String? = nil,
  assetID: String = "qb-01"
) -> Inspection {
  Inspection(
    id: assetID, title: "Water pump", asset: "P-014", location: "Utility room",
    instruction: "Read the test instrument.", unit: "psi",
    targetLow: 35, targetHigh: 65, revision: rev, result: value == nil ? .scheduled : .checked,
    reading: value, note: note, digest: hash,
    modified: 1_794_996_600_000 + Int64(rev), author: rev > 1 ? colleague.name : nil)
}
private let sample = Data(repeating: 84, count: 140)

private actor SimulatedService: FieldService {
  private var row = record()
  private var online = true
  private var loseReply = false
  private var invalid = false
  private var journal: [String: Inspection] = [:]
  private var picture: Data?
  private var omitPicture = false
  private(set) var attempts: [String] = []
  func fail(_ flag: Bool) { online = !flag }
  func reject() { invalid = true }
  func loseNext() { loseReply = true }
  func hideImage(_ flag: Bool) { omitPicture = flag }
  func replace(_ value: Inspection, image: Data? = nil) {
    row = value
    picture = image
  }
  func route(token: String) async throws -> RoutePayload {
    guard online else { throw FieldError.offline }
    return RoutePayload(profile: inspector, tasks: [row])
  }
  func submit(id: String, edit: Edit, token: String) async throws -> Delivery {
    attempts.append(edit.operation)
    guard online else { throw FieldError.offline }
    guard !invalid else { throw FieldError.invalid("bad_image") }
    if let prior = journal[edit.operation] {
      return .accepted(Accepted(task: prior, replayed: true))
    }
    guard row.revision == edit.baseRevision else { return .conflict(row) }
    row = record(
      row.revision + 1, note: edit.note, value: edit.reading, hash: edit.photo?.digest ?? row.digest
    )
    if let image = edit.photo { picture = image.base64 }
    journal[edit.operation] = row
    if loseReply {
      loseReply = false
      throw FieldError.offline
    }
    return .accepted(Accepted(task: row, replayed: false))
  }
  func photo(id: String, digest: String, token: String) async throws -> Data {
    guard !omitPicture, let picture else { throw FieldError.unavailable }
    return picture
  }
}

@MainActor
private struct TestStore {
  let directory: URL
  let file: URL
  init() throws {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    file = directory.appendingPathComponent("test.sqlite")
  }
  func close() throws { try FileManager.default.removeItem(at: directory) }
  func open(_ profile: Profile = inspector) throws -> LocalStore {
    try LocalStore(file: file, owner: profile)
  }
  func seed(_ service: SimulatedService) async throws -> Synchronizer {
    let store = try open()
    let engine = Synchronizer(store: store, service: service)
    _ = try await engine.run(login())
    return engine
  }
}

private func update(_ value: Int = 54) throws -> Edit {
  try Edit(
    inspection: record(), result: .checked, reading: value, note: "  Checked dial.  ",
    photo: Photograph(sample))
}

@MainActor
struct SyncTests {
  @Test func pullDuringEditingPreservesDraftForComparison() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let service = SimulatedService()
    let sync = try await t.seed(service)
    let edit = try update()
    await service.replace(record(2, note: "Saved by a teammate", value: 47))
    _ = try await sync.run(login())
    try sync.store.enqueue(id: "qb-01", edit: edit)
    _ = try await sync.run(login())
    let queued = try #require(try sync.store.pending().first)
    #expect(queued.edit.note == "Checked dial.")
    #expect(queued.conflict?.revision == 2)
    #expect(queued.attempts == 0)
    #expect(await service.attempts.isEmpty)
  }
  @Test func networkLossSurvivesReopening() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let service = SimulatedService()
    let edit = try update()
    do {
      let sync = try await t.seed(service)
      try sync.store.enqueue(id: "qb-01", edit: edit)
      await service.fail(true)
      await #expect(throws: FieldError.offline) { try await sync.run(login()) }
    }
    let reopened = try t.open()
    let pending = try #require(try reopened.pending().first)
    #expect(pending.edit.operation == edit.operation)
    #expect(pending.attempts == 1)
    #expect(try reopened.cards().first?.note == "Checked dial.")
    #expect(try reopened.photo(id: "qb-01", digest: Photograph.hash(sample)) == sample)
    await service.fail(false)
    let result = try await Synchronizer(store: reopened, service: service).run(login())
    #expect(result.committed == 1 && result.conflicts == 0)
    #expect(try reopened.pending().isEmpty)
    #expect(try reopened.cards().first?.task.revision == 2)
    #expect(try reopened.photo(id: "qb-01", digest: Photograph.hash(sample)) == sample)
  }

  @Test func lostReplyAndNewServerRevision() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let service = SimulatedService()
    let sync = try await t.seed(service)
    let edit = try update()
    try sync.store.enqueue(id: "qb-01", edit: edit)
    await service.loseNext()
    await #expect(throws: FieldError.offline) { try await sync.run(login()) }
    await service.replace(record(3, note: "Newer shift", value: 45))
    let result = try await sync.run(login())
    #expect(result.replayed == 1)
    #expect(await service.attempts == [edit.operation, edit.operation])
    #expect(try sync.store.cards().first?.task.revision == 3)
    #expect(try sync.store.cards().first?.note == "Newer shift")
    #expect(try sync.store.pending().isEmpty)
  }

  @Test func conflictRequiresFreshDecisionAndRebaseKey() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let service = SimulatedService()
    let sync = try await t.seed(service)
    let edit = try update()
    try sync.store.enqueue(id: "qb-01", edit: edit)
    await service.replace(record(2, note: "Replacement", value: 48))
    let result = try await sync.run(login())
    #expect(result.conflicts == 1)
    let stale = try #require(try sync.store.pending().first)
    #expect(stale.conflict?.note == "Replacement")
    #expect(stale.edit.note == "Checked dial.")
    await service.replace(record(3, note: "Further change", value: 41))
    _ = try await sync.run(login())
    #expect(throws: FieldError.changed) { try sync.store.resolve(stale, choosing: .applyMine) }
    let latest = try #require(try sync.store.pending().first)
    try sync.store.resolve(latest, choosing: .applyMine)
    let rebased = try #require(try sync.store.pending().first)
    #expect(rebased.edit.baseRevision == 3)
    #expect(rebased.edit.operation != edit.operation)
    #expect(rebased.edit.photo == edit.photo)
    _ = try await sync.run(login())
    #expect(try sync.store.cards().first?.task.revision == 4)
    #expect(try sync.store.pending().isEmpty)
  }

  @Test func serverChoiceDropsOnlyReviewedPendingChange() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let service = SimulatedService()
    let edit = try update()
    let sync = try await t.seed(service)
    try sync.store.enqueue(id: "qb-01", edit: edit)
    await service.replace(record(2, note: "Already done", value: 40))
    _ = try await sync.run(login())
    let op = try #require(try sync.store.pending().first)
    try sync.store.resolve(op, choosing: .useServer)
    #expect(try sync.store.cards().first?.note == "Already done")
    #expect(try sync.store.pending().isEmpty)
    #expect(try sync.store.photo(id: "qb-01", digest: Photograph.hash(sample)) == nil)
  }

  @Test func accountBoundaryAndInvalidRoute() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let sync = try await t.seed(SimulatedService())
    #expect(throws: FieldError.localStorage) { try t.open(colleague) }
    await #expect(throws: FieldError.expired) { try await sync.run(login(colleague)) }
    #expect(throws: FieldError.unreadable) {
      try sync.store.merge(RoutePayload(profile: colleague, tasks: [record()]))
    }
    #expect(throws: FieldError.unreadable) {
      try sync.store.merge(RoutePayload(profile: inspector, tasks: [record(), record()]))
    }
    #expect(try sync.store.cards().count == 1)
  }
  @Test func rejectedChangesArePreservedAndNotResent() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let service = SimulatedService()
    let sync = try await t.seed(service)
    let edit = try update()
    try sync.store.enqueue(id: "qb-01", edit: edit)
    #expect(throws: FieldError.changed) { try sync.store.enqueue(id: "qb-01", edit: edit) }
    await service.reject()
    let report = try await sync.run(login())
    #expect(report.rejected == 1)
    _ = try await sync.run(login())
    #expect(await service.attempts.count == 1)
    let op = try #require(try sync.store.pending().first)
    #expect(op.reason == "bad_image")
    try sync.store.discardBlocked(op)
    #expect(try sync.store.pending().isEmpty)
  }
  @Test func badAcknowledgementCannotDeleteAnEdit() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let sync = try await t.seed(SimulatedService())
    try sync.store.enqueue(id: "qb-01", edit: update())
    let pending = try #require(try sync.store.pending().first)
    #expect(throws: FieldError.unreadable) {
      try sync.store.acknowledge(pending, task: record(2, note: "Wrong item", value: 39))
    }
    #expect(try sync.store.pending().count == 1)
    #expect(try sync.store.cards().first?.task.revision == 1)
  }
  @Test func imageOutageRetriesIndependently() async throws {
    let t = try TestStore()
    defer { try? t.close() }
    let service = SimulatedService()
    let sync = try await t.seed(service)
    let hash = Photograph.hash(sample)
    await service.replace(record(2, note: "Evidence", value: 55, hash: hash), image: sample)
    await service.hideImage(true)
    let failed = try await sync.run(login())
    #expect(failed.missingImages == 1)
    #expect(try sync.store.cards().first?.task.revision == 2)
    #expect(throws: FieldError.unreadable) {
      try sync.store.cachePhoto(id: "qb-01", digest: hash, image: Data(repeating: 5, count: 140))
    }
    await service.hideImage(false)
    _ = try await sync.run(login())
    #expect(try sync.store.photo(id: "qb-01", digest: hash) == sample)
  }
  @Test func invalidReadingsAndNonlocalDestinations() throws {
    #expect(throws: FieldError.invalid("attention_required")) { try update(66) }
    #expect(throws: FieldError.invalid("image_size")) { try Photograph(Data(count: 500000)) }
    #expect(throws: FieldError.invalid("unknown_origin")) { try Client(port: 9999) }
  }
}
