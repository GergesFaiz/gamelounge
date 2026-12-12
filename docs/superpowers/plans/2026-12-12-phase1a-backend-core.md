# GameLounge Phase 1A — Backend Core Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A multi-tenant ASP.NET Core API that times gaming sessions, bills them, runs cash shifts, tracks staff pay, reports revenue, and pushes live floor state.

**Architecture:** Two source projects: `GameLounge.Domain` (pure logic: billing, payroll, drawer, phone normalization — no I/O) and `GameLounge.Api` (EF Core + PostgreSQL, minimal-API endpoints grouped by feature folder, SignalR hub). Every tenant table carries `ShopId`, enforced by a global query filter and stamped on save. Time comes from an injected `TimeProvider` so tests control the clock.

**Tech Stack:** .NET 10 / C#, ASP.NET Core minimal APIs, EF Core + Npgsql, PostgreSQL 16, SignalR, xUnit, `WebApplicationFactory`, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-12-gamelounge-design.md` (billing rule, roles table and API contract live there; this plan does not repeat them).

## Global Constraints

- .NET SDK `10.0.x` pinned in `global.json`; `<Nullable>enable</Nullable>`, `<TreatWarningsAsErrors>true</TreatWarningsAsErrors>`.
- Money is `decimal`, stored `numeric(12,2)`; never `double`/`float`.
- All instants are `DateTimeOffset` in UTC, stored `timestamptz`. Business days use the shop's IANA timezone (default `Africa/Cairo`).
- API prefix `/api/v1`; errors are `ProblemDetails`; unknown id **or another shop's id** → `404`.
- Billing rule exactly as in the spec: `ceil(Σ rate × seconds / 3600)` to whole EGP, `0` only for zero seconds.
- Roles: `Owner`, `Manager`, `Cashier` (matrix in spec). Access token 15 min, refresh token 30 days, rotating.
- Tests never touch a shared database: each test class gets its own PostgreSQL database.
- Library APIs named below (EF filters, SignalR auth, `FakeTimeProvider`, OpenAPI, rate limiting, `PasswordHasher`) are **unverified** — confirm against current docs before use.

## Review Focus

Inputs and conditions the spec implies but plain happy-path tests would miss, most likely first:

1. Shop A reads or edits shop B's device/session/shift by guessing its id → `404`, never `200`/`403`. *(pinned in Task 3 and Task 7)*
2. Two cashiers start a session on the same device at the same instant → exactly one `201`, the other `409`; never two active sessions. *(Task 7)*
3. App restarted, or the phone's clock is 10 minutes wrong → the floor snapshot carries `serverNowUtc` and every segment, so any client reproduces the same bill. *(Task 13)*
4. A session crosses local midnight, or the owner edits the hourly rate mid-session → revenue lands on the local day of checkout; the running session keeps its snapshot rate. *(Task 7 and Task 12)*
5. Shift closed while a session is still running → `409`, never silently dropping that revenue from the drawer. *(Task 9)*

---

## File Structure

```
global.json · Directory.Build.props · GameLounge.sln · docker-compose.yml
contracts/billing-vectors.json                 shared with Flutter tests
scripts/dev-setup.sh                           installs .NET 10 + local Postgres
.github/workflows/backend.yml
src/GameLounge.Domain/        Billing/ Payroll/ Drawer/ Phone/      pure logic
src/GameLounge.Api/           Program.cs, Data/ (DbContext, Entities, Migrations),
                              Tenancy/, Auth/, Features/<Feature>/ (endpoints+DTOs), Realtime/
tests/GameLounge.Domain.Tests/
tests/GameLounge.Api.Tests/   Support/ (TestDatabase, ApiFactory, TestClients)
```

---

### Task 1: Solution scaffold, toolchain, CI

