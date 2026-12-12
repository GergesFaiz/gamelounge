# GameLounge — Design Spec

Date: 2026-12-12 · Status: draft, awaiting owner review · Working name: **GameLounge** (placeholder, rename freely)

## Intent and why

A management system for PlayStation cafés and gaming lounges in Egypt. The owner stops losing money to unrecorded sessions and cashier mistakes: every session is timed by the server, every pound lands in a shift drawer, staff attendance and advances are tracked, and the owner watches the floor live from a phone.

The request came from a promo video for an existing product (inPlay). We build the same *kind* of product under our own name, palette, icons and copy. We do not reuse its name, logo, screenshots or wording.

**Open question (unanswered):** is this for one shop, many shops (SaaS), or a portfolio piece? Working assumption: single shop first, but multi-tenant from day one because adding tenancy later is expensive.

## Products

| Product | Users | Platform | Phase |
|---|---|---|---|
| Backend API | all apps | ASP.NET Core on .NET 10 LTS, PostgreSQL 16 | 1A |
| Cashier app | cashier, manager | Flutter — Windows (primary), Android tablet | 1B |
| Owner app | owner, manager | Flutter — Android, iOS | 1B |
| Customer app (map, players, chat) | players | Flutter — Android, iOS | 6 |

Cashier and Owner are **one Flutter app** with role-based screens (one codebase, one release pipeline).

## Goals (Phase 1)

- Devices/rooms with per-minute timers and two pricing modes: **single** and **multi** (each with its own hourly rate).
- Sessions: start, pause, resume, change mode, move to another device, add products, checkout.
- Shifts with a cash drawer: opening cash, expenses, expected vs counted cash at close.
- Staff: attendance/absence, advances, monthly payroll summary.
- Revenue reports by day, device kind and payment method.
- Live floor view on every connected app (SignalR, with polling fallback).
- Arabic first (RTL), English secondary. Currency EGP shown as `ج.م`.

## Non-goals (Phase 1)

Customer app and map, QR ordering, internet vouchers, receipt printing, automatic wallet/InstaPay confirmation, offline mode, SaaS billing/subscriptions, push notifications.

## Anti-goals (a failure even if it "works")

- Timers that drift or reset when an app restarts, or that trust the device clock.
- Money in floating point.
- Any way for shop A to read or write shop B's data.
- Copying another product's branding or screens.

## Constraints

- .NET SDK 10.0.x (apt `dotnet-sdk-10.0`), C# nullable enabled, warnings as errors.
- PostgreSQL 16; all instants are `timestamptz` in UTC; local business days use the shop's IANA timezone (default `Africa/Cairo`).
- Money: `decimal`, stored `numeric(12,2)`, EGP only.
- Flutter 3.50.3 stable / Dart 3.14.3 (verified available today from `storage.googleapis.com`).
- API: JSON, prefix `/api/v1`, errors as RFC 9457 `ProblemDetails`.
- Auth: JWT access token (15 min) + rotating refresh token (30 days).
- Container reality for this build environment: no Docker daemon, no Android SDK, no macOS. Windows/iOS/Android builds are verified in CI, not here.

## Billing rule (pinned)

A session is a list of **segments**. A segment = `(deviceId, mode, ratePerHour snapshot, startedAtUtc, endedAtUtc?)`. Pause closes the open segment; resume opens a new one; changing mode or moving device closes one and opens the next (new snapshot rate).
`timeCost = ceil( Σ over segments of ratePerHour × seconds / 3600 )` to the next whole EGP, `0` only when total seconds is `0`. An open segment is measured to "now" (server clock). `bill = timeCost + Σ(unitPrice × qty) − discount`.

Shared test vectors live in `contracts/billing-vectors.json`; backend (C#) and Flutter (Dart) tests both read it.

## Roles

| Action | Owner | Manager | Cashier |
|---|---|---|---|
| Shop/branch/staff accounts | ✔ | – | – |
| Devices, rates, products | ✔ | ✔ | – |
| Start/pause/move/checkout sessions, add items | ✔ | ✔ | ✔ |
| Discount at checkout | ✔ | ✔ | – |
| Open shift, drawer expenses | ✔ | ✔ | ✔ |
| Close shift | ✔ | ✔ | ✔ (own shift only) |
| Attendance, advances, payroll | ✔ | ✔ | – |
| Reports | ✔ | ✔ | – |

## API contract (v1)

Auth: `POST /auth/register-shop`, `/auth/login`, `/auth/refresh`, `/auth/logout`.
Setup: `GET|POST /branches`, `GET|POST /staff`, `PATCH /staff/{id}`, `GET|POST /branches/{branchId}/devices`, `PATCH /devices/{id}`, `PUT /devices/{id}/rates`, `GET|POST /products`, `PATCH /products/{id}`.
Floor: `GET /branches/{branchId}/floor` → devices with active-session summary + `serverNowUtc`.
Sessions: `POST /devices/{deviceId}/sessions` (client supplies `sessionId` GUID; repeating it is idempotent), `POST /sessions/{id}/pause|resume|mode|move|items|checkout`, `GET /sessions/{id}/bill`.
Shifts: `POST /branches/{branchId}/shifts/open`, `GET /branches/{branchId}/shifts/current`, `POST /shifts/{id}/drawer-entries`, `POST /shifts/{id}/close`.
Staff money: `POST /staff/{id}/attendance`, `POST /staff/{id}/advances`, `GET /staff/{id}/payroll?month=YYYY-MM`.
Reports: `GET /reports/revenue?from&to&groupBy=day|deviceKind|paymentMethod`, `GET /reports/shifts?from&to`.
Realtime: hub `/hubs/floor`; server→client `DeviceStateChanged`, `ShiftChanged`; one group per branch.

## Approaches considered

1. **Modular monolith (.NET) + one multi-platform Flutter app + SignalR** — *chosen*. Fewest moving parts; one team can hold it in its head; Flutter reaches Windows + Android + iOS from one codebase.
2. Separate native apps per platform — rejected: triples UI work for no user-visible gain.
3. Microservices — rejected: operational cost with no scale problem to justify it.
4. Offline-first from day one — rejected for Phase 1 (sync/conflict logic roughly doubles the work). Kept open: timers derive from timestamps, session start accepts a client-generated GUID.

**Decided by the owner:** .NET backend, Flutter frontend. **My calls** (changeable): PostgreSQL, SignalR, JWT, Riverpod, multi-tenant from day one, pinned billing rule above, phase order.

## Unverified library assumptions

Context7 hit its anonymous monthly quota during planning, so these were **not** checked against current docs. Each task that depends on one says "verify" and must confirm before coding (Context7 with an API key, or the library's official docs):
EF Core global query filters for tenancy (and whether the current EF Core offers a newer mechanism); SignalR JWT over WebSockets (token via query string); `FakeTimeProvider` package name; built-in OpenAPI generation; Flutter packages `flutter_riverpod`, `go_router`, `dio`, `flutter_secure_storage`, `fl_chart`, and a Dart SignalR client (`signalr_netcore` is the candidate).

## What is left to the builder

Palette and iconography (own identity, dark theme), Arabic font choice (must be bundled, not fetched at runtime), exact screen layouts, project namespace names beyond those in the plans, error-message copy.
