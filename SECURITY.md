# Security policy for FieldOps Mobile

This repository is intended for source review and isolated demonstrations. Run it on loopback. Never expose the demo server or its sample accounts to the internet. Use only local, synthetic fixtures. Do not paste credentials or real records into issues, logs, screenshots or pull requests. Keep local settings and generated data out of Git.

## Trust boundary

The API listens only on loopback and rejects browser origins. Anyone with direct loopback access can request a fictional profile, so these tickets cannot authenticate a real operator. Do not expose this port through a tunnel. Ticket and bearer values are stored as hashes server-side. Session credentials are stored in the iOS Keychain. The simulator generates a gauge and never needs a gallery or physical camera. Only use synthetic data and authorized test equipment. No person, address, customer record or production asset belongs in a demo image. Only the active team and current image digest are eligible for download. The local test bridge exists solely for isolated simulator tests.

## Reporting

Report concerns privately to the repository owner through an established private channel. If GitHub private vulnerability reporting is available, use it. Include the affected commit, expected and observed behavior, and a minimal synthetic regression case. Do not test anyone else’s service. If credentials are ever disclosed, notify their owner privately and arrange revocation before any cleanup.

Only the current development branch is maintained. Review security advisories and rerun negative cases before any release.