**Files:**
- Create: `global.json`, `Directory.Build.props`, `GameLounge.sln`, `docker-compose.yml`, `scripts/dev-setup.sh`, `.github/workflows/backend.yml`, `.gitignore`, `src/GameLounge.Api/Program.cs`, `tests/GameLounge.Api.Tests/Support/ApiFactory.cs`, `tests/GameLounge.Api.Tests/HealthTests.cs`
- Create (empty projects): `src/GameLounge.Domain`, `tests/GameLounge.Domain.Tests`

**Interfaces:**
- Produces: `public partial class Program` (for `WebApplicationFactory<Program>`); `GET /health` → `200`.
- Produces: env var `GL_TEST_PG` = server connection string (no database name) used by all API tests.

- [ ] **Step 1:** Write `scripts/dev-setup.sh`: `apt-get install -y dotnet-sdk-10.0`, ensure the PostgreSQL 16 cluster is running, set the `postgres` password to `postgres`, print the `GL_TEST_PG` export line (`Host=localhost;Username=postgres;Password=postgres`). Run it; `dotnet --list-sdks` shows `10.0.*`.
- [ ] **Step 2:** Scaffold solution and four projects (`dotnet new sln/classlib/web/xunit`), wire references (Api→Domain, tests→their targets, Api tests also `Microsoft.AspNetCore.Mvc.Testing`), add props and `global.json`.
- [ ] **Step 3:** Write failing test `HealthTests.Get_health_returns_200` (`GET /health` → `200`, body `Healthy`). Run `dotnet test tests/GameLounge.Api.Tests --filter HealthTests` → FAIL (404).
- [ ] **Step 4:** Add `app.MapHealthChecks("/health")` and `public partial class Program;`. Run → PASS.
- [ ] **Step 5:** Write `docker-compose.yml` (postgres:16, port 5432) and `backend.yml` (postgres service, `dotnet build -warnaserror`, `dotnet test`). Commit: `git commit -m "scaffold solution, toolchain script, CI"`.

### Task 2: Billing calculator and shared vectors

**Files:**
- Create: `src/GameLounge.Domain/Billing/Segment.cs`, `BillingCalculator.cs`, `contracts/billing-vectors.json`, `tests/GameLounge.Domain.Tests/BillingCalculatorTests.cs`

**Interfaces:**
- Produces: `enum DeviceMode { Single, Multi }`; `record Segment(Guid DeviceId, DeviceMode Mode, decimal RatePerHour, DateTimeOffset StartedAtUtc, DateTimeOffset? EndedAtUtc)`; `static decimal BillingCalculator.TimeCost(IReadOnlyList<Segment> segments, DateTimeOffset nowUtc)`.

- [ ] **Step 1:** Write `contracts/billing-vectors.json` (array of `{name, nowUtc, segments[], expectedTimeCost}`) with these cases, then a theory test `TimeCost_matches_vector(name)` that loads it:
  - `zero_length` → 0 · `one_second_rate20` → 1 · `thirty_min_rate20` → 10 · `thirty_one_min_rate20` → 11
  - `pause_gap`: 0–10 min, paused 10–20, 20–30, rate 20 → 7
  - `mode_change`: 0–30 min single@20 + 30–60 multi@30 → 25
  - `move_device`: 0–30 min PS4@20 + 30–60 PS5@40 → 30
  - `open_segment_uses_now`: one open segment, now = start+60 min, rate 20 → 20
  - `now_before_start_clamps`: now < start → 0
- [ ] **Step 2:** Run `dotnet test tests/GameLounge.Domain.Tests --filter BillingCalculatorTests` → FAIL (type missing).
- [ ] **Step 3:** Implement `TimeCost` with integer-safe decimal math: sum `rate × seconds / 3600` per segment (seconds clamped ≥ 0, open segment ends at `nowUtc`), then `Math.Ceiling` of the total unless the total seconds is 0.
- [ ] **Step 4:** Run → PASS. Commit: `"add billing calculator with shared vectors"`.

### Task 3: Persistence and tenant isolation

