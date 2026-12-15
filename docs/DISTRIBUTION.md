# Distribution

Whoosh targets macOS 13 or later. `scripts/build-app.sh release universal` builds arm64 and x86_64 slices and merges them into one app. Native developer builds remain available with `scripts/build-app.sh release`.

SwiftEdgeTTS 1.4.0 is fetched from GitHub and locked to the revision in Package.resolved. No sibling project is needed.

## Developer ID

```sh
SIGNING_IDENTITY='Developer ID Application: Your Company (TEAMID)' \
APP_OUTPUT_DIR="$PWD/dist" zsh scripts/build-app.sh release universal
```

Non-ad-hoc signing enables Hardened Runtime and a secure timestamp. The script validates the signature and each architecture. No private signing material belongs in this repository.

## Notarization

Set APPLE_NOTARY_KEYCHAIN_PROFILE to an existing notarytool profile. Alternatively set APPLE_NOTARY_KEY_PATH, APPLE_NOTARY_KEY_ID and APPLE_NOTARY_ISSUER_ID to your own App Store Connect API credentials. Credentials are read locally by Apple's tools.

```sh
APPLE_NOTARY_KEYCHAIN_PROFILE=your-profile zsh scripts/notarize-app.sh
```

The script submits a ZIP, requires Apple's Accepted result, staples and verifies the ticket, performs Gatekeeper assessment, then makes the final ZIP. A Developer ID signature alone is not notarization. Never publish the intermediate notarization ZIP or describe an unaccepted submission as notarized.

## Corresponding source and licenses

The app bundles Whoosh's notices and the dependency's MIT, LGPL-3.0, GPL-3.0 and attribution texts. The LGPL component remains under its original license; Whoosh's original code remains MIT. Notices alone do not replace source/relinking obligations.

Commit the complete source and run `zsh scripts/package-source.sh`. The resulting archive contains this app and the exact SwiftEdgeTTS source, including build assets, licenses and instructions for rebuilding with a modified local dependency. Supply this archive alongside a binary release, not just a link to whichever version main contains later. Building a modified copy can use an ad-hoc signature or the recipient's own signing identity; the original Developer ID private key is not required.

This is a source/build provision for redistribution, not a claim that all possible distribution channels have identical licensing requirements. Mac App Store packaging requires separate sandbox, signing, privacy and license review.

## Online service

Submitted text goes directly to Microsoft's Edge read-aloud endpoint. The code license does not grant permission to use that service, guarantee its availability, or grant rights to the submitted text. Do not describe the service as an officially supported public API, promise unlimited access, or imply Microsoft endorsement.

The public Edge feature documentation does not establish a third-party client authorization. [A Microsoft Q&A response](https://learn.microsoft.com/en-us/answers/questions/5925556/commercial-use-of-edge-read-aloud-voices-via-edge?page=0) also expressly avoids a binding licensing interpretation. This question remains unresolved by this project's technical validation. Resolve applicable service-use permissions before treating binary distribution or commercialization as cleared.

## Verification

```sh
swift test
WHOOSH_PLAYBACK_TESTS=1 WHOOSH_LIVE_TESTS=1 swift test --arch arm64
WHOOSH_PLAYBACK_TESTS=1 zsh scripts/test-intel.sh
```

Rosetta tests exercise the Intel slice on Apple Silicon; they do not replace testing on a physical Intel Mac. Keep signing identities, notarization submissions and local validation logs outside source control.
