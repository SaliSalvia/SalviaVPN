# Contributing

Thank you for helping SalviaVPN. Small, focused changes are the easiest to
review and the safest for users.

## Before you start

- Open an issue first for a larger change or a change in behavior, so the
  approach can be agreed on.
- Never include secrets, tokens, keystores, or signing keys.
- Do not change the restricted connection areas without an agreement: the
  proxy, WARP, evasion, TLS, egress, Guardian, resolver, TUN, WFP, update,
  signing, and netstate packages in `core/internal`, the connect and engine
  parts of `core/internal/service`, `core/mobile`, and the Android TUN and
  JNI sources.
- New user-visible behavior goes behind a flag that is off by default when it
  can change how users connect.

## Checks

Run the checks for the part you changed before you open a pull request.

Core (Go):

```bash
cd core
go vet ./...
go test ./...
```

If `TestALinuxSocketIsBoundToTheNetwork` fails in a container, see
`docs/MAINTAINERS.md`.

App (Flutter, version in `.github/workflows/build.yml`):

```bash
cd app
flutter pub get
flutter analyze
flutter test
```

## Pull requests

- One topic per pull request. Keep it small (about 400 lines or less).
- Add or update a test for every logic change, including the failure path.
- Do not delete or weaken existing tests.
- Say what changed, what could break, and how to turn the change off.
- Do not merge your own pull request until the checks pass and a maintainer
  has reviewed it.

## Reporting problems

- Bug: use the **Bug report** form.
- Connection or speed problem: use **Connection or speed problem**. For
  Android, follow `docs/DIAGNOSTICS-ANDROID.md`.
- Security problem: see `SECURITY.md`.
