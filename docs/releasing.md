# Releasing

This project ships as prebuilt macOS archives on GitHub Releases and updates a separate Homebrew tap repository with a generated `ios-simulator` formula.

## Release Shape

Each release archive contains:

- `bin/ios-simulator`
- `README.md`
- `LICENSE`, if the repo has one

The asset names are architecture-specific:

- `ios-simulator-vX.Y.Z-macos-arm64.tar.gz`
- `ios-simulator-vX.Y.Z-macos-x86_64.tar.gz`

Each archive also gets a matching `.sha256` file.

## Local Packaging

Build a release archive locally with:

```bash
./scripts/build-release-artifacts.sh v0.1.0
```

That writes archives and checksum files into `dist/release/`.

Render a Homebrew formula locally with:

```bash
./scripts/render-homebrew-formula.sh \
  --repository owner/repo \
  --tag v0.1.0 \
  --arm64-sha256 <arm64-sha> \
  --x86-64-sha256 <x86_64-sha> \
  --output /tmp/ios-simulator.rb
```

## GitHub Actions Release Flow

The workflow lives at [release.yml](/Users/vincentriemer/Workspace/ios-simulator-cli/.github/workflows/release.yml).

It does three things:

1. Builds release archives on macOS runners.
2. Publishes those archives and checksums to a GitHub Release.
3. Updates a Homebrew tap repo, if the required configuration is present.

The normal release path is:

```bash
git tag v0.1.0
git push origin v0.1.0
```

That tag triggers the workflow automatically.

The same workflow also supports manual dispatch with a `release_tag` input. The tagged release path is still the intended default because the release assets, notes, and Homebrew formula all key off the tag name.

## Homebrew Tap Configuration

The workflow expects:

- a repository variable named `HOMEBREW_TAP_REPOSITORY`
- a secret named `HOMEBREW_TAP_TOKEN`

`HOMEBREW_TAP_REPOSITORY` should be the tap repo in `owner/repo` form. This repository is now configured to use:

```text
vincentriemer/homebrew-tap
```

`HOMEBREW_TAP_TOKEN` needs `contents:write` access to that tap repository so the workflow can commit the updated formula.

The clean setup is a fine-grained personal access token scoped to:

- repository access: `vincentriemer/homebrew-tap`
- repository permissions: `Contents: Read and write`

Set it on the main repo with:

```bash
gh secret set HOMEBREW_TAP_TOKEN --repo vincentriemer/ios-simulator-cli
```

If either value is missing, the release still publishes GitHub assets and simply skips the tap update job.

## Homebrew Formula Strategy

The formula is generated from release metadata rather than checked into this repo as a static file.

That decision keeps two sources of truth from drifting:

- the release asset naming convention
- the Homebrew URLs and checksums

The tap repository remains the canonical place where Homebrew users install from:

```bash
brew tap vincentriemer/tap
brew install ios-simulator
```
