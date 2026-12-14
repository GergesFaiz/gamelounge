# GameLounge Phase 2 — Counter Sales, QR Ordering, Order Alerts Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Cashiers sell products without a device, players order from a per-device QR page, orders reach every till of the branch within 2 s, and the owner sees every removed item and rejected order.

**Architecture:** Backend features in `src/GameLounge.Api/Features/{Sales,Orders,PublicOrders}`; public endpoints run under `/api/public/v1` with the tenant taken from the device's order code instead of a JWT. The customer page is plain HTML/CSS/JS in the API's `wwwroot/order`, served at `/o/{code}`. Orders reach tills over the existing floor hub (`OrderPlaced`, `OrderUpdated`); the floor snapshot carries each device's pending count so the polling fallback cannot miss one. Each backend task regenerates the OpenAPI contract and adds the matching `GlApi` methods in the same commit, so the Dart contract test stays green.

**Tech Stack:** .NET 10, EF Core + Npgsql, SignalR; Flutter 3.50.3 / Dart 3.14.3, Riverpod, go_router, dio. New Flutter packages, all **verify against pub.dev/docs before use**: `flutter_local_notifications` (Windows via `flutter_local_notifications_windows`), `audioplayers`, `pdf`, `printing`, `barcode_widget`. Customer page: no framework, no build step. E2E: Playwright 1.63.0 (already in `e2e/`).

**Spec:** `docs/superpowers/specs/2026-12-14-phase2-orders-qr-design.md` (parent: `2026-12-12-gamelounge-design.md`). Execute on branch `phase-2` (worktree via `superpowers:using-git-worktrees`).

## Global Constraints

