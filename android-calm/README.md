# «Дракоша»: calm Hush Hoard for Android

Offline APK in Russian for an older player: sort treasures by three, a dragon sleeps on top. No losing, timers, ads, purchases or permissions.

- `web/core.js` rules and level generator; `web/app.js` screen; `java/` thin Android wrapper (saves, sound).
- Boards cannot lock up: all treasures are visible and at least 3 places are free. `node tools/check_levels.js` proves it by play.
- `node tools/ui_test.js <dir>` plays the page on 5 screen sizes; workflow `android-calm` plays the APK on emulators.
- Build: `build.sh`. The signing key is kept outside this public repo; raise versionCode for every update.
