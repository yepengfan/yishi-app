# CloudKit release setup

Signed builds select the same container in the application Info.plist and entitlements through
`YISHI_CLOUDKIT_CONTAINER`. The production app uses `iCloud.com.yepengfan.yishi` and the Dev app uses
`iCloud.com.yepengfan.yishi.dev`. The widget has its own bundle identifier and no CloudKit capability.
Debug builds use the Development environment. Release builds use Production.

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
   Under **Schema > Record Types**, verify `Task`, `Queue`, `QueueItem`, and `FocusSession`.
4. In the left sidebar select **Deploy Schema Changes**, review the four record types and their fields,
   then click **Deploy**. Switch to **Production** and verify that the same four record types are listed.
   CloudKit deploys schema without copying records. [Apple's schema deployment steps](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema)
5. Build and upload TestFlight with the production bundle identifier and container. TestFlight uses the
   Production environment.

## Dev builds

Enable the same capabilities on `com.yepengfan.yishi.dev` and associate
`iCloud.com.yepengfan.yishi.dev`. Add `YISHI_CLOUDKIT_CONTAINER=iCloud.com.yepengfan.yishi.dev` to
the signed Xcode command for each device. Import the same schema into the Dev container's
Development environment with the command above and the Dev container identifier, or let the first
successful Development writes create the types. Use the same iCloud account on both devices.
In Console.app, filter by subsystem `com.yepengfan.yishi` and category `CloudSync`.
