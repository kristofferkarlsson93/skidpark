# Glidlabbet

Glidlabbet is a Flutter app that helps a solo cross-country skier compare ski
glide. It records GPS and motion-sensor data and visualizes relative differences
between repeated downhill runs.

The current development focus is measurement validity: determining how much of
the difference between runs comes from the skis and how much comes from GPS,
phone movement, the skier, and the processing algorithm. The app's output is
intended to support the skier's interpretation rather than automatically name a
winning ski.

Curve distance is estimated by trapezoidal integration of nonnegative speed
(m/s) over GPS timestamp intervals (seconds), using GPS speed or sensor-fused
speed. Graph points are resampled every 2 metres by default. Between samples,
interpolated speed and time assume constant acceleration, consistent with the
distance integration; the final trimmed endpoint is retained. This assumption
does not resolve GPS errors or establish measurement accuracy.

## Project documentation

- [Agent and project guidance](AGENTS.md)
- [Current product and engineering tasks](TODO.md)
- [Current product and UX decisions](docs/product-ux/PRODUCT_DECISIONS.md)
- [iOS build and device instructions](docs/ios/README.md)

Glide-test exports, participant feedback, and analyses derived from them are
kept locally and are intentionally not version-controlled.

- `user_data/exported_tests/`: local recordings and experimental test exports.
- `user_data/feedback/`: participant feedback, including Markdown notes.
- `docs/glide-data-analysis/`: local reports derived from those recordings.

These directories are excluded from Git and are not Flutter assets. Git ignore
rules control versioning, not app packaging: only the single example file
`assets/example_data/glide_test.json` is declared in `pubspec.yaml` and bundled
for new users. Keep experimental recordings out of `assets/`.

## Getting started

The verified toolchain target is Flutter 3.50.2 with Dart 3.14.2. Android uses
the Gradle 9.5.0 wrapper (AGP 9.3.1 and Kotlin 2.4.20). Install Android SDK
command-line tools as well: Flutter uses `apkanalyzer` to validate release
app bundles. Java 17 or newer is required for the Android build.

The UI uses Flutter's standalone `material_ui` package. The Android app host
contains Java sources only and does not apply the Kotlin plugin. Kotlin 2.4.20
and the legacy Kotlin/Android DSL compatibility flags remain for native plugin
dependencies; `flutter_email_sender_method_channel` still applies the legacy
Kotlin plugin unconditionally.

The temporary `sensors_plus` override uses the public fork at
`https://github.com/kristofferkarlsson93/plus_plugins`, pinned to commit
`f384c04b23a65e41446857c11fb397a4262df2ae`. It includes the iOS sensor
timestamp fix from [upstream PR #4014](https://github.com/fluttercommunity/plus_plugins/pull/4014).
No sibling checkout is required. Keep the override until a published package
includes the fix.

```shell
flutter pub get
dart run build_runner build --delete-conflicting-outputs
flutter run
```

Run `flutter analyze` after Dart changes. The generated Drift database file is
ignored by Git and may need to be rebuilt after a fresh checkout or schema
change.

On Android, a regular `flutter run` installs **Glidlabbet Dev**
(`com.krikar.skidpark.skidpark.dev`). It can coexist with the Google Play app
and has its own local database. If you have an older local build with the same
package as the Play app, export the glide tests you want to keep and verify
that you can import them into Dev before uninstalling the old build.

To run **Glidlabbet Dev** locally with release optimizations, use:

```shell
flutter run --release --android-project-arg glidlabbet-local-release=true
```

This uses the same package and debug signing key as regular Dev builds, so it
shares their locally saved tests on the device.

## Android release builds

Use an existing upload keystore or create one with `keytool`, which prompts for
the password locally:

```shell
keytool -genkeypair -keystore ~/glidlabbet-upload.p12 -storetype PKCS12 \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Set these properties in the Git-ignored `android/key.properties`:

```properties
storeFile=/absolute/path/to/glidlabbet-upload.p12
storeType=PKCS12
keyAlias=upload
```

The release script prompts once for the password and passes it to Gradle via the
build environment. The keystore and key entry use the same password. Keep the
keystore and password private and back them up securely. Build and check the
upload bundle:

```shell
./scripts/build_android_release.sh
jarsigner -verify build/app/outputs/bundle/release/app-release.aab
keytool -printcert -jarfile build/app/outputs/bundle/release/app-release.aab
```

Check that the bundle certificate matches your upload key before uploading the
bundle to Play Console. Use Play App Signing for the key that signs installs
delivered by Google Play.
