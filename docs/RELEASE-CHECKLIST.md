# Release checklist

For a maintainer tagging a release. Use with `docs/MAINTAINERS.md` (secrets
and the release gate).

## Before the tag

- [ ] `app/pubspec.yaml` has the new `version: X.Y.Z+N`.
- [ ] `CHANGELOG.md` has the entries for this version.
- [ ] `cd core && go vet ./... && go test ./...` passes (the container-only
      `TestALinuxSocketIsBoundToTheNetwork` failure is known, see
      `docs/MAINTAINERS.md`).
- [ ] `cd app && flutter analyze && flutter test` passes with the pinned
      Flutter version.
- [ ] Connection scorecard (`docs/SCORECARD.md`) is filled for this version on
      at least three phones and three networks.

## The tag

- [ ] The tag is `vX.Y.Z`, the same as `app/pubspec.yaml`.
- [ ] Required secrets are set: `SALVIA_VPN_SIGNING_KEY`,
      `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD`.
- [ ] For an ordinary release (no `PROFILE_RELAY_KEY`), the release notes say
      so, and `ALLOW_ORDINARY_RELEASE` is set to `true` on purpose.
- [ ] The `Build` workflow finishes green on the tag.

## After publishing

- [ ] Download one file per platform from the release page.
- [ ] Install on a clean phone and a clean computer; connect once and run the
      connection test.
- [ ] Update `.github/updates.json` so each platform that gets this release
      names the new version. The release job validates the manifest but does
      not change it; the file is restricted, so only a maintainer commits it.
- [ ] Check the update offer on the previous version (About page, manual
      check).
- [ ] Check the signature of `SHA256SUMS.txt` with the release key
      (`tools/sign`, see `docs/MAINTAINERS.md`).
- [ ] Announce the release with the main fixes.

## Rollback

If a published release breaks connections:

1. Raise the version in `app/pubspec.yaml`, revert the breaking change, and
   tag again. Do not move the existing tag or replace its files.
2. If the update manifest offers a broken version, update the manifest to
   the last good version (`.github/updates.json` is a restricted file: only a
   maintainer changes it).
