import Foundation
import Network
import SwiftUI

enum Connection: Equatable {
  case offline, online, syncing, paused, unavailable
  var label: String {
    switch self {
    case .offline: "Offline"
    case .online: "Online"
    case .syncing: "Syncing"
    case .paused: "Paused"
    case .unavailable: "Service unavailable"
    }
  }
}

@MainActor
final class Workspace: ObservableObject {
  @Published private(set) var invitations: [Invitation] = []
  @Published private(set) var account: Profile?
  @Published private(set) var cards: [Card] = []
  @Published private(set) var connection: Connection = .syncing
  @Published private(set) var busy = false
  @Published private(set) var paused = false
  @Published private(set) var lastSync: Date?
  @Published private(set) var message: String?
  @Published private(set) var signingIn: String?
  @Published private(set) var ready = false
  @Published private(set) var images: [String: Data] = [:]
  @Published var selectedTab = 0
  private let client: Client
  private let vault: SecureAccess
  private var credential: Credential?
  private var sync: Synchronizer?
  private let monitor = NWPathMonitor()
  private var followUp = false
  private var failures = 0
  private var active = true
  private var timer: Task<Void, Never>?
  private var offlineSince: Date?

  var outbox: [Card] { cards.filter { $0.pending != nil } }
  var conflicts: [Card] { cards.filter(\.conflicted) }
  var completed: Int { cards.filter { $0.result != .scheduled }.count }

  init() {
    var namespace = "device"
    var port = 6218
    #if DEBUG && targetEnvironment(simulator)
      if let id = ProcessInfo.processInfo.environment["FIELDOPS_TEST_RUN"],
        let key = UUID(uuidString: id)
      {
        namespace = "test-" + key.uuidString
        port = 6518
      }
    #endif
    self.vault = SecureAccess(namespace: namespace)
    do { client = try Client(port: port) } catch {
      preconditionFailure("FieldOps only supports the configured loopback API.")
    }
  }

  func start() async {
    guard !ready else { return }
    monitor.pathUpdateHandler = { [weak self] path in
      guard path.status == .satisfied else { return }
      Task { @MainActor in
        if let self, self.active, self.connection == .offline, !self.busy { await self.refresh() }
      }
    }
    monitor.start(queue: DispatchQueue(label: "fieldops.reachability"))
    do {
      if let access = try vault.read(), access.isValid {
        try activate(access)
        ready = true
        await refresh()
        return
      }
    } catch { message = "Protected storage is unavailable. Unlock the device and try again." }
    ready = true
    await fetchInvitations()
  }
  func scene(active: Bool) {
    self.active = active
    if active && ready {
      Task { await refresh() }
    } else if !active {
      timer?.cancel()
    }
  }

  private func activate(_ value: Credential) throws {
    let store = try vault.openStore(value.profile)
    try vault.set(value)
    credential = value
    sync = Synchronizer(store: store, service: client)
    account = value.profile
    invitations = []
    failures = 0
    paused = false
    lastSync = nil
    selectedTab = 0
    try reloadLocal()
  }
  private func reloadLocal() throws {
    guard let store = sync?.store else { return }
    cards = try store.cards()
    var map: [String: Data] = [:]
    for card in cards {
      if let hash = card.digest {
        map[hash] = try store.photo(id: card.id, digest: hash)
      }
      if let hash = card.pending?.conflict?.digest {
        map[hash] = try store.photo(id: card.id, digest: hash)
      }
    }
    images = map
  }
  private func forget() throws {
    try vault.clear()
    credential = nil
    sync = nil
    account = nil
    cards = []
    images = [:]
    paused = false
    lastSync = nil
    selectedTab = 0
    timer?.cancel()
  }

  func fetchInvitations() async {
    guard !busy && account == nil else { return }
    busy = true
    defer { busy = false }
    do {
      invitations = try await client.invitations()
      connection = .online
    } catch {
      connection = .offline
      message = "The local API is offline. Start the Worker, then retry."
    }
  }

  func signIn(_ invited: Invitation) async {
    guard !busy && account == nil else { return }
    message = nil
    busy = true
    signingIn = invited.id
    defer { signingIn = nil }
    do {
      // Do not rely on an expired ticket from a long-open login screen.
      let available = try await client.invitations()
      guard let offer = available.first(where: { $0.profile == invited.profile }) else {
        throw FieldError.expired
      }
      let session = try await client.login(offer)
      try activate(session)
      busy = false
      await refresh()
    } catch {
      busy = false
      message = Self.explain(error)
    }
  }

