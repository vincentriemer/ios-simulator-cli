#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

swift build >/dev/null

BIN="$ROOT_DIR/.build/debug/ios-simulator"
OUT_DIR="$ROOT_DIR/docs/help"
mkdir -p "$OUT_DIR"

SUBCOMMANDS=(
  doctor
  booted-id
  open
  describe-all
  tap
  type
  swipe
  describe-point
  view
  screenshot
  record-video
  stop-recording
  install-app
  launch-app
)

"$BIN" --help > "$OUT_DIR/root.txt"

for subcommand in "${SUBCOMMANDS[@]}"; do
  "$BIN" "$subcommand" --help > "$OUT_DIR/$subcommand.txt"
done
