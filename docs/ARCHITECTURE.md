# LifeLoad MVP Architecture

## Scope

This build completes the local, deterministic MVP around the future agent system. Model inference, natural-language planning, and automatic training generation remain outside this milestone. The implemented shell collects trustworthy inputs, persists them, calculates load, and exposes explicit seams where an agent can later observe and act.

## Runtime layers

```text
SwiftUI tabs
  Chat | Calendar | Feedback | Insights | Settings
                         │
Main-actor view models   │
  CalendarViewModel | FeedbackViewModel | CorosConnectionViewModel
                         │
Core domain + repositories
  FeedbackRepository | Load calculators | Snapshot mappers
                         │
External/local adapters
  EventKit | COROS MCP/OAuth | Keychain | JSON state file
```

### LifeLoadApp

- `AppDelegate` is the composition root. It owns the shared state store, view models, overlay, hotkey, and wake scheduler.
- `OverlayPanelController` bridges the fixed top-center AppKit panel and SwiftUI.
- `WakeScheduler` runs the 15-minute fallback poll, exact event-end timers, morning prompts, and evening review prompts.
- Feature views contain interaction state only. Durable state is routed through repositories.

### LifeLoadCore

- `Domain` contains calendar categories, feedback requests/records, recovery snapshots, structured workouts, and load summaries.
- `FeedbackRepository` performs atomic read-modify-write operations for pending feedback, RPE records, category/flexibility overrides, morning check-ins, and COROS history.
- `LoadCalculator`, `LifeLoadSummaryCalculator`, and `RecoveryTrendCalculator` are deterministic and independent from any model provider.
- Integration protocols isolate EventKit and MCP from domain logic.

## Calendar and feedback flow

1. `CalendarViewModel` reads the visible six-week month grid plus the upcoming event window from EventKit.
2. Each refresh sends its event snapshots to `FeedbackViewModel`.
3. `FeedbackRepository.reconcileEndedEvents` creates one request per event after a five-minute grace period. A persisted resolved-ID set makes this idempotent.
4. `WakeScheduler` schedules the exact next `event.end + 5 minutes`; the 15-minute poll is only a fallback.
5. If another event is active, the request enters the queue silently. Otherwise the overlay opens the Feedback tab unless proactive prompts are paused.
6. The user records completion status, load dimension, and RPE, defers the card, or skips it. Skipping records missingness without creating an RPE-zero load.
7. Submitted feedback uses the event duration and occurrence time, then immediately updates Insights.

Event categories are inferred conservatively from titles and can be corrected. Fixed/flexible policy is stored separately, so a future agent cannot treat classification as permission to move an event.

## Load and recovery logic

- Session load is `duration_minutes × RPE`.
- A calendar event marked “not performed” contributes zero load.
- Physical and mental load remain separate; the UI does not combine them into an unexplained capacity number.
- COROS workouts provide physical history when no physical RPE exists for the period. Explicit physical RPE takes priority.
- Insights supports 7-day and 28-day windows.
- The recent seven-day daily load is compared with the preceding 21-day daily baseline when enough data exists.
- Confidence is derived from available physical and mental observations and is shown independently from load.
- COROS recovery snapshots are retained once per day for 35 days. Sleep, HRV, resting heart rate, and recovery can then be compared with the personal baseline.

## COROS MCP

The transport uses the official Swift MCP SDK and COROS remote MCP gateway. OAuth 2.1 authorization code flow uses PKCE and dynamic client registration. The access token is stored in macOS Keychain. Gateway discovery resolves and pins the CN/EU/US regional resource before MCP connection.

The client discovers tools at runtime and calls the supported read operations for workouts, daily health, sleep, sleep HRV, resting heart rate, and recovery. Health queries use a seven-day range; sport history uses 28 days. Parsed workout records retain the COROS record ID, occurrence time, duration, average heart rate, and sport name.

COROS remains read-only. Structured workout generation and Calendar write actions belong to the future planning/agent layer.

## Local persistence and privacy

- OAuth credentials: macOS Keychain.
- Product state: `Application Support/LifeLoad/state.json`, encoded atomically.
- Preferences: `UserDefaults` via `AppStorage`.
- Users can export local product state or delete feedback/check-in/history data.
- Privacy mode masks calendar titles and health/load values.
- Pause mode suppresses proactive panels while polling and recording can continue.

## Planning boundary

`StructuredWorkout` defines a structured running-workout data model. No AI runtime or model integration is currently included in the application.
