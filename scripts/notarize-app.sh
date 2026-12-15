#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
app="${1:-$PWD/dist/Whoosh.app}"
profile="${APPLE_NOTARY_KEYCHAIN_PROFILE:-}"
if [[ -n "$profile" ]]; then
  authentication=(--keychain-profile "$profile")
elif [[ -n "${APPLE_NOTARY_KEY_PATH:-}" && -n "${APPLE_NOTARY_KEY_ID:-}" && -n "${APPLE_NOTARY_ISSUER_ID:-}" ]]; then
  authentication=(--key "$APPLE_NOTARY_KEY_PATH" --key-id "$APPLE_NOTARY_KEY_ID" --issuer "$APPLE_NOTARY_ISSUER_ID")
else
  print -u2 'Set APPLE_NOTARY_KEYCHAIN_PROFILE, or APPLE_NOTARY_KEY_PATH / KEY_ID / ISSUER_ID.'
  exit 1
fi
codesign --verify --deep --strict --all-architectures "$app"
signature="$(codesign -dv --verbose=2 "$app" 2>&1)"
[[ "$signature" == *'Authority=Developer ID Application:'* ]] || { print -u2 'Developer ID Application signature required'; exit 1; }
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")"
output_directory="${app:h}"
submission="$output_directory/Whoosh-notarization.zip"
ditto -c -k --keepParent "$app" "$submission"
xcrun notarytool submit "$submission" "${authentication[@]}" --wait --timeout 15m --output-format json > "$output_directory/notarization.json"
python3 - "$output_directory/notarization.json" <<'PY'
import json,sys
result=json.load(open(sys.argv[1]))
print('Notarization:',result.get('status'),'submission:',result.get('id'))
if result.get('status')!='Accepted':
    raise SystemExit('Not accepted; inspect the submission log before distributing.')
PY
xcrun stapler staple "$app"
xcrun stapler validate "$app"
codesign --verify --deep --strict --all-architectures "$app"
spctl --assess --type execute --verbose=2 "$app"
artifact="$output_directory/Whoosh-$version-universal.zip"
ditto -c -k --keepParent "$app" "$artifact"
shasum -a 256 "$artifact"
print -r -- "$artifact"
