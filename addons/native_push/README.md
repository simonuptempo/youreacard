# Native push (iOS)

Turn notifications for You're a Card: asks permission, hands the game this phone's device
token (`NativePush` singleton, signals `status`, `permission_result`, `token_ready`,
`token_failed`, `opened`), sets the number on the app icon, and reports which game a tapped
notification was for. On a Mac it loads but reports "not available".

GitHub builds it automatically (`.github/workflows/native-push.yml`) whenever `src/` changes,
and commits the results to `bin/` plus `native_push.gdextension`.

The server side is `server/functions/push` (sends through Apple with the APNS_* secrets) and
the `notify_turn` / `notify_invite` triggers in `server/migrations/020_push.sql`.
