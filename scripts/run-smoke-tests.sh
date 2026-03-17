#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

DERIVED_DATA="${TMPDIR:-/tmp}/ios-simulator-smoke-derived-data"
rm -rf "$DERIVED_DATA"

xcodebuild \
  -project "$ROOT_DIR/Fixtures/SmokeFixture/SmokeFixture.xcodeproj" \
  -scheme SmokeFixture \
  -configuration Debug \
  -sdk iphonesimulator \
  -derivedDataPath "$DERIVED_DATA" \
  build

FIXTURE_APP_PATH="$DERIVED_DATA/Build/Products/Debug-iphonesimulator/SmokeFixture.app"

IOS_SIMULATOR_RUN_SMOKE_TESTS=1 \
IOS_SIMULATOR_FIXTURE_APP_PATH="$FIXTURE_APP_PATH" \
swift test --filter SmokeFixtureEndToEndTests
