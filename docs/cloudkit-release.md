# CloudKit release setup

Signed builds select the same container in the application Info.plist and entitlements through
`YISHI_CLOUDKIT_CONTAINER`. The production app uses `iCloud.com.yepengfan.yishi` and the Dev app uses
`iCloud.com.yepengfan.yishi.dev`. The widget has its own bundle identifier and no CloudKit capability.
Debug builds use the Development environment. Release builds use Production.

## Rolling out task notes and recurrence

Update both the iPhone and Mac through TestFlight before using repeating tasks. Notes and recurrence
use optional keys in the existing Task JSON payload, so the CloudKit schema stays the same.
The previous mapper keeps unknown task keys when it updates an existing CloudKit record, even
though the older app omits them from its UI and local snapshot. If an encrypted CloudKit zone reset
causes an older app to rebuild a missing record from that snapshot, the re-created record can lose
its notes and recurrence metadata. An updated app can advance a completion uploaded with a repeat
rule still attached. Use updated builds for other changes to repeating tasks.

## Rolling out nested steps

Nested steps add one field, `queueItem` (`REFERENCE`) on the existing `TaskStep` record type, for
steps owned by a queue item. Deploy the schema below before shipping a build with queue item steps.
Notes, the parent step ID, and the queue item ID are optional keys in the existing `TaskStep` JSON
payload, and `taskID` becomes optional there. Task step records never write the new field.
The record type version is now 2, so an upgraded app refetches the zone once and picks up queue
item steps that an older build skipped. Older builds ignore queue item steps and show nested task
steps as one flat list, so update both the iPhone and Mac before nesting steps.

## Deploy the production schema before TestFlight

