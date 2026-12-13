# Phase 1B execution ledger

Copied from the executor's working ledger when the branch was finished, so the rulings and deferred items outlive the workspace. Lines are verbatim.

```
# SDD ledger — plan: /home/user/gamelounge/docs/superpowers/plans/2026-12-12-phase1b-flutter-apps.md

Spec: docs/superpowers/specs/2026-12-12-gamelounge-design.md (read). Backend contract: contracts/openapi.v1.json (Phase 1A, merged to main 7d8364b).

## Pre-flight (interfaces between tasks, and against the shipped 1A contract)
- T2→T3: DeviceCard consumes Money, DeviceKind from gl_core — consistent.
- T2→T6/T8: ServerClock, Segment, timeCostEgp consumed by floor and checkout — consistent.
- T4→T5: TokenStore implemented by SecureTokenStore — consistent.
- T4 vs 1A contract: startSession returns SessionDto (1A ruling), not ActiveSession. Ruling: GlApi.startSession returns SessionDto; floor keeps ActiveSessionDto from snapshots/pushes — cost if wrong: none (names follow the contract).
- T4/T9 vs 1A contract: ShiftSummaryDto.CountedCash/Difference are nullable while open (1A final fix). Ruling: Dart model uses Money? for both; close screen shows difference only when non-null — cost if wrong: none.
- T11 vs 1A contract: POST /staff/{id}/advances needs branchId when payFromDrawer (1A ruling). Ruling: advance sheet sends the active branch — cost if wrong: none.
- T7 vs 1A: start/mode/move answer 422 "Set this device's rate…" for an unpriced device (1A final fix). Ruling: show the server's message in the start sheet; owner sets rates in a later phase screen (no rates editor is in Plan 1B) — cost if wrong: owner must set rates via API until a settings screen lands.
- T6 vs 1A: DeviceStateChanged carries no serverNowUtc (1A deferred minor). Ruling: pushes reuse the ServerClock from the last snapshot (snapshot reloaded on every reconnect) — cost if wrong: drift only if the device clock jumps while connected.
Task 1: note: Flutter 3.50.3 / Dart 3.14.3 confirmed as current stable (releases_linux.json). Material lives in package `material_ui` (import 'package:material_ui/material_ui.dart'), templates use dot-shorthands. go_router ^18.2.0.
Task 1: Ruling: path dependencies (plan) rather than pub workspaces — cost if wrong: separate `pub get` per package.
Task 1: Ruling: CI `dart test`/`flutter test` steps for packages have no tests until Tasks 2–4 add them; CI is not runnable here (no remote) — cost if wrong: a red CI run if pushed between tasks.
Task 1: complete (commits 7d8364b..4160a6b, tests: bash -c 'cd apps/gamelounge_app && flutter test' → exit 0 — 00:00 +1: All tests passed! (log: task-1-tests.log))
Task 2: Ruling: parseMoney treats "," as a decimal separator (plan) so it rejects thousands separators and >2 decimals ("1,250" → null, never 12.50) — cost if wrong: cashiers must type 1250 without separators.
Task 2: complete (commits 4160a6b..ad3b52d, tests: bash -c 'cd packages/gl_core && dart test' → exit 0 — +38: All tests passed! (log: task-2-tests.log))
Task 3: Ruling: font = IBM Plex Sans Arabic (SIL OFL, Regular+Bold, google/fonts repo) — covers Arabic and Latin in one family — cost if wrong: swap two TTFs.
Task 3: Ruling: in Arabic, timers and money use Arabic-Indic digits (consistent with the plan's `٣٥٫٥٠ ج.م`); added gl_core `localizeDigits` (test-first) for that — cost if wrong: one-line switch if cashiers prefer Western digits.
Task 3: Ruling: l10n lives in gl_ui (GlLocalizations, Arabic template ARB); generated files are committed because `flutter gen-l10n` does not run automatically for packages — cost if wrong: regenerate after ARB edits (documented in l10n.yaml use).
Task 3: Ruling: golden helper loads the bundled font and the SDK's MaterialIcons font so goldens show real glyphs; goldens inspected by eye (RTL order, Arabic digits, four distinct states) — cost if wrong: none.
Task 3: complete (commits ad3b52d..c636773, tests: bash -c 'cd packages/gl_ui && flutter test && cd ../gl_core && dart test' → exit 0 — +40: All tests passed! (log: task-3-tests.log))
Task 4: complete (commits c636773..8c5c35d, tests: bash -c 'cd packages/gl_api && dart test' → exit 0 — +15: All tests passed! (log: task-4-tests.log))
Task 5: Ruling: branchId = first branch from GET /branches (Me has no branch) — shops have one branch in Phase 1; a branch picker comes when multi-branch matters — cost if wrong: a multi-branch cashier lands on the alphabetically first branch.
Task 5: Ruling: added /splash route + stored_tokens_skip_login_on_restart test and SecureTokenStore unit tests beyond the brief — startup with saved tokens needs a non-login holding screen — cost if wrong: none.
Task 5: Ruling: placeholder FloorScreen/DashboardScreen with LogoutButton; Tasks 7/10 replace bodies — cost if wrong: none.
Task 5: complete (commits 8c5c35d..e7b3023, tests: bash -c 'cd apps/gamelounge_app && flutter test' → exit 0 — 00:03 +10: All tests passed! (log: task-5-tests.log))
Task 6: Ruling: own minimal SignalR JSON/WebSocket client instead of signalr_netcore — that package needs the Flutter SDK (gl_api is pure Dart) and lists no web support; spike + live test pass against the real hub (docs/decisions/realtime.md) — cost if wrong: if the server ever requires negotiation the hub stays down and the app falls back to 5 s polling (live test catches it).
Task 6: Ruling: FloorRealtime adds `ConnectionStatus get current` and `close()`; ConnectionStatus = connecting/connected/reconnecting/closed — the controller needs the initial status and must close the socket on dispose — cost if wrong: none.
Task 6: Ruling: snapshot reloads on every `connected` (also the first) to cover pushes missed between snapshot and join; polling runs whenever status != connected — cost if wrong: one extra GET per connect.
Task 6: Ruling: floorControllerProvider is autoDispose.family; leaving the floor closes the socket — cost if wrong: reconnect on return to floor.
Task 6: note: live test packages/gl_api/test/live_floor_realtime_test.dart (tag live, skipped by default).
Task 6: complete (commits e7b3023..9adf483, tests: bash -c 'cd packages/gl_api && dart test && cd ../../apps/gamelounge_app && flutter test' → exit 0 — 00:03 +17: All tests passed! (log: task-6-tests.log))
Task 7: Ruling: timer asserted in Arabic-Indic digits ('٠٠:٠١:٠١') not '00:01:01' — app default locale is ar and Task 3 ruled localized digits — cost if wrong: none (same value).
Task 7: Ruling: newGuid() (v4, Random.secure) in gl_core instead of the uuid package — 10 lines, tested — cost if wrong: none.
Task 7: Ruling: session actions sheet is one sheet with internal views (actions/move/items) and reads the device live from the floor controller; checkout button deferred to Task 8 — cost if wrong: none.
Task 7: Ruling: added errorText(e, t) — ApiError.message is nullable; a null message previously meant "no error shown" on login — cost if wrong: none.
Task 7: extra tests: move_posts_target_device, pause_on_running_session_posts_pause, gl_core guid tests.
Task 7: complete (commits 9adf483..7fd82f1, tests: bash -c 'cd apps/gamelounge_app && flutter test' → exit 0 — 00:04 +25: All tests passed! (log: task-7-tests.log))
Task 8: Ruling: no separate items_sheet.dart — adding items already lives in Task 7's session actions sheet (items view) — cost if wrong: none.
Task 8: Ruling: CheckoutController is Notifier.autoDispose.family(CheckoutArgs(branchId, sessionId)); typed amounts live in a keep-alive checkoutDraftsProvider keyed by sessionId, so an expired session → login → back (AuthController.returnTo) restores them — cost if wrong: a draft for an abandoned checkout lingers in memory until app restart.
Task 8: Ruling: time cost shown = local timeCostEgp(floor segments, floor ServerClock) each second; items/discount from GET bill. If the server's total moved past the typed amount (422), the error reads "server message — the bill was updated" and the bill reloads — cost if wrong: cashier retypes once in the rare minute-boundary case.
Task 8: Ruling: 409 → GET current shift; only a null shift shows the open-shift prompt (other 409s show the server message); the "open shift" button arrives with the shift screen in Task 9 — cost if wrong: none.
Task 8: Ruling: confirm is disabled while a payment problem exists (live message shown once anything is typed) instead of showing it only on tap — matches the test name "disables confirm and shows message" — cost if wrong: none.
Task 8: extra tests: split_payment_sends_each_method, non_cash_over_total_is_refused, refresh_failure_returns_to_login_and_keeps_entered_amounts; dashboard got a temporary nav-floor button (Task 10 builds real nav).
Task 8: complete (commits 7fd82f1..4712c77, tests: bash -c 'cd apps/gamelounge_app && flutter test' → exit 0 — 00:09 +36: All tests passed! (log: task-8-tests.log))
Task 9: Ruling: close-shift 409 shows the Arabic "check out every running device" message when the floor has an open session, else the server's message — server text is English and the 409 has two causes — cost if wrong: a 409 for another reason while sessions run shows the wrong (but harmless) hint.
Task 9: Ruling: currentShiftProvider (FutureProvider.autoDispose.family) is invalidated after open/expense/close/checkout; ShiftChanged pushes are not consumed yet — cost if wrong: another cashier's checkout updates the expected-drawer bar only on the next local action or screen visit.
Task 9: Ruling: floor_harness registers an open shift by default; open_shift test also checks the 201 → bar flips to shift-bar — cost if wrong: none.
Task 9: complete (commits 4712c77..a53f21f, tests: bash -c 'cd apps/gamelounge_app && flutter test' → exit 0 — 00:17 +40: All tests passed! (log: task-9-tests.log))
Task 10: Ruling: one revenue request (last 7 days, groupBy=day) feeds both the today KPI (last row) and the sparkline; revenue is shop-wide (endpoint has no branch filter) — cost if wrong: KPI shows shop total, not branch total, for multi-branch owners.
Task 10: Ruling: "today" = device local calendar date (till runs in shop time zone) — cost if wrong: a device set to another zone shifts the 7-day window by a day.
Task 10: Ruling: chart colour GlColors.chart #1FB396 — dataviz validator FAILED brand teal #2BD4B4 on the dark surface (L 0.781 outside 0.48–0.70); #1FB396 passes all checks. One series → no legend; tooltip + Semantics label carry values; time axis forced LTR — cost if wrong: none.
Task 10: Ruling: "running devices" counts running + paused (occupied) — cost if wrong: count includes paused.
Task 10: Ruling: DeviceCard timer and amount scale down (FittedBox) and grid cells grew to 176 px — dashboard cards overflowed at 240 px width; goldens regenerated and inspected — cost if wrong: none.
Task 10: Ruling: LiveDeviceCard extracted to floor/live_device_card.dart with readOnly flag; AuthController.selectBranch switches branch (floor family re-keys, realtime re-joins) — cost if wrong: none.
Task 10: complete (commits a53f21f..b089b59, tests: bash -c 'cd packages/gl_ui && flutter test && cd ../../apps/gamelounge_app && flutter test' → exit 0 — 00:13 +44: All tests passed! (log: task-10-tests.log))
Task 11: Ruling: "2300 fixture" defined in the test (salary 3000, 2 absent days × 100, advances 500) — spec names no fixture; remaining is the server's figure, the app only displays it — cost if wrong: none.
Task 11: Ruling: attendance toggle = tap a day: absent → Present, otherwise → Absent; future days disabled; payroll reloaded after each save — cost if wrong: none.
Task 11: Ruling: advance 409 with payFromDrawer shows the Arabic "no open shift" message; branchId = the device's selected branch — cost if wrong: none.
Task 11: Ruling: added a minimal owner-only create-staff sheet (name/phone/password ≥ 8/role cashier|manager/salary) so the hidden-button test has a real counterpart; staff list shows one payroll request per person for the remaining chip — cost if wrong: N requests on large staff lists.
Task 11: extra tests: tapping_an_absent_day_marks_it_present, owner_sees_create_staff_button.
Task 11: complete (commits b089b59..26db8b1, tests: bash -c 'cd apps/gamelounge_app && flutter test' → exit 0 — 00:13 +50: All tests passed! (log: task-11-tests.log))
Task 12: Ruling: reports = range presets (today / last 7 days default / this month / custom date-range picker) + tabs; each group-by shown as a table with one thin proportional bar per row (dataviz: one series, no legend, values in text inks, validated chart colour) — cost if wrong: none.
Task 12: Ruling: shift list rows have no dates (ShiftSummaryDto carries none) — labelled "Shift N" with expected/counted/difference — cost if wrong: owners can't tell which day a shift was; needs openedAt in the DTO (backend change, deferred).
Task 12: extra test: shifts_tab_lists_closed_shifts.
Task 12: complete (commits 26db8b1..edaa734, tests: bash -c 'cd apps/gamelounge_app && flutter test' → exit 0 — 00:18 +54: All tests passed! (log: task-12-tests.log))
Task 13: Ruling: e2e runs the web build from lib/main_e2e.dart (ensureSemantics + locale from ?lang=) instead of the prod entrypoint — Playwright needs the semantics tree and a way to pick ar/en per project — cost if wrong: e2e covers a slightly different entrypoint (two lines differ).
Task 13: Ruling: typeInto types key by key with select-all/verify/retry up to 3x — Flutter web drops the first keystrokes right after focus; fill() left fields empty — cost if wrong: masks a real input bug (mitigated: assertion compares final value).
Task 13: Ruling: e2e pins @playwright/test 1.63.0 to match the preinstalled browsers — avoids a second browser download — cost if wrong: CI must install matching browsers (documented in docs/release.md).
Task 13: Ruling: login clears the password field on submit and calls TextInput.finishAutofillContext on success — e2e found the password left in hidden DOM inputs on web after login — test submitted_password_is_cleared_from_the_field RED→GREEN.
Task 13: Ruling: shift bar chevron chosen by Directionality (rounded chevrons don't mirror) — en screenshot showed it pointing backwards — test shift_bar_chevron_points_forward_{ar,en} RED→GREEN.
Task 13: Ruling: e2e phones = Date.now()%1e6 + 2 random digits — the earlier slice() kept only the slow leading digits, so reruns reused phones; the API correctly answered 409 (cross-shop check + unique index verified in StaffEndpoints/AuthEndpoints), and the test then failed login — no backend change — cost if wrong: rare collision flake (1 in 100 per ms).
Task 13: complete (commits edaa734..15889a2, tests: bash -c 'cd apps/gamelounge_app && flutter test' → exit 0 — 00:16 +59: All tests passed! (log: task-13-tests.log))
Final review: opus subagent, verdict "With fixes" (1 Critical, 5 Important, 13 Minor).
Final: re-graded #7 (transient refresh failure logs out), #9 (English server text in Arabic UI — Global Constraint), #12 (closed shift shows open after dismissing summary) Minor→Important by effect on the cashier.
Final: fixed #1 Android release manifest lacks INTERNET — android_release_manifest_requests_internet RED→GREEN, suite 72/72
Final: fixed #2a reconnect reload dropped during a hung poll — reconnect_during_a_hung_poll_still_reloads_afterwards RED→GREEN, suite 72/72
Final: fixed #2b older snapshot wipes newer push — push_arriving_during_a_reload_survives_the_older_snapshot RED→GREEN, suite 72/72
Final: fixed #3 ServerClock follows wall-clock corrections — wall_clock_correction_while_connected_does_not_move_timers RED→GREEN (ServerClock now monotonic), gl_core 46/46, suite 72/72
Final: fixed #4 parseMoney wraps/throws on long input — rejects overlong "…" x3 RED→GREEN, gl_core 46/46
Final: fixed #5 owner/manager stuck on floor — owner_can_go_from_floor_back_to_dashboard RED→GREEN, suite 72/72
Final: fixed #6 mistaken item cannot be removed — a_mistaken_item_can_be_removed / adding_an_item_shows_its_count RED→GREEN, suite 72/72
Final: fixed #7 refresh network/5xx failure ends the session — refresh_lost_to_the_network_keeps_the_session / refresh_hitting_a_server_error_keeps_the_session RED→GREEN, gl_api 25/25
Final: fixed #9 English server messages in Arabic UI — error_text_test (4) RED→GREEN, suite 72/72
Final: fixed #12 closed shift looks open after dismissing summary — dismissing_the_summary_still_shows_the_shift_closed RED→GREEN, suite 72/72
Final: e2e re-run ar+en PASS after fixes; ar staff assertion now also matches a merged button label (Flutter semantics merge) — test-only change.
Final: minor (deferred): #8 sessionExpired() without returnTo overwrites a pending checkout return path (draft survives).
Final: minor (deferred): #10 checkout retry after a lost-but-landed response shows "already checked out" instead of treating it as done.
Final: minor (deferred): #11 expense/advance/item POSTs have no idempotency key; a retry after timeout can double-record (contract gap).
Final: minor (deferred): #13 staff month chevrons hard-coded for RTL (wrong in English).
Final: minor (deferred): #14 dashboard revenue/drawer KPIs not refreshed on pushes, no pull-to-refresh, no midnight rollover.
Final: minor (deferred): #15 runAction/login catch only API exceptions; an unexpected parse error leaves a spinner stuck.
Final: minor (deferred): #16 AmountPad numpad built in gl_ui but unused by the app (plan deviation).
Final: minor (deferred): #17 starting offline with valid tokens lands on login with no retry.
Final: minor (deferred): #18 actions sheet spins forever if another till ends/moves the session while it is open.
Final: minor (deferred): #19 'ج.م' suffix duplicated in amount_field and checkout_screen.
Final: Ruling: hub connections not dropped on token expiry/deactivation — backend Phase 1A concern; access tokens live 15 min — cost if wrong: a deactivated cashier keeps seeing floor pushes until reconnect.
Final: Ruling: no branch picker for cashiers / shop-wide dashboard revenue — Phase 1 assumes one branch per cashier and the contract has no per-branch revenue — cost if wrong: multi-branch shops see shop totals.
Final: Ruling: InstaPay exact amount can be overtaken by the 1-EGP ceiling tick while paying — inherent to the spec-pinned billing rule; checkout reloads the bill on 422 — cost if wrong: cashier re-enters one amount.
Final: Ruling: no offline mode, no rates editor, placeholder ids/icons, Linux-only goldens, unbuilt Windows/Android/iOS — spec non-goals or documented in docs/release.md — cost if wrong: discovered on first device install.
```
