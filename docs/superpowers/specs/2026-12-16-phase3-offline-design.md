# Phase 3 — Offline-first cashier: design

Status: approved by the owner, 2026-12-16.

## Intent

Power and internet cuts are common. The cashier must keep running devices, taking money and selling while the
server is unreachable, and nothing may be lost or billed differently once the connection returns.

Exit check (roadmap): in airplane mode, run a full session, reconnect, and the server totals equal the till's.
Also: kill the app in the middle of an outage, reopen it, and nothing is lost.

## Decided by the owner

- One cashier device per branch during an outage.
- Approach: "the device first" (below), chosen on my recommendation.

## Goals

- Every cashier action works with no connection: open shift, start, pause, resume, change mode, move, add and
  remove items, accept and reject orders already on the till, check out, quick sale, expense, close shift.
- The app restarts offline and shows the same floor, shift and money.
- Every queued action reaches the server exactly once, in order.
- The cashier sees at a glance that the till is offline and how many actions are waiting.

## Non-goals

- Owner and manager screens offline (dashboard, reports, staff, prices, devices, QR codes).
- Two tills, or a second device, sharing state while offline.
- Customer QR ordering without internet.
- First sign-in without internet.

## Anti-goals

- A sale or a checkout that disappears, or is counted twice.
- A second code path that only runs during outages.

## Approaches considered

| Approach | For | Against |
|---|---|---|
| **A. Device first (chosen):** every action is stored on the till, then sent in order | one path, exercised every day; survives a sudden power cut | larger change to the cashier screens |
| B. Emergency mode: online as today, queue only when the server does not answer | smaller change | two paths; the rare one rots; "did that request arrive?" at the moment of the cut |
| C. A server inside each shop, syncing to the cloud | QR ordering works on the shop Wi-Fi | install and upkeep of a database per shop; much harder sync; little gain with one till |

## How it works

**On the till**
- A local database holds the branch's last known catalogue (devices, rates, products), the open shift, the
  running sessions, waiting orders, and an ordered queue of actions not yet sent.
- Cashier screens read the local database and write actions to it. They never call the server directly.
- One sync worker sends the queue in order when the server answers, then applies what the server sends back.
  Online, this happens at once, so the screens behave as they do today.
- Bills are computed with `gl_core` (`timeCostEgp`), the same rule the server uses.

**On the server**
- One endpoint takes an ordered batch of actions for a branch. Each action has a client-made id, the time it
  happened, and the prices the till used.
- An action id is applied once; sending it again returns the first result.
- The existing online endpoints stay for owner screens and the customer page.

**The server records what happened.** By the time an action arrives, the money is already in the drawer, so the
server does not refuse it for business reasons. It records it and marks it for the owner when something is odd:
price or rate differs from the current one, product or device disabled meanwhile, suspicious time. Only a
malformed action is refused; it stays on the till in a visible "not sent" list and blocks nothing else.

**Time**
- While the app runs, action times come from `ServerClock` (server anchor plus monotonic time).
- After a restart with no connection, they come from the device clock plus the offset saved from the last
  server contact.
- A device clock that went backwards past the last saved time is flagged. This detects tampering; it cannot
  prevent it.

**Orders**
- Orders already on the till can be accepted or rejected offline.
- If only the shop's internet is down, players on mobile data can still reach the server. When no till is
  connected to a branch for one minute, the customer page says to order at the counter.
- An order the till never saw, on a session it checked out offline, is rejected automatically and listed in the
  voids report.

**Sign-in**
- The till keeps who is signed in and their role, so it opens offline.
- Signing out is blocked while actions are waiting, so no one else's token sends them.
- If the sign-in expires, the till asks for it again at reconnect and keeps the queue.

## What the cashier sees

- A bar: "offline — 7 actions waiting", and "all sent" when it clears.
- Owner-only screens say they need internet.
- The owner's reports gain a list of flagged actions with the reason.

## Constraints

Project rules apply: money in piasters (`int`) and `decimal(12,2)`, all text from ARB (Arabic first), test first,
contract test for the API, tenant filters on every query.

## Left to the builder

The local database library (check web support: e2e drives the web build), queue format, batch size, retry
back-off, the exact flag thresholds, and how the screens move to local reads (probably feature by feature).

## My calls, open to change

- The server accepts the till's price and flags a difference, rather than repricing.
- Sign-out is blocked while actions are waiting.
- The customer page stops taking orders when the branch's till is away.
