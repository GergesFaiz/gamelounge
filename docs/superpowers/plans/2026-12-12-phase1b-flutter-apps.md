# GameLounge Phase 1B — Flutter Cashier & Owner App Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** One Flutter app that gives cashiers a live floor with timers and checkout, and gives owners/managers a live dashboard, shifts, staff money and reports — against the Phase 1A API.

**Architecture:** One app (`apps/gamelounge_app`) plus three local packages: `gl_core` (pure Dart: money, billing math, server clock, digit normalization), `gl_api` (typed HTTP + realtime client), `gl_ui` (theme, RTL widgets, l10n). Feature folders in the app. Riverpod holds state; timers are *derived* from server timestamps and a measured clock offset, never from a local counter.

**Tech Stack:** Flutter 3.50.3 / Dart 3.14.3, `flutter_riverpod`, `go_router`, `dio`, `flutter_secure_storage`, `fl_chart`, `intl`, a Dart SignalR client (`signalr_netcore` candidate). All package choices are **unverified** — confirm each against current docs/pub.dev before use (Context7 hit its quota during planning).

**Spec:** `docs/superpowers/specs/2026-12-12-gamelounge-design.md`. Backend contract: `contracts/openapi.v1.json` (from Plan 1A Task 14). Billing vectors: `contracts/billing-vectors.json`.

## Global Constraints

- Arabic is the default locale (RTL); English secondary. All user-facing strings come from ARB files; none hard-coded in widgets.
- Currency is EGP displayed as `٣٥٫٥٠ ج.م` in Arabic locale and `35.50 EGP` in English. Internally money is an `int` number of piasters (`Money`), never `double`.
- Digits typed in Arabic-Indic (`٠–٩`) or Persian (`۰–۹`) must be accepted everywhere a number or phone is entered.
- Fonts are bundled as assets (SIL OFL fonts only); nothing is fetched at runtime.
- Own identity: dark theme, palette and icons designed here; no inPlay colours, logo, screenshots or copy.
- Timers show `HH:MM:SS`, update at 1 Hz, and are computed from `serverNow = deviceNow + clockOffset`.
- Targets: Windows (cashier), Android, iOS. In this cloud container only `flutter test`, `flutter analyze` and `flutter build web` are runnable; platform builds run in CI.

## Review Focus

1. Device clock is 10 minutes wrong → timers and bills still match the server (offset from `serverNowUtc`). *(Task 2, Task 6)*
2. Network drops while a session runs → timers keep ticking, a "reconnecting" banner shows, state reconciles on reconnect; no double-start from a retried tap. *(Task 6, Task 7)*
3. Cashier types a price/amount/phone with Arabic-Indic digits or a comma/Arabic decimal separator `٫` → parsed correctly, never silently `0`. *(Task 2, Task 8)*
4. Token expires mid-action → one silent refresh and retry; if refresh fails, return to login without losing the entered checkout data. *(Task 4, Task 8)*
5. Checkout with no open shift, or paid < total → clear Arabic message, nothing submitted twice. *(Task 8)*

---

## File Structure

```
apps/gamelounge_app/lib/{main.dart, app/{router,providers}.dart,
   features/{auth,floor,checkout,shift,dashboard,staff,reports}/}
packages/gl_core/lib/{money,billing,server_clock,digits}.dart
packages/gl_api/lib/{client,models,floor_realtime}.dart
packages/gl_ui/lib/{theme,widgets/*,l10n/app_ar.arb,l10n/app_en.arb}
contracts/                       shared with backend
scripts/install-flutter.sh · .github/workflows/flutter.yml · e2e/ (Playwright)
```

---

### Task 1: Flutter toolchain and workspace

**Files:**
- Create: `scripts/install-flutter.sh`, `apps/gamelounge_app/`, `packages/{gl_core,gl_api,gl_ui}/`, `analysis_options.yaml`, `.github/workflows/flutter.yml`

**Interfaces:**
- Produces: `flutter` on PATH at `~/flutter/bin` (3.50.3 stable, from `storage.googleapis.com/flutter_infra_release/releases/stable/linux/flutter_linux_3.50.3-stable.tar.xz`); path dependencies app → three packages.

- [ ] **Step 1:** Write and run `install-flutter.sh` (download, extract, `flutter precache --web`, `flutter --version` prints `3.50.3`).
- [ ] **Step 2:** `flutter create` the app (platforms: windows, android, ios, web) and `--template=package` for each package; enable strict analyzer rules; add path dependencies.
- [ ] **Step 3:** Failing smoke test `app_boots_to_login_when_unauthenticated` (widget test pumping `GameLoungeApp`). Run `flutter test` → FAIL; add the minimal `MaterialApp.router` redirecting to a placeholder login → PASS.
- [ ] **Step 4:** `flutter analyze` clean; `flutter build web` succeeds. CI workflow runs analyze, test, web build, and (windows-latest) `flutter build windows`. Commit `"scaffold flutter workspace"`.

