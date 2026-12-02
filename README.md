# Fourfold

A compact, portrait-oriented Godot 4 rhythm game project for Android. It uses a
draw-based playfield rather than per-note scene instances, keeping runtime
overhead low on entry-level devices such as phones with a Helio G36.

## Project layout

```text
project.godot
export_presets.cfg
addons/
  android_file_picker/
    plugin.gd
    src/
    bin/fourfold-file-picker.aar
scenes/
  main_menu.tscn
  chart_editor.tscn
  gameplay.tscn
  results.tscn
scripts/
  session.gd
  community_api.gd
  community_config.gd
  main_menu.gd
  chart_editor.gd
  chart_timeline.gd
  gameplay.gd
  results.gd
tests/
  test_chart_generation.gd
  test_community_chart_validation.gd
charts/
  demo.json
assets/
  demo.wav
  icon.svg
android/
  .build_version
  .gdignore
supabase/
  community_schema.sql
```

## Run and play

1. Install Godot 4.2 or newer.
2. In Godot, choose **Import** and select `project.godot`.
3. Press **F6** to run the project or **F5** for the main menu.
4. Touch a lane as a note reaches the receptor. For a hold, keep the same
   finger down through the body and release at the tail. Desktop mouse input is
   available for basic testing.

The demo is bundled and works offline. The scroll-speed slider is in pixels per
second; the audio-offset slider adjusts the audio-clock time used for rendering
and judgments. The seeded chart generator creates a randomized BPM-based chart.
Seed `0` generates a fresh pattern each time you press Play; entering a previous
positive seed locks and recreates that chart. It does not analyze audio onset
data, so set BPM to the song's tempo and adjust the chart as needed.

The main menu and gameplay screens use the deep-purple theme. The Community
page supports Supabase-backed chart browsing, account creation, submissions,
and downloads. Until a Supabase project is configured, it remains offline and
explains that setup is required.

## Community charts (Supabase)

The Android and Linux clients can use the same Supabase project. Community
uploads contain chart JSON only; players provide matching music on their own
devices. Downloads are saved under `user://community_downloads` and selected
as the active chart.

1. Create a Supabase project and run [`supabase/community_schema.sql`](./supabase/community_schema.sql)
   in its SQL Editor. This creates a private chart bucket, row-level security
   policies, a 2 MB per-chart limit, a 20-file per-account limit, and a
   five-submissions-per-24-hours limit.
2. Enable email sign-up in Supabase Auth. Email confirmation can remain enabled;
   players verify their address and then sign in inside Fourfold.
3. In both project copies, set `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` in
   [`scripts/community_config.gd`](./scripts/community_config.gd). Use the
   project URL and **publishable** key (the key starts with
   `sb_publishable_`). Never put a Supabase secret or `service_role` key in the
   game.
4. Rebuild the clients. The Android export preset includes the Internet
   permission. Browsing published charts works without sign-in; submissions
   require an account and remain private/pending until moderator approval.
5. Review submissions and their JSON in the Supabase dashboard. To publish an
   approved row, run this in the SQL Editor using its UUID:

   ```sql
   update public.community_levels
   set status = 'published'
   where id = 'LEVEL_UUID' and status = 'pending';
   ```

   The game does not expose moderation privileges.

The client validates chart JSON before upload and after download, and stores
session tokens only in memory. Players sign in again after restarting the game.
The list is capped at the 50 newest published charts; search filters those
results locally.

## Create and edit charts

Choose **LEVEL MAKER / EDIT CHART** after selecting a song. Use the timeline
seek bar and preview controls, select Tap, Hold, or Erase, then tap a lane and
time to place or remove notes. Placements snap to half-beats at the selected
BPM. Hold length is adjustable. Undo chart edits, test-play the chart, and
export it as JSON. Android uses the system document picker to choose an export
location; desktop uses a save-file dialog. A chart exported from the editor can
be re-imported from the main menu.

## Seeded random charts

