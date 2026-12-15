#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
configuration="${1:-release}"
architecture="${2:-native}"
identity="${SIGNING_IDENTITY:--}"
output_directory="${APP_OUTPUT_DIR:-$PWD/.build}"
case "$architecture" in
  native) architectures=("$(uname -m)") ;;
  universal) architectures=(arm64 x86_64) ;;
  arm64|x86_64) architectures=("$architecture") ;;
  *) print -u2 'Architecture must be native, universal, arm64 or x86_64'; exit 1 ;;
esac
binaries=()
for architecture in "${architectures[@]}"; do
  swift build -c "$configuration" --arch "$architecture"
  bin_path="$(swift build -c "$configuration" --arch "$architecture" --show-bin-path)"
  # SwiftPM's Xcode backend can reuse the same product path between architectures.
  # Preserve each slice before the following build replaces that product.
  slice_directory="$PWD/.build/packaging/$configuration/$architecture"
  mkdir -p "$slice_directory"
  cp "$bin_path/Whoosh" "$slice_directory/Whoosh"
  xcrun lipo "$slice_directory/Whoosh" -verify_arch "$architecture"
  binaries+=("$slice_directory/Whoosh")
done
swiftc Sources/WhooshCore/WindMark.swift scripts/draw-icon.swift -o .build/draw-icon
.build/draw-icon Resources/AppIcon.iconset
iconutil -c icns Resources/AppIcon.iconset -o Resources/AppIcon.icns
app="$output_directory/Whoosh.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
if (( ${#binaries[@]} == 1 )); then
  cp "${binaries[1]}" "$app/Contents/MacOS/Whoosh"
else
  xcrun lipo -create "${binaries[@]}" -output "$app/Contents/MacOS/Whoosh"
fi
cp Resources/Info.plist "$app/Contents/Info.plist"
if [[ -f Resources/AppIcon.icns ]]; then cp Resources/AppIcon.icns "$app/Contents/Resources/"; fi
mkdir -p "$app/Contents/Resources/Licenses"
cp LICENSE THIRD_PARTY_NOTICES.md "$app/Contents/Resources/Licenses/"
cp Resources/ThirdParty/* "$app/Contents/Resources/Licenses/"
if [[ "$identity" == '-' ]]; then
  codesign --force --sign - "$app"
else
  codesign --force --options runtime --timestamp --sign "$identity" "$app"
fi
codesign --verify --deep --strict --all-architectures "$app"
for architecture in "${architectures[@]}"; do
  xcrun lipo -verify_arch "$architecture" "$app/Contents/MacOS/Whoosh"
done
print -r -- "$app"
