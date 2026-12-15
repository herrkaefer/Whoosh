#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
[[ -z "$(git status --porcelain)" ]] || { print -u2 'Commit the complete release source first'; exit 1; }
dependency="$PWD/.build/checkouts/SwiftEdgeTTS"
revision="$(python3 -c 'import json; print(json.load(open("Package.resolved"))["pins"][0]["state"]["revision"])')"
[[ "$(git -C "$dependency" rev-parse HEAD)" == "$revision" ]] || { print -u2 'Dependency checkout does not match Package.resolved'; exit 1; }
version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
temporary_directory="$(mktemp -d)"
trap 'rm -rf "$temporary_directory"' EXIT
mkdir -p dist "$temporary_directory/SwiftEdgeTTS"
git archive --format=tar --prefix=Whoosh/ HEAD | tar -xf - -C "$temporary_directory"
git -C "$dependency" archive --format=tar "$revision" -- \
  Package.swift Sources Tests LICENSE LICENSES README.md THIRD_PARTY_NOTICES.md CHANGELOG.md \
  | tar -xf - -C "$temporary_directory/SwiftEdgeTTS"
cat > "$temporary_directory/REBUILD.md" <<EOF
# Whoosh $version source

Whoosh revision: $(git rev-parse HEAD)
SwiftEdgeTTS revision: $revision

This archive contains the complete application and library source, licenses, assets and build scripts.
To modify/relink the library without fetching another copy, change the dependency in
Whoosh/Package.swift to .package(path: "../SwiftEdgeTTS"). Keep the remaining product declarations.
From Whoosh/, run: zsh scripts/build-app.sh release universal
This applies an ad-hoc signature. It does not require the publisher's private signing key.
You can instead set SIGNING_IDENTITY to your own identity. Preserve the license notices.
EOF
artifact="$PWD/dist/Whoosh-$version-sources.tar.gz"
COPYFILE_DISABLE=1 tar --no-xattrs --no-acls --no-fflags \
  --uid 0 --gid 0 --uname root --gname wheel \
  -czf "$artifact" -C "$temporary_directory" Whoosh SwiftEdgeTTS REBUILD.md
shasum -a 256 "$artifact"
print -r -- "$artifact"
