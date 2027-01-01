import Foundation

struct SyncReport: Equatable {
  var committed = 0
  var replayed = 0
  var conflicts = 0
  var rejected = 0
  var missingImages = 0
}

/// Network calls suspend the main actor. All local state transitions remain
/// synchronous and guarded by the exact operation ID shown to the user.
@MainActor
final class Synchronizer {
  let store: LocalStore
  let service: any FieldService
  private var running = false

  init(store: LocalStore, service: any FieldService) {
    self.store = store
    self.service = service
  }

  func run(_ credential: Credential) async throws -> SyncReport {
    guard !running else { throw FieldError.busy }
    guard credential.isValid && credential.profile == store.owner else { throw FieldError.expired }
    running = true
    defer { running = false }
    var report = SyncReport()
    let token = credential.token

    // Retry the original operation before reading newer server versions.
    // A saved request with a lost reply can still be acknowledged exactly.
    for pending in try store.pending() where pending.isReady {
      try Task.checkCancellation()
      try store.attempted(pending)
      let response: Delivery
      do {
        response = try await service.submit(id: pending.taskID, edit: pending.edit, token: token)
      } catch FieldError.invalid(let code) {
        try store.block(pending, reason: code)
        report.rejected += 1
        continue
      }
      switch response {
      case .accepted(let accepted):
        try store.acknowledge(pending, task: accepted.task)
        if accepted.replayed { report.replayed += 1 } else { report.committed += 1 }
      case .conflict(let server):
        try store.markConflict(pending, with: server)
        report.conflicts += 1
      }
    }
    let latest = try await service.route(token: token)
    try store.merge(latest)
    // A temporarily unavailable attachment cannot undo an accepted edit.
    for row in latest.tasks {
      try Task.checkCancellation()
      guard let digest = row.digest, try store.photo(id: row.id, digest: digest) == nil else {
        continue
      }
      do {
        let image = try await service.photo(id: row.id, digest: digest, token: token)
        try store.cachePhoto(id: row.id, digest: digest, image: image)
      } catch FieldError.expired { throw FieldError.expired } catch FieldError.localStorage {
        throw FieldError.localStorage
      } catch is CancellationError { throw CancellationError() } catch { report.missingImages += 1 }
    }
    return report
  }
}
