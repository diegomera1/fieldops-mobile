import CryptoKit
import Foundation

enum FieldError: Error, Equatable {
  case offline
  case expired
  case invalid(String)
  case localStorage
  case changed
  case unreadable
  case unavailable
  case busy
}

struct Profile: Codable, Equatable, Identifiable, Sendable {
  let id: String
  let name: String
  let team: String
  let title: String
}

struct Invitation: Decodable, Identifiable, Sendable {
  let profile: Profile
  let ticket: String
  var id: String { profile.id }
}

struct Credential: Codable, Equatable, Sendable {
  let profile: Profile
  let token: String
  let expires: Int64
  var isValid: Bool { !token.isEmpty && expires > Int64(Date().timeIntervalSince1970 * 1000) }
}

enum Finding: String, Codable, CaseIterable, Sendable {
  case scheduled
  case checked
  case attention
  var label: String {
    switch self {
    case .scheduled: "To inspect"
    case .checked: "Checked"
    case .attention: "Needs attention"
    }
  }
}

struct Inspection: Identifiable, Codable, Equatable, Sendable {
  let id: String
  let title: String
  let asset: String
  let location: String
  let instruction: String
  let unit: String
  let targetLow: Int
  let targetHigh: Int
  let revision: Int
  let result: Finding
  let reading: Int?
  let note: String
  let digest: String?
  let modified: Int64
  let author: String?

  var interval: ClosedRange<Int> { targetLow...targetHigh }
  var isSane: Bool {
    targetLow >= 0 && targetHigh > targetLow && targetHigh <= 999 && revision > 0
      && id.range(of: "^[a-z]{2}-[0-9]{2}$", options: .regularExpression) != nil
      && (reading.map { (0...999).contains($0) } ?? (result == .scheduled))
      && (digest.map { $0.count == 64 && $0.allSatisfy(\.isHexDigit) } ?? true)
  }
}

struct Photograph: Codable, Equatable, Sendable {
  static let maximum = 491_520
  let digest: String
  let base64: Data

  static func hash(_ bytes: Data) -> String {
    SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
  }

  init(_ image: Data) throws {
    guard image.count >= 32 && image.count <= Self.maximum else {
      throw FieldError.invalid("image_size")
    }
    self.digest = Self.hash(image)
    self.base64 = image
  }
}

struct Edit: Codable, Equatable, Sendable {
  let operation: String
  let baseRevision: Int
  let result: Finding
  let reading: Int
  let note: String
  let photo: Photograph?

  init(inspection: Inspection, result: Finding, reading: Int, note: String, photo: Photograph?)
    throws
  {
    let normalized = note.trimmingCharacters(in: .whitespacesAndNewlines)
    guard result != .scheduled && (0...999).contains(reading) else {
      throw FieldError.invalid("invalid_reading")
    }
    guard (3...480).contains(normalized.utf16.count),
      normalized.unicodeScalars.allSatisfy({ $0.value == 10 || ($0.value >= 32 && $0.value != 127) }
      )
    else { throw FieldError.invalid("invalid_note") }
    guard inspection.isSane else { throw FieldError.unreadable }
    guard result == .attention || inspection.interval.contains(reading) else {
      throw FieldError.invalid("attention_required")
    }
    self.operation = UUID().uuidString.lowercased()
    self.baseRevision = inspection.revision
    self.result = result
    self.reading = reading
    self.note = normalized
    self.photo = photo
  }
}

struct Pending: Codable, Equatable, Sendable {
  let taskID: String
  let edit: Edit
  var attempts: Int = 0
  var conflict: Inspection?
  var reason: String?
  var isReady: Bool { conflict == nil && reason == nil }
}

struct Card: Identifiable, Equatable, Sendable {
  let task: Inspection
  let pending: Pending?
  var id: String { task.id }
  var result: Finding { pending?.edit.result ?? task.result }
  var reading: Int? { pending?.edit.reading ?? task.reading }
  var note: String { pending?.edit.note ?? task.note }
  var digest: String? {
    pending?.edit.photo?.digest ?? (reading == task.reading ? task.digest : nil)
  }
  var conflicted: Bool { pending?.conflict != nil }
}

struct RoutePayload: Decodable, Sendable {
  let profile: Profile
  let tasks: [Inspection]
}

struct Accepted: Decodable, Sendable {
  let task: Inspection
  let replayed: Bool
}

enum Delivery: Sendable {
  case accepted(Accepted)
  case conflict(Inspection)
}

enum Resolution {
  case useServer
  case applyMine
}

protocol FieldService: Sendable {
  func route(token: String) async throws -> RoutePayload
  func submit(id: String, edit: Edit, token: String) async throws -> Delivery
  func photo(id: String, digest: String, token: String) async throws -> Data
}
