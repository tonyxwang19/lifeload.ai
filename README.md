# LifeLoad AI

LifeLoad AI is a macOS capacity-management agent for knowledge workers who run. The current milestone includes the native top-center overlay, Apple Calendar integration, local state, and a real read-only COROS MCP connection.

## Current foundation

- Native SwiftUI + AppKit macOS application.
- Collapsed top-center capsule and expanded always-on-top panel.
- `Chat`, `Calendar`, `Feedback`, and `Insights` tabs.
- Global `⌘⇧Space` show/hide shortcut and menu-bar control.
- Apple Calendar full-access request, complete month view, event classification, overlap detection, and fixed/flexible constraints.
- Event-end feedback requests with completion state, physical/mental RPE, defer/skip controls, and durable badges.
- Local JSON state, morning check-ins, 7/28-day loads, personal baselines, confidence, export, and deletion.
- Read-only COROS MCP connection through the official remote gateway and official Swift MCP SDK.
- COROS OAuth 2.1 authorization code flow with PKCE, dynamic client registration, and tokens stored in macOS Keychain.
- Gateway discovery pins the OAuth flow and MCP calls to the CN, EU, or US resource selected by COROS, preventing cross-region resource mismatches.
- Runtime MCP tool discovery plus recovery mapping for sleep, HRV, resting heart rate, recovery score, and 28-day activity history.
- Fifteen-minute Calendar/COROS polling, exact event-end timers, and morning/evening wake scheduling.
- Pause and privacy modes plus profile, goals, routine, and planning-style settings.

## Build and test

The package requires macOS 14 or newer and Swift 6.1.

```bash
swift build
swift test
```

Run the local Pydantic AI gateway in a second terminal:

```bash
python3 -m venv .venv
.venv/bin/pip install -r agent/requirements.txt
./scripts/run-agent.sh
```

In **Settings → Agent 模型**, choose the API protocol (OpenAI-compatible,
Anthropic-compatible, or Google-compatible), then enter the service's model,
Base URL, API key, and agent goal. LifeLoad does not ship official model names
or endpoints. The API key is stored in macOS Keychain, while protocol, model,
Base URL, and goal use local preferences. Chat requests are sent
to the loopback gateway at `127.0.0.1:8123`, which forwards them to the selected
model endpoint. When an event ends, LifeLoad opens Chat and asks for feedback.
Calendar proposals are written only after the user chooses **确认添加到日历**.

Build an ad-hoc signed app bundle:

```bash
./scripts/build-app.sh
open dist/LifeLoad.app
```

On first Calendar connection, macOS asks for full Calendar access. The application creates a separate `LifeLoad` calendar after access is granted.

Open `Insights` and choose **连接 COROS** to connect a COROS account. LifeLoad opens the official COROS login page in the default browser and listens for the OAuth callback on `127.0.0.1:43123`. The integration is read-only and calls only health, recovery, sleep, and activity-query tools. Choosing **断开连接** removes the saved token from macOS Keychain.

## Project layout

```text
Sources/
├── LifeLoadApp/          # macOS lifecycle, overlay, tabs, and view models
└── LifeLoadCore/         # domain, agent, persistence, and integrations
Tests/
├── LifeLoadCoreTests/
└── LifeLoadAppTests/
Resources/
└── Info.plist
```

## Current limitations

- Agent schedule proposals use the configured goals and event context, but full
  recovery/COROS context injection and automatic plan revision are not yet implemented.
- The Pydantic AI gateway currently runs as a separate local process; it is not
  bundled into `LifeLoad.app`.
- COROS response fields are mapped defensively because the live MCP tool schemas can evolve; a real-account authorization pass is required when validating a new COROS server release.
- Heart-rate-zone targets are represented in the structured-workout schema but are not synthesized when COROS does not expose a personal-zone tool.
- A full Xcode installation is recommended for signing, entitlements, debugging, and distribution.

The product requirements live in [`docs/PRD.md`](docs/PRD.md).
The implemented architecture lives in [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md).