**Files:**
- Create: `src/GameLounge.Api/Tenancy/ITenantContext.cs`, `TenantContext.cs`; `Data/AppDbContext.cs`; `Data/Entities/{Shop,Branch,AppUser,TenantEntity}.cs`; first migration; `tests/GameLounge.Api.Tests/Support/TestDatabase.cs`, `ApiFactory.cs` (extend), `TenancyTests.cs`

**Interfaces:**
- Produces: `interface ITenantContext { Guid? ShopId { get; } }`; `abstract class TenantEntity { Guid Id; Guid ShopId; }`; `AppDbContext(DbContextOptions, ITenantContext, TimeProvider)` with a query filter `e.ShopId == tenant.ShopId` on every `TenantEntity`, and `SaveChanges` stamping `ShopId` on added tenant entities that have none. An explicitly set `ShopId` is kept (shop registration needs it); login looks the user up by phone with the filter bypassed, then verifies the password.
- Produces (tests): `TestDatabase.CreateAsync()` → unique `gl_test_<guid>` database on `GL_TEST_PG`, dropped on dispose; `ApiFactory` swaps the connection string and registers `FakeTimeProvider` (verify package) as `TimeProvider`.

- [ ] **Step 1:** Write failing tests: `Entities_saved_for_shop_A_are_invisible_to_shop_B`; `Saving_tenant_entity_stamps_current_ShopId`; `Saving_tenant_entity_without_tenant_throws InvalidOperationException`.
- [ ] **Step 2:** Run `--filter TenancyTests` → FAIL.
- [ ] **Step 3:** Implement context, filters (verify current EF Core filter API), stamping, and generate migration `InitialTenancy`; apply migrations in `TestDatabase`.
- [ ] **Step 4:** Run → PASS. Commit: `"add tenant-isolated persistence"`.

### Task 4: Authentication and phone normalization

**Files:**
- Create: `src/GameLounge.Domain/Phone/PhoneNumber.cs`; `src/GameLounge.Api/Auth/{AuthEndpoints,TokenService,RefreshToken}.cs`; tests `PhoneNumberTests.cs`, `AuthTests.cs`; `tests/GameLounge.Api.Tests/Support/TestClients.cs`

**Interfaces:**
- Produces: `static string PhoneNumber.Normalize(string input)` → `+20…` E.164 (accepts `01012345678`, `+201012345678`, `201012345678`, Arabic-Indic digits `٠١٠١٢٣٤٥٦٧٨`, spaces/dashes); throws `FormatException` otherwise.
- Produces: `POST /api/v1/auth/register-shop {shopName, ownerName, phone, password}` → `201 {accessToken, refreshToken, expiresInSeconds}`; `/login {phone,password}`; `/refresh {refreshToken}`; `/logout {refreshToken}`. JWT claims: `sub`, `shop`, `role`.
- Produces (tests): `TestClients.RegisterShopAsync(factory)` → `(HttpClient authed, Guid shopId)`; `TestClients.AsRole(...)`.

- [ ] **Step 1:** Write failing tests: phone normalization theory (the five accepted forms above → `+201012345678`; `"123"` and `"+441234567890"` throw); `Register_then_login_returns_tokens`; `Wrong_password_returns_401`; `Refresh_rotates_token_and_old_one_is_rejected`; `Reusing_a_rotated_refresh_token_revokes_the_family` (new token also → 401); `Register_with_existing_phone_returns_409` (a phone number belongs to one account across all shops in Phase 1); `Login_accepts_arabic_digit_phone`.
- [ ] **Step 2:** Run `--filter "PhoneNumberTests|AuthTests"` → FAIL.
- [ ] **Step 3:** Implement. Hash passwords with the framework `PasswordHasher` (verify); store refresh tokens hashed (SHA-256) with `RevokedAtUtc` and `ReplacedById`.
- [ ] **Step 4:** Run → PASS. Commit: `"add auth with rotating refresh tokens"`.

### Task 5: Branches and staff accounts

**Files:**
- Create: `src/GameLounge.Api/Features/Branches/*`, `Features/Staff/*`, `Auth/Policies.cs`; tests `BranchTests.cs`, `StaffTests.cs`

