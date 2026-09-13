# Brume Client — a native macOS app for the GL.iNet Brume 3

**Status:** design + working scaffold (see [README](README.md) for build instructions)

## 1. Goal

A lightweight, native macOS app that talks to a GL.iNet **Brume 3 (GL-MT5000)**
security gateway on the local network: see the gateway's health at a glance from
the menu bar, flip the VPN on and off, watch connected clients, and reboot the
device — without opening the web admin panel.

The Brume 3 is a wired (no Wi-Fi) VPN gateway: MediaTek quad-core A53, 1 GB
DDR4, 8 GB eMMC, three 2.5 GbE ports, hardware-accelerated WireGuard
(~1.1 Gbps) and OpenVPN-DCO, AmneziaWG obfuscation, DPI-based filtering, all on
OpenWrt 21.02 with GL.iNet's firmware 4.x on top. Because the management plane
is GL.iNet's standard firmware, everything below applies to any current
GL.iNet device — the app is Brume-first, not Brume-only.

## 2. How to talk to the router

| Channel | What it is | Use here |
|---|---|---|
| **GL.iNet 4.x JSON-RPC** (`https://<router>/rpc`) | The official API behind GL.iNet's own web UI; documented in the GL.iNet SDK 4.x API docs (dev.gl-inet.com) | **Primary.** Everything the web panel can do, one endpoint, session auth |
| OpenWrt ubus / LuCI RPC | Generic OpenWrt management bus | Not needed; the GL API wraps what we want |
| SSH | Shell escape hatch | Out of scope for the app; power users already have it |
| GoodCloud / AstroWarp | GL.iNet's cloud remote management | Explicit non-goal: this app is LAN-first, no third-party cloud in the path |

### 2.1 Protocol

Single endpoint, JSON-RPC 2.0 over HTTPS:

```json
POST /rpc
{"jsonrpc": "2.0", "id": 1, "method": "challenge", "params": {"username": "root"}}
→ {"result": {"alg": 1, "salt": "abcd1234", "nonce": "8f1c2a"}}
```

Login is a challenge–response built on **crypt(3) shadow hashes**, not plain
password hashing — the router never sees the cleartext password:

```mermaid
sequenceDiagram
    participant App
    participant Router as Brume 3 (/rpc)
    App->>Router: challenge {username}
    Router-->>App: {alg, salt, nonce [, hash-method]}
    Note over App: cipher = crypt(password, "$alg$salt")<br/>alg 1 = md5-crypt · 5 = sha256-crypt · 6 = sha512-crypt
    Note over App: hash = md5("user:cipher:nonce")<br/>(or sha-256 when the challenge says so, firmware ≥ 4.8)
    App->>Router: login {username, hash}
    Router-->>App: {sid}
    App->>Router: call [sid, "system", "get_status", {}]
    Router-->>App: {…status…}
    App->>Router: alive {sid}   (keep-alive)
    Note over App,Router: error −32000 ⇒ sid expired ⇒ re-run challenge/login once, retry the call
```

Consequences for the client:

- We must implement **md5-crypt / sha256-crypt / sha512-crypt** ourselves —
  CryptoKit has the digests but not the crypt(3) schemes. `GLiNetKit` ships all
  three in pure Swift, validated against `openssl passwd` vectors (21 vectors
  in `UnixCryptTests`, including multibyte UTF-8 passwords).
- Method `call` takes positional params `[sid, module, method, {args}]`;
  `challenge`/`login`/`alive`/`logout` take named params.
- Error `-32000` ("Access denied") means the sid expired; the client re-logs
  in transparently once and retries.

### 2.2 Modules used

| Module | Methods | Feature |
|---|---|---|
| `system` | `get_status`, `get_info`, `reboot` | Dashboard, reboot |
| `clients` | `get_list` | Connected clients |
| `wg-client` / `wg-server` | `get_status`, `start`, `stop` | VPN toggle |
| `adguardhome` | `get_status` | DNS filtering (post-MVP) |
| `upgrade` | check/download | Firmware update notice (post-MVP) |

