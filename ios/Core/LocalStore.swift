import Foundation
import SQLite3

@MainActor
final class LocalStore {
  private let db: Database
  let owner: Profile
  private let encoder = JSONEncoder()

  init(file: URL, owner: Profile) throws {
    db = try Database(path: file.path)
    self.owner = owner
    let scope = owner.id + "|" + owner.team
    try db.run("INSERT OR IGNORE INTO owner VALUES(1,?)", [.text(scope)])
    let actual = try db.rows("SELECT scope FROM owner WHERE slot=1") {
      String(cString: sqlite3_column_text($0, 0))
    }.first
    guard actual == scope else { throw FieldError.localStorage }
  }

  func cards() throws -> [Card] {
    try db.rows(
      "SELECT t.payload,o.payload FROM tasks t LEFT JOIN outbox o ON o.task=t.id ORDER BY t.ordinal,t.id"
    ) { row in
      let task = try db.decode(Inspection.self, row)
      guard task.isSane else { throw FieldError.localStorage }
      let pending =
        sqlite3_column_type(row, 1) == SQLITE_NULL ? nil : try db.decode(Pending.self, row, 1)
      return Card(task: task, pending: pending)
    }
  }
  func pending() throws -> [Pending] {
    try db.rows("SELECT payload FROM outbox ORDER BY rowid") { try db.decode(Pending.self, $0) }
  }
  private func queued(_ id: String) throws -> Pending? {
    try db.rows("SELECT payload FROM outbox WHERE task=?", [.text(id)]) {
      try db.decode(Pending.self, $0)
    }.first
  }
  private func task(_ id: String) throws -> Inspection? {
    try db.rows("SELECT payload FROM tasks WHERE id=?", [.text(id)]) {
      try db.decode(Inspection.self, $0)
    }.first
  }
  private func save(_ op: Pending) throws {
    try db.run(
      """
        INSERT INTO outbox(task,operation,payload) VALUES (?,?,?)
        ON CONFLICT(task) DO UPDATE SET operation=excluded.operation,payload=excluded.payload
      """, [.text(op.taskID), .text(op.edit.operation), .blob(try encoder.encode(op))])
  }
  private func require(_ original: Pending) throws -> Pending {
    guard let live = try queued(original.taskID), live.edit.operation == original.edit.operation
    else {
      throw FieldError.changed
    }
    return live
  }
  private func replace(_ remote: Inspection) throws {
    guard remote.isSane, let prior = try task(remote.id) else { throw FieldError.unreadable }
    if prior.revision > remote.revision { return }
    try db.run(
      "UPDATE tasks SET payload=? WHERE id=?",
      [.blob(try encoder.encode(remote)), .text(remote.id)])
    if prior.digest != remote.digest {
      try db.run("DELETE FROM photos WHERE task=?", [.text(remote.id)])
    }
  }

  func merge(_ payload: RoutePayload) throws {
    guard payload.profile == owner, Set(payload.tasks.map(\.id)).count == payload.tasks.count,
      payload.tasks.allSatisfy(\.isSane)
    else { throw FieldError.unreadable }
    try db.transaction {
      for (ordinal, remote) in payload.tasks.enumerated() {
        let old = try task(remote.id)
        if old == nil {
          try db.run(
            "INSERT INTO tasks VALUES(?,?,?)",
            [.text(remote.id), .number(Int64(ordinal)), .blob(try encoder.encode(remote))])
        } else {
          try replace(remote)
          try db.run(
            "UPDATE tasks SET ordinal=? WHERE id=?", [.number(Int64(ordinal)), .text(remote.id)])
        }
        if var item = try queued(remote.id), let previous = item.conflict,
          remote.revision > previous.revision
        {
          item.conflict = remote
          try save(item)
        }
      }
    }
  }

  func enqueue(id: String, edit: Edit) throws {
    try db.transaction {
      guard let stored = try task(id), stored.revision >= edit.baseRevision, try queued(id) == nil
      else {
        throw FieldError.changed
      }
      // A pull may finish while the user is editing the previous version.
      // Keep the exact draft and go directly to an explicit comparison.
      let newer = stored.revision > edit.baseRevision ? stored : nil
      try save(Pending(taskID: id, edit: edit, conflict: newer))
    }
  }

  func attempted(_ pending: Pending) throws {
    var item = try require(pending)
    guard item.isReady else { throw FieldError.changed }
    item.attempts += 1
    try save(item)
  }

  func block(_ pending: Pending, reason: String) throws {
    var live = try require(pending)
    live.reason = reason
    try save(live)
  }

  func markConflict(_ pending: Pending, with server: Inspection) throws {
    guard server.id == pending.taskID, server.revision > pending.edit.baseRevision else {
      throw FieldError.unreadable
    }
    try db.transaction {
      var op = try require(pending)
      try replace(server)
      op.conflict = try task(server.id)
      try save(op)
    }
  }

  func resolve(_ shown: Pending, choosing decision: Resolution) throws {
    try db.transaction {
      let op = try require(shown)
      guard let server = op.conflict, server == shown.conflict else { throw FieldError.changed }
      switch decision {
      case .useServer:
        try db.run("DELETE FROM outbox WHERE task=?", [.text(op.taskID)])
      case .applyMine:
        let edit = try Edit(
          inspection: server, result: op.edit.result, reading: op.edit.reading, note: op.edit.note,
          photo: op.edit.photo)
        try save(Pending(taskID: op.taskID, edit: edit))
      }
    }
  }

  func acknowledge(_ pending: Pending, task server: Inspection) throws {
    try db.transaction {
      let op = try require(pending)
      let edit = op.edit
      guard server.id == op.taskID, server.revision == edit.baseRevision + 1,
        server.note == edit.note,
        server.reading == edit.reading, server.result == edit.result,
        edit.photo == nil || server.digest == edit.photo?.digest
      else { throw FieldError.unreadable }
      try replace(server)
      if let photo = edit.photo, (try task(op.taskID))?.digest == photo.digest {
        try cachePhoto(id: op.taskID, digest: photo.digest, image: photo.base64)
      }
      try db.run(
        "DELETE FROM outbox WHERE task=? AND operation=?",
        [.text(op.taskID), .text(edit.operation)])
    }
  }

  func cachePhoto(id: String, digest: String, image: Data) throws {
    guard let current = try task(id), current.digest == digest, image.count <= Photograph.maximum,
      Photograph.hash(image) == digest
    else { throw FieldError.unreadable }
    try db.run(
      "INSERT OR REPLACE INTO photos VALUES (?,?,?)", [.text(digest), .text(id), .blob(image)])
  }

  func photo(id: String, digest: String) throws -> Data? {
    if let image = try queued(id)?.edit.photo, image.digest == digest {
      guard Photograph.hash(image.base64) == digest else { throw FieldError.unreadable }
      return image.base64
    }
    guard
      let value = try db.rows(
        "SELECT payload FROM photos WHERE task=? AND digest=?", [.text(id), .text(digest)],
        { try db.bytes($0) }
      ).first
    else { return nil }
    guard Photograph.hash(value) == digest else { throw FieldError.unreadable }
    return value
  }

  func discardBlocked(_ op: Pending) throws {
    let current = try require(op)
    guard current.reason != nil else { throw FieldError.changed }
    try db.run("DELETE FROM outbox WHERE task=?", [.text(current.taskID)])
  }
}
