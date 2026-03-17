#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

RELEASE_TAG="${1:-${GITHUB_REF_NAME:-}}"
OUTPUT_DIR="${2:-$ROOT_DIR/dist/release}"

if [[ -z "$RELEASE_TAG" ]]; then
  echo "usage: $0 <release-tag> [output-dir]" >&2
  exit 1
fi

case "$(uname -m)" in
  arm64) ARCH="arm64" ;;
  x86_64) ARCH="x86_64" ;;
  *)
    echo "Unsupported architecture: $(uname -m)" >&2
    exit 1
    ;;
esac

ASSET_BASENAME="ios-simulator-${RELEASE_TAG}-macos-${ARCH}"
STAGE_DIR="$OUTPUT_DIR/$ASSET_BASENAME"
ARCHIVE_PATH="$OUTPUT_DIR/${ASSET_BASENAME}.tar.gz"
CHECKSUM_PATH="${ARCHIVE_PATH}.sha256"

rm -rf "$STAGE_DIR"
mkdir -p "$STAGE_DIR/bin" "$OUTPUT_DIR"

swift build -c release --product ios-simulator

cp "$ROOT_DIR/.build/release/ios-simulator" "$STAGE_DIR/bin/ios-simulator"
cp "$ROOT_DIR/README.md" "$STAGE_DIR/README.md"

if [[ -f "$ROOT_DIR/LICENSE" ]]; then
  cp "$ROOT_DIR/LICENSE" "$STAGE_DIR/LICENSE"
fi

tar -czf "$ARCHIVE_PATH" -C "$OUTPUT_DIR" "$ASSET_BASENAME"
shasum -a 256 "$ARCHIVE_PATH" > "$CHECKSUM_PATH"

cat <<EOF
Built release artifacts:
  archive: $ARCHIVE_PATH
  sha256:  $CHECKSUM_PATH
EOF
