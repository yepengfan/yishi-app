#!/bin/bash
set -euo pipefail

action=${1:?Expected build or upload}
ref=${GITHUB_REF:-}
event=${GITHUB_EVENT_NAME:-}
if [[ "${GITHUB_ACTIONS:-}" != true ||
      "${GITHUB_WORKFLOW_REF:-}" != "yepengfan/yishi-app/.github/workflows/release.yml@$ref" ]] ||
   ! [[ ( "$event" == push && "$ref" =~ ^refs/tags/v[0-9]+\.[0-9]+\.[0-9]+$ ) ||
        ( "$action" == build && "$event" == workflow_dispatch && "${RELEASE_MODE:-}" == dry-run ) ]]; then
  echo "TestFlight commands require the GitHub Actions release workflow. Use a vX.Y.Z tag push or a build-only dry run. See docs/release.md." >&2
  exit 1
fi

cd "$(dirname "$0")/.."

: "${RELEASE_DIR:?Set RELEASE_DIR to an absolute scratch directory}"
[[ "$RELEASE_DIR" == /* ]]
platform=${2:?Expected iOS or macOS}
case "$platform" in
  iOS)
    category=()
    info_plist=Info.plist
    ;;
  macOS)
    category=(INFOPLIST_KEY_LSApplicationCategoryType=public.app-category.productivity)
    info_plist=Contents/Info.plist
    ;;
  *) echo "Unsupported platform: $platform" >&2; exit 1 ;;
esac

archive="$RELEASE_DIR/$platform.xcarchive"
options=scripts/testflight-export.plist
case "$action" in
  build)
    (
      unset ASC_KEY_PATH ASC_KEY_DIR ASC_KEY_ID ASC_ISSUER_ID
      # Sign locally and preserve entitlements for Xcode to re-sign at export.
      # Manual archive signing permits profile-free signing for restricted entitlements.
      xcodebuild -project apple/Yishi.xcodeproj -scheme Yishi -configuration Release \
        -destination "generic/platform=$platform" -archivePath "$archive" \
        -derivedDataPath "$RELEASE_DIR/DerivedData-$platform" \
        DEVELOPMENT_TEAM=926CZZBG77 CODE_SIGN_STYLE=Manual CODE_SIGNING_ALLOWED=YES \
        CODE_SIGN_IDENTITY=- AD_HOC_CODE_SIGNING_ALLOWED=YES \
        PROVISIONING_PROFILE_REQUIRED=NO PROVISIONING_PROFILE_SUPPORTED=NO \
        MARKETING_VERSION="${MARKETING_VERSION:?Missing marketing version}" \
        CURRENT_PROJECT_VERSION="${BUILD_NUMBER:?Missing build number}" \
        INFOPLIST_KEY_ITSAppUsesNonExemptEncryption=NO ${category[@]+"${category[@]}"} archive
    )
    ;;
  upload)
    # Xcode sends the internal-testing designation when it exports with destination=upload.
    options="$RELEASE_DIR/testflight-upload.plist"
    cp scripts/testflight-export.plist "$options"
    /usr/libexec/PlistBuddy -c 'Set :destination upload' "$options"
    ;;
  *) echo "Unsupported action: $action" >&2; exit 1 ;;
esac

if [[ "$action" == build && "$(/usr/libexec/PlistBuddy -c 'Print :destination' "$options")" != export ]]; then
  echo "TestFlight build requires local export." >&2
  exit 1
fi

app_path=$(/usr/libexec/PlistBuddy -c 'Print :ApplicationProperties:ApplicationPath' "$archive/Info.plist")
if ! container=$(/usr/libexec/PlistBuddy -c 'Print :YishiCloudKitContainer' "$archive/Products/$app_path/$info_plist") ||
  [[ "$container" != iCloud.com.yepengfan.yishi ]]; then
  echo "The $platform TestFlight archive must use the production Yishi CloudKit container." >&2
  exit 1
fi

if [[ "$(codesign -d --entitlements - --xml "$archive/Products/$app_path" |
        plutil -extract 'com\.apple\.developer\.usernotifications\.time-sensitive' raw -o - -)" != true ]]; then
  echo "The $platform TestFlight archive must carry the Time Sensitive Notifications entitlement." >&2
  exit 1
fi

xcodebuild -exportArchive -archivePath "$archive" \
  -exportPath "$RELEASE_DIR/$action-$platform" -exportOptionsPlist "$options" \
  -allowProvisioningUpdates \
  -authenticationKeyPath "${ASC_KEY_PATH:?Missing App Store Connect key path}" \
  -authenticationKeyID "${ASC_KEY_ID:?Missing App Store Connect key ID}" \
  -authenticationKeyIssuerID "${ASC_ISSUER_ID:?Missing App Store Connect issuer ID}"
