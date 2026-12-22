#!/usr/bin/env bash
# Makes sure the selected Xcode can compile Metal shaders. The replay room's shader is built with the app,
# and Apple ships the compiler as a separate component that a runner image can lack.
set -euo pipefail

build=$(xcodebuild -version | awk '/^Build version/ { print $3 }')
[[ -n "$build" ]] || { echo "::error::Cannot read the selected Xcode's build version."; exit 1; }

component() { xcodebuild -showComponent MetalToolchain -buildVersion "$build" 2>&1 || true; }

SECONDS=0
if grep -q '^Status: installed$' <<< "$(component)"; then
  echo "Metal toolchain $build is already installed."
else
  # Pinned to the selected Xcode, so a newer toolchain never changes a build on its own.
  echo "Downloading Metal toolchain $build."
  xcodebuild -downloadComponent MetalToolchain -buildVersion "$build"
  grep -q '^Status: installed$' <<< "$(component)" || {
    echo "::error::Metal toolchain $build is still missing after the download."
    component
    exit 1
  }
fi
xcrun metal --version
echo "Metal toolchain ready after ${SECONDS}s."