  func signOut() async {
    guard let credential, !busy else { return }
    busy = true
    defer { busy = false }
    var revoked = false
    if !paused {
      do {
        try await client.logout(credential.token)
        revoked = true
      } catch FieldError.expired { revoked = true } catch {}
    }
    do {
      try forget()
      busy = false
      message =
        revoked ? nil : "Signed out locally. The offline server session expires automatically."
      await fetchInvitations()
    } catch { message = Self.explain(error) }
  }

  func pause(_ value: Bool) async {
    guard !busy else { return }
    paused = value
    timer?.cancel()
    if value { connection = .paused } else { await refresh() }
  }
  private func schedule() {
    timer?.cancel()
    guard active, account != nil, !paused else { return }
    let seconds: Double = failures == 0 ? 18 : min(18, pow(2, Double(min(failures, 5))))
    timer = Task { [weak self] in
      do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
      guard !Task.isCancelled, let self, self.active else { return }
      await self.refresh()
    }
  }
  func refresh() async {
    guard !paused, active else { return }
    guard let sync, let credential else {
      if !busy { await fetchInvitations() }
      return
    }
    if busy {
      followUp = true
      return
    }
    busy = true
    defer {
      busy = false
      if followUp {
        followUp = false
        Task { await refresh() }
      } else {
        schedule()
      }
    }
    if connection != .offline { connection = .syncing }
    do {
      let report = try await sync.run(credential)
      try reloadLocal()
      failures = 0
      lastSync = Date()
      connection = .online
      offlineSince = nil
      if report.missingImages > 0 {
        message = "Some photos could not be verified. Another attempt will run automatically."
      } else if report.rejected > 0 {
        message = "A report needs review in the outbox."
      } else {
        message = nil
      }
    } catch FieldError.expired {
      do {
        try forget()
        message = "Session expired. Sign in with the same profile to continue."
      } catch { message = Self.explain(error) }
      followUp = true
    } catch {
      failures += 1
      do { try reloadLocal() } catch { message = Self.explain(error) }
      if error as? FieldError == .offline {
        connection = .offline
        if offlineSince == nil { offlineSince = Date() }
      } else {
        connection = .unavailable
        message = Self.explain(error)
      }
    }
  }
  func save(_ row: Inspection, result: Finding, reading: Int, note: String, image: Data?) throws {
    guard let store = sync?.store else { throw FieldError.expired }
    let photo = try image.map(Photograph.init)
    let edit = try Edit(inspection: row, result: result, reading: reading, note: note, photo: photo)
    try store.enqueue(id: row.id, edit: edit)
    try reloadLocal()
    Task { await refresh() }
  }
  func resolve(_ pending: Pending, choice: Resolution) throws {
    guard let store = sync?.store else { throw FieldError.expired }
    try store.resolve(pending, choosing: choice)
    try reloadLocal()
    Task { await refresh() }
  }
  func discardRejected(_ pending: Pending) throws {
    guard let store = sync?.store else { throw FieldError.expired }
    try store.discardBlocked(pending)
    try reloadLocal()
  }

  static func explain(_ error: Error) -> String {
    guard let value = error as? FieldError else {
      return "Could not complete the local operation. Try again."
    }
    switch value {
    case .offline: return "Cannot reach the local service. Your saved work remains on this device."
    case .busy: return "A sync is already in progress."
    case .expired: return "Sign in again with the same demo profile."
    case .localStorage: return "Protected storage is unavailable. Unlock this device and retry."
    case .changed: return "The inspection changed. Open it again before continuing."
    case .unreadable: return "The response did not match the saved information."
    case .unavailable: return "The Worker could not complete this request. We’ll retry."
    case .invalid(let reason):
      switch reason {
      case "attention_required": return "An out-of-range reading must be marked for attention."
      case "image_size": return "Retake the sample photo at a smaller size."
      case "invalid_note": return "Add a note between 3 and 480 characters."
      default: return "Check the reading, note and image before saving."
      }
    }
  }
}
