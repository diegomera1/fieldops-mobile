# Simulator and service verification

All data belongs to the synthetic demo. Hardware used for the development environment was Apple silicon on macOS. The iPhone 17 Pro was a simulator running iOS 27.3 with Xcode 27.3 and Swift 6.4.4. Node 24.22.3 and Wrangler 4.177.0 ran the loopback Worker.

## Recorded sequence

The [trace](../results/offline-session.json) contains observed relative offsets, API status codes and capture markers from the recorded test, without tickets, session values or device identifiers. The presentation video combines two simulator captures, omitting the operating-system launcher during relaunch. The screenshots are native XCUITest attachments.

| Step | What was verified |
| --- | --- |
| [Sign-in](images/login.png) and [route](images/route.png) | A fictional profile obtained its four assignments |
| [Capture](images/camera.png) and [save](images/draft.png) | The simulator’s test connection was closed before recording 50 psi and attaching a synthetic JPEG |
| [Offline](images/offline.png) and [relaunch](images/reopened.png) | The original process was terminated. Its replacement restored the session, note, image and operation from local storage |
| [Conflict](images/conflict.png) | A second profile saved 48 psi as revision 2. The restored channel returned HTTP 409 to the first profile’s original request |
| [Comparison](images/compare.png) | Both revisions and notes were visible before any override. The inspector explicitly chose the local report |
| [Confirmed](images/complete.png) and [evidence](images/evidence.png) | The operation succeeded as revision 3, the outbox cleared and the photo was still accessible |

## Test gates

| Suite | Result | Scope |
| --- | ---: | --- |
| Swift Testing | 10 passed | Durable queue, lost acknowledgements, stale and updated conflicts, account isolation, image recovery, invalid data and origin restrictions |
| Vitest | 5 passed | Input policy, JPEG validation, digest checks and nine OpenAPI operations |
| Playwright HTTP | 6 passed | D1 migrations, one-time login, revocation, team denials, exact R2 bytes, replays, concurrent writes and image retention |
| XCUITest | 5 passed | Offline photo and restart, lost reply, sign-out with pending work, accessibility and changed-reading photo protection |

A fresh Git archive was installed and tested using a newly created simulator and its own Worker. The Xcode result summary confirmed five tests, zero failures and no skips. FieldOps isolates two teams and allows the nominated demonstration inspectors to edit only their team’s tasks.

The native [accessibility audit](https://developer.apple.com/documentation/xcuiautomation/xcuiapplication) exercised sign-in, the route and the inspection form. An early failure identified low contrast and another found a small touch target. Both were addressed. The taller form with an existing photo also exposed an unreliable keyboard tap during scrolling. The final test waits for the complete field to settle in the viewport, requires visible focus, enters a digit, confirms saving is disabled, removes the mismatched photo and verifies that the note survived.

A lost-response test drops the connection only after the Worker has returned success. The retry must not advance the revision a second time. Another test signs out while offline, confirms the other team cannot see the pending change, then returns to the original account and delivers it.

Type checks, Biome, Swift formatting, the local bundle and Xcode simulator builds succeeded. npm audit and OSV returned no known findings at check time across the 192 locked npm coordinates queried. The Swift implementation uses Apple frameworks and the system SQLite library.

## Compiling the sign-in view on different Xcode versions

The [first GitHub Actions run](https://github.com/diegomera1/fieldops-mobile/actions/runs/53187637512) passed the service and core checks. On Xcode 26.6 the compiler could not type-check the nested SwiftUI sign-in button within its time budget. The same expression had built locally. The failure happened before the simulator tests could run.

The fix separates the asynchronous action in `InvitationButton` from the layout in `ProfileCard`. The parent still owns the session and invitation list. The route helper in the UI suite also checks the accessible name of the synthetic inspector button before tapping it. Reproduce with `npm run test:ios` after setup and compare the [latest workflow results](https://github.com/diegomera1/fieldops-mobile/actions/workflows/ci.yml).

## Keeping the demo notice readable

The [next hosted run](https://github.com/diegomera1/fieldops-mobile/actions/runs/53190855385/attempts/2) compiled the app. Four device-interface tests passed, including the offline conflict and lost-response cases. The native accessibility audit reported a contrast failure at “Simulated equipment and readings”. The original screenshot showed that text at the edge of the floating tab bar.

The notice now appears on the dark route summary above the location, using the same high-contrast accent as the progress display. Its text can wrap. The UI test verifies its accessible label and that it is fully in the window and above both the route title and tab control. The three native accessibility audits still run with all checks enabled.

The [new route screenshot](images/route.png) came from the simulator run after this change. The original video and timing trace predate the placement fix. A fresh local checkout passed all 26 tests, including the five UI tests with zero failures. The hosted workflow reports its own outcome against the public commit.

## Checking a smaller display

The iPhone SE (3rd generation) exposed two additional problems in dark mode. The native audit flagged the profile prompt as clipped and a task location lost contrast at the bottom of the screen. Extra bottom padding by itself still left an incomplete card. A first compact layout also failed the Dynamic Type check when different copies of the labels switched places.

The compact route omits a decorative icon on short screens. `AnyLayout` keeps one location and one status per task while moving the status below the location at larger text sizes. A regression check scrolls to the last inspection if the tab bar would cover it. The native checks run without ignoring any issue category.

On the larger simulator a scaled layout threshold caused a separate Dynamic Type failure on the route name. Increasing the system font size could switch the title to a smaller style. The viewport height now controls the header arrangement independently. The selected text style still scales with the user's preference.

[See the compact route in dark mode](images/route-compact.png). Reproduce it with `npm run test:ios -- --compact-dark` on a Mac with a compatible runtime. All five UI tests passed on the simulated SE with iOS 27.3. Repeating the same tests on another screen does not change the 26-test total.

## Hosted execution

Two hosted attempts did not receive an ARM64 runner within the queue window. One of them was [this check](https://github.com/diegomera1/fieldops-mobile/actions/runs/53196617446). No tests ran in that attempt. The workflow now targets the [standard macOS 26 Intel image](https://github.com/actions/runner-images/blob/main/images/macos/macos-26-Readme.md) by default. It can use the standard ARM64 image on manual dispatch. The two choices run identical steps.

## Remaining limits

The measurements establish local behavior. They do not cover real cellular handovers, a physical camera, device-lock recovery, background synchronization, a live identity provider, a cloud deployment or App Store distribution. Manual VoiceOver testing by a user is still valuable. The reviewer’s personal study and approval are separate from these technical checks.

The UI suite passed again on a second temporary simulator after moving keyboard dismissal beside the inputs. The prior keyboard layout warning no longer appeared. Xcode noted that App Intents metadata extraction was skipped, as this app has no App Intents dependency. The interactive launcher was started twice in headless verification mode, using the same dedicated demo device and loading synthetic login offers both times. Stopping it released the HTTP port and left the reusable demo simulator shut down.
