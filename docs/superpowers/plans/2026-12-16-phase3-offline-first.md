# Phase 3 — Offline-first cashier: implementation plan

> **For agentic workers:** REQUIRED SUB-SKILL: superpowers:executing-plans, task by task, test first.

**Goal:** the cashier keeps working with no server, and every action reaches the server exactly once.

**Architecture:** the till stores a server snapshot plus a queue of commands; the screen state is
`snapshot + queued commands`. A `TillApi` (a `GlApi` subclass) does this behind the methods the screens already
call, so screens barely change. The server applies an ordered batch of commands idempotently and records what
happened, flagging anything odd.

**Tech stack:** ASP.NET Core minimal APIs, EF Core + PostgreSQL; Flutter, Riverpod; a JSON file as the local
store (`localStorage` on web). No local database: one writer and a few hundred records.

**Spec:** `docs/superpowers/specs/2026-12-16-phase3-offline-design.md`

## Global constraints

- Money is `int` piasters in Dart, `decimal(12,2)` in the API. Never `double` for arithmetic.
- All UI text from the ARB files (Arabic template); run `flutter gen-l10n` and commit the output.
- `contracts/openapi.v1.json` and the `gl_api` route table stay equal (contract tests).
- Tenant query filters on every new entity; new staff routes are `AnyStaff`, the flags report `ManagerUp`.
- Own wording; test first; full suites before each commit; commits local on `main`; no push without the owner.

## Review focus

1. The app is killed between sending a batch and reading the answer → the retry applies nothing twice.
2. A command the server cannot apply in the middle of a batch → later commands still apply; the till lists it.
3. The till restarts offline with a stale or changed device clock → timers never go negative; the action is flagged.
4. The sign-in expires during an outage → the queue survives the login screen and is sent afterwards.
5. A second staff member signs in while commands are queued → each is attributed to whoever did it.

## Wire format (all tasks use these names)

```
GET  /api/v1/branches/{branchId}/till?heartbeat=bool  → TillSnapshot
POST /api/v1/branches/{branchId}/till/commands        {commands: TillCommand[]} → {results: CommandResult[], snapshot: TillSnapshot}
GET  /api/v1/reports/flags?from=&to=                  → FlagRow[]

TillSnapshot  {serverNowUtc, devices: DeviceStateDto[], rates: [{deviceId, single, multi}], products: ProductDto[],
               shift: ShiftDto|null, payments: {method: amount}, sessions: [{sessionId, items: SessionItemDto[]}], orders: OrderDto[]}
TillCommand   {id, type, atUtc, byUserId, clockSuspect, sessionId?, deviceId?, orderId?, saleId?, shiftId?, productId?,
               mode?, controllers?, quantity?, unitPrice?, ratePerHour?, amount?, note?, reason?, discount?, total?,
               lines?: [{productId, quantity, unitPrice}], payments?: [{method, amount}]}
type          openShift | expense | closeShift | start | pause | resume | mode | move | item | accept | reject | checkout | sale
CommandResult {id, outcome: applied|duplicate|rejected, code?, detail?}
FlagRow       {atUtc, type, userName, outcome, flags: string[], detail?}
flags         priceChanged | rateChanged | clockSuspect | futureTime | totalMismatch | disabledDevice | cashierDiscount | autoRejectedOrders
```

---

### Task 1: Till snapshot, till presence, customer page

**Files:** create `src/GameLounge.Api/Features/Till/TillSnapshot.cs`; modify `Branch.cs` (`DateTimeOffset? TillSeenAtUtc` + migration),
`PublicOrderEndpoints.cs`, `Program.cs`, `wwwroot/order/app.js`, `strings.json` (via the export tool), ARB `orderPageTillAway`.
Test: `tests/GameLounge.Api.Tests/TillSnapshotTests.cs`.

**Produces:** `TillSnapshotService.BuildAsync(AppDbContext, Guid branchId) : Task<TillSnapshotDto>`; public closed reason `tillAway`.

- `snapshot_has_floor_rates_products_shift_items_and_pending_orders`; other shop → 404; disabled products excluded.
- `menu_is_closed_tillAway_after_90s_without_a_heartbeat` (and open again after one; a branch that never had a till stays open;
  `heartbeat=false` does not count).

### Task 2: Commands — sessions, items, orders, checkout

**Files:** create `Features/Till/{TillCommand.cs,CommandApplier.cs,TillEndpoints.cs}`, `Data/Entities/TillCommandLog.cs` + migration;
modify `SessionItemsService.RemoveAsync` (optional `DateTimeOffset? at`). Test: `TillCommandTests.cs`.

**Produces:** `CommandApplier.ApplyAsync(Guid branchId, TillCommand) : Task<CommandResult>`; one transaction per command
including its log row (primary key = command id).