Method names follow the GL.iNet SDK 4.x docs and the community `python-glinet`
client; the dev-docs site is the authority and names should be re-checked
against the firmware actually shipping on the Brume 3 (the API browser in
`python-glinet` enumerates them live). Everything is also reachable through the
generic `GLRouterClient.call(module, method, args)`, so a renamed method is a
one-line fix, and responses are decoded leniently (`JSONValue` +
`firstValue(forKey:)`) because field shapes drift between firmware builds.

## 3. App architecture

Native Swift, no third-party dependencies.

```
┌────────────────────────────────────────────────────────┐
│ BrumeClient (SwiftUI, macOS 14+)                       │
│   MenuBarExtra  ·  Main window  ·  Settings            │
│   AppModel (@Observable, MainActor)                    │
│   Keychain (admin password, per host)                  │
├────────────────────────────────────────────────────────┤
│ GLiNetKit (SwiftPM library, UI-free)                   │
│   GLRouterClient   actor: sid, keep-alive, re-login    │
│   Auth             challenge parsing, login hash       │
│   UnixCrypt        md5/sha256/sha512-crypt             │
│   Transport        URLSession + TOFU cert pinning      │
│   JSONValue        lenient JSON tree + JSON-RPC        │
│   Models/Endpoints typed wrappers over modules         │
└────────────────────────────────────────────────────────┘
```

Decisions and why:

- **SwiftUI + `MenuBarExtra`, macOS 14+.** The app's main surface is a menu
  bar popover (status dot, uptime, client count, VPN switch); a regular window
  adds the dashboard, client table, and VPN detail. Modern Observation
  (`@Observable`) keeps the model layer free of Combine.
- **`GLRouterClient` is an actor.** Session state (sid, request ids, cached
  credentials for silent re-login) is isolated; every UI call funnels through
  `call()`, which retries exactly once on `-32000`.
- **Transport is a protocol.** `URLSessionTransport` in production; a scripted
  `MockTransport` in tests. This also leaves room for an SSH-tunnelled
  transport later without touching the client.
- **Polling, not push.** The firmware exposes no event stream; the app
  refreshes every 15 s while running. Cheap calls, LAN latency.
- **Multi-router-ready.** Credentials are keyed by host (Keychain account =
  host); a profile picker is additive later.

## 4. Security model

- **Password handling.** The admin password is kept in the macOS Keychain
  (generic password, service `com.hdbp.BrumeClient`, account = router host) and
  in the actor's memory for silent re-login; never in UserDefaults, never
  logged. The wire only ever carries `md5(user:crypt(pw):nonce)`.
- **TLS with a self-signed router cert.** Factory firmware serves HTTPS with a
  self-signed certificate, so plain system trust fails. The transport does
  **trust-on-first-use pinning**: system-trusted chains pass; otherwise the
  leaf cert's SHA-256 fingerprint must equal the pinned one. On first contact
  the app shows the fingerprint and asks the user to trust it (compare against
  the admin panel); the pin is stored per host and a changed cert hard-fails
  with a visible warning. No "ignore TLS errors" mode exists.
- **App Sandbox.** Only entitlement needed is
  `com.apple.security.network.client`.
- **LAN-only by design.** No cloud relay, no telemetry, no third-party
  services. Remote use composes with the user's own WireGuard/Tailscale path
  to the router.

## 5. Features

**MVP (scaffolded now)**
- Login with challenge–response auth; session keep-alive and auto re-login
- Menu bar: connection state, uptime, online-client count, WireGuard toggle
- Dashboard: model, firmware, uptime, LAN IP, load, memory, raw status JSON
- Clients table: name / IP / MAC / interface / online
- VPN pane: WireGuard client toggle + raw status
- Reboot with confirmation; TOFU certificate trust flow; Settings

**v1.x candidates**
- AdGuard Home toggle + stats; firmware-update notice; WAN/multi-WAN status
  and failover view; per-client block; port forwards; Tailscale status;
  notifications (new client joined, WAN failover, VPN dropped); menu-bar-only
  mode (`LSUIElement`); multiple router profiles; Shortcuts actions
  ("Toggle VPN") and widgets.

