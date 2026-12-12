#!/bin/bash
set -euo pipefail

cd "$(dirname "$0")/.."

: "${RELEASE_DIR:?Set RELEASE_DIR to an absolute scratch directory}"
[[ "$RELEASE_DIR" == /* ]]
action=${1:?Expected build or upload}
platform=${2:?Expected iOS or macOS}
case "$platform" in
  iOS) category=() ;;
  macOS) category=(INFOPLIST_KEY_LSApplicationCategoryType=public.app-category.productivity) ;;
  *) echo "Unsupported platform: $platform" >&2; exit 1 ;;
esac

auth=(-allowProvisioningUpdates)
if [[ "${GITHUB_ACTIONS:-}" == true || "$action" == upload ]]; then
  auth+=(
    -authenticationKeyPath "${ASC_KEY_PATH:?Missing App Store Connect key path}"
    -authenticationKeyID "${ASC_KEY_ID:?Missing App Store Connect key ID}"
    -authenticationKeyIssuerID "${ASC_ISSUER_ID:?Missing App Store Connect issuer ID}"
  )
fi

archive="$RELEASE_DIR/$platform.xcarchive"
options=scripts/testflight-export.plist
case "$action" in
  build)
    xcodebuild -project apple/Yishi.xcodeproj -scheme Yishi -configuration Release \
      -destination "generic/platform=$platform" -archivePath "$archive" \
      -derivedDataPath "$RELEASE_DIR/DerivedData-$platform" "${auth[@]}" \
      DEVELOPMENT_TEAM=926CZZBG77 CODE_SIGN_STYLE=Automatic \
      MARKETING_VERSION="${MARKETING_VERSION:?Missing marketing version}" \
      CURRENT_PROJECT_VERSION="${BUILD_NUMBER:?Missing build number}" \
      INFOPLIST_KEY_ITSAppUsesNonExemptEncryption=NO ${category[@]+"${category[@]}"} archive
    ;;
  upload)
    # Match Xcode's manual upload so it sends the internal-testing designation.
    options="$RELEASE_DIR/testflight-upload.plist"
    cp scripts/testflight-export.plist "$options"
    /usr/libexec/PlistBuddy -c 'Set :destination upload' "$options"
    ;;
  *) echo "Unsupported action: $action" >&2; exit 1 ;;
esac

xcodebuild -exportArchive -archivePath "$archive" \
  -exportPath "$RELEASE_DIR/$action-$platform" -exportOptionsPlist "$options" "${auth[@]}"
