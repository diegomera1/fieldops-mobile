# FieldOps Mobile

**In development · Native SwiftUI client and local Worker · Simulator evidence**

[Watch the local demo · 50 s](docs/demo.mp4) · [English captions](docs/demo.en.vtt) · [Subtítulos en español](docs/demo.es.vtt)

[Español](README.es.md) · [Sync contract](docs/sync.md) · [API](contract/openapi.json) · [Recorded tests](docs/evidence.md) · [Study guide](docs/study.md)

A field inspector needs to record findings and an equipment photo in an area with unreliable coverage. A teammate may update the same assignment while the first device is offline. FieldOps stores the report on the phone, survives an app restart, compares conflicting versions and retries an interrupted operation without committing a second revision.

<p>
  <img src="docs/images/route.png" alt="Quarry Bay route with four synthetic assignments" width="224"/>
  <img src="docs/images/draft.png" alt="Pending gauge reading with a captured synthetic image" width="224"/>
  <img src="docs/images/compare.png" alt="Comparison of the local 50 psi observation and 48 psi team report" width="224"/>
</p>

## Run the demo

Use macOS with full Xcode, an installed iOS simulator runtime for iOS 17 or newer, Node 24.22.3 and npm 11. This project was tested with Xcode 27.3 and Swift 6.4.4. The Swift client has no third-party package dependencies. It requires no Apple developer account for the local simulator.

```sh
npm ci --ignore-scripts
npm run demo:ios
```

The command creates one dedicated simulator on the first launch. Its identifier stays in `.local/demo-device.json`. It applies local D1 migrations and fixtures, starts the Worker at `127.0.0.1:6218`, builds the app and launches it. Control+C stops the Worker and shuts down the dedicated simulator. Subsequent launches reuse the same device and local Worker state. Keep the project folder in place.

To work through Xcode instead, use `npm run setup` and `npm run dev`, then open `ios/FieldOps.xcodeproj`. Choose the shared FieldOps scheme and an iPhone simulator. Use only one startup method at a time.

### Manual conflict exercise

1. Sign in as Inés Vega. In **Account**, enable **Pause sync** to practice disconnection.
2. Open **Water pump** on **Route**. Choose **Use sample**, **Add test photo**, the shutter and **Use photo**. Select **Save on device**. The outbox preserves 50 psi and a generated test image.
3. From another terminal run `npm run compete`. Marco Cruz records 48 psi for the same task in the same team.
4. Resume sync, open **Outbox** and compare the reports. Choose a resolution explicitly. Applying the local report produces a new operation against the displayed revision.
5. Switch to the Pine Annex profile and confirm it has a different inspection route.

The UI test goes further. It disconnects the simulator’s actual API route, terminates the app and launches it again before restoring connectivity. That test uses isolated ports and leaves the regular demo data untouched.

## Engineering walkthrough

![What survives a network outage?](docs/decision.en.svg)

Start with the simulated inspector, make an offline edit and restart the app. After reconnecting, compare the pending and remote readings. A replay keeps the same identifier, while a conflicting edit requires an explicit decision. The evidence comes from an iOS simulator.

[Reproduce the checks](docs/evidence.md) · [Study guide](docs/study.md) · [AI assistance](docs/AI-ASSISTANCE.md)

## Architecture

```mermaid
flowchart LR
  UI[SwiftUI route and conflict screens] --> Local[(SQLite cache and outbox)]
  UI --> Photo[Normalized test JPEG]
  Photo --> Local
  Key[Keychain session] --> Client[Ephemeral URLSession]
  Local --> Sync[Foreground synchronizer]
  Sync --> Client
  Client --> Worker[Hono Worker]
  Worker --> DB[(D1 tasks and operation receipts)]
  Worker --> Media[(Private R2 binding)]
  Worker -->|409 with server version| UI
  Worker -->|verified acknowledgement| Local
```

[Architecture decision](docs/adr/001-native-client.md) · [Sequence diagram and failure cases](docs/sync.md)

## Test

```sh
npm run setup
npm run lint
npm test
npm run e2e
npm run test:core
npm run test:ios
```

The API tests need no browser window. The native suite creates and removes its own temporary simulator. Keep ports 6418, 6518 and 6519 free. Port 6418 serves a separate Worker. The relay on 6518 can disconnect the tested client or lose a response. The controller on 6519 is a loopback-only fixture for XCUITest. Never expose these ports publicly. Each run writes diagnostic files under `.local`. The test scheme is configured for a simulator, and the shared workflow performs no publishing.

### Check the compact layout

After the default suite finishes, run `npm run test:ios -- --compact-dark`. This repeats the five UI tests in dark mode on a disposable iPhone SE (3rd generation). It requires an installed iOS 17+ runtime that supports this model. If none is available, the command reports the missing prerequisite. The shared workflow uses the default simulator.

Compare the [compact dark route](docs/images/route-compact.png) with the [larger route](docs/images/route.png). Check that the profile prompt fits, the simulated-data notice appears above the route name, and the last task is reachable above the floating tabs. The compact run uses the same loopback ports as the default run, so run them one at a time.

The [workflow](.github/workflows/ci.yml) uses the standard macOS 26 Intel image for pushes and pull requests. In a manual run, select **Repeat on the standard Apple Silicon image** to compare the same tests on ARM64. Both choices run the full service, Swift and simulator checks with read-only repository permissions.

## Limits, privacy and costs

- The accounts, readings and site names are fictional. Anyone with direct loopback access can use the local picker. Real authentication, server-side device management and remote revocation are outside this lab.
- One immutable change per task can be pending. The sync loop runs while the app is active. It makes no guarantee of work in the background.
- The sample camera renders a synthetic instrument. The physical camera code path, locked-device storage behavior and real mobile connectivity were not tested. Do not submit real people, identifiers or customer information.
- Local testing used USD 0 in cloud services. A hosted version would need actual identity, HTTPS, network hardening, privacy review, retention and budget approval. Consult [Workers](https://developers.cloudflare.com/workers/platform/pricing/), [D1](https://developers.cloudflare.com/d1/platform/pricing/) and [R2](https://developers.cloudflare.com/r2/pricing/) before projecting usage.

[MIT](LICENSE) covers the original code and synthetic examples. Apple SDKs, system symbols and dependencies retain their own terms. [Security](SECURITY.md) · [Contributing](CONTRIBUTING.md) · [AI disclosure](docs/AI-ASSISTANCE.md)
