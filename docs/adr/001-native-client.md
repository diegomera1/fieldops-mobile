# ADR 001 · Native client and a durable local outbox

**Accepted for the local demonstration.**

## Context and choice

An inspector can lose service mid-route. The next successful connection may reveal an edit from a teammate or the acknowledgement of a request whose response was lost. A spinner with an in-memory retry cannot distinguish those outcomes after a process restart.

The initial portfolio plan listed Flutter as a candidate. This implementation uses [SwiftUI](https://developer.apple.com/documentation/swiftui) on iPhone. The available native SDK and simulator allow direct testing of App lifecycle, SQLite, Keychain, accessibility and photo handling without third-party mobile packages. The tradeoff is a single iOS implementation. Android and physical device behavior are outside the current results.

## Local commit and synchronization

SQLite keeps a cached server task, at most one immutable pending edit per task and a local photo cache. The operation UUID, base revision, edited fields and optional JPEG travel together. No success message is shown until the local transaction completes. While an acknowledgement is pending, the edit is read-only. This bounds conflict complexity at the cost of allowing one outstanding edit per task.

If a refresh updates a task while the form is open, the captured edit retains the original revision. It becomes a conflict immediately instead of overwriting the newer version. A stale choice in the comparison form also fails safely. A rejected change remains visible until the user explicitly discards it. An interrupted request keeps its original ID and fields. A deliberate rebase creates a new ID.

The application checks network changes with [NWPathMonitor](https://developer.apple.com/documentation/network/nwpathmonitor) and uses actual request results as evidence of service availability. A functioning Wi-Fi path alone does not prove the Worker is reachable. Foreground retries use increasing delays, capped at 18 seconds. There is no promise of background delivery. Reopening the app resumes from SQLite.

## Server boundary

One Hono Worker checks the bearer session and reads the team from D1. A conditional task update requires both the current team and base revision. A D1 trigger records a unique operation and an immutable acknowledgement in that same statement. Repeated keys must match the normalized payload fingerprint. An acknowledged retry returns the original snapshot even after later edits. A subsequent pull restores the latest team version.

R2 stores normalized JPEG bytes by team and digest. A photo write can succeed before D1 detects a race. This may leave an unreferenced object. Only the current object is available on the read route. The prototype retains past objects and operation snapshots. A production service would need explicit retention, deletion and audit policies. A changed measurement must supply fresh evidence or the current photo link is cleared.

## Protection and limits

[Keychain](https://developer.apple.com/documentation/security/keychain-services) holds the credential using an unlocked, device-only accessibility class. Sensitive data is kept out of defaults and URLs. The [complete file protection class](https://developer.apple.com/documentation/foundation/fileprotectiontype/complete) and backup exclusion are requested for app storage. Each account has a distinct local database with an owner check. Lock and backup behavior need physical-device testing.

A production deployment requires real identity and revocation, authenticated TLS, authorization policy, image scanning and a separate privacy review. The simulator app only addresses the local service. The team selector and short-lived tickets are intentionally synthetic.
