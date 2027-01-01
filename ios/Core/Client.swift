import Foundation

private struct Options: Decodable { let profiles: [Invitation] }
private struct Ticket: Encodable {
  let id: String
  let ticket: String
}
private struct Problem: Decodable {
  let error: String
  let current: Inspection?
}

private final class NoRedirects: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

struct Client: FieldService {
  private let base: URL
  private let network: URLSession

  init(port: Int = 6218) throws {
    guard [6218, 6418, 6518].contains(port), let url = URL(string: "http://127.0.0.1:\(port)/api/")
    else {
      throw FieldError.invalid("unknown_origin")
    }
    base = url
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = nil
    config.httpCookieStorage = nil
    config.urlCredentialStorage = nil
    config.requestCachePolicy = .reloadIgnoringLocalCacheData
    config.timeoutIntervalForRequest = 5
    config.timeoutIntervalForResource = 10
    config.waitsForConnectivity = false
    network = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
  }

  private func fetch(
    _ components: [String], method: String = "GET", token: String? = nil, body: Data? = nil
  ) async throws -> (Data, Int) {
    var url = base
    for piece in components {
      guard !piece.isEmpty && !piece.contains("/") && !piece.contains(".") else {
        throw FieldError.invalid("path")
      }
      url.appendPathComponent(piece)
    }
    var request = URLRequest(url: url)
    request.httpMethod = method
    request.httpBody = body
    request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
    if let token { request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization") }
    if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
    let data: Data
    let response: URLResponse
    do { (data, response) = try await network.data(for: request) } catch is CancellationError {
      throw CancellationError()
    } catch { throw FieldError.offline }
    guard let http = response as? HTTPURLResponse, data.count <= 1_048_576 else {
      throw FieldError.unreadable
    }
    if http.statusCode == 401 { throw FieldError.expired }
    if http.statusCode >= 500 { throw FieldError.unavailable }
    return (data, http.statusCode)
  }

  private func parse<T: Decodable>(_ type: T.Type, _ data: Data) throws -> T {
    do { return try JSONDecoder().decode(type, from: data) } catch { throw FieldError.unreadable }
  }

  func invitations() async throws -> [Invitation] {
    let (data, status) = try await fetch(["profiles"])
    guard status == 200 else { throw FieldError.unavailable }
    return try parse(Options.self, data).profiles
  }

  func login(_ selected: Invitation) async throws -> Credential {
    let body = try JSONEncoder().encode(Ticket(id: selected.id, ticket: selected.ticket))
    let (data, status) = try await fetch(["session"], method: "POST", body: body)
    guard status == 201 else { throw FieldError.expired }
    let access = try parse(Credential.self, data)
    guard access.isValid, access.profile == selected.profile else { throw FieldError.unreadable }
    return access
  }

  func logout(_ token: String) async throws {
    let (_, status) = try await fetch(["session"], method: "DELETE", token: token)
    guard status == 204 else { throw FieldError.unavailable }
  }
  func route(token: String) async throws -> RoutePayload {
    let (data, status) = try await fetch(["tasks"], token: token)
    guard status == 200 else { throw FieldError.unavailable }
    let payload = try parse(RoutePayload.self, data)
    guard payload.tasks.allSatisfy(\.isSane) else { throw FieldError.unreadable }
    return payload
  }
  func submit(id: String, edit: Edit, token: String) async throws -> Delivery {
    let packet = try JSONEncoder().encode(edit)
    let (data, status) = try await fetch(["tasks", id], method: "PUT", token: token, body: packet)
    if status == 200 {
      let result = try parse(Accepted.self, data)
      guard result.task.isSane, result.task.id == id else { throw FieldError.unreadable }
      return .accepted(result)
    }
    let p = try parse(Problem.self, data)
    if status == 409, p.error == "version_conflict", let current = p.current, current.id == id,
      current.isSane
    {
      return .conflict(current)
    }
    throw FieldError.invalid(p.error)
  }
  func photo(id: String, digest: String, token: String) async throws -> Data {
    let (data, status) = try await fetch(["tasks", id, "photo", digest], token: token)
    guard status == 200, data.count <= Photograph.maximum, Photograph.hash(data) == digest else {
      throw FieldError.unreadable
    }
    return data
  }
}
