# ios-simulator Skill

Use this skill when you need to operate the local `ios-simulator` CLI from this repository.

## What It Provides

- The CLI executable name is `ios-simulator`.
- Start with `ios-simulator doctor` before simulator-dependent work.
- Discover usage from the CLI itself instead of guessing flags.

## Workflow

1. Run `ios-simulator --help`.
2. Run `ios-simulator <subcommand> --help` for the exact command you need.
3. Prefer `--json` when the output will be parsed or fed back into another tool.
4. For image or video workflows, expect file paths rather than inline binary data.

## Useful Commands

- `ios-simulator doctor`
- `ios-simulator booted-id --json`
- `ios-simulator describe-all --json`
- `ios-simulator describe-point --json <x> <y>`
- `ios-simulator screenshot <path>`
- `ios-simulator view --output-path <path>`
- `ios-simulator record-video --udid <udid> --output-path <path> --force`
- `ios-simulator stop-recording`

## Notes

- Commands that default to the booted simulator accept `--udid` to target a specific device.
- `type` only accepts ASCII printable text.
- `doctor` reports remediation steps if `idb`, CoreSimulator, or output-path prerequisites are not healthy.