- Money: `decimal(12,2)` EGP in the API, `int` piasters (`Money`) in Dart. Never `double`.
- Times: server `TimeProvider` (`db.Clock`) in the API; `ServerClock` in the app. Never the device clock for bills.
- All app UI text from `packages/gl_ui/lib/l10n/*.arb` (Arabic is the template); run `flutter gen-l10n` in `packages/gl_ui` and commit the generated files. The customer page reads its text from a JSON exported from the same ARB files.
- Arabic first (RTL, Arabic-Indic digits, `ج.م`), English secondary.
- Every new request body carrying an id the client generated (`saleId`, `orderId`) is idempotent: repeating it returns the stored result.
- Errors are ProblemDetails; a 409 the client must branch on carries `extensions.code` (see Task 1's `ApiResults.ConflictCode`).
- Tenancy: every query runs under the tenant filter. The only `IgnoreQueryFilters()` added is the order-code lookup in Task 2.
- Contract: after each backend task run `UPDATE_CONTRACT=1 dotnet test --filter OpenApiContractTests`, review the diff, commit `contracts/openapi.v1.json`.
- Own branding; nothing copied from the reference product's name, look or copy.
- Test first for every task; the full suites (Commands in `CLAUDE.md`) pass before each commit.

## Review Focus

1. A player double-taps "send", or the phone retries after a timeout → exactly one order. *(Task 3: `Repeating_order_id_returns_the_same_order`; Task 7 disables the button while sending)*
2. Two tills accept the same order at the same moment → its lines are added once. *(Task 4: `Parallel_accepts_add_lines_once`)*
3. The session moves to another device while its order waits → accepting adds to that session, and the badge follows to the new device. *(Task 4: `Order_follows_its_session_after_move`)*
4. A product's price changes between ordering and accepting → the bill uses the price the player saw. *(Task 4: `Accept_uses_the_price_the_player_saw`)*
5. The till is disconnected when an order arrives → the order shows after reconnect or on the next poll, with its sound. *(Task 9: `order_placed_while_disconnected_shows_after_reconnect`)*

---

## File Structure

```
src/GameLounge.Api/
  Data/Entities/{Sale,Order,ItemRemoval}.cs        Device/Branch/Payment/DrawerEntryRow/SessionItem: new columns
  Features/Payments/PaymentRules.cs                shared by checkout and sales
  Features/Sessions/SessionItemsService.cs         add/remove lines (from ProductEndpoints.AddItem)
  Features/Sales/SaleEndpoints.cs
  Features/Orders/{OrderEndpoints,OrderService,OrderCodeEndpoints}.cs
  Features/PublicOrders/{PublicOrderEndpoints,OrderCode}.cs
  Features/Reports/VoidsReport.cs
  wwwroot/order/{index.html,app.js,app.css,strings.json,font.woff2}
packages/gl_api/lib/{client,models,floor_realtime}.dart
packages/gl_ui/{lib/l10n/*.arb, lib/widgets/device_card.dart, tool/export_order_page_strings.dart}
apps/gamelounge_app/lib/features/{sale,orders,qr}/   checkout/payment_entry.dart, reports (voids tab)
e2e/qr-order.spec.ts
```

---

### Task 1: Counter sales (API + client)

**Files:**
- Create: `Data/Entities/Sale.cs`, `Features/Payments/PaymentRules.cs`, `Features/Sales/SaleEndpoints.cs`, migration `AddSales`; test `tests/GameLounge.Api.Tests/SaleTests.cs`
- Modify: `Payment.cs`, `Shift.cs` (`DrawerEntryRow`), `AppDbContext.cs`, `CheckoutEndpoint.cs`, `ShiftService.cs`, `ReportEndpoints.cs`, `Http/ApiResults.cs`, `Program.cs`, `OpenApiContractTests.cs` (expected routes); `packages/gl_api/lib/{client,models}.dart`, `packages/gl_api/test/{contract_test,client_test}.dart`

**Interfaces:**
- Produces: `Sale : TenantEntity { Guid BranchId; Guid ShiftId; Guid CreatedByUserId; DateTimeOffset CreatedAtUtc; decimal Discount; decimal Total; List<SaleLine> Lines }` (Id client-generated, `ValueGeneratedNever`); `SaleLine : TenantEntity { Guid SaleId; Guid ProductId; string Name; decimal UnitPrice; int Quantity }`.
- `Payment.SessionId` becomes `Guid?`, adds `Guid? SaleId`; check constraint `ck_payment_one_owner`: `("SessionId" IS NULL) <> ("SaleId" IS NULL)`. `DrawerEntryRow` adds `Guid? SaleId`; `ShiftService.AddEntry(..., Guid? sessionId = null, Guid? saleId = null)`.
- `PaymentRules.Evaluate(PaymentLine[]? payments, decimal total, out IResult? error) -> PaymentOutcome?`; `record PaymentOutcome(IReadOnlyList<(PaymentMethod Method, decimal Amount)> Lines, decimal Paid, decimal Change, decimal NetCash)`. Same messages and rules as today's checkout.
- `ApiResults.ConflictCode(string code, string detail)` → 409 ProblemDetails with `extensions["code"] = code`.
- `POST /api/v1/branches/{branchId}/sales` (AnyStaff) body `CreateSaleRequest(Guid SaleId, SaleLineRequest[] Lines, decimal Discount, PaymentLine[]? Payments)`, `SaleLineRequest(Guid ProductId, int Quantity)` → 201 `SaleDto(Guid Id, Guid BranchId, decimal Total, decimal Paid, decimal Change, DateTimeOffset CreatedAtUtc, SaleLineDto[] Lines)`, `SaleLineDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity)`; repeat `SaleId` → 200 with the stored sale.
- `RevenueRow(string Key, decimal Total, int Sessions, int Sales)`; deviceKind key for sales is `"Counter"`.
- Dart: `Future<SaleDto> createSale(String branchId, {required String saleId, required List<({String productId, int quantity})> lines, required Money discount, required List<PaymentLine> payments})`; `SaleDto`, `SaleLineDto`; `RevenueRow.sales`.

- [ ] **Step 1: Failing tests in `SaleTests.cs`:** `Cash_sale_moves_expected_cash_by_its_total` (2 × 15 EGP, cash 50 → 201, `Total == 30`, `Change == 20`, shift `ExpectedCash` rises by 30); `Sale_without_open_shift_409`; `Repeating_sale_id_returns_the_same_sale` (second POST 200, one sale, drawer moved once); `Inactive_or_unknown_product_422`; `Quantity_out_of_1_to_100_422`; `Cashier_discount_403`; `NonCash_over_total_422`; `Sale_lines_snapshot_name_and_price` (price patched after → sale unchanged); `Sales_count_in_revenue_by_day_kind_and_method` (deviceKind row `Counter`, `Sales == 1`); `Other_shops_product_422`. Existing `CheckoutTests` stay green.
- [ ] **Step 2:** `dotnet test --filter SaleTests` → FAIL (route missing).
- [ ] **Step 3:** Implement entities + migration, `PaymentRules` (move checkout's validation into it; checkout calls it), the endpoint (lines with the same product merged; max 50 lines; open shift via `ShiftService.OpenShiftAsync`; after commit `FloorService.PublishShiftAsync`), revenue changes (payment-method grouping takes payments of sessions closed in range **or** sales created in range).
- [ ] **Step 4:** `dotnet test` → all PASS; regenerate the contract; add the route to `Contract_lists_every_public_route`.
- [ ] **Step 5:** gl_api: add `createSale` to `GlApi.routes` and the method; models; extend `contract_test` call table; `client_test`: `create_sale_posts_lines_and_payments`. `dart test` PASS.
- [ ] **Step 6:** Commit `"add counter sales"`.

### Task 2: Order codes, branch pause, public menu

**Files:**
- Create: `Features/PublicOrders/{OrderCode,PublicOrderEndpoints}.cs`, `Features/Orders/OrderCodeEndpoints.cs`, migration `AddOrderCodes`; tests `OrderCodeTests.cs`, `PublicMenuTests.cs`
- Modify: `Device.cs`, `Branch.cs`, `BranchEndpoints.cs` (`BranchDto` gains `bool QrOrderingPaused`), `Tenancy/TenantContext.cs`, `Http/Hardening.cs`, `Program.cs`, `OpenApiContractTests.cs`, `appsettings.json`; gl_api client/models/tests

**Interfaces:**
- `Device.OrderCode` (`string?`, max 43, unique index filtered `IS NOT NULL`), `Device.OrderCodeCreatedAtUtc`; `Branch.QrOrderingPaused` (bool, default false). The code is stored as is (owners reprint stickers without rotating); it only lets someone place orders for review.
- `OrderCode.New() -> string` (32 bytes from `RandomNumberGenerator`, base64url, 43 chars); `OrderCode.IsWellFormed(string) -> bool`; `OrderCode.ResolveAsync(AppDbContext db, HttpContext ctx, string code) -> Task<Device?>`: well-formed check, then `db.Devices.IgnoreQueryFilters()` lookup, then `ctx.Items[TenantContext.PublicShopKey] = device.ShopId`.
- `TenantContext.ShopId` = `HttpContext.Items[PublicShopKey] as Guid?` first (set only by `OrderCode.ResolveAsync`), else the shop claim. Code first so a bearer token of another shop sent to a public route cannot split the tenant (device from the code, queries and `StampTenant` from the token).
- Staff (ManagerUp): `POST /api/v1/devices/{id}/order-code` → 200 `OrderCodeDto(Guid DeviceId, string DeviceName, string Code, string Url)` (each call issues a new code = rotate); `DELETE /api/v1/devices/{id}/order-code` → 204; `GET /api/v1/branches/{branchId}/order-codes` → `OrderCodeDto[]` (devices with a code); `PUT /api/v1/branches/{branchId}/qr-ordering` body `QrOrderingRequest(bool Paused)` → 204. `Url = {PublicOrderPage:Origin}/o/{code}`; when the setting is empty, the request's scheme + host.
- Public (anonymous, rate-limit policy `Hardening.PublicPolicy`, per client IP, `RateLimiting:PublicPermitsPerMinute` default 60): `GET /api/public/v1/o/{code}/menu` → `PublicMenuDto(string ShopName, string DeviceName, bool OrderingOpen, string? ClosedReason, PublicProductDto[] Products)`, `ClosedReason ∈ {"noSession","paused"}`, `PublicProductDto(Guid Id, string Name, decimal Price, string? Category)` (active products only, by category then name). Unknown, malformed or rotated code → 404 `ApiResults.NotFound()`.
- Dart: `createOrderCode(deviceId)`, `deleteOrderCode(deviceId)`, `orderCodes(branchId)`, `setQrOrderingPaused(branchId, bool)`; `OrderCodeDto`; `Branch.qrOrderingPaused`.

- [ ] **Step 1: Failing tests:** `Rotating_code_kills_the_old_one` (old → 404, new → 200); `Cashier_cannot_manage_codes_403`; `Menu_lists_only_this_shops_active_products` (shop B's products absent, inactive absent); `Menu_closed_without_session` (`OrderingOpen == false`, `ClosedReason == "noSession"`) and `Menu_open_with_running_session`; `Menu_closed_when_branch_paused` (`"paused"`); `Malformed_code_404_without_db_hit` (e.g. `"x"`); `Menu_has_no_staff_or_bill_fields` (JSON property set equals the DTO's); `Public_menu_rate_limited_429` (61st call in a minute, with `RateLimiting__PublicPermitsPerMinute` lowered in the test factory); `Code_list_returns_printable_urls`.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. Public routes use `.Returns<T>(authenticated: false)`; in `OpenApiContractTests.Every_operation_documents_its_success_body_and_errors` skip the 401 rule for paths starting `/api/public/`.
- [ ] **Step 4:** `dotnet test` PASS; regenerate the contract. gl_api: methods + routes; in `contract_test` ignore contract paths starting `/api/public/` (the app never calls them; the page does) and say so in a comment. `dart test` PASS.
- [ ] **Step 5:** Commit `"add device order codes and public menu"`.

### Task 3: Placing orders from the page + realtime push

**Files:**
- Create: `Data/Entities/Order.cs`, migration `AddOrders`; test `PublicOrderTests.cs`
- Modify: `PublicOrderEndpoints.cs`, `AppDbContext.cs`, `Realtime/{IFloorNotifier,FloorNotifier}.cs`, `Hardening.cs`, `FloorHubTests.cs`

**Interfaces:**
- `enum OrderStatus { Pending, Accepted, Rejected, Cancelled }`; `Order : TenantEntity { Guid BranchId; Guid DeviceId; Guid SessionId; OrderStatus Status; string? Note; DateTimeOffset CreatedAtUtc; DateTimeOffset? DecidedAtUtc; Guid? DecidedByUserId; string? RejectReason; string? RejectNote; uint Version /* xmin */; List<OrderLine> Lines }` (table `Orders`, Id client-generated); `OrderLine : TenantEntity { Guid OrderId; Guid ProductId; string Name; decimal UnitPrice; int Quantity }`.
- `POST /api/public/v1/o/{code}/orders` body `PlaceOrderRequest(Guid OrderId, PlaceOrderLine[] Lines, string? Note)`, `PlaceOrderLine(Guid ProductId, int Quantity)` → 201 `PublicOrderDto(Guid Id, string Status, string? RejectReason, decimal Total, DateTimeOffset CreatedAtUtc, PublicOrderLineDto[] Lines)`, `PublicOrderLineDto(string Name, decimal UnitPrice, int Quantity)`. Limits: 1–20 lines, quantity 1–10 each, ≤ 20 units, note ≤ 140 chars (422); 409 codes `noSession`, `paused`, `tooManyPending` (more than 3 pending on the session). The order binds to the device's open session at that moment. Same `OrderId` again from the same device → 200 stored order; from another device → 404.
- `GET /api/public/v1/o/{code}/orders/{orderId}` → `PublicOrderDto` (only that device's orders; else 404). `POST /api/public/v1/o/{code}/orders/{orderId}/cancel` → 200 with `Cancelled`; not pending → 409 `notPending`.
- Second rate-limit policy `Hardening.PublicOrderPolicy`: per order code, `RateLimiting:OrdersPerCodePer10Minutes` default 10, on the POST routes only.
- `OrderDto(Guid Id, Guid DeviceId, string DeviceName, Guid SessionId, string Status, string? Note, string? RejectReason, string? RejectNote, decimal Total, DateTimeOffset CreatedAtUtc, DateTimeOffset? DecidedAtUtc, OrderLineDto[] Lines)`, `OrderLineDto(Guid ProductId, string Name, decimal UnitPrice, int Quantity)` (staff shape, used by pushes and Task 4).
- `IFloorNotifier.OrderPlaced(Guid shopId, Guid branchId, OrderDto order)` → hub method `"OrderPlaced"`; `IFloorNotifier.OrderUpdated(...)` → `"OrderUpdated"`. `OrderService.ToDto(Order o, string deviceName) -> OrderDto`.

- [ ] **Step 1: Failing tests:** `Order_needs_an_open_session_409_noSession`; `Paused_branch_409_paused`; `Order_snapshots_names_and_prices_and_binds_session`; `Repeating_order_id_returns_the_same_order` (one row); `Same_order_id_from_another_device_404`; `Other_shops_product_422`; `Other_shops_order_id_404` (shop A's order through shop B's code); `Fourth_pending_order_409_tooManyPending`; `Limits_422` (21 lines, quantity 11, 141-char note); `Cancel_pending_then_cancel_again_409_notPending`; `Status_shows_rejection_reason` (set via DB in this task); `Order_posts_rate_limited_per_code_429`. In `FloorHubTests`: `Placed_order_reaches_branch_group_within_2_seconds` (LongPolling client joined to the branch; measure POST → `OrderPlaced` received < 2 s, payload lines match).
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement; push `OrderPlaced` / `OrderUpdated` (cancel) after commit.
- [ ] **Step 4:** `dotnet test` PASS; regenerate the contract. **Step 5:** Commit `"add public ordering"`.

### Task 4: Staff side — list, accept, reject, floor count, checkout guard

**Files:**
- Create: `Features/Orders/{OrderEndpoints,OrderService}.cs`, `Features/Sessions/SessionItemsService.cs`; test `OrderTests.cs`
- Modify: `ProductEndpoints.cs` (AddItem uses `SessionItemsService`), `SessionItem` (`bool FromOrder`), `FloorService.cs` (`DeviceStateDto` gains `int PendingOrders`), `CheckoutEndpoint.cs`, `OpenApiContractTests.cs`; gl_api client/models/tests

**Interfaces:**
- `SessionItemsService.AddAsync(AppDbContext db, Session s, Guid productId, string name, decimal unitPrice, int quantity, bool fromOrder) -> Task`; merge key `(ProductId, UnitPrice, FromOrder)`. `SessionItemDto` gains `bool FromOrder`.
- `GET /api/v1/branches/{branchId}/orders?status=pending|all` (AnyStaff; default `pending`; `all` = last 24 h) → `OrderDto[]`, oldest first.
- `POST /api/v1/orders/{id}/accept` → `OrderDto`: adds every line at the order's `UnitPrice` with `fromOrder: true`, touches the session (xmin, like AddItem), status `Accepted`, `DecidedByUserId/AtUtc`. Already accepted → 200 same; rejected or cancelled → 409 `notPending`; concurrency → 409.
- `POST /api/v1/orders/{id}/reject` body `RejectOrderRequest(string Reason, string? Note)`, `Reason ∈ {"outOfStock","wrongOrder","duplicate","other"}`, `Note` required for `other`, ≤ 100 chars → `OrderDto`. Already rejected → 200 same; accepted/cancelled → 409 `notPending`.
- Checkout of a session with pending orders → 409 `pendingOrders`.
- After accept/reject: `OrderUpdated` push + `FloorService.PublishDevicesAsync(device)`. Place/cancel (Task 3) also publish the device so the count moves.
- Dart: `orders(branchId, {bool all = false})`, `acceptOrder(id)`, `rejectOrder(id, {required RejectReason reason, String? note})`; `OrderDto`, `OrderLineDto`, `enum OrderStatus`, `enum RejectReason`; `DeviceStateDto.pendingOrders`; `SessionItem.fromOrder`; `ApiError` gains `final String? code` read from the ProblemDetails `code` member (ASP.NET writes extensions at the top level of the JSON).

- [ ] **Step 1: Failing tests:** `Accept_adds_lines_to_the_bill`; `Accept_uses_the_price_the_player_saw` (price patched before accept); `Parallel_accepts_add_lines_once` (two clients, `Task.WhenAll`; one 200 + one 200/409, items quantity counted once); `Order_follows_its_session_after_move` (move session, accept → items on that session; floor shows the count on the new device); `Reject_needs_a_known_reason_and_note_for_other_422`; `Accepting_a_rejected_order_409_notPending`; `Checkout_with_pending_order_409_pendingOrders`; `Floor_snapshot_counts_pending_orders`; `Accept_pushes_OrderUpdated_and_device_state`; `Other_shops_order_404`; `Cashier_can_accept_and_reject`.
- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** `dotnet test` PASS; regenerate the contract; gl_api methods, routes, models, `client_test` cases for accept/reject (409 `pendingOrders` surfaces as `ApiError.code`). `dart test` PASS.
- [ ] **Step 5:** Commit `"add staff order handling"`.

### Task 5: Removed-item log and voids report

**Files:**
- Create: `Data/Entities/ItemRemoval.cs`, `Features/Reports/VoidsReport.cs`, migration `AddItemRemovals`; test `VoidsReportTests.cs`
- Modify: `SessionItemsService.cs` (removal path), `ProductEndpoints.cs` (pass the user id), `ReportEndpoints.cs`, `OpenApiContractTests.cs`; gl_api

**Interfaces:**
- `ItemRemoval : TenantEntity { Guid SessionId; Guid DeviceId; Guid ProductId; string Name; decimal UnitPrice; int Quantity; Guid RemovedByUserId; DateTimeOffset AtUtc }` — one row per removed line slice (a removal spanning two price lines writes two rows).
- `SessionItemsService.RemoveAsync(AppDbContext db, Session s, Guid productId, int quantity, Guid userId) -> Task`.
- `GET /api/v1/reports/voids?from&to` (ManagerUp, same date-range rules as revenue) → `VoidsReport(VoidRow[] Rows, int RemovedUnits, decimal RemovedValue, int RejectedOrders)`; `VoidRow(string Kind /* "removedItem" | "rejectedOrder" */, DateTimeOffset AtUtc, string DeviceName, string ByUserName, VoidItemDto[] Items, decimal Value, string? Reason, string? Note)`; `VoidItemDto(string Name, int Quantity)`; rows newest first.
- Dart: `voids({required DateTime from, required DateTime to})`; `VoidsReport`, `VoidRow`, `VoidItemDto`.

- [ ] **Step 1: Failing tests:** `Removing_an_item_logs_who_what_and_value` (2 Pepsi at 15 → remove 1 → row with cashier's name, `Value == 15`); `Removal_across_two_prices_logs_both`; `Rejected_orders_appear_with_reason_and_note`; `Cashier_cannot_read_voids_403`; `Range_uses_shop_local_days` (same boundary style as `ReportTests`); `Other_shops_voids_absent`.
- [ ] **Step 2–4:** FAIL → implement → `dotnet test` PASS; contract; gl_api method + test. **Step 5:** Commit `"add removed-item log and voids report"`.

### Task 6: App strings and the device-card badge

**Files:**
- Modify: `packages/gl_ui/lib/l10n/app_{ar,en}.arb` (+ generated), `packages/gl_ui/lib/widgets/device_card.dart`; test `packages/gl_ui/test/widgets_test.dart`

**Interfaces:**
- `DeviceCard(..., int pendingOrders = 0)`: when > 0, a badge with the count in localized digits and semantics label `ordersPendingSemantics(count)`.
- ARB keys (Arabic text written here, English beside): `quickSale`, `quickSalePayNow`, `quickSaleAddToDevice`, `quickSalePickDevice`, `quickSaleDone`, `ordersTitle`, `ordersEmpty`, `ordersPendingSemantics` (plural `{count}`), `orderAccept`, `orderReject`, `orderRejectReasonOutOfStock`, `…WrongOrder`, `…Duplicate`, `…Other`, `orderRejectNoteHint`, `orderFromQr`, `orderNewNotificationTitle`, `orderNewNotificationBody` (`{device}`), `checkoutPendingOrders`, `qrCodesTitle`, `qrCreate`, `qrRotate`, `qrRotateConfirm`, `qrDisable`, `qrPrintSheet`, `qrPausedSwitch`, `qrNoCode`, `voidsTitle`, `voidsRemovedItem`, `voidsRejectedOrder`, `voidsToday` (`{count}`), `revenueCounter`.

- [ ] **Step 1:** Failing test `device_card_shows_pending_orders_badge` (count 2 in `ar` → `٢` visible; 0 → no badge). **Step 2:** FAIL. **Step 3:** Add keys, `flutter gen-l10n`, implement the badge (goldens unchanged: default 0). **Step 4:** `flutter test -x golden` PASS (CI runs goldens on Linux). **Step 5:** Commit `"add phase 2 strings and order badge"`.

### Task 7: Customer order page

**Files:**
- Create: `src/GameLounge.Api/wwwroot/order/{index.html,app.js,app.css,strings.json,font.woff2}`, `packages/gl_ui/tool/export_order_page_strings.dart`, `packages/gl_ui/test/order_page_strings_test.dart`, `tests/GameLounge.Api.Tests/OrderPageTests.cs`
- Modify: `packages/gl_ui/lib/l10n/app_{ar,en}.arb` (`orderPage*` keys), `Program.cs` (static files under `/order`, `MapGet("/o/{code}")`), `GameLounge.Api.csproj` (copy `wwwroot`)

**Interfaces:**
- `/o/{code}` returns `wwwroot/order/index.html` for any code (the page itself calls the menu API; unknown code shows the "invalid code" state). Headers on the page and its assets: `Content-Security-Policy: default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'`, `Cache-Control: no-cache`.
- `strings.json` = `{ "ar": { key: text }, "en": { … } }` for every ARB key starting `orderPage`, produced by `dart run tool/export_order_page_strings.dart` (writes the API file).
- ARB keys: `orderPageOrderingFor` (`{device}`), `orderPageSend` (`{total}`), `orderPageNoteHint`, `orderPageStatusPending`, `orderPageStatusAccepted`, `orderPageStatusRejected`, `orderPageStatusCancelled`, `orderPageCancel`, `orderPageOrderAgain`, `orderPageClosedNoSession`, `orderPageClosedPaused`, `orderPageInvalidCode`, `orderPageTooMany`, `orderPageRejectOutOfStock`, `…WrongOrder`, `…Duplicate`, `…Other`, `orderPageError`, `orderPageCurrency`.
- `app.js` behaviour: language = `ar` unless `navigator.language` starts with `en`; money via `Intl.NumberFormat(lang === 'ar' ? 'ar-EG' : 'en', { minimumFractionDigits: 2 })` + `orderPageCurrency`; one `crypto.randomUUID()` per order attempt, reused on retry; the send button is disabled while a request is in flight; status polled every 3 s while pending; the current order id kept in `sessionStorage` so a reload shows its status; 409 `extensions.code` → its string. No inline script or style (CSP).

- [ ] **Step 1: Failing tests:** C# `Order_page_served_for_any_code_with_csp` and `Order_page_assets_served`; Dart `order_page_strings_match_arb` (export in memory equals committed `strings.json`; every `orderPage*` key exists in both locales).
- [ ] **Step 2:** FAIL. **Step 3:** Implement the page (RTL layout, shop + device name at the top, categories, +/−, note, total, send; states: open, closed-no-session, paused, invalid code, after-send status with cancel / order again). Font: convert the bundled IBM Plex Sans Arabic Regular to woff2 (OFL allows it).
- [ ] **Step 4:** Both tests PASS; open `/o/{code}` against a local API at 375 px width (Playwright screenshot, `ar` and `en`) and inspect. **Step 5:** Commit `"add customer order page"`.

### Task 8: Quick sale in the cashier app

**Files:**
- Create: `apps/gamelounge_app/lib/features/sale/{quick_sale_controller,quick_sale_sheet}.dart`, `apps/gamelounge_app/lib/features/checkout/payment_entry.dart`; test `apps/gamelounge_app/test/quick_sale_test.dart`
- Modify: `checkout_screen.dart` (uses `PaymentEntry`), `floor_screen.dart` (quick-sale button)

**Interfaces:**
- `PaymentEntry({required Money total, required Map<PaymentMethod, TextEditingController> controllers, required ValueChanged<String?> onProblem})` — the payment fields and live problem message now inside `_CheckoutFormState`, extracted unchanged (checkout tests stay green).
- `QuickSaleController` (`Notifier.autoDispose.family<QuickSaleState, String /*branchId*/>`): `add(Product)`, `remove(Product)`, `Future<SaleDto?> payNow(List<PaymentLine>, {Money discount})` (one `newGuid()` per sheet, reused on retry), `Future<void> addToDevice(String sessionId)` (one `addItem` per line).

- [ ] **Step 1: Failing tests:** `pay_now_posts_one_sale_with_lines_and_payments`; `retry_after_timeout_reuses_the_sale_id`; `add_to_device_lists_only_running_or_paused_devices_and_adds_each_line`; `no_open_shift_shows_open_shift_prompt`; `arabic_digits_in_paid_amount_are_parsed`; `cashier_sees_no_discount_field`.
- [ ] **Step 2–4:** FAIL → implement → `flutter analyze` clean, `flutter test` PASS. **Step 5:** Commit `"add quick sale"`.

### Task 9: Orders on the tills

**Files:**
- Create: `apps/gamelounge_app/lib/features/orders/{orders_controller,orders_panel,reject_sheet,order_alert}.dart`, `apps/gamelounge_app/assets/sounds/new_order.wav`; tests `apps/gamelounge_app/test/orders_test.dart`, `packages/gl_api/test/floor_realtime_test.dart` (new cases)
- Modify: `packages/gl_api/lib/floor_realtime.dart`, `floor_screen.dart`, `live_device_card.dart`, `checkout_screen.dart`, `checkout_controller.dart`, `app/providers.dart`, `pubspec.yaml`, `windows/` runner if the notification package needs it

**Interfaces:**
- `FloorRealtime.orderChanges() -> Stream<OrderDto>` (both `OrderPlaced` and `OrderUpdated`).
- `OrdersController` (`AsyncNotifier.autoDispose.family<List<OrderDto>, String /*branchId*/>`): loads `api.orders(branchId)`; merges pushes by id (pending kept, others dropped); reloads whenever the floor reconnects or polls; `accept(id)`, `reject(id, RejectReason, String?)`.
- `abstract class OrderAlert { Future<void> newOrder(OrderDto order); }`, provider `orderAlertProvider`; real `SystemOrderAlert` plays `new_order.wav` and shows a Windows notification (title `orderNewNotificationTitle`, body with the device name) only when the window is not focused; tests use a recording fake. Fires once per order id, for pushes and for orders first seen on a reload.
- `LiveDeviceCard` passes `pendingOrders` to `DeviceCard`; the floor top bar shows an orders button with the branch's pending count opening `OrdersPanel`.
- Checkout: on 409 `pendingOrders`, show the session's pending orders with accept / reject, then let the cashier retry.
- Sound: own file generated here (short two-tone sine, e.g. a 20-line Python script), no third-party audio.

- [ ] **Step 1: Failing tests:** gl_api `order_placed_frame_emits_order`; app `new_order_push_shows_in_panel_and_badge_and_alerts_once`; `accept_removes_it_from_the_panel`; `reject_needs_a_reason_and_note_for_other`; `order_placed_while_disconnected_shows_after_reconnect` (no push; reconnect reload brings it; alert fires); `checkout_with_pending_orders_offers_to_decide_them`; `accepted_items_show_qr_mark_in_session_sheet`.
- [ ] **Step 2–4:** FAIL → implement (verify `audioplayers` and `flutter_local_notifications` Windows setup first) → `flutter analyze` clean, `flutter test` PASS; `flutter build windows` once locally to catch plugin setup. **Step 5:** Commit `"add order alerts and orders panel"`.

### Task 10: Owner screens — QR codes and voids

**Files:**
- Create: `apps/gamelounge_app/lib/features/qr/{qr_codes_screen,qr_sheet_pdf}.dart`; tests `apps/gamelounge_app/test/qr_codes_test.dart`, `voids_test.dart`
- Modify: `app/router.dart` (route `/qr`, owner/manager only), `dashboard_screen.dart` (entry + `voidsToday` KPI), `reports_screen.dart` (voids tab), `pubspec.yaml`

**Interfaces:**
- `QrCodesScreen`: every device of the branch with its code state; create / rotate (confirm dialog `qrRotateConfirm`) / disable; branch switch `qrPausedSwitch`; on-screen QR with `barcode_widget`.
- `Future<Uint8List> buildQrSheetPdf(List<OrderCodeDto> codes, {required String shopName, required GlLocalizations t})` — A4, 2 × 3 labels, each: QR (`pw.BarcodeWidget(Barcode.qrCode())`), device name, a one-line ordering hint; bundled Arabic font; shared or printed with `printing`.
- Voids tab: rows newest first (kind icon, device, who, items, value, reason); dashboard KPI = today's `RemovedUnits + RejectedOrders`.

- [ ] **Step 1: Failing tests:** `cashier_cannot_open_qr_screen`; `rotate_asks_first_then_calls_api`; `pause_switch_calls_api`; `pdf_has_one_label_per_code` (page count and text extraction, or the label list passed to the builder); `voids_tab_lists_rows_with_reason`; `dashboard_shows_today_voids_count`.
- [ ] **Step 2–4:** FAIL → implement (verify `pdf`, `printing`, `barcode_widget`) → analyze clean, tests PASS. **Step 5:** Commit `"add qr codes and voids screens"`.

### Task 11: End to end, docs, security

**Files:**
- Create: `e2e/qr-order.spec.ts`
- Modify: `docs/security.md` (public endpoints, code model, rate limits, CSP), `docs/release.md` (`PublicOrderPage__Origin`, rate-limit settings), `CLAUDE.md` ("Where things stand"), roadmap row for Phase 2

- [ ] **Step 1:** Playwright spec `qr_order_reaches_the_till_and_the_bill`: owner (API) creates shop, device, rates, product, order code; cashier (web build) opens shift and starts the device; player context opens `/o/{code}` at 375 px, adds 2 items, sends; the till shows the badge **within 2 s** (`expect(...).toBeVisible({ timeout: 2000 })` measured from the send click); cashier accepts; the player page shows "accepted"; checkout total includes the items. Second test `rejected_order_shows_reason_to_player_and_owner`. Both locales.
- [ ] **Step 2:** Run per `docs/release.md` against a local API → PASS; inspect the screenshots (ar, en).
- [ ] **Step 3:** Docs updates; `superpowers:requesting-code-review`, `code-review`, `security-review` (public endpoints first), `simplify`; fix findings test-first.
- [ ] **Step 4:** Full suites (backend, gl_core, gl_api, gl_ui `-x golden`, app analyze + test, e2e) PASS. **Step 5:** Commit `"finish phase 2"`; `superpowers:finishing-a-development-branch` (merge to `main` only with the owner's yes).
