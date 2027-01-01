# Synchronization contract

The [HTTP schema](../contract/openapi.json) covers all nine operations. The API requires a loopback hostname, rejects browser-origin requests and never accepts a team from the update body. A demo login offer is valid for two minutes and can be redeemed once. Bearer sessions last eight hours. Online sign-out revokes the session, while offline sign-out removes local credentials and leaves remote expiry to the server. Pending work remains private to its profile in this local UI.

```mermaid
sequenceDiagram
  actor A as Inspector
  participant App as SwiftUI
  participant DB as Local SQLite
  participant API as Worker
  participant D1 as D1 and R2
  A->>App: Save 50 psi and test image
  App->>DB: Commit operation k1 against v1
  App-xAPI: Connection refused
  Note over DB: Relaunch from the local outbox
  API->>D1: Teammate saves 48 psi as v2
  App->>API: Retry k1 against v1
  API-->>App: 409 and team revision v2
  App->>DB: Keep both reports
  A->>App: Compare and confirm my report
  App->>DB: Replace k1 with k2 against v2
  App->>API: Submit k2 with photo
  API->>D1: Store image, then guarded update and acknowledgement
  API-->>App: Accepted v3
  App->>DB: Validate v3 and remove pending k2 atomically
```

## Local files

- `ios/Core/Domain.swift` defines task, edit, media, conflict and acknowledgement values.
- `Database.swift` and `LocalStore.swift` create the owner record, task cache, outbox and photo table. SQLite user version 1 is the initial local schema. Unknown newer versions fail closed.
- `Synchronizer.swift` processes queued operations first and fetches the current team route afterward. A failed media download leaves the confirmed inspection intact.
- `Client.swift` uses an ephemeral URLSession with redirects disabled. Only the demo and isolated test origins are supported. Image bytes are verified before local caching.
- `ios/App/SecureAccess.swift` manages scoped Keychain data and the protected storage directory. `Workspace.swift` handles foreground scheduling, retries and current-profile transitions.
- `worker/inspections.ts` guards writes and downloads. `0001_core.sql` creates identities and inspections. `0002_acknowledgements.sql` adds immutable response snapshots.

## Failure matrix

| Event | Expected effect |
| --- | --- |
| Service disappears before save | Pending operation survives a process restart |
| Server commits and loses response | Same key returns the prior receipt, with no new revision |
| Another inspector wins | 409 with the current task, both reports available to the inspector |
| Another update occurs during comparison | Previous decision rejected, compare the latest revision again |
| Operator changes a reading after capturing evidence | Saving is disabled until the image is removed or retaken |
| Same operation ID and altered body | 409, no overwrite |
| Unavailable or changed JPEG | Refuse the image, keep the accepted task, retry separately |
| Expired credential | Reauthenticate, retaining this profile’s local edits |
| Sign out offline and select another team | The first profile’s draft is not available to the new one |

## Limits to explain

A test image is a generated dial. The [camera capture interface](https://developer.apple.com/documentation/uikit/uiimagepickercontroller) is available only on compatible physical hardware and has not been exercised. Test media is decoded and re-encoded in the app. The Worker bounds size, validates a restricted JPEG envelope, rejects EXIF and comments and verifies the digest. The byte check cannot tell whether a photographed object is genuine or whether a person appears in the pixels. Only approved synthetic records belong here.

A queue row is locked until accepted, explicitly reconciled or rejected. The small demo fetches the entire route. The fixtures have no deletion or reassignment workflow. A real system would need revocation and tombstones for cached tasks, a retention window for idempotency, and a migration strategy for pending edits across schema changes.
