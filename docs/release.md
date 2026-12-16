# Releasing the apps

`.github/workflows/release.yml` builds the store packages. Run it by pushing a version tag
(`git tag v1.0.0 && git push origin v1.0.0`) or by hand from the Actions tab. Bump `version:` in
`apps/gamelounge_app/pubspec.yaml` first: stores reject a version code they have already seen.

| Job | Runner | Output (artifact) |
|-----|--------|-------------------|
| `config` | ubuntu | fails the run unless `GL_API_URL` is an `https://` URL |
| `windows` | windows | `gamelounge.msix` + `gamelounge-windows.zip` (portable folder) |
| `android` | ubuntu | `app-release.aab` (Play app bundle) |
| `ios` | macOS | `.ipa` when signed, else `ios-unsigned.zip` |

A platform with no signing secrets still builds, unsigned, with a warning, so the pipeline can be
tried before the accounts exist. Unsigned outputs cannot be installed from a store.

## Settings the owner adds (repo → Settings → Secrets and variables → Actions)

Never commit any of these, and never paste them into an issue or a chat.

**Variables**

| Name | Value |
|------|-------|
| `GL_API_URL` | production API origin, e.g. `https://api.example.com` (required) |
| `WINDOWS_PUBLISHER` | certificate subject, e.g. `CN=Your Company` (only for unsigned MSIX test builds) |

**Secrets**

| Name | What it is | How to make it |
|------|------------|----------------|
| `WINDOWS_PFX_BASE64` | code-signing certificate (.pfx), base64 | from your CA; `base64 -w0 cert.pfx` |
| `WINDOWS_PFX_PASSWORD` | its password | |
| `ANDROID_UPLOAD_KEYSTORE_BASE64` | Play upload key (.jks), base64 | `keytool -genkey -v -keystore upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload`, then `base64 -w0 upload.jks` |
| `ANDROID_UPLOAD_STORE_PASSWORD` | keystore password | |
| `ANDROID_UPLOAD_KEY_ALIAS` | key alias (`upload` above) | |
| `ANDROID_UPLOAD_KEY_PASSWORD` | key password | |
| `IOS_DIST_P12_BASE64` | Apple Distribution certificate + key (.p12), base64 | Keychain Access → export |
| `IOS_DIST_P12_PASSWORD` | its password | |
| `IOS_PROFILE_BASE64` | App Store provisioning profile, base64 | developer.apple.com → Profiles |
| `IOS_EXPORT_OPTIONS_PLIST_BASE64` | `ExportOptions.plist` (method `app-store`, team id, profile name), base64 | |

Keep an offline backup of the Android upload key: losing it means asking Google to reset it.

Android reads the key from the environment (`android/app/build.gradle.kts`): with no
`GL_UPLOAD_KEYSTORE`, release builds use debug keys so `flutter run --release` works locally.

## Before the first store release

- Replace the placeholder name `GameLounge`, the application id `com.gamelounge.gamelounge_app`
  (Android), the bundle id (iOS, in Xcode) and `msix_config` in `pubspec.yaml` with the final
  product name and ids. Ids cannot change after the first upload.
- Replace the default Flutter icons.
- The Windows, Android and iOS builds have only been run in CI, never on a device here: install
  each package on real hardware before you submit.

## QR ordering settings (API)

Players scan a sticker that opens `<origin>/o/<code>`, a plain page the API itself serves. Set these on the API:

| Setting (environment variable) | What it does | Default |
|---|---|---|
| `PublicOrderPage__Origin` | The public address printed in the QR codes and shown in the app, e.g. `https://orders.example.com`. Empty: the address the staff request came in on (fine for a LAN test, wrong behind a proxy). Changing it needs the stickers reprinted. | empty |
| `RateLimiting__PublicPermitsPerMinute` | Per client IP, on all public routes; also caps order POSTs per IP | 60 |
| `RateLimiting__PublicStatusPermitsPerMinute` | Per client IP, on the order status route only (the page polls it every 5 s) | 300 |
| `RateLimiting__OrdersPerCodePer10Minutes` | Per order code, on placing and cancelling orders | 10 |

Behind a reverse proxy, configure `ForwardedHeaders` first, or every phone counts as one client (see `docs/security.md`).
Proxy rules: forward `/o/*`, `/order/*` and `/api/public/*` to the API, and keep its `Content-Security-Policy` and `Cache-Control: no-cache` headers on `/o/*` and `/order/*`.
Order codes are created and rotated in the app (dashboard, QR codes); the stickers can be reprinted from there at any time.

## Build notes from Phase 2

- Android: `flutter_local_notifications` needs `compileSdk = 37` and core library desugaring (both set in `android/app/build.gradle.kts`).
- Windows: `windows/CMakeLists.txt` creates the native-assets folder (`file(MAKE_DIRECTORY ...)`); the Windows build needs it for native assets.
- Very long checkout paths (a git worktree under `.claude/worktrees` for example) can break the plugin MSBuild steps of the Windows build. Build from a short path: `subst X: <checkout>` and build in `X:\apps\gamelounge_app`.

## End-to-end check (before tagging)

The Playwright suite drives the web build against a real API. `happy-path.spec.ts` runs the whole day:
cashier opens a shift, runs a session, checks out, closes the shift; the owner sees the
dashboard, reports and staff. `qr-order.spec.ts` runs the QR flow: a player (a 375 px phone context)
orders two items from `/o/<code>`, the till shows the badge within 2 s of the send click, the cashier
accepts, the player's page shows "accepted" and the checkout total includes the items; and a second
test where the cashier rejects an order, the player sees the reason and the owner finds it in the
removed-items report. `offline.spec.ts` cuts the
browser's network after the shift is open, runs and bills a session, reconnects and checks that the
server's drawer equals the till's. Everything runs once in Arabic and once in English. `happy-path` saves a
screenshot of every screen to `e2e/screenshots/`; `qr-order` saves its screenshots to
`$GL_E2E_SHOTS` (default `e2e/screenshots/` too).

```bash
# 1. API with a throwaway database (PostgreSQL running locally; ConnectionStrings__Default picks a scratch name)
cd src/GameLounge.Api
ASPNETCORE_ENVIRONMENT=Development Database__MigrateOnStartup=true \
  ConnectionStrings__Default="Host=localhost;Database=gl_e2e;Username=postgres;Password=postgres" \
  Cors__AllowedOrigins__0=http://127.0.0.1:8090 RateLimiting__AuthPermitsPerMinute=1000 \
  ASPNETCORE_URLS=http://127.0.0.1:5080 dotnet run --no-launch-profile

# 2. e2e web build, served on :8090
cd apps/gamelounge_app
flutter build web -t lib/main_e2e.dart --no-web-resources-cdn --dart-define=GL_API_URL=http://127.0.0.1:5080
python3 -m http.server 8090 --directory build/web

# 3. the suite
cd e2e && npm ci && npx playwright install chromium && npm test
```

`GL_E2E_API` and `GL_E2E_WEB` override the two URLs. The player page is opened on the API's own address. `lib/main_e2e.dart` differs from `main.dart`
only in turning on the accessibility tree (Playwright finds widgets by role and label) and
reading `?lang=ar|en`; never ship it. The rate-limit override is for the test run only.
