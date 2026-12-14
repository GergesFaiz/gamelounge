# GameLounge Phase 2 — Counter Sales, QR Ordering, Order Alerts

Date: 2026-12-14 · Status: draft, awaiting owner review · Parent spec: `2026-12-12-gamelounge-design.md`

The owner asked Claude to study the reference promo video, compare it with what the market offers, and pick the
best design without more questions. Everything below is Claude's call unless marked otherwise; the owner can
overrule any line.

## Intent and why

The product's promise is "the owner stops losing money". Phase 1 closed the gap on **time**: the server times
every session. Phase 2 closes the gap on **products**, where money still leaks today:

- A drink sold to someone who is not on a device has no place in the system, so it can go into a pocket.
- A drink served to a player is billed only if the cashier remembers (or chooses) to add it.
- An item can be removed from a bill after it was served, and nobody sees that it happened.

QR ordering fixes the second leak from the customer's side: the order is recorded **before** the cashier
touches it, and every rejection is visible to the owner. It also saves the customer a walk to the counter.

## What the reference video shows (features only; we copy none of its name, look or copy)

- Session actions around the timer: add orders, add controllers, set a fixed time, switch device, merge bills,
  close the bill, pause, cancel.
- "Order by QR from your seat": a QR sticker; the cashier sees a "new order" alert; the order's lines appear on
  that device's bill at checkout.
- Internet-card sale offers two ways to charge: **direct sale** (pay now, no device) or **add to a device's
  bill**.
- Checkout offers cash / InstaPay / wallet, split payment, and pay-later; transfers confirmed automatically.
- Also: owner phone dashboard, drawer, attendance/advances/payroll (all in our Phase 1), Wi-Fi vouchers with a
  captive portal, offline mode, customer app with a map, and "book your turn early" (live device availability,
  book / notify-me / book-next).

## What the market does

| Product | Ordering from the seat | Guard against fake orders | Where the order goes |
|---|---|---|---|
| HandyCafe (PC cafés) | table QR → web menu | customer types a 6-digit code | staff list refreshing every few seconds, sound + desktop alert; settled per table |
| Square | QR per station → web menu | none beyond the station mapping; venue can switch QR ordering off | straight to POS / kitchen ticket |
| Toast | QR "Order & Pay" | pay before the kitchen gets it; optional manual approval for unpaid online orders | kitchen display |
| Petpooja | QR per table | staff reject orders from empty tables | POS, staff confirm |
| Solum (ESL) | QR on e-ink labels | code rotates automatically | POS |
| Egyptian PS-café tools (PS System, Daftra, Enerpize) | none found | — | items added by the cashier only |

Lessons taken: the order must be tied to a **place that is in use right now**; staff must be able to switch
ordering off; a printed QR can be photographed or covered by a fake sticker, so codes must be rotatable and the
page must show the shop and device name clearly; a pending list with a sound is the norm for staff.

## Goals

1. **Counter sale (بيع سريع).** The cashier sells products without a device and is paid on the spot, or adds
   them to a running device's bill (the existing items flow). Counter sales count in the drawer and in reports.