The chart generator randomizes lane patterns, occasional offbeat notes, and
hold-note placements. Generated holds vary from 0.75 to 2 beats in quarter-beat
steps. Seed `0` creates a fresh pattern each time you press Play; entering a
positive seed replays that exact pattern. The seed is shown during play and on
the results screen. The generator follows the chosen BPM but does not analyze
the audio.

## Beatmap JSON

`charts/demo.json` is the format example. Times and hold durations are seconds,
lane numbering is zero-based, and each note is a tap or hold. The optional
top-level `seed` records the generated chart seed:

```json
{
  "seed": 123456,
  "notes": [
    {"time": 1.25, "lane": 0, "type": "tap"},
    {"time": 2.00, "lane": 2, "type": "hold", "duration": 0.75}
  ]
}
```

The menu can import MP3, OGG, or WAV files, then import a matching JSON chart or
generate a BPM grid. Desktop uses Godot's `FileDialog`; Android opens the
system Storage Access Framework picker and copies the selected item into the
app's cache before loading it. Audio imports are limited to 128 MiB and JSON
charts to 2 MiB. For Android exports from source, install the matching Gradle
build template with **Project > Install Android Build Template**; the included
Android preset enables Gradle so the picker plugin is packaged.

## Export an APK

An arm64 Android export preset is included in `export_presets.cfg`.

1. Install the Android export templates matching your Godot editor version:
   **Editor > Manage Export Templates > Download and Install**.
2. Install Android Studio's SDK Platform, Build Tools, command-line tools, and
   the matching Godot Android Gradle build template (needed by the SAF plugin).
   In Godot, set **Editor > Editor Settings > Export > Android** paths for the
   Android SDK and Java SDK (JDK 17 for current Godot 4 Android templates).
   Install the project template from **Project > Install Android Build
   Template** before exporting.
3. Choose **Project > Export**, add an **Android** preset, and set:
   - Package/Unique Name: `com.example.fourfold`
   - Orientation: Portrait
   - Architecture: arm64-v8a (add armeabi-v7a only if you need 32-bit support)
   - Permissions: enable audio/media read permission only if required by the
     Android version and file import workflow you target.
4. For a debug build, enable **Export With Debug** and export to
   `Fourfold-debug.apk`. Install it with Android Studio or `adb install`.
5. For a signed release, create a keystore in the preset's signing section,
   keep the keystore and passwords private, disable **Export With Debug**, and
   export to `Fourfold-release.apk`.

The bundled debug APK is `dist/Fourfold-debug.apk`. To install it from a
computer with Android Platform Tools, connect the phone with USB debugging
enabled and run `adb install -r dist/Fourfold-debug.apk`. Alternatively, copy
the APK to the phone and open it to install (allow installs from that file
manager when Android asks). If a different debug build of Fourfold is already
installed, uninstall it first because debug signing keys are specific to the
machine that created each build.

The game sets portrait orientation, uses the GL Compatibility renderer, and
draws notes in one canvas pass. It avoids per-note nodes and expensive effects;
the visual update and hit checks scale linearly with the chart note count.

Run the deterministic/random chart generation test with:

```sh
godot --headless --path . --script res://tests/test_chart_generation.gd
godot --headless --path . --script res://tests/test_community_chart_validation.gd
godot --headless --path . --script res://tests/test_community_scene.gd
```

## Gameplay rules

- Audio timing is anchored to `AudioStreamPlayer.get_playback_position()` with
  the audio server's mix/output-latency correction; frame delta is not used as
  the music clock.
- Judgment windows: MAX ±16 ms, 300 ±40 ms, 200 ±73 ms, 100 ±103 ms, 50 ±127
  ms, then MISS.
- Accuracy weights are 100%, 100%, 66.67%, 33.33%, 16.67%, and 0%.
- Score is normalized to a 1,000,000-point maximum for the chart's tap/head/tail
  judgment-unit count. Grades are S, A, B, C, or D.
