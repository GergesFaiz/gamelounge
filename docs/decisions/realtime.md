# Realtime floor updates: own SignalR client over WebSockets

**Date:** 2026-12-13 · **Status:** accepted · **Plan:** Phase 1B Task 6

## Decision

The app talks to `/hubs/floor` with a small SignalR client of its own
(`packages/gl_api/lib/floor_realtime.dart`, about 200 lines): the JSON hub protocol over one WebSocket,
negotiation skipped, `access_token` in the query string. Polling every 5 s covers any time the hub is down.

## Why not a package

- `signalr_netcore` 1.4.4 (the plan's candidate) depends on the Flutter SDK, which would turn the pure-Dart `gl_api`
  into a Flutter package. pub.dev also lists no web support, and web is the build that CI and the e2e tests run.
- `signalr_core` 1.1.2 was last published in Feb 2024 and pins `web_socket_channel` ^2.
- We use a small part of SignalR: one server-to-client method (`DeviceStateChanged`), one invocation
  (`JoinBranch`), pings, and close. `web_socket_channel` 3 already runs on the Dart VM (Windows, Android, iOS) and in
  browsers.

## Spike result

- A throwaway script on the Dart VM went handshake → `JoinBranch` → session start through the REST API.
  `DeviceStateChanged` arrived within a second with the full `DeviceStateDto`.
- The spike is now a lasting test: `packages/gl_api/test/live_floor_realtime_test.dart` (tag `live`).
  Run it with `GL_LIVE_API=http://127.0.0.1:5080 dart test -t live --run-skipped`.
- Web: `flutter build web` compiles the same client. The browser path is exercised by the Playwright e2e run
  (Task 13).

## Behaviour

- Reconnect backoff is 1, 2, 5, then 10 s. After every reconnect the client re-joins its branch.
- The client pings every 15 s. If the server is silent for 30 s, the connection counts as dropped.
- The floor controller reloads the snapshot on every `connected` event, to recover pushes missed while away. It polls
  every 5 s while the status is anything else.
- Token expiry: the WebSocket stays authorised once open. A reconnect reads the current access token. While the hub
  is down, the polling requests refresh an expired token through the HTTP client, so the next reconnect
  gets a fresh one.

## Cost if wrong

If the server-side protocol changes (e.g. a future ASP.NET version requires negotiation), the hub stays down
and the app silently falls back to 5 s polling. That is slower, but correct. The live test catches it.