### Task 2: `gl_core` — money, billing math, server clock, digits

**Files:**
- Create: `packages/gl_core/lib/{money,billing,server_clock,digits}.dart`; tests `money_test.dart`, `billing_vectors_test.dart`, `server_clock_test.dart`, `digits_test.dart`

**Interfaces:**
- Produces: `class Money { const Money(int piasters); factory Money.fromJson(num egp); num toJson(); Money operator +(Money o); String format(String languageCode); }` (`'ar'` or `'en'`; `gl_core` is pure Dart, no Flutter imports); `enum DeviceKind { ps3, ps4, ps5, pc, billiard, room }`; `enum DeviceMode { single, multi }`; `class Segment { String deviceId; DeviceMode mode; Money ratePerHour; DateTime startedAtUtc; DateTime? endedAtUtc; }`; `int timeCostEgp(List<Segment> segments, DateTime nowUtc)` (whole EGP, integer math only); `class ServerClock { ServerClock.fromSnapshot({required DateTime serverNowUtc, required DateTime deviceNowUtc}); DateTime nowUtc(); }`; `String normalizeDigits(String s)`; `Money? parseMoney(String s)` (accepts `٣٥٫٥`, `35,5`, `35.5`).

- [ ] **Step 1:** Failing tests: `billing_vectors_test` loads `contracts/billing-vectors.json` and asserts every vector equals `timeCostEgp` (same cases as backend Task 2); `server_clock`: device 10 min fast, snapshot taken → `nowUtc()` equals server time at snapshot and advances with the device clock; `digits`: `normalizeDigits('٠١٠١٢٣٤٥٦٧٨') == '01012345678'`, Persian `۱۲۳`→`123`; `parseMoney('٣٥٫٥') == Money(3550)`, `parseMoney('abc') == null`, `parseMoney('') == null`; `money.format` in `ar` → `٣٥٫٥٠ ج.م`, in `en` → `35.50 EGP`.
- [ ] **Step 2–4:** Run `cd packages/gl_core && dart test` → FAIL → implement → PASS. **Step 5:** Commit `"add gl_core"`.

### Task 3: `gl_ui` — design system, RTL, l10n

**Files:**
- Create: `packages/gl_ui/lib/theme.dart`, `widgets/{status_chip,device_card,money_text,amount_pad,primary_button}.dart`, `l10n/app_ar.arb`, `app_en.arb`, `fonts/` (one OFL Arabic font, regular+bold); golden tests under `test/goldens/`

**Interfaces:**
- Produces: `ThemeData glTheme(Brightness b)`; `enum DeviceVisualState { available, running, paused, disabled }`; `DeviceCard({required String name, required DeviceKind kind, required DeviceVisualState state, Duration? elapsed, Money? accrued, VoidCallback? onTap})`; `AmountPad({required ValueChanged<Money?> onChanged})` (on-screen numpad that emits `Money?`, also accepts hardware-keyboard Arabic digits); `MoneyText(Money m)`.

- [ ] **Step 1:** Failing tests: widget tests `device_card_shows_elapsed_as_hh_mm_ss`; `amount_pad_emits_money_for_arabic_digits`; golden tests for `DeviceCard` in four states × {ar, en} (run on Linux only — golden bytes differ by platform; tag `golden`).
- [ ] **Step 2–4:** FAIL → implement; generate goldens once, inspect them visually (screenshot via `flutter test --update-goldens`, open the PNGs) → PASS. **Step 5:** Commit `"add design system"`.

### Task 4: `gl_api` — typed client and auth

**Files:**
- Create: `packages/gl_api/lib/{client.dart,models.dart}`; tests `client_test.dart`, `contract_test.dart`

**Interfaces:**
- Produces: `class GlApi { GlApi({required Dio dio, required TokenStore tokens}); Future<AuthTokens> login(String phone, String password); Future<FloorDto> floor(String branchId); Future<ActiveSession> startSession({required String deviceId, required String sessionId, required DeviceMode mode, required int controllers}); Future<ReceiptDto> checkout(String sessionId, {required Money discount, required List<PaymentLine> payments}); … one method per contract route }`; `abstract class TokenStore { Future<AuthTokens?> read(); Future<void> write(AuthTokens t); Future<void> clear(); }`; a Dio interceptor: on `401`, call `/auth/refresh` once (single-flight), retry the request once, else `tokens.clear()` and throw `SessionExpired`.

- [ ] **Step 1:** Failing tests (mock HTTP adapter): `login_stores_tokens`; `expired_access_token_refreshes_once_and_retries`; `concurrent_401s_trigger_only_one_refresh`; `failed_refresh_clears_tokens_and_throws_SessionExpired`; `problem_details_maps_to_ApiError_with_status_and_title`; `contract_test`: every path+method in `contracts/openapi.v1.json` has a `GlApi` method (list compared by name table).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add gl_api client"`.

