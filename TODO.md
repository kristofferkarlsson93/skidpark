# Glidlabbet TODO

## Product direction and validation

- [x] Update project dependencies, including Flutter.
- [x] Apply the Flutter/Dart and Gradle security patches and restrict bundled example data to the single public example. Local recordings and feedback stay under the Git-ignored `user_data/` directory.
- [x] Refresh compatible Pub dependencies, preserve the local iOS sensor timestamp patch, and retain strict validation of compressed sensor data.
- [x] Migrate to Flutter 3.50.2 / Dart 3.14.2, Gradle 9.5.0, AGP 9.3.1 and Kotlin 2.4.20, including the standalone Material library and deprecated Dart APIs.
- [ ] Enable built-in Kotlin for Android plugin dependencies once `flutter_email_sender_method_channel` supports it; retain the compatibility flags until then.
- [ ] Collect exported glide-test data and feedback from pilot users.
- [ ] Evaluate whether the app’s current approach solves the core problem reliably, based on pilot data. Include how skiers interpret the comparison intervals and missing measurements in the field.
- [ ] Assess whether phone GPS and motion sensors provide sufficient accuracy for meaningful relative ski-glide comparisons, or whether the measurement approach should be reconsidered.
- [ ] Review the glide-test calculation and plotting algorithms to identify potential improvements.
- [ ] Revisit the distance reference model before choosing a production approach. Compare speed integrated over time with GPS positions projected along the shared course. Do not return to summing raw `distanceBetween` segments, because lateral and back-and-forth GPS jitter can only add distance. Validate the alternatives with repeated A–A tests before replacing today’s primary graph.
- [ ] Run a controlled A–A baseline before further algorithm tuning: repeat the same ski or roller skis at least 8–10 times from a marked start, record the physical stopping position, and measure the spread produced by the skier, phone, and app when no ski difference exists. Follow the local validation plan when available, and repeat the test on snow before drawing conclusions about ski glide.
- [ ] Run the downward-camera feasibility test on roller skis and asphalt: record the ground at 60 or 120 fps, include measured visual gates, and determine whether optical flow is stable before building camera support into the app.
- [ ] If the camera signal is promising, prototype synchronized logging of video timestamps, GPS, accelerometer, gyroscope, and rotation vector. Use phone orientation to separate hand rotation from forward acceleration.
- [ ] Repeat the A–A and camera tests on snow when conditions allow; success on textured asphalt is only a best-case indication for optical flow.
- [ ] Complete and document domain and trademark checks for “Glidlabbet” before a public launch.
- [x] Make glide testing the primary workflow and ski inventory a supporting feature.

## Improvements if we continue in the current direction

- [x] Enable local iOS builds, Simulator testing, and installation on an iPhone. See the [build instructions](docs/ios/README.md).
- [ ] Complete physical iOS checks: denied/reduced location permission, repeated recordings, start/stop/save/cancel/back, screen lock, app switching, calls, sensor interruptions, and file import/sharing. Verify gesture selection and countdown, haptics without spoken or other app audio, and restoration of normal screen sleep. Repeat Android short/long volume actions in overview and ski selection.
- [x] Limit location services to the recording route, entered after `Nytt åk`.
- [ ] Measure and reduce battery use during active GPS recording.
- [x] Let users choose a subset of skis for each test session.
- [x] Include a real example test in the first-use introduction.
- [ ] Support testing a ski before and after a change, such as a new structure or wax treatment, while clearly separating runs from before and after the change.

## Approved addition

- [ ] Define a simple data-quality indicator for each run, such as poor GPS accuracy, insufficient glide distance, or unusual sensor data, so unreliable comparisons are not presented with false confidence.

## Reliability and data integrity

- [ ] Show an internal missing GPS speed as a gap in GPS-only Översikt. A numeric zero with unavailable speed currently produces a false dip and can shorten the integrated distance. Keep the two comparison views aligned when defining distance across the gap.
- [ ] If Släppunkt returns, refresh release-point analysis when sensor fusion changes, including averages per ski; the overview currently updates while release-point results can remain stale (`CompareRunsViewModel`).
- [ ] If Släppunkt returns, keep the release-point slider within its valid range when filtering out longer runs; invalidate or recompute results when the selected point becomes unusable (`ReleasePointControls`).
- [ ] Handle GPS stream failures explicitly: stop presenting a growing recording timer as healthy after the subscription ends, clear stale speed, preserve collected data, and support controlled recovery (`DataRecorder`). Prioritize this and stale analysis before wider field testing.
- [ ] Require actual movement before automatic stop/save, using fresh valid GPS data and elapsed time rather than only a count of points. Waiting still before a run must not save it automatically (`RunRecorderViewModel`).
- [ ] Define and implement interruption handling for an active recording. Backgrounding, screen lock and sensor gaps must preserve collected data and expose interrupted runs; input pausing and screen wakefulness do not provide that transition.
- [ ] Reject duplicate imported ski IDs and non-integral IDs before storage (`GlideTestImportService`); duplicates currently attach runs to the last matching ski.
- [ ] Bound import file size, decompressed bytes, point counts and numeric/timestamp ranges, and bound analysis work. A finite speed such as `1e12` m/s can otherwise request hundreds of billions of interpolated points. Move expensive processing off the UI isolate after defensive limits exist.
- [ ] Preserve the original recording device/platform and sensor settings through import and re-export, separately from the exporting device (`ExportedGlideTest`).
- [ ] Preserve ski notes in export/import and define whether exports also retain archived state and original creation dates; current exports are not complete ski backups.
- [ ] Await create/edit/delete/export writes and show recoverable errors before discarding drafts. Replace `async void` at persistence boundaries with awaitable operations.
- [ ] Add explicit error/missing-data states to analysis streams, including corrupted stored sensor blobs and deleted tests.
- [x] Replace the local sibling-repository sensor override with a reproducible pinned fork commit while the timestamp fix awaits upstream release.

## UI polish

- [x] Keep feedback contact actions usable in wide layouts and after rotation, with scroll access on narrow screens with large text.
- [ ] Verify the field-feedback UX fixes on Android and iPhone with gloves: fixed `Lägg till` action above the keyboard, full notes, long-note scrolling and automatic editor positioning above the tabs as the iPhone keyboard opens, autosave on pause/blur/back/app switching, and recovery with `Ångra ändringar` before leaving the test.

- [ ] Prevent the final distance-axis label from overlapping its neighboring tick
  in the comparison graph (seen at 160/170 m in the Android example test).

## Feedback delivery checks

- [ ] Verify feedback on physical Android and iPhone: recipient, editable body,
  JSON attachment, send/cancel, unavailable email, and export fallback. Check
  large test attachments against mail size limits.
- [x] Use the Glidlabbet mailbox for app feedback.

## Before public distribution

- [x] Configure Android release builds to use a dedicated upload key.
- [x] Set up the local upload key and verify the signed Android bundle.
- [ ] Upload the signed Android bundle to Play Console for internal testing.
- [x] Link the published privacy policy from Mer.
- [ ] Add the privacy policy URL to the App Store and Google Play metadata.
- [ ] Complete Apple App Privacy and Google Play Data safety declarations from actual app/SDK behavior; assess received pilot/support exports separately from local-only processing.
- [ ] Establish the handling basis, access and retention period for received pilot recordings. Treat timestamped GPS tracks as personal data and verify permission to distribute the bundled example.
- [ ] Explain what shared raw-data exports contain and avoid exporting the personal iOS device name unless needed.
- [ ] Check Android/iOS cloud backup behavior before promising that recordings never leave the phone.
