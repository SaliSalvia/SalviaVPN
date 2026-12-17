# Changelog

Notable changes to SalviaVPN. Older releases are listed on the GitHub
releases page.

## Unreleased

### Added

- Quality workflow for the Go core and the Flutter app
  (`.github/workflows/quality.yml`): `go vet`, `go test`, `govulncheck`,
  `flutter analyze`, and `flutter test`.
- CodeQL analysis and Dependabot updates.
- Read-only connection doctor on the About page and `GET /api/doctor`: checks
  the internet, DNS, and the relay without changing any setting.
- Optional (off by default, `--dart-define=STILL_WHEN_HIDDEN=true`):
  animations stop while the window is hidden in the tray or the app is in
  the background.
- Scorecard template for connection, recovery, battery, and memory checks
  (`docs/SCORECARD.md`).
- Weekly Arman watch workflow that opens an issue when the upstream
  `armanlife/arman-vpn-client` has a newer release.
- Connection issue form that asks for the app version and the Android stage
  line.
- `SECURITY.md`, `CONTRIBUTING.md`, and `docs/RELEASE-CHECKLIST.md`.

### Changed

- Flutter pinned to 3.50.2 to match the upstream toolchain.
- Go toolchain updated to 1.27.5 and vulnerable modules updated; the quality
  workflow pins `govulncheck` to v1.11.0.
- Optional (off by default, `--dart-define=WARP_DELAY_LIMIT=true`): delays
  measured through WARP turn red at two seconds instead of one, on the home
  page and the Servers page.