2. **QR ordering.** Each device has its own QR code. A player scans it, sees the shop name, the device name and
   the menu in a phone browser (no app install), and sends an order. The cashier accepts it (its lines join that
   session's bill) or rejects it with a reason. The player sees the status on the same page.
3. **Order alerts.** A new order reaches every cashier till of that branch within 2 seconds, with a badge on the
   device card, an orders list, a sound, and a Windows notification when the app is not in front.
4. **Owner visibility.** Every item removed from a bill and every rejected order is listed for the owner with
   who, when and why.

## Non-goals (Phase 2)

- Paying from the QR page (Phase 5, payments).
- Push notifications to phones (FCM/APNs): needs a Firebase project and the store accounts, both still open
  owner decisions. Becomes **Phase 2b** once those exist. The cashier's alerts do not depend on it.
- Stock counts per product: moved to Phase 4 next to voucher stock (same machinery: stock in, counts, variance).
- Kitchen display or kitchen printer (Phase 4 does printing).
- Tables or seats that are not devices; booking / queue ("book your turn") — Phase 6 customer network.
- Customer accounts, product photos, pay-later tabs, merging bills.

## Anti-goals (a failure even if it works)

- A QR code, or its page, that lets anyone read or change another shop's data, or another device's orders.
- An order changing a bill without a staff member accepting it.
- A served order that silently disappears: a session must not close while it has orders nobody decided.
- A customer page that takes seconds to open on mobile data.

## Approaches considered

**Customer page**

1. **Small web page served by the API at `/o/{token}`** (plain HTML, CSS and JavaScript, no framework, Arabic
   RTL, a few tens of KB) — **chosen**. Opens instantly on 4G, same origin as the API (no CORS opening), easy to
   lock down with a strict Content-Security-Policy, and the repo's Playwright suite can drive it.
2. Flutter web build of a second entry point — rejected: reuses our widgets, but the first load is the Flutter
   engine (about 1.5 MB for CanvasKit alone, more with the app), on a page each player opens once; Safari and
   Firefox fall back to the slower renderer; it needs its own hosting origin.
3. Customer native app — rejected for Phase 2: nobody installs an app to order a Pepsi. Phase 6.

The page's text still comes from the ARB files (Global rule): its strings live in `gl_ui`'s ARB under an
`orderPage` prefix and a small export step writes the JSON the page reads; a test fails when they drift.

**Guard against fake orders**

1. **Static QR per device + order allowed only while that device has an open session + staff accept + rate
   limits + rotatable code** — **chosen**. No friction for the player; the worst a prankster with a photo of
   the code can do is put an order in the cashier's list, which the cashier rejects.
2. A per-session code the player must type (HandyCafe style) — kept as a fallback if prank orders become a
   problem; adds a step for every player and work for the cashier.
3. Rotating codes on a screen (Solum style) — rejected: needs hardware at every device.

**How an order reaches the bill**

1. **Pending until accepted; accepting adds its lines to the session's items** — **chosen**.
2. Added to the bill at once, cashier removes it if wrong — rejected: fake orders touch bills; removals are the
   leak we are closing.
3. Paid before it is prepared — needs online payment (Phase 5).

## Design

### Counter sale

- New endpoint `POST /branches/{branchId}/sales` with a client-generated `saleId` (repeating it is idempotent,
  as session start already is), product lines, discount (owner/manager only, as at checkout) and payments.
  Same payment rules as checkout: non-cash may not exceed the total, change comes from cash, an open shift is
  required (409 otherwise).
- Prices and names are snapshotted on the sale lines. Cash lands in the shift drawer as a cash payment linked
  to the sale. A `Payment` belongs to exactly one of a session or a sale.
- Reports: revenue by day and by payment method include sales; by device kind adds a `Counter` row. Revenue
  rows also count sales, not only sessions.
- Cashier app: a "quick sale" button on the floor opens a sheet: product grid by category with +/−, a running
  total, and two choices — **pay now** (the checkout payment widget) or **add to a device** (pick a running
  device; uses the existing items endpoint).

### QR codes

- Each device can hold one order code: 32 random bytes, base64url. No code means QR ordering is off for that
  device. The code is stored as is, not hashed, so the owner can reprint stickers without rotating them; it
  only lets someone put an order up for staff review (changed while planning).
- Owner/manager: create or **rotate** a device's code (the old one stops working at once), and get a printable
  sheet (PDF) of the branch's codes, each labelled with the device name.
- A branch-level switch pauses QR ordering for the whole branch (busy hour, kitchen closed). The page then says
  ordering is paused.
- The QR encodes `{public API origin}/o/{code}`.

### Public API (no login)

- Under `/api/public/v1` (the routes below are relative to it; the page itself is `/o/{code}`), anonymous,
  its own rate limits: per code and per client IP (orders per 10 minutes,
  at most a few pending orders per session, at most N units per order). The proxy caveat in `docs/security.md`
  applies here too.
- The code is the only key. The server resolves it (bypassing the tenant filter for that one lookup) to the
  shop, branch and device, then runs the rest of the request **as that shop** so every query keeps the tenant
  filter. Unknown or rotated code → 404, same body as any other 404.
- `GET /o/{code}/menu` → shop name, device name, whether ordering is open (device has an open session, branch
  not paused), active products (id, name, price, category).
- `POST /o/{code}/orders` with a client-generated `orderId` (idempotent), lines and an optional short note →
  201 with the order and its status. Refused (409, with a message the page shows) when the device has no open
  session or ordering is paused. The order is bound to the session open at that moment.
- `GET /o/{code}/orders/{orderId}` → status (pending, accepted, rejected + reason, cancelled). Only orders of
  that code's device are visible.
- `POST /o/{code}/orders/{orderId}/cancel` → allowed while pending.
- Responses carry no staff names, no other devices, nothing about bills.

### Customer page

- One screen: shop name and device name at the top (so a fake sticker is easy to spot), menu by category with
  +/− per item, note field, total, "send order" button.
- After sending: the order and its status, refreshed every few seconds; cancel while pending; "order again".
- States: ordering open, closed (no session: "ask the cashier to start your device"), paused, unknown code.
- Arabic first with Arabic-Indic digits and `ج.م`; English by the browser's language; bundled font, nothing
  fetched from other sites.

### Staff side

- Orders: `GET /branches/{branchId}/orders?status=pending`, `POST /orders/{id}/accept`,
  `POST /orders/{id}/reject {reason}` (reason from a short list: out of stock, wrong order, duplicate, other +
  text). Any staff role may accept or reject. Accepting adds each line to the session's items at the price the
  customer saw; accept and reject are idempotent and race-safe (two tills accepting once → one wins, the other
  gets 409).
- Realtime: new hub events `OrderPlaced` and `OrderUpdated` to the branch group. The floor snapshot carries each
  device's pending-order count, so reconnects and the polling fallback cannot miss an order.
- Checkout of a session with pending orders → 409 "decide the pending orders first"; the checkout screen lists
  them with accept/reject.
- Cashier app: badge with the count on the device card, an orders list (oldest first, device, lines, note, age)
  with accept / reject, a sound on every new order, and a Windows notification when the app is not focused.
  Accepted lines show in the session's items marked as a QR order.

### Owner visibility

- Every removal of an item from a session (negative quantity on the items endpoint) writes a record: session,
  device, product, quantity, unit price, who, when.
- `GET /reports/voids?from&to` (owner/manager) lists removals and rejected orders with who, when and why.
  The owner app shows them under reports, and today's count on the dashboard.

## Exit checks

1. An order placed on the page shows on a cashier till within 2 seconds (integration test on the hub; Playwright
   places an order on the page and sees it in the cashier web build).
2. A QR code of shop A cannot read or write shop B's data: B's product ids, B's order ids and a rotated code all
   fail (tests).
3. A counter sale moves the drawer's expected cash and the revenue reports by exactly its amount.
4. Every removed item and rejected order appears in the owner's list with who and when.
5. `security-review` clean over the phase's diff, with the public endpoints called out.

## Constraints carried from Phase 1

Money `decimal(12,2)` in the API and `int` piasters in Dart; ServerClock for times; all UI text from the ARB
files; OpenAPI contract regenerated and the Dart client kept equal to it; test first; branch per phase.

## What is left to the builder

Exact rate-limit numbers, the reject-reason list wording, the sound file (own, license-clean), the PDF layout,
table and column names, whether the page polls or uses server-sent events (polling is enough), and verifying
the notification, PDF and QR packages against their current docs before use (Context7 or official docs).
