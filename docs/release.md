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

## End-to-end check (before tagging)

The Playwright suite drives the web build against a real API through the whole day:
cashier opens a shift, runs a session, checks out, closes the shift; the owner sees the
dashboard, reports and staff. It runs once in Arabic and once in English and saves a screenshot
of every screen to `e2e/screenshots/`.

```bash
# 1. API with a throwaway database (PostgreSQL running locally)
cd src/GameLounge.Api
ASPNETCORE_ENVIRONMENT=Development Database__MigrateOnStartup=true \
  Cors__AllowedOrigins__0=http://127.0.0.1:8090 RateLimiting__AuthPermitsPerMinute=1000 \
  ASPNETCORE_URLS=http://127.0.0.1:5080 dotnet run --no-launch-profile

# 2. e2e web build, served on :8090
cd apps/gamelounge_app
flutter build web -t lib/main_e2e.dart --no-web-resources-cdn --dart-define=GL_API_URL=http://127.0.0.1:5080
python3 -m http.server 8090 --directory build/web

# 3. the suite
cd e2e && npm ci && npx playwright install chromium && npm test
```

`GL_E2E_API` and `GL_E2E_WEB` override the two URLs. `lib/main_e2e.dart` differs from `main.dart`
only in turning on the accessibility tree (Playwright finds widgets by role and label) and
reading `?lang=ar|en`; never ship it. The rate-limit override is for the test run only.