**Interfaces:**
- Consumes: Task 4 tokens. Produces: policies `OwnerOnly`, `ManagerUp`, `AnyStaff`; `POST /branches {name}`, `GET /branches`; `POST /staff {name, phone, password, role, monthlySalary}`, `GET /staff`, `PATCH /staff/{id} {name?, role?, monthlySalary?, isActive?}`; entities `Branch`, `AppUser.MonthlySalary`.

- [ ] **Step 1:** Failing tests: `Owner_creates_branch_and_staff`; `Cashier_cannot_create_staff_403`; `Manager_cannot_create_staff_403`; `Staff_list_excludes_other_shops`; `Deactivated_staff_cannot_login_401`; `Owner_role_cannot_be_assigned_via_staff_endpoint_422`.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement endpoints and policies; migration `BranchesAndStaff`. **Step 4:** Run → PASS. **Step 5:** Commit `"add branches and staff"`.

### Task 6: Devices and rates

**Files:**
- Create: `Data/Entities/{Device,DeviceRate}.cs`, `Features/Devices/*`; test `DeviceTests.cs`

**Interfaces:**
- Produces: `enum DeviceKind { Ps3, Ps4, Ps5, Pc, Billiard, Room }`; `POST /branches/{branchId}/devices {name, kind}`, `GET …/devices`, `PATCH /devices/{id} {name?, isActive?}`, `PUT /devices/{id}/rates {single, multi}` (both `decimal` ≥ 0, ≤ 10 000).

- [ ] **Step 1:** Failing tests: `Manager_creates_device_with_rates`; `Cashier_cannot_create_device_403`; `Duplicate_name_in_branch_409`; `Negative_rate_422`; `Other_shops_branch_returns_404`; `Rate_change_does_not_alter_existing_segments` (asserted again in Task 7).
- [ ] **Step 2–4:** Run FAIL → implement (migration `Devices`) → PASS. **Step 5:** Commit `"add devices and rates"`.

### Task 7: Sessions

**Files:**
- Create: `Data/Entities/{Session,SessionSegment}.cs`, `Features/Sessions/{SessionEndpoints,SessionService,Dtos}.cs`; migration `Sessions` including partial unique index; test `SessionTests.cs`

**Interfaces:**
- Consumes: `BillingCalculator`, devices/rates (Task 6).
- Produces: `enum SessionStatus { Running, Paused, Closed }`; unique index `ux_session_active_per_device` on `DeviceId` where `Status <> Closed`.
- Produces: `POST /devices/{deviceId}/sessions {sessionId, mode, controllers}` → `201`/`200` (same `sessionId` again returns the existing session); `POST /sessions/{id}/pause|resume`; `POST /sessions/{id}/mode {mode}`; `POST /sessions/{id}/move {deviceId}`; `GET /sessions/{id}/bill` → `BillDto(Guid SessionId, decimal TimeCost, decimal ItemsTotal, decimal Discount, decimal Total, DateTimeOffset ServerNowUtc)`.
- Produces: `SessionService.ToActiveDto(Session) → ActiveSessionDto(Guid SessionId, DeviceMode Mode, int Controllers, SegmentDto[] Segments)` (used by floor in Task 13).

- [ ] **Step 1:** Failing tests (clock = `FakeTimeProvider`): `Start_opens_segment_with_snapshot_rate`; `Start_with_same_sessionId_twice_is_idempotent`; `Two_parallel_starts_on_one_device_give_one_201_and_one_409`; `Start_on_disabled_device_422`; `Pause_then_resume_excludes_paused_time_from_bill`; `Mode_change_snapshots_new_rate`; `Move_to_busy_device_409`; `Move_keeps_history_and_bills_each_rate`; `Rate_edit_mid_session_does_not_change_running_segment`; `Other_shops_session_returns_404`; `Pause_on_paused_409`.
- [ ] **Step 2:** Run `--filter SessionTests` → FAIL. **Step 3:** Implement; map the unique-violation to `409`. **Step 4:** Run → PASS. **Step 5:** Commit `"add sessions with segment billing"`.

