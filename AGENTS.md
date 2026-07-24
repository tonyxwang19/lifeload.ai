# Repository Guidelines

## Project Structure & Module Organization

LifeLoad is a Swift 6.1 package targeting macOS 14 or newer.

- `Sources/LifeLoadCore/` contains reusable domain models, deterministic calculations, persistence, and integration boundaries.
- `Sources/LifeLoadApp/` contains the SwiftUI/AppKit application, feature views, view models, scheduling, and COROS transport.
- `Tests/LifeLoadCoreTests/` and `Tests/LifeLoadAppTests/` mirror the two package targets.
- `Resources/Info.plist` supplies app-bundle metadata.
- `scripts/build-app.sh` produces the distributable bundle under `dist/`.
- `docs/PRD.md` and `docs/ARCHITECTURE.md` describe product intent and implemented design.

Keep business rules in `LifeLoadCore`; UI state and macOS-specific composition belong in `LifeLoadApp`. Extend existing feature directories rather than creating unrelated top-level folders.

## Build, Test, and Development Commands

- `swift build` — compile the debug package and resolve dependencies.
- `swift test` — build and run all Core and App tests.
- `swift build -c release --product LifeLoad` — compile the optimized executable.
- `./scripts/build-app.sh` — create and ad-hoc sign `dist/LifeLoad.app`.
- `open dist/LifeLoad.app` — launch the bundled app after building.

A full Xcode installation is recommended for signing, entitlements, and interactive debugging.

## Coding Style & Naming Conventions

Follow standard Swift conventions: four-space indentation, one primary type per file, `UpperCamelCase` for types, and `lowerCamelCase` for methods and properties. Name files after their main type, such as `CalendarViewModel.swift`. Prefer value types for domain data, protocols at integration boundaries, and small deterministic calculators for business logic. UI-facing mutable types should respect actor isolation; use `@MainActor` where appropriate.

No formatter or linter is currently configured. Match surrounding code and use Xcode’s standard formatting.

## Testing Guidelines

Tests use Swift Testing (`import Testing`, `@Test`, and `#expect`). Give tests descriptive behavior names, for example `calendarMonthGridIsComplete`. Add Core tests for calculations, mapping, and persistence behavior; add App tests for view-model and AppKit/SwiftUI policies. Avoid live Calendar, Keychain, OAuth, or COROS dependencies—use protocol-based stubs and deterministic dates. Run `swift test` before submitting changes.

## Commit & Pull Request Guidelines

The short Git history does not yet establish a formal convention. Use concise, imperative commit subjects such as `Add recovery baseline tests`, and keep each commit focused.

Pull requests should explain the user-visible change, note architectural or privacy implications, link relevant issues, and report test results. Include screenshots or a short recording for overlay, calendar, settings, or other visual changes. Never commit tokens, OAuth credentials, local state exports, `.build/`, `.swiftpm/`, or `dist/`.
