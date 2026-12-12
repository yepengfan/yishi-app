# TestFlight releases

Pushing a version tag such as `v0.1.6` starts the **TestFlight** workflow. It verifies that the tagged commit is on `origin/main` before entering the `testflight` environment. It archives and exports iOS and macOS with Xcode 27.2 (27B52), uploads both as internal TestFlight builds, and waits up to 45 minutes for App Store Connect to report processing results. Both builds share the tag's marketing version and a UTC build number in `YYYYMMDDHHMM` format. The first upload requires a timestamp greater than `202612121511`, the last manual build. [GitHub runner image inventory](https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md)

## One-time owner setup

1. In repository **Settings > Environments**, create `testflight`. Under **Deployment branches and tags**, choose **Selected branches and tags**. Add a **Branch** rule for `main` and a **Tag** rule for `v*`. Add `yepengfan` as the required reviewer, leave **Prevent self-review** off so the owner can approve their own releases, and disable administrator bypass of deployment protection rules. The owner approves the TestFlight job before it receives any Apple credentials. [GitHub environment settings](https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments)
2. In **Settings > Rules > Rulesets**, create a **New tag ruleset** named `TestFlight release tags`. Set enforcement to **Active**. Under **Target tags**, include matching pattern `v*` (`refs/tags/v*` in the API), with no exclusions. Enable **Restrict creations**, **Restrict updates**, and **Restrict deletions**. Add two bypass actors with **Always allow** mode. Select **Repository admin** for `yepengfan`, currently the sole admin on this personal repository, and the installed **yepengfan** GitHub App whose bot login is `yepengfan[bot]`. Keep repository admin access limited to the owner for this rule. The shared ruleset templates cover branch protection and required CI, so the owner creates this tag rule in GitHub. [GitHub tag rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository)
3. Sign in to App Store Connect as the Account Holder for team `926CZZBG77`. Under **Users and Access > Integrations > App Store Connect API**, request API access if it has never been enabled. In **Team Keys**, create a key named, for example, `Yishi TestFlight GitHub Actions`, with **Admin** access. Admin is the lowest team-key role with cloud distribution signing by default. Apple offers Developer cloud-signing access through a separate permission for human accounts. An individual key cannot use the provisioning endpoints. Team keys can access all apps on the team. Record the Key ID and Issuer ID and download the `.p8` once. [Apple team API keys](https://developer.apple.com/documentation/appstoreconnectapi/creating-api-keys-for-app-store-connect-api), [Apple cloud signing](https://developer.apple.com/videos/play/wwdc2021/10204/)
4. Run the following as the owner. The first two commands prompt for the IDs. Replace the example file path with the downloaded key file. Keep all three secrets in `testflight` only. Xcode uses Apple cloud-managed signing with this key, and the signed packages use the production CloudKit container.

   ```sh
   gh secret set ASC_KEY_ID --env testflight --repo yepengfan/yishi-app
   gh secret set ASC_ISSUER_ID --env testflight --repo yepengfan/yishi-app
   gh secret set ASC_PRIVATE_KEY --env testflight --repo yepengfan/yishi-app < /path/to/AuthKey_KEYID.p8
   ```

## Run a dry run

After the workflow is on `main` and the environment is configured, open **Actions > TestFlight > Run workflow**, select `main` and leave **Archive and export both platforms without uploading** enabled. Approve the environment deployment. The job uses the project's Release marketing version and a UTC timestamp, and signs and exports both packages. Its summary shows both upload steps skipped.

```sh
gh workflow run release.yml --ref main -f dry_run=true --repo yepengfan/yishi-app
```

For a local archive and export with an existing signed-in Xcode account, run these commands from the repository root. Use Xcode 27.2 and pick an appropriate version and build number.

```sh
export RELEASE_DIR="$(mktemp -d)"
export MARKETING_VERSION=0.1.6 BUILD_NUMBER="$(date -u +%Y%m%d%H%M)"
bash scripts/testflight.sh build iOS
bash scripts/testflight.sh build macOS
```

## Cut a release

After CI passes on the commit you want to release, change the example version and push an annotated tag from `origin/main`.

```sh
git fetch origin main
git tag -a v0.1.6 origin/main -m 'Release 0.1.6'
git push origin refs/tags/v0.1.6
```

Approve the `testflight` job in GitHub Actions. Check its summary for the version, build number, commit and both processing results. A successful upload can precede a processing failure. Inspect both platforms in App Store Connect if the run fails or times out. If the tag points to the intended commit and the issue is transient, rerun the workflow after the UTC minute advances to produce a new build number. If the fix needs a code change, land it on `main` and use a new version tag.