### Task 8: Products and session items

**Files:**
- Create: `Data/Entities/{Product,SessionItem}.cs`, `Features/Products/*`, extend `Features/Sessions`; test `ProductTests.cs`

**Interfaces:**
- Produces: `POST|GET /products {name, price, category}`, `PATCH /products/{id}`; `POST /sessions/{id}/items {productId, quantity}` (negative quantity removes, floor at 0). Items snapshot `Name` and `UnitPrice`. `Bill.ItemsTotal = Σ unitPrice × qty`.

- [ ] **Step 1:** Failing tests: `Item_snapshots_price_when_product_price_changes_later`; `Adding_item_to_closed_session_409`; `Removing_more_than_added_clamps_to_zero`; `Cashier_cannot_create_product_403`; `Bill_total_is_time_plus_items`.
- [ ] **Step 2–4:** FAIL → implement (migration `Products`) → PASS. **Step 5:** Commit `"add products and session items"`.

### Task 9: Shifts and cash drawer

**Files:**
- Create: `src/GameLounge.Domain/Drawer/DrawerCalculator.cs`; `Data/Entities/{Shift,DrawerEntry}.cs`; `Features/Shifts/*`; tests `DrawerCalculatorTests.cs`, `ShiftTests.cs`

**Interfaces:**
- Produces: `enum PaymentMethod { Cash, InstaPay, Wallet }` (Domain; reused by Task 10); `enum DrawerEntryKind { CashPayment, Expense, StaffAdvance }`; `record DrawerEntry(DrawerEntryKind Kind, decimal Amount)` (amount always positive; `CashPayment` adds, others subtract); `static decimal DrawerCalculator.ExpectedCash(decimal openingCash, IEnumerable<DrawerEntry> entries)`. `ShiftSummaryDto.PaymentsByMethod` is an empty dictionary until Task 10 writes `Payment` rows.
- Produces: `POST /branches/{id}/shifts/open {openingCash}`; `GET /branches/{id}/shifts/current`; `POST /shifts/{id}/drawer-entries {kind: Expense, amount, note}`; `POST /shifts/{id}/close {countedCash}` → `ShiftSummaryDto(decimal OpeningCash, decimal ExpectedCash, decimal CountedCash, decimal Difference, Dictionary<PaymentMethod,decimal> PaymentsByMethod)`.

- [ ] **Step 1:** Failing tests: domain `Expected_cash_is_opening_plus_cash_minus_expenses_and_advances` (200 + 150 − 50 − 100 = 200; non-cash ignored); API `Only_one_open_shift_per_branch_409`; `Close_with_running_session_409`; `Close_with_paused_session_409`; `Close_reports_difference_counted_minus_expected`; `Cashier_cannot_close_someone_elses_shift_403`; `Expense_on_closed_shift_409`.
- [ ] **Step 2–4:** FAIL → implement (migration `Shifts`) → PASS. **Step 5:** Commit `"add shifts and drawer"`.

### Task 10: Checkout and payments

**Files:**
- Create: `Data/Entities/Payment.cs`, `Features/Sessions/CheckoutEndpoint.cs`; test `CheckoutTests.cs`

**Interfaces:**
- Consumes: the open `Shift` of the device's branch and `DrawerEntry`/`PaymentMethod` (Task 9).
- Produces: `POST /sessions/{id}/checkout {discount, payments:[{method, amount}]}` → `200 ReceiptDto(Guid SessionId, decimal Total, decimal Paid, decimal Change, DateTimeOffset ClosedAtUtc)`. Closes the open segment, sets `Closed`, creates `Payment` rows (`Cash` payments also create a `CashPayment` drawer entry for `min(amount, total − nonCash)`).

