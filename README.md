# ios-simulator

`ios-simulator` is a macOS-only Swift CLI for interacting with the iOS Simulator from the terminal. It is a derivative of the reference project in [`.reference`](/Users/vincentriemer/Workspace/ios-simulator-cli/.reference), but packaged as a standalone CLI instead of an MCP server.

The CLI keeps the same underlying simulator capabilities while changing the interface model:

- unix-style subcommands instead of MCP tool registrations
- a built-in `doctor` command for prerequisite checks and remediation
- JSON output on demand for automation and smoke tests
- a repo-local Codex skill that teaches an LLM how to discover command help

## Why Swift

The implementation is in Swift for three reasons:

- it produces a native macOS CLI without a Node runtime dependency
- it integrates cleanly with Apple tooling like `xcrun`, `simctl`, and Xcode builds
- it lets the smoke test fixture live in the same language/toolchain as the CLI

The detailed design tradeoffs are documented in [docs/design.md](/Users/vincentriemer/Workspace/ios-simulator-cli/docs/design.md).

## Prerequisites

- macOS
- Xcode with at least one iOS Simulator runtime installed
- `idb` available in `PATH` or configured with `IOS_SIMULATOR_IDB_PATH`

Run the doctor command before using the CLI:

```bash
swift run ios-simulator doctor
```

## Installation

Install from a Homebrew tap:

```bash
brew tap vincentriemer/tap
brew install ios-simulator
```

Or download a release archive from GitHub Releases, unpack it, and move `bin/ios-simulator` onto your `PATH`.

For local development, build the CLI with SwiftPM:

```bash
swift build
```

Run it directly from the package:

```bash
swift run ios-simulator --help
```

The built binary will also be available at `.build/debug/ios-simulator`.

Maintainer-facing release details live in [docs/releasing.md](/Users/vincentriemer/Workspace/ios-simulator-cli/docs/releasing.md).

## Commands

### Simulator Health

- `doctor`
- `booted-id`
- `open`

### Accessibility and Input

- `describe-all`
- `describe-point`
- `tap`
- `type`
- `swipe`

### Images and Video

- `view`
- `screenshot`
- `record-video`
- `stop-recording`

### App Lifecycle

- `install-app`
- `launch-app`

Every mutating command supports `--json`. Query commands such as `describe-all` and `describe-point` also support `--json`, which wraps upstream JSON in a small success envelope. `view` reports the written path together with image dimensions, and commands that default to the booted simulator accept `--udid` when the underlying tool supports explicit targeting.

## Command Mapping

This table shows how the new CLI maps back to the reference MCP tool surface.

| Reference tool | CLI subcommand |
| --- | --- |
| `get_booted_sim_id` | `booted-id` |
| `open_simulator` | `open` |
| `ui_describe_all` | `describe-all` |
| `ui_tap` | `tap` |
| `ui_type` | `type` |
| `ui_swipe` | `swipe` |
| `ui_describe_point` | `describe-point` |
| `ui_view` | `view` |
| `screenshot` | `screenshot` |
| `record_video` | `record-video` |
| `stop_recording` | `stop-recording` |
| `install_app` | `install-app` |
| `launch_app` | `launch-app` |

## Environment Variables

| Variable | Purpose |
| --- | --- |
| `IOS_SIMULATOR_IDB_PATH` | Primary override for the `idb` executable path |
| `IOS_SIMULATOR_DEFAULT_OUTPUT_DIR` | Primary default directory for screenshots and videos |
| `IOS_SIMULATOR_MCP_IDB_PATH` | Deprecated compatibility fallback |
| `IOS_SIMULATOR_MCP_DEFAULT_OUTPUT_DIR` | Deprecated compatibility fallback |

## Examples

Open the Simulator app:

```bash
swift run ios-simulator open
```

Get the booted simulator identifier:

```bash
swift run ios-simulator booted-id --json
```

Describe the screen:

```bash
swift run ios-simulator describe-all --json
```

Type into the focused field:

```bash
swift run ios-simulator type "Codex"
```

Take a screenshot:

```bash
swift run ios-simulator screenshot smoke.png
```

Record a video:

```bash
swift run ios-simulator record-video --udid <SIMULATOR_UDID> --output-path smoke.mp4 --force
swift run ios-simulator stop-recording
```

Install and launch an app:

```bash
swift run ios-simulator install-app --udid <SIMULATOR_UDID> /path/to/App.app
swift run ios-simulator launch-app --udid <SIMULATOR_UDID> --terminate-running com.example.app
```

## Testing

Fast tests:

```bash
swift test
```

Real smoke test against the committed fixture app:

```bash
IOS_SIMULATOR_RUN_SMOKE_TESTS=1 swift test --filter SmokeFixtureEndToEndTests
```

Or use the helper script:

```bash
./scripts/run-smoke-tests.sh
```

## Releases

Tagged releases are packaged and published by GitHub Actions. The release workflow builds macOS archives, attaches checksums, and can update a separate Homebrew tap repo if it has the required token and repository configuration.

To cut a release:

```bash
git tag v0.1.0
git push origin v0.1.0
```

The workflow implementation and tap configuration details are documented in [docs/releasing.md](/Users/vincentriemer/Workspace/ios-simulator-cli/docs/releasing.md).

## Help Snapshots

The checked-in help snapshots in [docs/help](/Users/vincentriemer/Workspace/ios-simulator-cli/docs/help) are generated from the built CLI:

```bash
./scripts/generate-help-snapshots.sh
```
