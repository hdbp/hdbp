# Brume Client for macOS

Native menu-bar + window app for the GL.iNet **Brume 3 (GL-MT5000)** VPN
security gateway (works with any GL.iNet firmware 4.x device). Design
rationale, protocol details, and roadmap live in [DESIGN.md](DESIGN.md).

- **GLiNetKit** — dependency-free Swift library: GL.iNet 4.x JSON-RPC client
  with full challenge–response auth (md5/sha256/sha512-crypt implemented in
  pure Swift), trust-on-first-use TLS pinning, session keep-alive and
  automatic re-login.
- **BrumeClient** — SwiftUI app (macOS 14+): menu bar status + VPN toggle,
  dashboard, connected-clients table, VPN pane, reboot, Keychain-stored
  credentials.

## Build & run (macOS 14+, Xcode 15+)

```sh
open Package.swift            # open in Xcode, select the BrumeClient scheme, Run
# or, from the command line:
swift build
swift run BrumeClient
swift test                    # GLiNetKit unit tests (openssl-verified vectors)
```

The package builds on macOS only (CryptoKit, SwiftUI, Security). For a
distributable .app, wrap the package in a thin Xcode app target and sign —
see DESIGN.md §7.

## First connection

1. Launch, enter the router address (default `192.168.8.1`) and the admin
   password (username is `root` on stock firmware).
2. Stock firmware serves a self-signed certificate: the app shows its SHA-256
   fingerprint once — compare and trust. The pin is remembered per host; a
   changed certificate fails loudly.
3. The password is stored in the macOS Keychain, keyed by router host.

## Layout

```
Package.swift
Sources/GLiNetKit/        protocol client (UI-free, testable)
Sources/BrumeClient/      SwiftUI app
Tests/GLiNetKitTests/     crypt vectors · auth · JSON-RPC behaviour
DESIGN.md                 architecture & protocol design
```

## Status

Scaffold implementing the MVP feature set. The auth layer is verified against
independently generated vectors; module/method names beyond `challenge`/
`login`/`call` follow the GL.iNet 4.x SDK docs and should be smoke-tested
against the firmware on your device (any mismatch surfaces as a clean
`GLError.rpc` and is a one-line fix in `Endpoints.swift`).
