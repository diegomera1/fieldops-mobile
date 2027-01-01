# Changelog

## Unreleased

Moved the synthetic-data disclaimer from the end of the route to the dark route header. The accessibility test now checks the complete disclaimer, its bounds and its position before running the native audit. Allowed extra time for a cold hosted iOS build.

Split the SwiftUI sign-in controls into smaller views to fix a compiler timeout on Xcode 26.6. The simulator suite now verifies the profile button's accessible name as well as its behavior.

Added synthetic login, a SwiftUI inspection route, Keychain access, a profile-scoped SQLite outbox, test image capture, Hono, D1 and R2 bindings, replay-safe acknowledgements, manual conflict decisions and local simulator integration tests. Added a guard against attaching a previous photo to a changed value.

Development identifiers are for local builds only. No release or hosted deployment is implied.
