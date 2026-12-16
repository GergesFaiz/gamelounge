# GameLounge — Roadmap and Working Method

Spec: `docs/superpowers/specs/2026-12-12-gamelounge-design.md`

The product is several independent subsystems, so it is planned as phases. Each phase gets its **own** detailed plan, written just before it starts, because it depends on what the previous phase taught us. Phase 1 is planned in full now.

## Phases

| Phase | Deliverable | Detailed plan | Exit check |
|---|---|---|---|
| 1A | Backend core: auth, tenancy, devices, sessions, billing, products, checkout, shifts, staff pay, reports, realtime | `2026-12-12-phase1a-backend-core.md` | all API tests green; OpenAPI snapshot committed; `security-review` clean |
| 1B | Flutter app: cashier floor + checkout + shifts; owner dashboard, staff, reports | `2026-12-12-phase1b-flutter-apps.md` | widget tests green; Playwright happy path green; screenshots reviewed (ar + en) |
| 2 | **Done (pending merge of `worktree-phase-2`).** Orders and QR ordering: counter sales, device QR → order reaches cashier, order alerts, removed-item log (spec: `specs/2026-12-14-phase2-orders-qr-design.md`) | `2026-12-14-phase2-orders-qr.md` | order shows on cashier within 2 s; QR link cannot reach another shop's data |
| 2b | Phone push notifications (FCM/APNs) | blocked on the Firebase project and store accounts | an owner phone gets a push for a chosen event |
| 3 | **Done.** Offline-first cashier: local store, command queue, idempotent replay, flagged conflicts (spec: `specs/2026-12-16-phase3-offline-design.md`) | `2026-12-16-phase3-offline-first.md` | airplane-mode scenario: run a full session offline, reconnect, server totals equal client totals |
| 4 | Internet vouchers + receipt printing (thermal printers on Windows) + product stock counts | written after Phase 3 | voucher and product stock reconcile with sales and drawer |
| 5 | Payments: manual → assisted confirmation → provider integration (InstaPay / wallets) | starts with a discovery spike on what providers offer | a transfer marks its order paid without cashier action; reconciliation report |
| 6 | Customer network: customer app, map, find players, chat, moderation, SaaS subscription billing | written after Phase 5 | privacy review; abuse/report flow; app-store review passed |
| 7 | Hardening and launch: Strix + manual pen test, load test, backups, monitoring, store listings | written after Phase 6 | no open high/critical findings; restore-from-backup drill done |

Ordering reasoning: offline (3) comes before vouchers and payments because Egyptian power/internet cuts hit the core cashier loop first; payments (5) depend on provider agreements that take calendar time, so the discovery spike should start in parallel with Phase 3.

## How each task is executed

1. `superpowers:using-git-worktrees` — one isolated branch per phase.
2. `superpowers:subagent-driven-development` (or `executing-plans`) — task by task.
3. `superpowers:test-driven-development` — the failing test is always step 1.
4. On any failure: `superpowers:systematic-debugging` before changing code.
5. `superpowers:verification-before-completion` — run the stated command, quote its output, then claim done.
6. End of phase: `superpowers:requesting-code-review`, `code-review`, `security-review`, `simplify`, then `superpowers:finishing-a-development-branch`.

## Your five tools, and where they actually fit

| Tool | Status today | Where it is used |
|---|---|---|
| **Agent Skills** | working | the process skills above; project-specific skills can be added later (e.g. "add a new report") |
| **Context7** | installed; **monthly anonymous quota exhausted** | verify every library marked "verify" before coding. Needs a free API key from context7.com/dashboard to be reliable. Until then use official docs. |
| **Graphify** | installed, skill active | run `/graphify .` after Plan 1A Task 15 and after each phase; answer "where is X handled?" from the graph before grepping |
| **21st MCP** | host allowed, **not configured** (needs account API key) | generates *web* (React) components, so it does **not** help the Flutter apps. Reserve it for a marketing site or web admin portal if we build one (Phase 6/7). |
| **Strix** | installed | Plan 1A Task 15 and Phase 7: security scans of **our own** staging API. Needs Docker and an LLM key, so it runs on your machine or CI, not in this cloud container. |

## Environment reality (this cloud session)

- Can do here: .NET 10 builds and tests (after `dev-setup.sh`), PostgreSQL tests, Flutter unit/widget/golden tests, Flutter web build, Playwright screenshots.
- Cannot do here: Docker, Android/iOS/Windows builds, Strix runs, anything needing a store account or signing key.
- **The container is ephemeral.** There is no GitHub remote yet and `gh` is not logged in, so nothing survives the session until the repo is pushed.

## Risks

1. Scope: this is a multi-year product if "complete" includes Phases 5–6. Phase 1 alone is a usable product for one shop.
2. Payment auto-confirmation depends on third parties; may land partly manual.
3. A Dart SignalR client may not behave on every platform; Plan 1B Task 6 has a polling fallback.
4. Flutter web + Playwright needs accessibility semantics; Task 13 has a fallback.
5. Several library details are unverified (spec, "Unverified library assumptions").

## Decisions still needed from you

1. **Who is this for?** one shop, many shops (SaaS), or portfolio — affects Phase 6 and billing.
2. **A GitHub repository** to push to (create an empty one and attach it, or tell me the name).
3. **Context7 API key** (free) — optional but recommended.
4. **Product name** (GameLounge is a placeholder) and whether docs should be translated to Arabic.
