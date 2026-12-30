# Release guide

## Required conditions

- Lock file hashes match downloaded artifacts
- P0 tests that can run on the builder pass
- The Windows job succeeds before a release is published. macOS is on hold and its workflow runs only by hand
- The tag equals `v` plus the version in `version.json`
- Signing keys stay in CI secrets and are never committed. No signing step is wired into the workflows yet

## Automated builds

In `chendss/wezterm`, GitHub runs `.github/workflows/wezterm-plus-*.yml` at the repository root. The copies in `wezterm-plus/.github/workflows/` are ignored there and apply only if this directory becomes its own repository. Keep both sets in step.

- Pushing a change under `wezterm-plus/`, or opening a pull request with one, builds and tests the Windows packages. Download them from the run's artifacts.
- Pushing a tag such as `v0.1.0` builds, tests, and publishes a GitHub Release.
- A daily job reports newer upstream versions without changing the lock file.

To publish a new version, update `version.json`, commit, then push the matching tag:

```bash
git tag v0.1.0
git push origin v0.1.0
```

## Signing

Windows: Authenticode if a certificate is available. Unsigned test packages may trigger SmartScreen. Users should not disable OS security features.

When macOS work resumes: development builds may be unsigned or ad-hoc signed and must be labeled un-notarized. Public distribution needs Developer ID signing from the inside out, notarization, and stapling. This repository does not disable Gatekeeper or strip quarantine attributes.

## GitHub repository settings

WezTerm Plus lives in the `wezterm-plus/` directory of the `chendss/wezterm` fork. Upstream WezTerm releases use `20*` tags, so `v*` tags are free. The upstream scheduled build jobs run only in `wezterm/wezterm`.

Needed:

- Actions enabled on the fork's Actions tab
- Optional secrets: Windows Authenticode, Apple Developer ID, notary credentials

No remote was created and nothing was pushed from this implementation session.
