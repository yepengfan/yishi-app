#!/usr/bin/env bash
# Makes sure the selected Xcode can compile Metal shaders. The replay room's shader is built with the app,
# and Apple ships the compiler as a separate component that a runner image can lack.
#
# The download is not pinned to the Xcode build: Apple stops serving a toolchain build once a newer Xcode
# ships, so the selected Xcode takes the toolchain Apple serves for it. scripts/check_metal_build.py then
# proves from the build log which toolchain compiled the shader.
set -euo pipefail

xcodebuild -version
installed() { xcodebuild -showComponent MetalToolchain 2>&1 || true; }

SECONDS=0
if grep -q '^Status: installed$' <<< "$(installed)"; then
  echo "The Metal toolchain is already installed."
else
  echo "Downloading the Metal toolchain."
  xcodebuild -downloadComponent MetalToolchain
  grep -q '^Status: installed$' <<< "$(installed)" || {
    echo "::error::The Metal toolchain is still missing after the download."
    installed
    exit 1
  }
fi
installed
xcrun metal --version
echo "Metal toolchain ready after ${SECONDS}s."
