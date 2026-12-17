# Changelog

Notable changes to SalviaVPN. Older releases are listed on the GitHub
releases page.

## Unreleased

### Added

- Quality workflow for the Go core and the Flutter app, CodeQL analysis, and
  Dependabot updates.
- Scorecard template for connection, recovery, battery, and memory checks
  (`docs/SCORECARD.md`).
- Weekly Arman watch workflow that opens an issue when the upstream
  `armanlife/arman-vpn-client` has a newer release.
- `StillWhenHidden`: animations stop while the window is hidden in the tray
  or the app is in the background.
- Connection issue form that asks for the app version and the Android stage
  line.
- `SECURITY.md`, `CONTRIBUTING.md`, and `docs/RELEASE-CHECKLIST.md`.

### Changed

- Flutter pinned to 3.50.2 to match the upstream toolchain.
- Delays measured through WARP turn red at two seconds instead of one, on the
  home page and the Servers page.
- Optional (off by default, `--dart-define=CORE_RESTART_UNANSWERED=true`):
  the core process is ended and started again when it runs but does not
  answer within the start limit (at most twice), then reported as not
  answering with Retry.