- `offline_day_replayed_gives_the_tills_times_and_totals` (start, items, pause, resume, move, checkout with past `atUtc`;
  time cost computed from those times; drawer and payments match).
- `the_same_batch_twice_applies_once` → second run all `duplicate`, no new rows.
- `a_rejected_command_does_not_stop_the_next` (start on a busy device → `rejected` `deviceBusy`).
- `checkout_auto_rejects_orders_the_till_never_saw` (flag `autoRejectedOrders`).
- `flags_price_and_rate_differences_future_time_and_cashier_discount`; the till's price is what is billed.
- `commands_are_attributed_to_byUserId_of_the_same_shop`; a `byUserId` of another shop → rejected.

Lenient rules: business oddities are flagged, not refused. Refused: unknown ids, another shop's ids, no open shift for
money, a second active session on a device, invalid amounts.

### Task 3: Commands — shift and counter sale; flags report

**Files:** extend `CommandApplier.cs`; modify `ShiftService.AddEntry` (optional `at`), `ReportEndpoints.cs`.

- `open_expense_sale_close_offline_matches_the_drawer`.
- `repeating_a_sale_id_sells_once`.
- `flags_report_lists_flagged_and_rejected_commands_for_managers_only`.

### Task 4: gl_api

**Files:** modify `packages/gl_api/lib/{client.dart,models.dart}`, regenerate `contracts/openapi.v1.json`.

**Produces:** `Future<Json> tillSnapshot(String branchId, {required bool heartbeat})`,
`Future<Json> sendTillCommands(String branchId, List<Json> commands)`, `Future<List<FlagRow>> flags({required DateTime from, required DateTime to})`.
The till works on raw JSON (it stores exactly what the wire carries).

- Contract test green; `flags` parses; commands are posted unchanged.

### Task 5: The till in the app

**Files:** create `apps/gamelounge_app/lib/offline/{local_store.dart,local_store_io.dart,local_store_web.dart,till_projection.dart,till_api.dart}`.
Test: `apps/gamelounge_app/test/till_api_test.dart`, `till_projection_test.dart`.

**Produces:**
```dart
abstract class LocalStore { Future<Json?> read(); Future<void> write(Json state); }   // MemoryLocalStore, openLocalStore()
Json applyCommand(Json snapshot, Json command);                                       // pure
class TillApi extends GlApi {
  TillApi({required Dio dio, required TokenStore tokens, required LocalStore store, required DateTime Function() deviceNow});
  ValueListenable<TillStatus> get status;            // offline, pending, failed
  Future<void> tick();                               // send the queue, else heartbeat
}
class TillBusy implements Exception {}               // logout with a queue
```
Overrides: `me, branches, logout, floor, products, currentShift, orders, bill, sessionItems, startSession, pause, resume,
changeMode, move, addItem, checkout, createSale, openShift, addExpense, closeShift, acceptOrder, rejectOrder`.
The file store writes a temp file, flushes, then renames over the old one.

- `online_actions_are_sent_at_once_and_server_rejections_surface_as_ApiError`.
- `offline_actions_succeed_locally_and_show_on_the_floor`, `..._are_sent_in_order_when_the_server_returns`.
- `a_restart_offline_keeps_floor_shift_queue_and_timers` (new `TillApi` on the same store; device clock moved back → no
  negative time, `clockSuspect`).
- `a_lost_answer_resends_the_same_ids`.
- `offline_checkout_totals_match_the_server_rule`; short payment, no shift and pending orders are refused locally.
- `logout_is_refused_while_commands_wait`; `a_replay_refusal_lands_in_failed`.
- `me_and_branches_come_from_cache_when_unreachable`.

### Task 6: Wiring and screens

**Files:** modify `app/providers.dart` (`localStoreProvider`, default null; `apiProvider` builds `TillApi` when set),
`main.dart`, `main_e2e.dart`, `app/app.dart`, `logout_button.dart`, `voids_tab.dart`; create `offline/till_status_bar.dart`; ARB keys
`tillOffline({count})`, `tillSending({count})`, `tillFailed({count})`, `tillLogoutBlocked`, `flagsTitle`, one label per flag.

- `the_bar_shows_offline_and_the_waiting_count_and_hides_when_all_sent`.
- `logout_with_a_queue_shows_why`.
- `voids_tab_lists_flagged_actions`.
- A floor reload follows a sync that sent something.

### Task 7: End to end and docs

**Files:** create `e2e/offline.spec.ts`; modify `docs/security.md`, `docs/release.md`, `CLAUDE.md`, roadmap.

- `a_session_run_offline_reaches_the_server_with_equal_totals`: cashier opens a shift; `context.setOffline(true)`; start,
  add an item, check out; reload the page still offline is out of scope on web (no service worker) — the kill-and-reopen case
  is Task 5's restart test; `setOffline(false)`; the bar clears; the owner API shows the same total and drawer.
- Full suites, then the final review.
