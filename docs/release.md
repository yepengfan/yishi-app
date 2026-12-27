# TestFlight releases

The **TestFlight** workflow is the sole release path for iOS and macOS. After the owner agrees to the release, push an annotated `vX.Y.Z` tag on green `main` as `yepengfan[bot]`. The workflow verifies that the tagged commit is on `origin/main` and waits for the owner to approve the `testflight` environment before signing or uploading.

The workflow archives and exports both platforms with Xcode 27.2 (27B52), uploads them as internal TestFlight builds, and waits up to 45 minutes for App Store Connect processing results. Both builds use the marketing version from the tag and the same build number, a UTC timestamp in `YYYYMMDDHHMM` format. [GitHub runner image inventory](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)

Release archives use manual ad hoc signing without provisioning profiles to retain entitlements. Xcode 27.2 documents in `xcodebuild -help` under `signingStyle` that automatic distribution signing can provision profiles and cloud-managed signing certificates for a manually signed archive. Export uses the existing App Store Connect API credentials for that step. [Apple's cloud-signing walkthrough](https://developer.apple.com/videos/play/wwdc2021/10204/?time=866)

## One-time owner setup

1. In repository **Settings > Environments**, create `testflight`. Under **Deployment branches and tags**, choose **Selected branches and tags**. Add a **Branch** rule for `main` to allow dry runs and a **Tag** rule for `v*` to allow releases. Add `yepengfan` as the required reviewer, leave **Prevent self-review** off so the owner can approve their own releases, and disable administrator bypass of deployment protection rules. The owner approves the TestFlight job before it receives any Apple credentials. [GitHub environment settings](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)
2. In **Settings > Rules > Rulesets**, create a **New tag ruleset** named `TestFlight release tags`. Set enforcement to **Active**. Under **Target tags**, include matching pattern `v*` (`refs/tags/v*` in the API), with no exclusions. Enable **Restrict creations**, **Restrict updates**, and **Restrict deletions**. Add two bypass actors with **Always allow** mode. Select **Repository admin** for `yepengfan`, currently the sole admin on this personal repository, and the installed **yepengfan** GitHub App whose bot login is `yepengfan[bot]`. Keep repository admin access limited to the owner for this rule. The shared ruleset templates cover branch protection and required CI, so the owner creates this tag rule in GitHub. [GitHub tag rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository)
3. Sign in to App Store Connect as the Account Holder for team `926CZZBG77`. Under **Users and Access > Integrations > App Store Connect API**, request API access if it has never been enabled. In **Team Keys**, create a key named, for example, `Yishi TestFlight GitHub Actions`, with **Admin** access. Admin is the lowest team-key role with cloud distribution signing by default. Apple offers Developer cloud-signing access through a separate permission for human accounts. An individual key cannot use the provisioning endpoints. Team keys can access all apps on the team. Record the Key ID and Issuer ID and download the `.p8` once. [Apple team API keys](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api), [Apple cloud signing](https://developer.apple.com/videos/play/wwdc2021/10204/)
4. Run the following as the owner. The first two commands prompt for the IDs. Replace the example file path with the downloaded key file. Keep all three secrets in `testflight` only. Xcode uses Apple cloud-managed signing with this key, and the signed packages use the production CloudKit container.

   ```sh
   gh secret set ASC_KEY_ID --env testflight --repo yepengfan/yishi-app
   gh secret set ASC_ISSUER_ID --env testflight --repo yepengfan/yishi-app
   gh secret set ASC_PRIVATE_KEY --env testflight --repo yepengfan/yishi-app < /path/to/AuthKey_KEYID.p8
   ```

### App signing capabilities

In **Certificates, Identifiers & Profiles** for team `926CZZBG77`, register each iOS group under **Identifiers > App Groups**. Enable **App Groups** on both App IDs in its row and select that group on each. Register explicit App IDs if they are missing. [Register an app group](https://developer.apple.com/help/account/identifiers/register-an-app-group), [Enable app capabilities](https://developer.apple.com/help/account/identifiers/enable-app-capabilities/)

| Build | iOS App Group | App ID (`Yishi`) | Widget App ID (`YishiWidgetsExtension`) |
| --- | --- | --- | --- |
| Production | `group.com.yepengfan.yishi.shared` | `com.yepengfan.yishi` | `com.yepengfan.yishi.widgets` |
| Dev | `group.com.yepengfan.yishi.dev.shared` | `com.yepengfan.yishi.dev` | `com.yepengfan.yishi.dev.widgets` |

Enable **Time Sensitive Notifications** on the two `Yishi` App IDs. The focus and break alerts use it on iOS and macOS, and the widget App IDs stay without it. Do this before the first release that carries the entitlement: with a manually signed archive, the automatic export creates profiles but does not "modify app ID settings" (`xcodebuild -help`, `signingStyle`). [Time Sensitive notifications](https://developer.apple.com/documentation/usernotifications/unnotificationinterruptionlevel/timesensitive)

Enable **HealthKit** on the two iOS `Yishi` App IDs. Set up **Push Notifications** and **iCloud** on the main app as described in the [CloudKit release setup](cloudkit-release.md). Regenerate any provisioning profiles created before these capability changes. [Configure HealthKit access](https://developer.apple.com/documentation/xcode/configuring-healthkit-access), [Regenerate provisioning profiles](https://developer.apple.com/help/account/provisioning-profiles/edit-download-or-delete-profiles)

On macOS, the app and widget use the team-prefixed groups `926CZZBG77.com.yepengfan.yishi.shared` and `926CZZBG77.com.yepengfan.yishi.dev.shared` for Production and Dev, respectively. macOS validates these identifiers against the signing team. The macOS app's checked-in App Sandbox entitlements allow outgoing connections, calendar access, and temporary read-only access to the legacy `~/Library/Application Support/Yishi/focus-store.json` path. [macOS app group containers](https://developer.apple.com/documentation/xcode/accessing-app-group-containers), [App Sandbox](https://developer.apple.com/documentation/xcode/configuring-the-macos-app-sandbox)

## Validate signing and export

Under **Actions > TestFlight > Run workflow**, select the ref to verify and leave **Archive and export both platforms without uploading** enabled. The ref must be allowed by the `testflight` environment's deployment rules, and the owner approves the deployment. The job uses the project's Release marketing version and a UTC build number to sign and export both platforms. The summary shows both App Store Connect uploads skipped, and the job log records the exported bundles' signatures, entitlements, and build versions.

## Cut a release

1. Confirm the version with the owner, fetch `origin/main`, and verify that the exact commit to be tagged has passed CI on `main`.
2. Start a verified GitHub App session scoped to this repository for the push. Set the Git tagger identity to `yepengfan[bot]` for the tag command and substitute the approved version for `X.Y.Z`.

   ```sh
   git tag -a vX.Y.Z origin/main -m 'Release X.Y.Z'
   git push origin refs/tags/vX.Y.Z
   ```

3. The owner approves the `testflight` deployment in GitHub Actions. Check the workflow summary for the version, build number, commit, and processing results for both platforms.

A successful upload can precede a processing failure. Inspect both platforms in App Store Connect if the run fails or times out. If the tag points to the intended commit and the issue is transient, rerun the workflow after the UTC minute advances to produce a new build number. If the fix needs a code change, land it on `main` and use a new version tag.
