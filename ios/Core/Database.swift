import Foundation
import SQLite3

/// The handle is owned exclusively by the main-actor store. The small local
/// route uses short synchronous transactions. No statement survives a call.
private final class FileHandleBox {
  let value: OpaquePointer
  init(path: String) throws {
    var raw: OpaquePointer?
    let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
    guard sqlite3_open_v2(path, &raw, flags, nil) == SQLITE_OK, let raw else {
      if let raw { sqlite3_close(raw) }
      throw FieldError.localStorage
    }
    self.value = raw
  }
  deinit { sqlite3_close(value) }
}

enum Argument {
  case text(String)
  case number(Int64)
  case blob(Data)
}

@MainActor
final class Database {
  private let handle: FileHandleBox

  init(path: String) throws {
    handle = try FileHandleBox(path: path)
    try run("PRAGMA foreign_keys=ON")
    try run("PRAGMA synchronous=FULL")
    try run("PRAGMA secure_delete=ON")
    try run("PRAGMA journal_mode=DELETE")
    let version = try rows("PRAGMA user_version") { sqlite3_column_int($0, 0) }.first
    guard version == 0 || version == 1 else { throw FieldError.localStorage }
    if version == 0 {
      try transaction {
        try run("CREATE TABLE owner(slot INTEGER PRIMARY KEY CHECK(slot=1),scope TEXT NOT NULL)")
        try run(
          "CREATE TABLE tasks(id TEXT PRIMARY KEY, ordinal INTEGER NOT NULL, payload BLOB NOT NULL)"
        )
        try run(
          "CREATE TABLE outbox(task TEXT PRIMARY KEY REFERENCES tasks(id), operation TEXT NOT NULL UNIQUE, payload BLOB NOT NULL)"
        )
        try run(
          "CREATE TABLE photos(digest TEXT NOT NULL, task TEXT PRIMARY KEY REFERENCES tasks(id), payload BLOB NOT NULL)"
        )
        try run("PRAGMA user_version=1")
      }
    }
  }

  func transaction<T>(_ body: () throws -> T) throws -> T {
    try run("BEGIN IMMEDIATE")
    do {
      let v = try body()
      try run("COMMIT")
      return v
    } catch {
      try? run("ROLLBACK")
      throw error
    }
  }

  func rows<T>(_ sql: String, _ arguments: [Argument] = [], _ read: (OpaquePointer) throws -> T)
    throws -> [T]
  {
    var pointer: OpaquePointer?
    guard sqlite3_prepare_v2(handle.value, sql, -1, &pointer, nil) == SQLITE_OK, let pointer else {
      throw FieldError.localStorage
    }
    defer { sqlite3_finalize(pointer) }
    let copy = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    guard sqlite3_bind_parameter_count(pointer) == arguments.count else {
      throw FieldError.localStorage
    }
    for (offset, arg) in arguments.enumerated() {
      let n = Int32(offset + 1)
      let rc: Int32
      switch arg {
      case .text(let string):
        rc = sqlite3_bind_text(pointer, n, string, -1, copy)
      case .number(let int):
        rc = sqlite3_bind_int64(pointer, n, int)
      case .blob(let data):
        rc = data.withUnsafeBytes { bytes in
          sqlite3_bind_blob(pointer, n, bytes.baseAddress, Int32(bytes.count), copy)
        }
      }
      guard rc == SQLITE_OK else { throw FieldError.localStorage }
    }
    var results: [T] = []
    while true {
      let step = sqlite3_step(pointer)
      if step == SQLITE_DONE { return results }
      guard step == SQLITE_ROW else { throw FieldError.localStorage }
      results.append(try read(pointer))
    }
  }
  func run(_ sql: String, _ arguments: [Argument] = []) throws {
    _ = try rows(sql, arguments) { _ in true }
  }
  func bytes(_ statement: OpaquePointer, _ index: Int32 = 0) throws -> Data {
    guard let pointer = sqlite3_column_blob(statement, index) else { throw FieldError.localStorage }
    return Data(bytes: pointer, count: Int(sqlite3_column_bytes(statement, index)))
  }
  func decode<T: Decodable>(_ type: T.Type, _ statement: OpaquePointer, _ index: Int32 = 0) throws
    -> T
  {
    do { return try JSONDecoder().decode(type, from: bytes(statement, index)) } catch {
      throw FieldError.localStorage
    }
  }
}
