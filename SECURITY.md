# Security policy

SalviaVPN is a VPN client. Please report security problems privately, not in a
public issue.

## How to report

Use the repository's GitHub **Security** tab: **Report a vulnerability**
(private vulnerability reporting). Include:

- the affected version and platform (Android, Windows, macOS, Linux);
- what an attacker can do, and the steps to reproduce it;
- any log line or file that shows the problem.

Do not paste tokens, account passwords, relay `secret=` values, signing keys,
or keystore files. If a secret was posted somewhere, say so in the report so
it can be rotated.

## What counts as a security problem

- A way to leak traffic outside the VPN, or defeat split tunneling.
- A way to read another user's account, token, or traffic.
- A signature or update check that accepts an unsigned or altered update.
- A relay or Guardian request that can be turned into an open proxy.
- A way for an installed app to run code or read data it should not.

Connection failures on a filtered network (for example HTTP 451 or 406) are
bugs, not vulnerabilities: use the **Connection or speed problem** issue form.

## Secrets

Secrets are kept only in GitHub repository settings (see
`docs/MAINTAINERS.md`). Never commit a key, seed, keystore, or secret to the
repository, and never paste one in an issue or pull request.

## Supported versions

Only the latest published release gets security fixes. Update from the app's
About page or from the GitHub releases page.
