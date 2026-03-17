# Design Notes

This document captures the main implementation decisions behind `ios-simulator`.

## Native Swift Instead of Node

The reference project is TypeScript-based and intentionally simple. This derivative project keeps the same behavioral surface, but reimplements it in Swift because the requested packaging model is a native CLI rather than a Node-distributed MCP server.

Swift was chosen because it:

- removes a runtime dependency for end users
- keeps the CLI in the Apple toolchain that it already depends on
- allows the committed smoke fixture app and the CLI to share one build ecosystem

The tradeoff is a larger rewrite. To reduce drift, the CLI preserves the reference project’s external command shapes and validation rules wherever practical.

## Shared Process Boundary

All shell-facing behavior sits behind a `ProcessRunning` abstraction in [Support.swift](/Users/vincentriemer/Workspace/ios-simulator-cli/Sources/IOSSimulatorCore/Support.swift). That decision is the main testing lever in the project.

It exists for two reasons:

- fast tests need to verify command construction without requiring a live simulator
- a small fake runner makes it possible to assert security-sensitive details such as argument ordering, `--udid` propagation, and non-shell execution

This is why the CLI does not interpolate user data into a shell string. Everything is executed as an explicit executable path plus argument array.

## Behavioral Parity With the Reference Project

Parity is implemented at the service layer in [SimulatorService.swift](/Users/vincentriemer/Workspace/ios-simulator-cli/Sources/IOSSimulatorCore/SimulatorService.swift).

The project intentionally keeps these reference behaviors:

- strict UDID validation
- ASCII-only text typing for `type`
- `idb ui describe-all --json --nested` for accessibility descriptions
- `simctl io screenshot` and `sips` for the `view` flow
- `simctl launch --terminate-running-process` for app relaunches

The main intentional difference is output formatting. The reference project returns MCP tool payloads. This CLI instead prints terminal-friendly text by default and supports `--json` for automation. Where the CLI already has useful metadata locally, it includes that too. For example, `view` returns the written file path plus the captured width and height.

## Why `doctor` Is Built In

The reference repo documents troubleshooting separately. In a CLI, the fastest way to reduce setup friction is to turn prerequisite validation into an executable command.

`doctor` checks:

- Xcode selection
- `xcrun` and `simctl` resolution
- CoreSimulator connectivity
- installed simulator runtimes
- `idb` availability
- writable output directories
- presence of a booted simulator

The booted-simulator check is deliberately a warning, not a hard failure, because many commands can still operate with an explicit `--udid`.

## Recording State Persistence

The reference MCP server stops recording with a broad `pkill` pattern. That is acceptable inside a single-purpose MCP process, but less precise for a shared CLI.

This project persists recording state in the user application-support directory and stores:

- the `simctl recordVideo` PID
- the target output path
- the stderr log path

That makes `stop-recording` more specific and gives the CLI enough context to report stale state or early process exit.

`record-video` also accepts `--udid` even though it defaults to the booted simulator. That keeps the CLI aligned with the rest of the targeted command surface and avoids forcing callers to rely on implicit device selection when the underlying `simctl io <udid> recordVideo` path supports explicit targeting.

## Smoke Fixture App

The committed fixture app under [Fixtures/SmokeFixture](/Users/vincentriemer/Workspace/ios-simulator-cli/Fixtures/SmokeFixture) exists to make smoke tests deterministic.

The app is intentionally small:

- one screen
- stable accessibility identifiers
- a text field for typing
- a button for tapping
- a swipe gesture that changes visible state

This keeps the smoke test focused on CLI correctness rather than app complexity.

## Release Packaging and Homebrew

Distribution is handled as release archives plus a Homebrew tap update instead of shipping the formula from this repository directly.

That split is intentional:

- GitHub Releases are the source of truth for versioned binaries and checksums.
- The tap repository is the source of truth for Homebrew installation.
- A generated formula avoids hand-editing URLs and checksum drift on every release.

The local scripts in [scripts/build-release-artifacts.sh](/Users/vincentriemer/Workspace/ios-simulator-cli/scripts/build-release-artifacts.sh) and [scripts/render-homebrew-formula.sh](/Users/vincentriemer/Workspace/ios-simulator-cli/scripts/render-homebrew-formula.sh) encapsulate the release mechanics so the GitHub Actions workflow is orchestration rather than business logic.