### Task 5: App shell, login, role routing

**Files:**
- Create: `apps/gamelounge_app/lib/app/{router,providers}.dart`, `features/auth/{login_screen,auth_controller}.dart`; tests `auth_flow_test.dart`

**Interfaces:**
- Produces: `authControllerProvider` (`AsyncNotifier<AuthState>`; `AuthState { Role role; String shopId; String? branchId }`); routes `/login`, `/floor` (Cashier default), `/dashboard` (Owner/Manager default); `SecureTokenStore implements TokenStore` using `flutter_secure_storage` (verify); on Windows/web falls back to the same API.

- [ ] **Step 1:** Failing widget tests: `login_with_arabic_digits_phone_succeeds`; `cashier_lands_on_floor`; `owner_lands_on_dashboard`; `cashier_cannot_open_dashboard_route_redirects_to_floor`; `wrong_password_shows_arabic_error`; `logout_clears_tokens_and_returns_to_login`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add login and role routing"`.

### Task 6: Live floor state

**Files:**
- Create: `packages/gl_api/lib/floor_realtime.dart`, `apps/gamelounge_app/lib/features/floor/floor_controller.dart`; tests `floor_controller_test.dart`

**Interfaces:**
- Produces: `abstract class FloorRealtime { Stream<DeviceStateDto> deviceChanges(); Stream<ConnectionStatus> status(); Future<void> join(String branchId); }`; `class FloorState { List<DeviceStateDto> devices; ServerClock clock; ConnectionStatus connection; }`; `floorControllerProvider.family(branchId)` (`AsyncNotifier<FloorState>`) — loads snapshot, builds `ServerClock.fromSnapshot`, merges `DeviceStateChanged`, reloads the snapshot on every reconnect, and polls every 5 s while the hub is down. A first step spikes the SignalR client on web **and** Windows; if it fails, implement `FloorRealtime` over polling only and record the decision in `docs/decisions/realtime.md`.

- [ ] **Step 1:** Failing tests with a fake `FloorRealtime`: `snapshot_then_push_updates_one_device`; `device_clock_10_minutes_fast_still_yields_server_elapsed`; `reconnect_reloads_snapshot`; `hub_down_falls_back_to_polling_every_5s`; `connection_status_is_reconnecting_while_down`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add live floor controller"`.

### Task 7: Cashier floor screen and session actions

**Files:**
- Create: `features/floor/{floor_screen,start_session_sheet,session_actions_sheet}.dart`; tests `floor_screen_test.dart`

**Interfaces:**
- Consumes: `floorControllerProvider`, `GlApi`, `DeviceCard`.
- Produces: grid of `DeviceCard` (1 Hz ticker via a `TickerProvider`-free `Stream.periodic` provider, derived from `ServerClock`); tap available device → `StartSessionSheet(mode, controllers)`; tap running device → `SessionActionsSheet` with pause/resume, change mode, move (device picker listing only available devices), add items, checkout. Each start generates a fresh `sessionId` GUID once per sheet and **reuses it on retry**.

- [ ] **Step 1:** Failing tests: `tapping_available_device_opens_start_sheet`; `start_posts_session_with_generated_guid_and_same_guid_on_retry`; `double_tap_on_start_sends_one_request`; `running_card_shows_ticking_timer` (fake clock advances 61 s → `00:01:01`); `move_sheet_lists_only_available_devices`; `reconnecting_banner_visible_when_connection_down`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add cashier floor screen"`.

### Task 8: Items and checkout

**Files:**
- Create: `features/checkout/{items_sheet,checkout_screen,checkout_controller}.dart`; tests `checkout_test.dart`

**Interfaces:**
- Produces: `CheckoutController` (`Notifier<CheckoutState>`): `BillDto bill` (fetched, then recomputed locally each second with `timeCostEgp` for display), `List<PaymentLine> payments`, `Money discount` (editable only for Manager/Owner), `Money change`; `submit()` is guarded against double submission and keeps the form on failure.

- [ ] **Step 1:** Failing tests: `total_is_time_plus_items_minus_discount`; `cashier_does_not_see_discount_field`; `paid_less_than_total_disables_confirm_and_shows_message`; `cash_overpay_shows_change`; `amount_typed_with_arabic_digits_is_parsed`; `no_open_shift_409_shows_open_shift_prompt`; `token_expiry_during_submit_refreshes_and_keeps_entered_amounts`; `confirm_tapped_twice_submits_once`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add checkout flow"`.

### Task 9: Shifts and drawer

**Files:**
- Create: `features/shift/{shift_screen,open_shift_sheet,close_shift_sheet,expense_sheet}.dart`; tests `shift_test.dart`