## 6. UI sketch

```
Menu bar popover                     Main window
┌──────────────────────────┐  ┌────────────┬──────────────────────────────┐
│ ● Brume 3    192.168.8.1 │  │ Dashboard  │  Model      GL-MT5000        │
│ Uptime   3d 4h 12m       │  │ Clients    │  Firmware   4.8.x            │
│ Clients  7 online        │  │ VPN        │  Uptime     3d 4h 12m        │
│ WireGuard VPN      [ON]  │  │            │  Load       0.12 0.08 0.06   │
│ ────────────────────     │  │            │  Memory     312 MB of 1 GB   │
│ Open Brume Client        │  │            │  Clients    7 online         │
│ Settings…      Quit      │  │            │  ▸ Raw system status         │
└──────────────────────────┘  └────────────┴──────────────────────────────┘
```

## 7. Packaging & distribution

- Develop and run straight from the Swift package (Xcode ▸ open
  `Package.swift` ▸ run `BrumeClient`).
- Ship by wrapping the package in a thin Xcode app target (bundle id, icon,
  sandbox entitlement, `LSUIElement` if menu-bar-only), then **Developer ID
  sign + notarize** a DMG. Mac App Store is possible (network-client only) but
  Developer ID keeps release friction low for a homelab tool.
- CI: `swift build && swift test` on a `macos-14` GitHub Actions runner.

## 8. Testing

- `UnixCryptTests` — 21 vectors generated with `openssl passwd -1|-5|-6`,
  cross-validated against an independent Python implementation before
  transliteration to Swift.
- `AuthTests` — challenge parsing (int/string `alg`, `hash-method`), login-hash
  construction for the md5 and sha-256 variants.
- `GLRouterClientTests` — scripted `MockTransport`: exact request shapes
  (named vs. positional params), sid propagation, one-shot re-login on
  `-32000`, error surfacing, `JSONValue` coercions.
- On-device smoke test (manual): login, dashboard, toggle WG against real
  firmware — the one thing unit tests can't pin down is current method names.

## 9. Alternatives considered

- **Electron / Tauri wrapper** — rejected: 100× the footprint for an app whose
  core value is a lightweight always-running menu bar presence; Keychain and
  MenuBarExtra integration are exactly the native strengths.
- **Web app / dashboard** — rejected: the router already ships one; the gap is
  a resident native client, not another browser tab.
- **Scripting the LuCI/ubus layer** — rejected: GL.iNet's own RPC is the
  supported, stable surface and covers VPN/AdGuard features LuCI doesn't.

## 10. Open questions / risks

1. **Exact method names per firmware build** — mitigated by the generic
   `call()`, lenient decoding, and the on-device smoke test (§2.2).
2. **Login-hash digest on newest firmware** (≥ 4.8 may announce
   `hash-method`) — handled leniently; verify against the Brume 3's shipped
   firmware.
3. **Session lifetime/keep-alive cadence** — `alive` is implemented; tune the
   interval once observed on hardware.
4. **API rate behaviour under 15 s polling** — expected trivial on LAN;
   confirm, and back off when the Mac sleeps/wakes.

## References

- [Brume 3 (GL-MT5000) product page](https://store-us.gl-inet.com/products/brume-3-gl-mt5000-high-speed-vpn-security-gateway)
- [GL-MT5000 user guide (docs.gl-inet.com)](https://docs.gl-inet.com/router/en/4/user_guide/gl-mt5000/)
- [GL.iNet SDK 4.x API docs (dev.gl-inet.com)](https://dev.gl-inet.com/router-4.x-api/)
- [python-glinet — community 4.x JSON-RPC client](https://github.com/tomtana/python-glinet) (auth flow reference)
- [GL.iNet forum: router authentication API](https://forum.gl-inet.com/t/assistance-required-with-gl-inet-router-authentication-api/49772)
