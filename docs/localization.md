# Localization

English (`en`) is the development language for iOS, macOS and SwiftPM. Simplified Chinese
(`zh-Hans`) ships alongside it. Apple selects the bundle language using the system or per-app
language preference and uses English when no preferred translation is available. Formatters respect
the current regional settings. User-entered titles and calendar event names retain their original
text. Debug demo names use the app's selected language when the in-memory workspace is created.

## Catalogs

- `apple/Sources/YishiCore/Localizable.xcstrings` holds Foundation-only time descriptions, dial
  captions, and demo data.
- `apple/Sources/YishiUI/Localizable.xcstrings` holds shared iOS and macOS interface text.
- `apple/Sources/YishiLiveActivity/Localizable.xcstrings` holds the Lock Screen and Dynamic Island
  strings used by the widget extension.
- `apple/Sources/YishiApp/Localizable.xcstrings` holds the SwiftPM executable's window title.
- `InfoPlist.xcstrings` in the app host and widget extension holds system labels and permission
  prompts. Each target also has a `Dev/InfoPlist.xcstrings`. `YISHI_FLAVOR=Dev` selects the Dev
  catalog, icon and bundle identifiers. The standard Debug configuration still uses the production
  name and identifier when the flavor setting is omitted.

CloudKit uses silent background notifications. Live Activity permission text comes from iOS,
which includes the localized app display name.

Use `--build-system swiftbuild` for SwiftPM commands. It applies Xcode's String Catalog resource
rules on Swift 6.3. Swift 6.4 and later select Swift Build by default.

## Add a language

1. In Xcode, select the **Yishi** project. Under **Info > Localizations**, add the language using
   its BCP 47 identifier. Keep English as the development language.
2. Open each catalog listed above and add the same language in the catalog editor. Translate
   each entry with its comment as context, including the app and extension names in both flavors.
   Use English as the source for new strings. Pass `bundle: .module` to SwiftUI and Foundation
   localization APIs in package code so they look in the owning package's catalog.
3. Keep a complete sentence in one entry. Use interpolation for values and use the catalog's
   positional specifiers if the translation changes argument order. Add the plural categories
   Xcode offers for that language, including `other`. Use Foundation format styles for dates, times,
   durations and numbers. Keep the original text for user-entered data.
4. Build the Debug scheme for both platforms to extract their strings. Run
   `python3 scripts/check_localization.py` and the [local quality gates](../README.md#quality-gates).
   CI also compares compiler-extracted strings with the shared catalogs across the two builds.
5. In Xcode's **Edit Scheme > Run > Options**, select the new App Language and run on both
   platforms. Then select **Double-Length Pseudolanguage** to check sizing. Check the app name,
   Calendar permission, dial value, queue section initials and Live Activity. Try the system's
   per-app language setting and a system language without a translation.

The existing locale selection, formatting and collation pick up the new catalog entries
automatically. To require the new language in CI, add its identifier to `LANGUAGES` in
`scripts/check_localization.py`.

## Seeded Mac review build

The Debug app can start a fresh in-memory demo workspace each time it opens. For a review copy
that seeds when launched from Finder, use the following from the repository root:

```sh
yishi_mac_demo=$(mktemp -d)
xcodebuild -project apple/Yishi.xcodeproj -scheme Yishi -configuration Debug \
  -destination 'platform=macOS' -derivedDataPath "$yishi_mac_demo" \
  YISHI_FLAVOR=Dev YISHI_SEED_DEMO=YES CODE_SIGNING_ALLOWED=NO build
ditto "$yishi_mac_demo/Build/Products/Debug/Next Dev.app" "$HOME/Desktop/Yishi-i18n-test.app"
codesign --force --sign - "$HOME/Desktop/Yishi-i18n-test.app"
```

For the signed physical iPhone build, use the [device command in the README](../README.md).
