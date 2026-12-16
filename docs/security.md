# Security notes — backend (Phase 1A)

Last reviewed: 2026-12-12, branch `phase1a-backend-core`. A manual review of the whole Phase 1A branch; the Phase 2 additions are covered in their own section below (the `security-review` skill needs a git remote, and this repository has none yet).

## Controls in place

| Area | Control | Test |
|---|---|---|
| Tenant isolation | Global query filter on every `TenantEntity`; `SaveChanges` stamps `ShopId` and refuses cross-tenant writes. The only `IgnoreQueryFilters` calls are on login, register, refresh (by phone or id, before a tenant exists), the hub's explicit shop check and, since Phase 2, the order-code lookup (`OrderCode.ResolveAsync`). | `TenancyTests`, the `*_other_shop*_404` tests |
| Realtime | `/hubs/floor` requires a JWT; `JoinBranch` checks the branch against the caller's `shop` claim; groups are keyed `shop:{shopId}:branch:{branchId}`. | `FloorHubTests` |
| Tokens | HS256 access tokens (15 min), validated against the app clock. Refresh tokens: 32 random bytes, stored as SHA-256 only, rotated on use; reuse revokes the whole family. Deactivated users can't log in or refresh. | `AuthTests` |
| Query-string tokens | `access_token` is accepted only under `/hubs` (browsers can't set WebSocket headers). | `Token_in_access_token_query_is_accepted_for_hub` |
| Passwords | ASP.NET Core Identity `PasswordHasher` (PBKDF2), minimum 8 characters. | `AuthTests` |
| Brute force | `/api/v1/auth/*` limited to 10 requests per minute per client IP; 429 with `Retry-After`. | `Eleventh_login_attempt_in_a_minute_returns_429` |
| Roles | Owner, Manager and Cashier policies on every route; discounts need Manager or above; a cashier can close only their own shift. | the `*_403` tests |
| Browser | CORS allow-list (`Cors:AllowedOrigins`); `nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer`; `Cache-Control: no-store` on `/api`. | `HardeningTests` |
| Errors | ProblemDetails everywhere; unhandled exceptions give a bare 500 with no internals; optimistic-concurrency conflicts give 409. | `HardeningTests` |
| Contract | OpenAPI is served only in Development; the published copy is `contracts/openapi.v1.json`. | `OpenApiContractTests` |
| Container | Runs as the image's non-root `app` user on port 8080. Compose refuses to start without `GL_JWT_SIGNING_KEY`. | smoke-tested with `docker compose` |

## Accepted risks and follow-ups

- **Behind a reverse proxy, every client shares the proxy's IP** for the rate limit. Configure `ForwardedHeaders` with the proxy's known address before production. Never trust `X-Forwarded-For` from anywhere else.
- **Role or active-status changes take up to 15 minutes** to reach access tokens that were already issued; open hub connections stay until they reconnect.
- **Phone enumeration.** Register returns 409 for a known phone, and login answers faster for unknown phones. Accepted for now: the phone is not secret in this domain, and the rate limit bounds probing.
- **Concurrent refresh of one token** can mint two successors in the same family. Low impact; fix with a concurrency token on `RefreshToken` if needed.
- **The compose database password is `postgres`** and port 5432 is published. It is for development and staging only.

## Dynamic testing (Strix)

Not run yet. It needs an LLM API key, which this environment doesn't have. On a machine that has one, run it against our own stack only:

```bash
export GL_JWT_SIGNING_KEY="$(openssl rand -base64 48)"
docker compose up -d --build
strix -n -t http://localhost:8080 -m standard   # check flags with: strix --help
```

Triage each finding, and fix confirmed ones test-first.

# Security notes — apps (Phase 1B)

Last reviewed: 2026-12-13, branch `phase1b-flutter-apps`. A manual review of the Flutter code (no git remote, so the `security-review` skill can't run).

| Area | Control | Test |
|---|---|---|
| Token storage | Access and refresh tokens live only in `flutter_secure_storage` (Keychain, Android Keystore, DPAPI); a corrupt entry is dropped. Android auto-backup is off, so a token never lands in a cloud backup. | `secure_token_store_test` |
| Session expiry | One refresh at a time; a rejected refresh clears the tokens and returns to login. The "return to" path is set only by app code (`/checkout/<id>`), never read from a URL, so it can't redirect anywhere else. | `client_test`, `auth_flow_test` |
| Logout | Revokes the refresh token on the server when online, and always clears it locally. | `logout_clears_tokens_and_returns_to_login` |
| Deep links | No custom URL schemes or app links on Android/iOS. On web, every path goes through the router guard: manager-only screens redirect a cashier to the floor, and the API enforces roles on its side too. | `auth_flow_test` |
| Password field | Cleared on submit, and the autofill context is closed on success. Found by the e2e run: on web the password was still in hidden DOM inputs after login. | `submitted_password_is_cleared_from_the_field`, e2e `signIn` |
| Logging | No `print`, `debugPrint` or Dio log interceptor in app or package code; errors shown to people are the API's ProblemDetails text. | grep in review |
| Transport | Release builds refuse to start the pipeline unless `GL_API_URL` is `https://`; Android release blocks cleartext by default. The SignalR client sends the access token in the query string (WebSocket can't set headers), and the API accepts that only under `/hubs`. | `release.yml` `config` job |

## Accepted risks and follow-ups

- **Web keeps the tokens in browser storage**, encrypted with a WebCrypto key that sits in the same storage, so a script running on the page (XSS) could read them. Web is used only for the e2e check, not shipped. If it ever is: serve it with a strict Content-Security-Policy and move the refresh token to an `HttpOnly` cookie.
- **`lib/main_e2e.dart` turns on the accessibility tree and reads `?lang=`.** It is for tests only; the release workflow builds `lib/main.dart`.
- **Hub tokens in the query string** can end up in reverse-proxy access logs. Strip `access_token` from proxy logs in production.

# Security notes — orders and QR ordering (Phase 2)

Last reviewed: 2026-12-15, branch `worktree-phase-2`. Written from the code at the end of Phase 2 and re-read in the final whole-branch code review (2026-12-15); a dedicated security review still runs before the merge.

Public endpoints, all anonymous, under `/api/public/v1/o/{code}`: `GET menu`, `POST orders` (place), `GET orders/{orderId}` (status), `POST orders/{orderId}/cancel`. The customer page is plain HTML/JS served at `/o/{code}` (assets in `/order/`). Staff endpoints added in this phase need a token as before: sales, order codes, the QR-ordering pause, orders list/accept/reject, `GET /sessions/{id}/items` and the voids report.

| Area | Control | Test |
|---|---|---|
| Tenant from the code | A public request has no token: the shop is the shop of the device whose order code is in the URL (`OrderCode.ResolveAsync`, the only new `IgnoreQueryFilters()`; every query after it is tenant-filtered). `TenantContext.ShopId` prefers that shop over any bearer token's shop claim, so a token of another shop sent along changes nothing. An id from another shop (product, order) is 404 or 422. | `Bearer_token_of_another_shop_does_not_change_the_menu`, `Other_shops_product_422`, `Other_shops_order_id_404` |
| Order code | 32 random bytes, base64url, 43 characters. Stored as is, so a sticker can be reprinted from the app. Malformed codes are rejected before any database query; unknown, rotated and revoked codes all give the same 404. Rotate = new code, the old one is 404 at once. Managing codes needs Manager or above and the device must be in the caller's shop. | `Unknown_or_malformed_code_is_404`, `Malformed_code_404_without_db_hit`, `Rotating_code_kills_the_old_one`, `Deleting_code_makes_it_404`, `Cashier_cannot_manage_codes_403` |
| Idempotent orders | The client generates `orderId`; repeating it (double tap, retry after a timeout) returns the stored order. An id used on another device is 404. | `Repeating_order_id_returns_the_same_order`, `Same_order_id_from_another_device_404` |
| Input limits | At most 20 lines, 10 per line, 20 units, a 140-character note, 3 pending orders per session. Names and prices are copied from the product when the order is placed. | `Limits_422` |
| Rate limits | `PublicPolicy`: per client IP, `RateLimiting:PublicPermitsPerMinute` (default 60), on the whole group. `PublicStatusPolicy`: per client IP, `RateLimiting:PublicStatusPermitsPerMinute` (default 300), on the status route only (the page polls it). `PublicOrderPolicy`: per order code, `RateLimiting:OrdersPerCodePer10Minutes` (default 10), on the two POST routes; those POSTs also keep a per-IP limit through the global limiter. 429 with `Retry-After`. | `Public_menu_rate_limited_429`, `Order_posts_rate_limited_per_code_429`, `Order_posts_keep_the_per_ip_limit`, `Status_route_still_answers_after_the_menu_limit_is_spent` |
| Page headers | `/o/*` and `/order/*` carry `Content-Security-Policy: default-src 'self'; img-src 'self' data:; style-src 'self'; script-src 'self'; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'` (no inline script or style) and `Cache-Control: no-cache`; the global `nosniff`, `X-Frame-Options: DENY` and `Referrer-Policy: no-referrer` apply too. The code is in the page URL, so `no-referrer` keeps it out of outgoing requests. | `OrderPageTests` |
| Page code | Every string from the API is written with `textContent`, never `innerHTML`. | review |
| Staff side | Accepting or rejecting is a single winning save (the order's row version), so two tills cannot add the lines twice. Rejections and removed items are logged with who and when, and the owner reads them in the voids report (Manager or above). | `Parallel_accepts_add_lines_once`, `VoidsReportTests` |
| End to end | A real browser runs the QR flow against a real API (accept, reject, the 2 s budget, both languages). | `e2e/qr-order.spec.ts` |

## Accepted risks and follow-ups

- **The code is the only secret on the page.** Whoever can see the sticker can place orders for that device until the owner rotates the code. Orders still wait for a cashier, and a spammer is bounded by the limits above; rotate the code (Dashboard, QR codes) if a sticker leaks.
- **Rate limits per client IP see the proxy's address** behind a reverse proxy, like the login limit: a café's phones share one public IP anyway, which is why the status limit is higher. Configure `ForwardedHeaders` with the proxy's address before production.
- **The code appears in the URL**, so it can end up in access logs of a reverse proxy. Do not forward `/o/` URLs to third-party analytics, and keep proxy logs private.
- **The page has no login or captcha:** a player at the café is not identified, only the device. An unauthenticated order can be cancelled by anyone holding the same code and order id (a random GUID the page keeps in session storage).
- **Anyone holding a code can use up its per-code budget** (10 order POSTs per 10 minutes; rejected requests such as 422 count too) and lock the real player at that device into "too many requests", without any message to the cashier. Remedy: rotate the code (Dashboard, QR codes) if players report it.
- **Dynamic testing of the public routes (Strix) is not run yet:** Strix needs Docker and an LLM API key, and this machine has neither.

# Security notes — offline till (Phase 3)

Last reviewed: 2026-12-16, on `main`. Written from the code at the end of Phase 3; a dedicated security review has not run.

Staff endpoints added, all needing a token: `GET /api/v1/branches/{id}/till`, `POST /api/v1/branches/{id}/till/commands` (at most 200 per call), `GET /api/v1/reports/flags` (Manager or above).

| Area | Control | Test |
|---|---|---|
| Exactly once | Every command has a client-made id, logged with its outcome; a repeat returns `duplicate` and changes nothing. | `TillCommandTests` |
| Tenant | The routes run under the normal tenant filter; ids of another shop are not found. | `TillCommandTests` |
| Input | Types, amounts (at most 1,000,000) and times (within 14 days back and 5 minutes ahead, else flagged) are checked; an unapplicable command is refused and logged, and the rest of the batch still runs. | `TillCommandTests` |
| Audit | The log keeps who did each command and who sent it. Odd ones are flagged and listed for the owner. | `TillCommandTests` |
| Till state | Holds the last snapshot, the queue and who is signed in. No password and no token: tokens stay in `flutter_secure_storage`. | `till_api_test` |
| Sign-out | Blocked while actions wait, so another account's token does not send them. | `logout_is_refused_while_actions_wait` |

## Accepted risks and follow-ups

- **The server trusts the till about who did an action** (`byUserId`, any user of the shop) and when. A cashier with a modified client could record an action under an owner's name. A discount or a shift close sent by a cashier's token is flagged `cashierDiscount` or refused, and the log always keeps the real sender.
- **The till file is plain JSON** (`till.json` in the app's support folder; `localStorage` on web). Anyone with access to the Windows account can read or edit it, including queued amounts. Use a separate Windows account for the till.
- **A cashier can set the device clock** during an outage that includes an app restart. A clock behind the last seen time is flagged `clockSuspect`; a clock set forward is caught only by the 5-minute future limit at sync.
- **Dynamic testing (Strix) is still not run.**
