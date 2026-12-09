# Operator Guide

How to run, configure, and troubleshoot the service. The [dashboard guide](DASHBOARD.md) describes the web interface, [MULTI-ACCOUNT.md](MULTI-ACCOUNT.md) the account rules, and [CONFIGURATION.md](CONFIGURATION.md) every setting and file.

## Capabilities

- SOCKS5 CONNECT and an HTTP proxy on the same port, for IPv4, IPv6, and domain targets; SOCKS5 UDP ASSOCIATE for UDP to the ports Mozilla carries (80, 443, 3478, 8080, 8443, 49152 to 65534; [SESSIONS.md](SESSIONS.md#udp-connect-udp)); no BIND. The desktop app adds a TUN mode that carries every app's TCP, and UDP on those ports ([TUN mode](#tun-mode)), and on Windows, Linux, and macOS updates itself ([App updates](#app-updates)).
- Optional routing: the sites and networks of a region (Iran by default; also China, Russia, Afghanistan, Turkey, Indonesia, Brazil, or none), or any listed destination, directly through your own internet, the rest through Mozilla.
- Windows: v2rayN's choice of Set system proxy (while the proxy runs) or Clear system proxy (the default), applied by the tray, the desktop app's core process, or the status screen when the proxy runs in its window. The proxy runs from the start, except in the desktop app, which starts it off; the app and `POST /api/power` turn it on and off.
- One or more Firefox Accounts; the next account takes over when the active one reaches the switch threshold (default 95% of its quota; the last usable account goes on to the end of its quota), keeps open connections, and returns to rotation after the quota reset.
- Upstream HTTP/2 over TLS (recommended) or experimental HTTP/3 over QUIC to Mozilla's Fastly proxies; one multiplexed session or a small pool.
- Location selection compatible with Firefox: recommended location by default, version-gated records honored; every location usable, including those the server list marks locked.
- Web dashboard for accounts, settings, live logs, and connection tests; all data in a portable `user-data` folder next to the
 executable.
- Tray icon (Windows and Linux desktops) with status and quick actions; notifications on Linux desktops.

## Windows

1. Put `salvia-vpn-core.exe` in a folder you can write to (not `Program Files`), for example `C:\Tools\SalviaVPN\`.
2. Double-click it. A window shows the status screen (below) and runs the proxy. The `user-data` folder appears next to the executable, and the log is written to `user-data\logs`, one file per day.
3. Choose **1 Open the dashboard** (or browse to <http://127.0.0.1:10820/app/>), add an account on the Accounts page, and use `127.0.0.1:10810` as the SOCKS5 proxy in your applications (in a browser: SOCKS v5 with remote DNS).

Closing the window (with ✕ or **0 Quit**) stops the proxy. To keep it running without a window, start it with `-tray` (a tray icon). When a copy already serves the data folder (the desktop app's core or a tray), double-clicking the program opens the status screen for that copy instead: closing the window then leaves it running, and **Exit SalviaVPN completely** stops it. It never starts a second copy. Beside the desktop app (`salvia-vpn.exe` in the same folder, or the bundled core in its `core` folder) the program uses the app's `user-data` folder beside `salvia-vpn.exe`, so double-clicking it shows the app's core.

### Status screen

Whenever the program runs in an interactive terminal (double-click, PowerShell, cmd, or a Linux terminal) without a command, it shows a status screen instead of the raw log: the state and location, the SOCKS5 and dashboard addresses, the active account with a usage bar, followed by a numbered list of actions. Type a number and press Enter:

```text
  What would you like to do?

     1  Open the dashboard in the browser
    ────────────────────────────────────────────────────────────
     2  Choose a server
     3  Test the connection
     4  Restart the proxy
     5  Turn on system proxy
    ────────────────────────────────────────────────────────────
     6  Set panel login
    
────────────────────────────────────────────────────────────
     7  Show the log
    ────────────────────────────────────────────────────────────
     0  Quit (stops the proxy)

  Enter a number and press Enter: _
```

The list adapts to the situation, so the numbers can shift: **Start SalviaVPN** replaces the proxy actions when nothing runs; **Turn on system proxy** (or **Turn off system proxy**) appears where the system proxy is supported (Windows, macOS, and GNOME on Linux), and the window applies the choice itself while the proxy runs in it; **Exit SalviaVPN completely** appears when the window controls a copy running elsewhere (a tray or the desktop app's core), not a copy in another terminal or under systemd. **0** closes the window: it stops the proxy that runs in the window, and leaves a copy running elsewhere running.

**Set panel login** is the way back in after a forgotten panel password: **1** gives the panel a random username and password and shows them once (write them down); **2** asks for your own username and password (the password hidden as you type, at least six characters). Every browser signed in is signed out.

**Choose a location** lists 1 Always the fastest, 2 Recommended, 3 Test the real delay again, and then every measured location from 4 on, lowest latency first; 0 goes back. In the log, 0 goes back.

Backspace corrects the number, Esc clears it (or goes back), and Ctrl+C closes the window. Persian and Arabic digits work as well. While a task runs (a measurement can take a minute), other choices wait with a message; exiting never waits.

When nothing else serves the data folder, the proxy runs in the window and **0** stops it, on every system. `-plain` prints the classic log instead, and a terminal that is not interactive (a pipe, systemd, or a redirect) always gets the plain log. The screen needs ANSI colors (Windows 10 1511 or later).

### Version

The version (`major.minor.patch`, for example `1.1.0`) is shown on the status screen, at 
the bottom of the dashboard's sidebar, and by `salvia-vpn-core -version`. When a newer version serves the data folder (a copy in a terminal, after an update), an older tray icon keeps controlling it and says "served by version …" in its tooltip, but never starts the proxy itself again, so older code does not take over a folder a newer version wrote. When that copy stops, the older icon closes, so the new file's tray or the desktop app can take the folder; start the tray of the new file.

### Tray icon

The icon is the program's symbol, four rings along a path; a dot on its last bar, between the third ring and the fourth, tells the state by its color:

| Icon | Meaning |
| --- | --- |
| Green dot | Proxy running (faded while asleep) |
| Blue dot | Proxy running, Windows' system proxy points at it (Set system proxy) |
| The first ring filled white | Starting, waiting (no account yet, or every account waits for its quota reset), or turned off (tooltip "Proxy off") |
| Red dot | Error; the tooltip gives a short reason, the dashboard and the status screen the whole message |
| No dot | The service is not reachable (stopped, or still starting) |

The menu follows v2rayN's: **Open dashboard**, the system proxy modes (**Clear system proxy**, **Set system proxy**; the current one is checked), **Restart proxy**, and **Exit SalviaVPN (stops the proxy)**, which reads **Close icon (the service keeps running)** when another copy (one in a terminal) runs the proxy. It is the native Windows menu: a menu drawn like v2rayN's (a WPF program) would need a UI framework and make the program much larger. v2rayN's subscription items do not apply here. Hovering over the icon shows the connection state and, when connected, where the traffic leaves: the city and country of the public IP (for example "SalviaVPN: Connected · Amsterdam, Netherlands"), which also names Mozilla's recommended location; while waiting or after an error it gives a short reason ("Waiting: No usable account", "Error: The
 proxy's port is in use"), and "Proxy off" when the proxy was turned off; details are on the dashboard and the status screen. The dashboard's Help page explains the icon colors and the system proxy modes. A left click opens the dashboard. On Windows the tray shows no notifications: the icon and its tooltip carry the state, the tooltip ends in "sign-in needed" while an account must sign in again, and it shows why the tray's own proxy could not start or stopped ("Could not start: …", until the service answers) and the error of a menu action that failed (for two minutes). Every such error is also written to the log. (A Windows notification would need a hidden script host such as PowerShell, which antivirus heuristics flag.) On a Linux desktop, notifications report account switches, errors, waiting states, and accounts that must sign in again.

When another copy already serves the data folder (one in a terminal), the tray only displays and controls it, and closing the icon leaves the proxy running. Otherwise the tray runs the proxy itself, and **Exit SalviaVPN** stops it. Only one tray (or desktop app core) runs per data folder; starting another tray exits quietly.

The program does not add itself to sign-in. To show the tray at sign-in, put a shortcut to `salvia-vpn-core.exe -tray` in the Startup folder (`shell:startup`); a console window flashes briefly before the icon appears. The desktop app has its own start-at-sign-in setting.

## Linux and systemd

On a desktop, run the binary from a writable folder like on Windows. On a server, install it as a service:

```bash
sudo ./scripts/install-systemd.sh install            # builds with Go, or BINARY=/path/to/salvia-vpn-core
sudo ./scripts/install-systemd.sh add-account        # terminal sign-in (email code), then restarts
sudo ./scripts/install-systemd.sh status
sudo ./scripts/install-systemd.sh logs
```

On a Linux desktop, `./salvia-vpn-core -tray` shows the tray icon (the desktop needs a StatusNotifierItem/AppIndicator h
ost; GNOME needs the AppIndicator extension). To show it at sign-in, add `salvia-vpn-core -tray` to the desktop's autostart programs. Notifications use `notify-send` when it is installed.

The program and its data live in `/opt/salvia-vpn/` (`salvia-vpn-core` owned by root, `user-data/` owned by the `salvia-vpn` user). The unit runs with `ProtectSystem=strict`, `ProtectHome`, `PrivateTmp`, `NoNewPrivileges`, and write access only to the data folder, and restarts on failure.

The dashboard page is at `/app/` (`http://<address>:10820/app/`); the site root shows a plain "Up and running" page that does not name the program. A new server installed with the repository's `install.sh` opens the dashboard and the proxy to the network: it asks for the panel's username (left empty, a random one such as `panel5354`), then `setup-server` (`salvia-vpn-core -setup-server <user>`) sets `dashboard.listen` and `proxy.listen` to `0.0.0.0` on their ports, and gives each its own login with a random 16-character password: the dashboard's for that username, and a SOCKS5/HTTP proxy login with a random username such as `proxy4827` ("proxy" and four digits), so the proxy can be shared on the local network, and `install.sh` prints both logins and then the local and public panel addresses. It does not touch any firewall: it reminds to allow the two TCP ports in the server's firewall and the cloud provider's. An update keeps the addresses and logins.

`sudo salvia-vpn update` (also the last item of the `sudo salvia-vpn` menu) updates such a server: it asks GitHub which release is the newest (where `releases/latest` leads) and, when that one is newer than the installed core's `-version`, runs the `install.sh` from the repository's main branch with that release, as a rerun of the install command would: it downloads the release's core, checks it against the release's `SHA256SUMS.txt`, replaces the program and the `salvia-vpn` command, restarts the service, and keeps the data folder (accounts, settings, lo
gins). When the installed core is as new, it only says so. `INSTALLER_URL` and `RELEASES_URL` replace the two addresses (tests, mirrors).

The dashboard opens to other devices only with a login: a non-loopback `dashboard.listen` without `dashboard.username` makes it listen on `127.0.0.1` with a warning, and settings that would open it without a login are refused. Without a login, reach it through an SSH tunnel (`ssh -L 10820:127.0.0.1:10820 server`). To set or change the login:

```bash
sudo ./scripts/install-systemd.sh panel
```

The dashboard has no HTTPS: its traffic, including passwords typed into it, crosses the network unencrypted.

`uninstall` (menu: **Uninstall**) asks first on a terminal, and whether to delete `/opt/salvia-vpn` with the accounts and settings; without a terminal it keeps them unless `PURGE=1`. It removes the `salvia-vpn` command too.

### OpenWrt

OpenWrt has no systemd, and `install.sh` needs bash: [docs/OPENWRT.md](../../docs/OPENWRT.md) is the guide for it, in English, for the people who run it. The core runs there from `/root/salvia-vpn/` under procd, OpenWrt's service manager, with an init script (`/etc/init.d/salvia-vpn`, `-plain`, `respawn`); devices use it as a proxy after `-setup-server`. The releases' amd64, arm64, and armv7 builds are supported (`x86_64`, `aarch64`, and `arm_cortex-a…` routers; armv7 is built with `GOARM=7`, whose hardware floating point the Go runtime checks for at start, and it encrypts in software). MIPS routers rarely have the room for the 14 MB program or the speed for its encryption, so the guide leaves them out (the core still compiles for them).

### Docker

The same core runs in a container. A release tag `vX.Y.Z` publishes the image ([docs/DOCKER.md](../../docs/DOCKER.md)). The container runs `salvia-vpn-core -plain -data-dir /var/lib/salvia-vpn`, and that folder is the volume (accounts, settings, logs). The first start runs `-setup-server`, which opens the panel and the proxy to the network and prints the log
ins. The desktop app and the TUN mode are not in the image.

## Command line

| Command | Effect |
| --- | --- |
| `salvia-vpn-core` | Run the service (dashboard + proxy) with the status screen in an interactive terminal, or the plain log otherwise |
| `-plain` | Print the log instead of the status screen |
| `-version` | Print the version and exit |
| `-tray` | Show the tray icon; it runs the proxy itself unless another copy already serves the data folder |
| `-app` | Run the service for the desktop app, which starts the core this way; see [Desktop app mode](#desktop-app-mode) |
| `-update` | Install the desktop app's downloaded update: run only by the app's core, from a copy of itself (see [App updates](#app-updates)) |
| `-add-account` | Sign in on the terminal and store the account; restart a running service afterwards |
| `-list-accounts` | Print accounts, status, and usage |
| `-status` | Print the running service's proxy state, active account (masked), and data left in a few lines (`salvia-vpn status` on a server, under the service's own and autostart lines) |
| `-panel` | Set the panel username and password (a random one for each left empty, shown once); restart afterwards |
| `-setup-server USERNAME` | For a new headless server (`install.sh` runs it): open the dashboard and the proxy to the network: the dashboard login for USERNAME (`-` for a random one, `panel` and four digits) and a random proxy login (`proxy` and four digits), each with a random password; print the logins as `key=value` lines; restart afterwards |
| `-data-dir PATH` | Use another data folder |
| `-verbose` | Log CONNECT destinations and debug lines regardless of the config |

Settings live in `config.json` and the dashboard, not in flags.

## Desktop app mode

The desktop app starts the core as a child process with `-app [-data-dir DIR] [-verbose]` when it opens and talks to it only through the dashboard API with the `X-Local-Token` header (the token in `user-data/local-api.token`). In thi
s mode the process:

- runs the service (dashboard and proxy) in-process, with no tray icon and no status screen; on Windows it closes a console window that was opened for it;
- starts with the proxy off (`Daemon.Off`), so nothing connects and the system proxy is not set until the user presses the button in the app (`POST /api/power`); the tray and the terminal (also under systemd) start on. Typed in a terminal, `-app` says so on the standard error: the mode for a terminal or a service is the core without `-app`;
- logs only to the day's file in `user-data/logs`, because its standard output and error are pipes the app may never read; an error that stops it is also written to the standard error (see [App error line](#app-error-line)) before it exits;
- is the only desktop host of the data folder: it shares the single-instance lock with the tray icon, and refuses to start when a tray, another `-app` copy, or a copy whose dashboard API answers (in a terminal or under systemd) already serves the folder;
- refuses to start when `dashboard.enabled` is false, since the app needs the API;
- applies `system_proxy.mode` like the tray (it reads the status every two seconds) and restores the previous Windows proxy setting when it stops; during auto-connect (below) it waits for a passed connection test first;
- reports `can_exit: true` in `GET /api/status`.

The dashboard API answers as soon as the process has loaded `config.json` and the account list (tens of milliseconds; nothing waits for the network). The proxy then starts asleep: it listens on `proxy.listen` at once and `GET /api/status` reports `state.phase` `running` with `proxy.sleeping_since` set, but nothing is sent to Mozilla until a client connection through Mozilla, `POST /api/test`, or a real-delay test needs it (see [Sleeping when unused](#sleeping-when-unused)). With `system_proxy.mode` `set`, the Windows proxy is applied right away, since the listener is open.

It stops cleanly (system proxy restored, proxy and 
dashboard stopped) on `POST /api/app/exit` with the local token, on Ctrl+C or SIGTERM, when its standard input ends, and on Windows when the user signs out or the computer shuts down or restarts. For the last, a hidden window receives `WM_ENDSESSION`, and the core restores the system proxy before answering it (Windows ends the process soon after the answer; after 3 seconds the proxy setting is restored directly), so applications are not left pointed at a closed port at the next sign-in. The app keeps the write end of the child's standard input pipe open for its whole life, so when the app quits or crashes the system closes it and the core follows. Anything written to the standard input is ignored. Only a pipe (or socket) is watched: with a terminal, the null device, or a file as standard input, the process runs until the exit request or a signal, and logs a warning.

| Exit status | Meaning |
| --- | --- |
| 0 | Stopped on request (exit API, end of standard input, signal, end of the Windows session) |
| 1 | Error: the service could not start (for example the dashboard is disabled, or `config.json` is invalid) |
| 2 | Bad arguments from the flag parser (an unknown flag or a stray argument); the usage text is written to the standard error, without an app error line |
| 3 | Another copy already serves the data folder; the app can use it through the API instead |
| 4 | Another program holds `dashboard.listen`; the app can offer another port and write it to `config.json` before starting again |

### App error line

When an `-app` run fails, the first line it writes to the standard error is machine-readable:

```text
app-error: <code> <detail>
```

The app reads lines that start with `app-error: `; `<code>` is one word, and `<detail>` is the rest of the line (it may contain spaces; line breaks in it are replaced with spaces).

| Code | Exit status | Detail | Lines |
| --- | --- | --- | --- |
| `dashboard_port_in_use` | 4 | The `dashboard.listen` address that is taken | Th
is line only |
| `already_running` | 3 | The data folder | Followed by one line for people (`salvia-vpn-core: another copy …`) |
| `start_failed` | 1 | The error message | This line only; also for a mode conflict such as `-app -plain` |

A dashboard address held by another copy of this program that serves the same data folder is `already_running` (its API answers with this folder's token); one held by anything else, including a copy for another data folder, is `dashboard_port_in_use`. A taken proxy address does not stop the process: the dashboard runs and `GET /api/status` reports `state.code` `proxy_port_in_use` ([DASHBOARD.md](DASHBOARD.md#api)).

## TUN mode

The desktop app's third connection mode, **TUN** (`system_proxy.mode` `tun`), sends every app's traffic through the VPN, not only programs that use a proxy: store apps, WSL2 on Windows (NAT and mirrored networking), containers and virtual machines on Linux, terminal tools such as `curl`, `git`, and `pip`, and browsers. Only the desktop app has it, on Windows, Linux, and macOS; the core in a terminal, the tray copy, and the service on a server do not. UDP to the ports Mozilla carries (3478, 8080, 80, 8443, and 49152 to 65534) goes through the VPN too. Other UDP is refused at once: a call or a game on another port does not work unless its program [bypasses the VPN](#programs-that-bypass-the-vpn), and QUIC (443) falls back to TCP, unless `tun.quic` is set ([CONFIGURATION.md](CONFIGURATION.md#windows-system-proxy)). Mozilla's port rule still applies to TCP ([below](#a-site-on-an-unusual-port-does-not-open); `github.com:22` is rewritten to `ssh.github.com:443`; Google's push server (`mtalk.google.com`, the notifications of Android and Chrome) goes directly, else through Mozilla on port 443, [SESSIONS.md](SESSIONS.md#failure-classification)).

The TUN runs in a separate program, the TUN service `salvia-vpn-tun` (`salvia-vpn-tun.exe` on Windows), which runs with the system's rights; the core stays an ordinary program.


| | Windows | Linux | macOS |
|---|---|---|---|
| The service | `SalviaVPNTun` ("SalviaVPN TUN") | the systemd unit `salvia-vpn-tun.service` | the launchd daemon `com.salvia.vpn.tun` |
| Its folder (with its log in `logs`) | `C:\Program Files\SalviaVPN\` | `/opt/salvia-vpn-tun/` | `/Library/Application Support/SalviaVPN TUN/` |
| The adapter | "SalviaVPN" (wintun) | `salvia-vpn` | the first free `utunN` |
| The core's channel to it | the named pipe `\.\pipe\salvia-vpn-tun` | the socket `/run/salvia-vpn-tun.sock` | the socket `/var/run/salvia-vpn-tun.sock` |
| Installing it asks with | Windows' administrator prompt | polkit's (`pkexec`) | the administrator's password |

While the mode is on and the proxy runs, the service:

- creates the adapter (`198.18.0.1/30` and `fdfe:dcba:9876::1/126`, MTU 9000) and routes everything into it. On Windows these are `0.0.0.0/0` and `::/0`. On Linux they are a routing table of their own (2026) with policy rules (priorities 9100 to 9110), which keep the local networks' routes, sockets bound to an interface, and the replies to connections from outside on the network (an SSH session to the computer keeps working). On macOS they are ranges more specific than the default route, which the local networks' routes still are. When the adapter gets no IPv6 address (IPv6 turned off), IPv6 is blocked instead, never leaked: by filters on Windows, an unreachable rule on Linux, blackhole routes for `::/1` and `8000::/1` on macOS;
- answers every DNS query (UDP or TCP port 53, to any address) itself with fake addresses from `198.18.0.0/15` that stand for names (`internal/tun` FakeDNS), and keeps DNS from leaving outside the TUN, so no query reaches the network's (possibly filtered) DNS servers. On Windows, Windows Filtering Platform filters block it. On Linux the rules send every packet to port 53 into the TUN, and systemd-resolved, where it runs, is given the TUN's DNS server for every name (`~.`). On macOS every network service's DNS servers are 
the TUN's (`198.18.0.2`) while it runs, as `networksetup -setdnsservers` sets them, and are set back afterwards from a backup in the service's folder (after a crash, when the service starts again);
- hands every TCP connection, with the name the fake address stands for, to a private SOCKS5 listener the core opens for the session (a random loopback port and login), so routing, accounts, and Mozilla apply as for any proxy client, and likewise the UDP the core names (`open`'s `udp_ports`, and the `udp_ports` message when that changes while the TUN runs: every port but QUIC's while WARP carries the connections), on a UDP association per app socket; only the traffic of the programs that bypass the VPN it sends directly itself ([below](#programs-that-bypass-the-vpn)).

The core's own connections (Mozilla, the account and server-list services, DNS over HTTPS, destinations routed directly) are bound to the network interface that has the default route besides the TUN (`internal/egress`: `IP_UNICAST_IF` on Windows, `SO_BINDTOIFINDEX` on Linux, `IP_BOUND_IF` on macOS) and follow Wi-Fi or cable changes; its "system" DNS lookups ask that network's DNS servers directly: the adapter's on Windows; systemd-resolved's or `/etc/resolv.conf`'s on Linux; on macOS the ones DHCP gave (a DNS server set by hand in macOS' settings is not used meanwhile); else the gateway. Linux lets an ordinary program bind a socket to an interface from version 5.7 on: an older Linux has no TUN mode. Only the users who installed the service can use the channel: the pipe's access list keeps others out on Windows; on Linux and macOS the service asks the kernel who connected and answers others `not_allowed`, and the app then installs it for that user too. Both sides learn each other's version first. The TUN lives as long as the core's connection: turning the mode or the proxy off, quitting the app, a crash of the app or the core, signing out, and shutting down remove the adapter, the routes, and the filters wit
hin about a second (Windows removes the filters, a dynamic WFP session, with the service's process; on Linux the rules that a crash of the service leaves are removed when it starts again, two seconds later).

The service is installed once, with administrator rights: on Windows by Setup, always, with the service's own administrator prompt (Setup itself runs without administrator rights), or by the app the first time the mode is chosen (a portable copy, or the prompt declined in Setup; one prompt); on Linux (with systemd) and macOS by the app the first time the mode is chosen. **Settings → Advanced** ends with **Remove the TUN service**, red, which asks before it removes the service (choosing TUN again installs it again, with the administrator prompt); Setup's uninstaller removes it on Windows, and `install.sh remove-desktop` on Linux and macOS. `salvia-vpn-tun install | uninstall | update | -version` does the same from a terminal (opened with no command, as from Explorer, it says in a line what it is, with the project's link; on Windows in a console window of its own); on Linux and macOS, `sudo salvia-vpn-tun install` installs it for the user who ran `sudo`. A newer app updates the installed service with no prompt: the service accepts only an executable signed with the key built into it (`salvia-vpn-tun.sig` beside it; in the macOS app in `Contents/Resources`; [Development](DEVELOPMENT.md#signing-key)), and the core asks an older service to update itself before it opens a TUN, and after the app updated itself. A service newer than the app speaks no older protocol; the app then says so.

`GET /api/status` reports `tun_supported` and `tun` ([DASHBOARD.md](DASHBOARD.md#api)): `state` (`off`, `starting`, `on`, `error`), `code` when it does not run (`missing`: not installed, or installed by another user of the computer; `not_running`; `outdated`: older than the app and could not update; `app_outdated`; `busy`: another copy of the app has the TUN; `no_driver`: Linux's kernel 
has no TUN driver, which the service first tries to load with `modprobe tun`; usually a kernel update, until the computer restarts; `failed`; `lost`: the adapter went away), `installed`, `service_version`, `programs_supported` (programs can bypass the VPN here), and `refused_udp` (below).

### Programs that bypass the VPN

**Settings → TUN settings** (Windows and Linux) lists the programs whose traffic skips the VPN (`tun.programs`, [CONFIGURATION.md](CONFIGURATION.md#windows-system-proxy)), each with **All traffic** (the whole program connects directly: a game launcher or a torrent client then uses none of an account's 50 GB) or **UDP only** (its UDP alone: a messenger blocked in the country keeps its messages in the VPN while its calls over UDP go the direct way). **Add program** offers three ways: **From running programs** (the programs running now, by the file names the TUN sees, with a search; `GET /api/tun/programs`, which only the desktop app's core answers, without the system's own programs and the app's), **Choose a file…** (the system's open dialog), and **Type a name…**. A program is known by its file name (`steam.exe`, `telegram-desktop`), without case, so it holds after an update moves the program's folder; a name with `*` (any text) or `?` (one character) is a pattern: `steam*` is every Steam program (`steam.exe`, `steamwebhelper.exe`). A name wins over a pattern; patterns are tried in the list's order. The list shows each program's name, and the path it was chosen from (a file, or a running program; none for a name typed by hand), both read left to right from the left in every language; only the name decides, so a program that moved or was updated keeps skipping the VPN, and one deleted or renamed simply matches nothing.

The TUN service finds the program behind each new connection by the connection's address on the adapter: in Windows' tables of TCP and UDP sockets with their processes (`GetExtendedTcpTable`, `GetExtendedUdpTable`), or on Linux in th
e kernel's (`/proc/net`) and then the process holding the socket. It sends that traffic directly itself, outside the TUN and bound to the physical interface like the core's own (`internal/egress`), a fake address's name resolved with that network's DNS servers; UDP replies reach the app from the address it sent to. QUIC (UDP to port 443) of a program whose UDP alone skips the VPN is still refused, so it falls back to TCP through the VPN. A change of the list applies at once: new TCP connections take it, and every UDP flow is judged again. Limits: the traffic still passes through the service (Windows has no routes per program); the system's own services (Windows Update and the Store, which run in `svchost.exe`), WSL, and containers have no program of their own to choose; macOS does not find connections' programs yet, so it has no such list.

When TUN mode refuses a program's UDP that looks like a call or a game (to an address on the internet, on a port Mozilla does not carry; not QUIC, DNS, or the clock; not one of the system's own programs), the service tells the core once per program and TUN session (`udp_refused`, tunapi protocol 2), the status shows it as `tun.refused_udp` (its executable in `tun.refused_udp_path`) while the TUN runs and the program is not in the list, and the home page shows a card naming it; **Don't show again** turns the card off (Settings' **Notice when UDP is blocked**). The card offers no way to send the program's UDP directly: that takes the choice of **UDP only** in the TUN settings, since a button could be pressed without knowing that a call's address then shows. The card goes a minute after it can first be seen (the window shown, the app in front), and comes back for another program, or for the same one after the TUN starts again.

## Android Quick Settings

Tap the SalviaVPN tile to toggle the connection. Long-press it to open the app's home page through `ACTION_QS_TILE_PREFERENCES`, instead of Android's App Info page. An already open 
app closes its nested pages and selects Home without changing the VPN's power state.

## App updates

The desktop app updates itself on Windows (installed by Setup or portable), Linux, and macOS. It checks a minute after startup, then daily; About checks immediately. The primary update manifest is [`salvia-vpn-client/updates.json` in salvia-org/update-manifests](https://github.com/salvia-org/update-manifests/blob/main/salvia-vpn-client/updates.json), fetched from GitHub Raw with jsDelivr as a fallback. If neither supplies usable desktop metadata, GitHub's latest-release API supplies the published assets. Android retries unavailable metadata rather than bypassing its managed rollout with GitHub's latest release. Requests use the local proxy while 

... [Content truncated]