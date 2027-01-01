# Contributing to FieldOps Mobile

Start with the English or Spanish README and the architecture decision records. Open a focused branch. Describe the failing case first, then implement the smallest change that fixes it. Include a negative test and a short note on the tradeoff. Keep user-facing changes keyboard accessible, verify a narrow viewport, and use fictional fixtures.

## Local gates

Use `npm ci --ignore-scripts`, `npm run setup`, `npm run lint`, `npm test` and `npm run e2e` for the service. On macOS with full Xcode run `npm run test:core` and `npm run test:ios`. The native suite creates its own temporary simulator and Worker, injects transport faults and removes only the temporary device on exit. Keep ports 6418, 6518 and 6519 available. Verify accessibility for new screens and check that photo retention matches the selected reading.

Keep lockfiles in sync. Use a separate database or local state for tests. Never run cleanup scripts against shared resources. Document any AI assistance, the code you inspected yourself, the checks you ran, and what remains unverified. Commit messages should describe an actual change. Do not publish packages, data or deployments from CI.
