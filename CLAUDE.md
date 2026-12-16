# GameLounge — notes for Claude

PlayStation-café management system: a .NET 10 + PostgreSQL backend and Flutter apps (Windows, Android, iOS), Arabic-first (RTL), with English.
"GameLounge" is a placeholder name until the owner picks the product name.

**The owner writes in Egyptian Arabic. Answer in Egyptian Arabic, in plain words, one step at a time.** Their machine is Windows (PowerShell 5: no `&&`; give one command per code block).

## First session on a new machine

If this file shows as untracked in `git status`, commit it (`add CLAUDE.md`) and push it to `origin main`.
Then make sure the tests run here (see Commands) before any new work, and tell the owner what is missing.

## Where things stand

- Phase 1A (backend) and Phase 1B (Flutter apps) are done, reviewed and merged into `main`.
  Remote: https://github.com/GergesFaiz/gamelounge (private). Push after every finished piece of work.
- Phase 2 (counter sales, QR ordering, order alerts, voids report) is done, reviewed and merged into `main`.
  Plan: `docs/superpowers/plans/2026-12-14-phase2-orders-qr.md`.
  Phase 2b (phone push) is blocked on the Firebase project and store accounts.
- Phase 3 (offline-first cashier) is done and on `main`: the app's `lib/offline` holds the till (`TillApi` over the
  last snapshot plus a command queue); the API applies each command once (`Features/Till`).
  Plan: `docs/superpowers/plans/2026-12-16-phase3-offline-first.md`; rulings and deferred items:
  `docs/superpowers/plans/2026-12-16-phase3-execution-ledger.md`.
- Next: **Phase 4 — vouchers, receipt printing, stock** (see the roadmap). Brainstorm → spec update → plan first.
- Read before working:
  - Spec: `docs/superpowers/specs/2026-12-12-gamelounge-design.md`
  - Roadmap and working method: `docs/superpowers/plans/00-roadmap.md`
    (its "Environment reality" section describes the old cloud container; ignore it on this machine)
  - Every decision made so far, and the deferred items: `docs/superpowers/plans/2026-12-12-phase1a-execution-ledger.md`
    and `docs/superpowers/plans/2026-12-12-phase1b-execution-ledger.md`
  - `docs/security.md`, `docs/release.md`, `docs/decisions/realtime.md`
- Owner decisions still open: product name; one shop or many (SaaS); store accounts and signing keys
  (listed in `docs/release.md`); a Context7 API key.

## Rules

- Own branding and design. Never copy the inPlay product's name, logo, screens, colours or copy.
- Strix (security scanner) only against our own API (local or staging), never anything else.
- Never ask the owner to paste a secret into the chat. Secrets go in environment variables or GitHub secrets.
- Test first: every feature and every fix starts with a failing test (superpowers TDD), then the full suite.
- Money is `int` piasters in Dart and `decimal(12,2)` EGP in the API. Never `double`.
- Timers and bills use `ServerClock` (monotonic, anchored on the server's time), never the device clock.
- All UI text comes from the ARB files in `packages/gl_ui/lib/l10n` (Arabic is the template).
  After editing them run `flutter gen-l10n` in `packages/gl_ui` and commit the generated files.
- The API contract lives in `contracts/openapi.v1.json`; `gl_api` has a test that keeps the Dart client equal to it.
- Commit on a branch per phase; merge to `main` only when the owner agrees.

## Layout

- `src/GameLounge.Api`, `src/GameLounge.Domain`: backend. `tests/`: xUnit tests (need PostgreSQL).
- `packages/gl_core`: money, digits, billing, server clock (pure Dart).
- `packages/gl_api`: typed HTTP client and the in-house SignalR client (pure Dart).
- `packages/gl_ui`: theme, widgets, translations (Flutter).
- `apps/gamelounge_app`: the app (Riverpod + go_router).
- `e2e/`: Playwright happy path and QR-order flow against a real API and the web build (how to run: `docs/release.md`).
- `.github/workflows`: `backend.yml`, `flutter.yml` (on push), `release.yml` (on `v*` tags).

## Commands (Windows PowerShell)

Backend (PostgreSQL 16 must be running; with Docker: `docker compose up -d db`, user and password `postgres`):

```powershell
$env:GL_TEST_PG = "Host=localhost;Username=postgres;Password=postgres"
dotnet build -warnaserror
dotnet test --no-build
```

The owner's Windows PC has no Docker: PostgreSQL 16 is a portable copy in `D:\postgres16` (not a service, so
start it after a reboot), on port 5433 because Odoo's PostgreSQL owns 5432. There, add `Port=5433;` to `GL_TEST_PG`.

```powershell
D:\postgres16\pgsql\bin\pg_ctl.exe -D D:\postgres16\data -l D:\postgres16\log.txt start
```

Flutter (version 3.50.3; Material is imported from `package:material_ui/material_ui.dart`).
On the owner's PC the PATH has Flutter 3.47.9 for other projects; 3.50.3 is in `D:\flutter\flutter_3.50.3`,
so first run `$env:Path = "D:\flutter\flutter_3.50.3\bin;" + $env:Path` in the shell.
Golden tests are Linux-only (CI runs them); on Windows skip them with `-x golden`.

```powershell
cd packages\gl_core; dart test; cd ..\..
cd packages\gl_api; dart test; cd ..\..
cd packages\gl_ui; flutter test -x golden; cd ..\..
cd apps\gamelounge_app; flutter analyze; flutter test
```

Run the app against a local API: `flutter run -d windows --dart-define=GL_API_URL=http://localhost:8080`.

## Tools

Install on this machine when first needed: Context7 MCP (needs a free API key for reliable use), Graphify
(`graphify-out/` is ignored by git; rebuild with `/graphify`), Strix (needs Docker and an LLM key), 21st MCP
(only useful for a future web site, not the Flutter apps).