- [ ] **Step 1:** Failing tests: `Checkout_without_open_shift_409`; `Paid_less_than_total_422`; `Discount_by_cashier_403`; `Discount_above_total_422`; `Cash_overpay_returns_change`; `Mixed_cash_and_instapay_records_both`; `Checkout_twice_409`; `Checkout_stops_the_clock` (later `GET /bill` unchanged after time advances); `Closing_shift_lists_payments_by_method` (Cash 100 + InstaPay 50 → both appear in `PaymentsByMethod`).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add checkout"`.

### Task 11: Attendance, advances, payroll

**Files:**
- Create: `src/GameLounge.Domain/Payroll/PayrollCalculator.cs`; `Data/Entities/{AttendanceRecord,Advance}.cs`; `Features/StaffMoney/*`; tests `PayrollCalculatorTests.cs`, `StaffMoneyTests.cs`

**Interfaces:**
- Produces: `record PayrollSummary(decimal DailyRate, decimal AbsenceDeduction, decimal AdvancesTotal, decimal Remaining)`; `static PayrollSummary PayrollCalculator.Summarize(decimal monthlySalary, int absentDays, decimal advancesTotal)` with `DailyRate = salary / 30`.
- Produces: `POST /staff/{id}/attendance {date, status: Present|Absent, checkIn?, checkOut?}` (one record per staff per local date, upsert); `POST /staff/{id}/advances {amount, note, payFromDrawer}` (when `payFromDrawer`, also adds a `StaffAdvance` drawer entry to the open shift); `GET /staff/{id}/payroll?month=YYYY-MM` → `PayrollSummary` + lists.

- [ ] **Step 1:** Failing tests: domain `Salary_3000_two_absences_advance_500_remaining_2300`; `Remaining_never_below_zero`; API `Attendance_upsert_replaces_same_day`; `Advance_from_drawer_without_open_shift_409`; `Advance_from_drawer_reduces_expected_cash`; `Payroll_only_counts_requested_month`; `Cashier_cannot_read_payroll_403`.
- [ ] **Step 2–4:** FAIL → implement (migration `StaffMoney`) → PASS. **Step 5:** Commit `"add attendance, advances, payroll"`.

### Task 12: Reports

**Files:**
- Create: `Features/Reports/*`; test `ReportTests.cs`

**Interfaces:**
- Produces: `GET /reports/revenue?from=YYYY-MM-DD&to=YYYY-MM-DD&groupBy=day|deviceKind|paymentMethod` → `{rows:[{key, total, sessions}], grandTotal}` where `from`/`to` are **local dates** in the shop timezone, inclusive; revenue is attributed to the local date of `ClosedAtUtc`. `GET /reports/shifts?from&to` → list of `ShiftSummaryDto`.

- [ ] **Step 1:** Failing tests (winter, Cairo = UTC+2): `Checkout_at_2027-01-15T22:30Z_counts_on_2027-01-16`; `Checkout_at_2027-01-15T21:30Z_counts_on_2027-01-15`; `Group_by_device_kind_sums_per_kind`; `Group_by_payment_method_splits_mixed_payments`; `Range_is_inclusive_both_ends`; `Other_shops_revenue_excluded`; `Cashier_403`.
- [ ] **Step 2–4:** FAIL → implement with a SQL-side local-date conversion → PASS. **Step 5:** Commit `"add revenue and shift reports"`.

### Task 13: Floor snapshot and realtime hub

**Files:**
- Create: `Features/Floor/FloorEndpoints.cs`, `Realtime/{FloorHub,IFloorNotifier,FloorNotifier}.cs`; wire notifier calls into Tasks 7–10 services; tests `FloorTests.cs`, `FloorHubTests.cs`

