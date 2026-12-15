Cut taglines, helper text and secondary labels. If a screen needs them to make sense, fix the layout.

Make the best decision that will elevate all three: the user experience (UX), developer experience (DX), and agent experience (AX) always, without breaking anything.

Use native AppKit/SwiftUI controls, semantic colors and inherited system appearance. Preserve the compact menu bar layout and accessibility identifiers.

Use `swift test` for offline checks. Audio/network tests are opt-in; use generic test sentences and preserve system volume and mute settings. `scripts/test-intel.sh` runs cross-built XCTest bundles under Rosetta on Apple Silicon.

Keep SwiftEdgeTTS as the pinned remote dependency. Developer ID signing is configured through SIGNING_IDENTITY; notarization uses environment variables or a Keychain profile. Never commit private keys, certificates with private keys, credentials, dist, or local reports.

Ship matching source and third-party license materials alongside any binary release. See docs/DISTRIBUTION.md.

Use a GitHub noreply email for commits and tags. Keep local home-directory paths out of release binaries and source archives.