1. Sign in as an administrator of Apple Developer team `926CZZBG77`. In
   [Certificates, Identifiers & Profiles](https://developer.apple.com/account/resources/identifiers/list),
   select the `com.yepengfan.yishi` App ID and enable **Push Notifications** and **iCloud**.
   Under iCloud, enable CloudKit and associate `iCloud.com.yepengfan.yishi`. If the container is
   absent, register it under **Identifiers > iCloud Containers**, then return to the App ID
   and associate it. Regenerate any distribution profile created before these capabilities were enabled.
2. In the [CloudKit Console](https://icloud.developer.apple.com/), open your user account **Settings**
   and generate a **CloudKit Management Token**. From the repository root, save the token in the
   secure prompt and import the checked-in schema into the production container's **Development**
   environment. [Apple's cktool reference](https://developer.apple.com/icloud/ck-tool/)

   ```sh
   xcrun cktool save-token --type management
   xcrun cktool import-schema --team-id 926CZZBG77 \
     --container-id iCloud.com.yepengfan.yishi --environment development \
     --validate --file apple/CloudKitSchema.ckdb
   ```

3. Open the [CloudKit Console](https://icloud.developer.apple.com/), select **CloudKit Database**,
   team `926CZZBG77`, container **iCloud.com.yepengfan.yishi**, and environment **Development**.
   Under **Schema > Record Types**, verify `Task`, `TaskStep`, `Queue`, `QueueItem`, and `FocusSession`.
4. In the left sidebar select **Deploy Schema Changes**, review the record types and their fields,
   then click **Deploy**. Switch to **Production** and verify that the same five record types are listed.
   CloudKit deploys schema without copying records. [Apple's schema deployment steps](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema)
5. Complete the [app signing capabilities setup](release.md#app-signing-capabilities), then follow the
   [TestFlight release workflow](release.md). It builds with the production bundle identifier and
   CloudKit container and uses the Production environment.

## Dev builds

Enable **Push Notifications** and **iCloud** on `com.yepengfan.yishi.dev` and associate
`iCloud.com.yepengfan.yishi.dev`. Complete the Dev app and widget steps under
[app signing capabilities](release.md#app-signing-capabilities). Add
`YISHI_CLOUDKIT_CONTAINER=iCloud.com.yepengfan.yishi.dev` to
the signed Xcode command for each device. Import the same schema into the Dev container's
Development environment with the command above and the Dev container identifier, or let the first
successful Development writes create the types. Use the same iCloud account on both devices.
In Console.app, filter by subsystem `com.yepengfan.yishi` and category `CloudSync`.

## Release launch regression

Run this test on a fresh iOS simulator. It saves a task and then verifies that the task is
still visible after relaunch with the demo switches. The build uses a separate bundle
identifier. Disabling code signing leaves the app's CloudKit container setting empty,
so the test uses only its local store.

```sh
python3 scripts/ui_lane.py ios --label iphone-release-regression -- \
  -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  -configuration Release YISHI_SUFFIX_Production=.launch-regression \
  CODE_SIGNING_ALLOWED=NO \
  -only-testing:YishiCloudSyncUITests/YishiTaskFirstUITests/testReleaseSeedArgumentKeepsSavedTask test
```

## Signed two-device UI test

Use a signed Debug Dev app on a Mac and a registered iPhone signed into the same iCloud account.
Copy the signed Mac app to `~/Applications` and launch that copy for notification testing.
macOS can unregister push notifications for an app launched from a temporary build directory
even after the registration callback succeeds.
The UI test scheme is opt-in and uses the Dev app's actual private database. On the Mac, create and
sync the test tasks `CloudKit E2E 1211` and `CloudKit E2E Offline 1211`, plus the queue
`CloudKit E2E Queue 1211` with `CloudKit E2E First` followed by `CloudKit E2E Second`.
Settle a short focus session on the first item and verify the same time on the iPhone.

From the repository root, replace `<registered-iPhone-UDID>` and `<scenario>`, then run:

```sh
xcodebuild -project apple/Yishi.xcodeproj -scheme YishiCloudSyncUITests \
  -configuration Debug -destination 'platform=iOS,id=<registered-iPhone-UDID>' \
  DEVELOPMENT_TEAM=926CZZBG77 CODE_SIGN_STYLE=Automatic \
  YISHI_FLAVOR=Dev \
  YISHI_CLOUDKIT_CONTAINER=iCloud.com.yepengfan.yishi.dev -parallel-testing-enabled NO \
  -only-testing:YishiCloudSyncUITests/YishiCloudSyncUITests/<scenario> test
```

Run one scenario at a time. Verify each change on the Mac before moving on. Bring the
Mac app to the foreground to refresh when a push notification is delayed.

1. `testEditTask` changes the title to `CloudKit E2E Edited 1211`.
2. `testAddAndReorderQueueItem` adds `CloudKit E2E Phone` and moves the second item ahead of the first.
3. `testCompleteEditedTask` completes the renamed task.
4. `testDeleteCompletedTask` deletes that completed task.
5. `testDeleteWhileOffline` deletes `CloudKit E2E Offline 1211` with the Debug Dev-only
   `--pause-cloud-sync` launch argument. The local outbox stays active while transport is paused,
   so the iPhone can still communicate with the test runner. Make a later edit to that task on the
   online Mac and wait for its edit to upload. Record the offline fixture's task UUID from the
   Mac's Dev snapshot. Relaunch the iPhone app without the pause argument to reconnect:

   ```sh
   xcrun devicectl device process launch --terminate-existing \
     --device '<registered-iPhone-UDID>' com.yepengfan.yishi.dev
   ```

   Copy the iPhone Dev app's `Library/Application Support/Yishi/focus-store.json` using
   `xcrun devicectl device copy from --domain-type appDataContainer --domain-identifier
   com.yepengfan.yishi.dev`. The Mac Dev snapshot is
   `~/Library/Containers/com.yepengfan.yishi.dev/Data/Library/Application Support/Yishi/focus-store-dev.json`.
   Run the following against snapshots taken after sync. The command succeeds when both
   devices have acknowledged the same tombstone and the task is absent from both task lists.

   ```sh
   python3 apple/Tests/YishiCloudSyncUITests/verify_conflict.py \
     '<offline-task-UUID>' '<Mac-snapshot-path>' '<iPhone-snapshot-path>'
   ```

To measure passive reception, keep the Mac app running in the background and run
`testCreateBackgroundProbe`. Compare the iPhone's upload acknowledgment with the time the
Mac receives `CloudKit E2E Background 1211` before activating its window.
