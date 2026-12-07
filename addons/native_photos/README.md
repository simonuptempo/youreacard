# Native photos (iOS)

Opens the iPhone's own camera and Photos picker for the card maker, and hands the
picture to the game as JPEG bytes (`NativePhotos` singleton, signals `photo_ready`,
`photo_cancelled`, `photo_failed`). On a Mac it loads but reports "not available",
so the editor keeps using the game's own screens.

GitHub builds it automatically (`.github/workflows/native-photos.yml`) whenever
`src/` changes, and commits the results to `bin/` plus `native_photos.gdextension`.

It also carries the turn notifications (`NativePush` singleton, `src/native_push.*`): asks
permission, hands the game this phone's device token (signals `status`, `permission_result`,
`token_ready`, `token_failed`, `opened`), sets the number on the app icon, and reports which game
a tapped notification was for. Both live in one add-on so the app has a single copy of godot-cpp.
The server side is `server/functions/push` and `server/migrations/020_push.sql`.
