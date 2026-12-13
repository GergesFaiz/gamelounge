# Security notes — backend (Phase 1A)

Last reviewed: 2026-12-12, branch `phase1a-backend-core`. A manual review of the whole branch (the `security-review` skill needs a git remote, and this repository has none yet).

## Controls in place

| Area | Control | Test |
|---|---|---|
| Tenant isolation | Global query filter on every `TenantEntity`; `SaveChanges` stamps `ShopId` and refuses cross-tenant writes. The only `IgnoreQueryFilters` calls are on login, register, refresh (by phone or id, before a tenant exists) and the hub's explicit shop check. | `TenancyTests`, the `*_other_shop*_404` tests |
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