**Interfaces:**
- Produces: shift status bar on the floor screen (open/closed, expected drawer); open (`openingCash`), add expense (`amount`, `note`), close (`countedCash`) → shows `ShiftSummaryDto` with difference.

- [ ] **Step 1:** Failing tests: `floor_shows_open_shift_prompt_when_none`; `close_with_running_session_shows_blocking_message_409`; `close_shows_difference_counted_minus_expected`; `expense_requires_positive_amount_and_note`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add shift screens"`.

### Task 10: Owner dashboard

**Files:**
- Create: `features/dashboard/{dashboard_screen,kpi_cards,live_floor_view}.dart`; tests `dashboard_test.dart`

**Interfaces:**
- Produces: cards (today's revenue, drawer expected, running devices, open shift cashier); read-only live floor (reuses `floorControllerProvider`); revenue sparkline for the last 7 days (`fl_chart`, verify) using `GET /reports/revenue?groupBy=day`.

- [ ] **Step 1:** Failing tests: `shows_todays_revenue_from_report`; `running_count_updates_on_push`; `branch_switcher_changes_floor`; `cashier_role_cannot_reach_dashboard`.
- [ ] **Step 2–4:** FAIL → implement (apply the `dataviz` skill to chart colours and labels) → PASS. **Step 5:** Commit `"add owner dashboard"`.

### Task 11: Staff, attendance, advances, payroll

**Files:**
- Create: `features/staff/{staff_list_screen,staff_detail_screen,advance_sheet}.dart`; tests `staff_test.dart`

**Interfaces:**
- Produces: staff list with remaining salary chip; detail with month picker, attendance toggle per day, advance form (`payFromDrawer` switch), payroll card from `PayrollSummary`.

- [ ] **Step 1:** Failing tests: `payroll_card_shows_remaining_2300_for_fixture`; `marking_absent_updates_deduction`; `advance_from_drawer_without_shift_shows_message`; `manager_cannot_create_staff_account_button_hidden`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add staff screens"`.

### Task 12: Reports

**Files:**
- Create: `features/reports/{reports_screen,range_picker}.dart`; tests `reports_test.dart`

**Interfaces:**
- Produces: date-range picker (local dates), tabs for by-day / by-device-kind / by-payment-method, grand total, shift list.

- [ ] **Step 1:** Failing tests: `range_is_inclusive_and_sent_as_local_dates`; `tab_switch_changes_groupBy_param`; `empty_range_shows_empty_state`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add reports"`.

### Task 13: End-to-end check and platform packaging

**Files:**
- Create: `e2e/{package.json,playwright.config.ts,happy-path.spec.ts}`, `apps/gamelounge_app/lib/main_e2e.dart`, `.github/workflows/release.yml`, `docs/release.md`

**Interfaces:**
- Produces: `main_e2e.dart` enabling Flutter's accessibility semantics so Playwright can find widgets by label (verify; fallback: Flutter `integration_test` on web).

- [ ] **Step 1:** Write the failing Playwright test `happy_path`: start API + Postgres locally, serve `flutter build web`; register shop (API call), add branch/device/product via API; log in as cashier in the browser; open shift; start a session; wait 3 real seconds (any positive rate bills exactly `1` EGP under the ceiling rule); checkout cash (total `1`); close shift; log in as owner → the day report shows `1`. Run → FAIL.
- [ ] **Step 2:** Make it pass (fix the gaps it exposes, each with its own unit test in the owning task's area).
- [ ] **Step 3:** Capture Playwright screenshots of every screen (ar + en) and review them for RTL breakage, overflow and unreadable contrast.
- [ ] **Step 4:** `release.yml`: Windows MSIX (or installer), Android app bundle, iOS archive on macOS runner; signing secrets are the owner's to supply. Document in `docs/release.md`.
- [ ] **Step 5:** Run the `security-review` skill on the Flutter code (token storage, logging, deep links). Commit `"add e2e and release pipeline"`; run Graphify again.

---

## Self-review (done)

- **Spec coverage:** floor/timers (T6–7), billing parity (T2 vectors), checkout/discount rule (T8), shifts (T9), owner dashboard (T10), staff pay (T11), reports (T12), roles (T5, per-screen tests), Arabic/RTL/digits (T2–3, Global Constraints), e2e (T13).
- **Type consistency:** `Money`, `Segment`, `DeviceMode`, `ServerClock`, `FloorState`, `GlApi` names are defined in Tasks 2/4/6 and reused unchanged. DTO names mirror Plan 1A (`BillDto`, `ActiveSessionDto`, `ShiftSummaryDto`, `PayrollSummary`).
- **Review Focus** items 1–5 each map to named tests.
- **Known gaps:** package choices and the SignalR client are unverified; Windows/Android/iOS builds are CI-only.
