#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF' >&2
usage: render-homebrew-formula.sh \
  --repository <owner/repo> \
  --tag <release-tag> \
  --output <path> \
  [--arm64-sha256 <sha>] \
  [--x86-64-sha256 <sha>]
EOF
}

REPOSITORY=""
RELEASE_TAG=""
OUTPUT_PATH=""
ARM64_SHA=""
X86_64_SHA=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repository)
      REPOSITORY="$2"
      shift 2
      ;;
    --tag)
      RELEASE_TAG="$2"
      shift 2
      ;;
    --output)
      OUTPUT_PATH="$2"
      shift 2
      ;;
    --arm64-sha256)
      ARM64_SHA="$2"
      shift 2
      ;;
    --x86-64-sha256)
      X86_64_SHA="$2"
      shift 2
      ;;
    *)
      usage
      exit 1
      ;;
  esac
done

if [[ -z "$REPOSITORY" || -z "$RELEASE_TAG" || -z "$OUTPUT_PATH" ]]; then
  usage
  exit 1
fi

if [[ -z "$ARM64_SHA" && -z "$X86_64_SHA" ]]; then
  echo "At least one architecture checksum is required." >&2
  exit 1
fi

VERSION="${RELEASE_TAG#v}"
HOMEPAGE="https://github.com/${REPOSITORY}"

mkdir -p "$(dirname "$OUTPUT_PATH")"

{
  cat <<EOF
class IosSimulator < Formula
  desc "CLI tools for interacting with the iOS Simulator"
  homepage "${HOMEPAGE}"
  version "${VERSION}"

EOF

  if [[ -n "$ARM64_SHA" ]]; then
    cat <<EOF
  on_arm do
    url "${HOMEPAGE}/releases/download/${RELEASE_TAG}/ios-simulator-${RELEASE_TAG}-macos-arm64.tar.gz"
    sha256 "${ARM64_SHA}"
  end

EOF
  fi

  if [[ -n "$X86_64_SHA" ]]; then
    cat <<EOF
  on_intel do
    url "${HOMEPAGE}/releases/download/${RELEASE_TAG}/ios-simulator-${RELEASE_TAG}-macos-x86_64.tar.gz"
    sha256 "${X86_64_SHA}"
  end

EOF
  fi

  cat <<'EOF'
  depends_on macos: :ventura

  def install
    binary = Dir["*/bin/ios-simulator", "bin/ios-simulator"].first
    raise "ios-simulator binary not found in release archive" unless binary

    bin.install binary => "ios-simulator"
  end

  test do
    assert_match "CLI tools for interacting with the iOS Simulator", shell_output("#{bin}/ios-simulator --help")
  end
end
EOF
} > "$OUTPUT_PATH"