**Interfaces:**
- Produces: `GET /branches/{id}/floor` → `FloorDto(DateTimeOffset ServerNowUtc, DeviceStateDto[] Devices)`; `DeviceStateDto(Guid DeviceId, string Name, DeviceKind Kind, DeviceStatus Status /*Available|Running|Paused|Disabled*/, ActiveSessionDto? Session)` (reuses Task 7 `ActiveSessionDto`, which includes all segments).
- Produces: hub `/hubs/floor` (JWT; token also accepted as `access_token` query for WebSockets — verify); client calls `JoinBranch(Guid branchId)` (rejected if not in caller's shop); server sends `DeviceStateChanged(DeviceStateDto)` and `ShiftChanged(ShiftSummaryDto?)` to group `branch:{id}`; `interface IFloorNotifier { Task DeviceChanged(Guid shopId, Guid branchId, DeviceStateDto state); Task ShiftChanged(Guid shopId, Guid branchId, ShiftSummaryDto? shift); }`.

- [ ] **Step 1:** Failing tests: `Floor_returns_server_time_and_all_segments` (the client can recompute the bill); `Floor_for_other_shops_branch_404`; hub: `Unauthenticated_connection_rejected`; `Join_other_shops_branch_fails`; `Start_session_pushes_DeviceStateChanged_to_joined_client`; `Client_of_shop_B_receives_nothing_from_shop_A`.
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit `"add floor snapshot and realtime hub"`.

### Task 14: API contract snapshot

**Files:**
- Create: `contracts/openapi.v1.json`, `tests/GameLounge.Api.Tests/OpenApiContractTests.cs`

**Interfaces:**
- Produces: `GET /openapi/v1.json` (built-in generator — verify); test fails when the generated document differs from `contracts/openapi.v1.json`; `UPDATE_CONTRACT=1` rewrites it. The Flutter client (Plan 1B) is checked against this file.

- [ ] **Step 1:** Failing test `Generated_openapi_matches_committed_contract`. **Step 2:** Run → FAIL (no file). **Step 3:** Enable OpenAPI generation, run once with `UPDATE_CONTRACT=1`, review the diff by eye (every route in the spec's contract section is present). **Step 4:** Run → PASS. **Step 5:** Commit `"snapshot openapi contract"`.

### Task 15: Hardening, container image, security gate

**Files:**
- Create: `src/GameLounge.Api/Dockerfile`, extend `docker-compose.yml` (api + db), `Program.cs` (rate limiting, CORS allow-list, security headers, structured logging); tests `HardeningTests.cs`; `docs/security.md`

**Interfaces:**
- Produces: auth endpoints limited to 10 requests/minute per IP; config `Cors:AllowedOrigins`; response headers `X-Content-Type-Options: nosniff`, `Cache-Control: no-store` on auth routes.

- [ ] **Step 1:** Failing tests: `Eleventh_login_attempt_in_a_minute_returns_429`; `Auth_responses_are_no_store`; `Unlisted_origin_gets_no_CORS_headers`. **Step 2–4:** FAIL → implement (verify rate-limiting API) → PASS.
- [ ] **Step 5:** Run the `security-review` skill on the branch; fix findings with tests. Record results in `docs/security.md`.
- [ ] **Step 6:** On a machine with Docker and an LLM key, run `docker compose up -d` then `strix -n -t http://localhost:8080 -m standard --fail-on high` (flags per `strix --help`; our own staging data only). Triage findings; fix confirmed ones test-first. This step cannot run in the current cloud container (no Docker daemon).
- [ ] **Step 7:** Commit `"harden api and add container image"`. Then run the Graphify skill (`/graphify .`) so later phases navigate the codebase from the graph.

---

## Self-review (done)

- **Spec coverage:** goals → sessions (T7), pricing (T2/T6), products (T8), shifts/drawer (T10), staff pay (T11), reports (T12), live floor (T13), roles (T5 + per-task 403 tests), contract (T14), security (T15). Auth/tenancy (T3/T4) cover constraints.
- **Type consistency:** `Segment`, `DeviceMode`, `BillDto`, `ActiveSessionDto`, `DrawerEntry`, `ShiftSummaryDto`, `PayrollSummary` are defined once and reused with identical names.
- **Review Focus** items 1–5 each have a named test in the owning task.
- **Known gap:** every `verify` marker above is an unchecked library assumption (see spec).
