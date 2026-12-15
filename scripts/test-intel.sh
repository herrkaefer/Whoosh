#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
swift build --build-tests --arch x86_64
bin_path="$(swift build --arch x86_64 --show-bin-path)"
# Recent Apple Silicon SwiftPM helpers may be arm64-only. Use the universal XCTest runner.
for target in WhooshPlaybackTests WhooshCoreTests; do
  arch -x86_64 "$(xcrun --find xctest)" "$bin_path/$target.xctest"
done
