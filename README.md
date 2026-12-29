<div align="center">

<img src="docs/images/logo.png" width="128" alt="SalviaVPN">

# SalviaVPN
### Multi-platform secure tunnel client & connection manager

**An open-source tool for managing VPN connections on Android, Windows, macOS and Linux, with smart routing, encrypted DNS and server-side management tools.**

![Platforms](https://img.shields.io/badge/Platforms-Android%20%7C%20Windows%20%7C%20macOS%20%7C%20Linux-3178C6)
![License](https://img.shields.io/badge/Open%20Source-Licensed-blue)
![Languages](https://img.shields.io/badge/Localization-15%20Languages-2D8A62)

Full Persian version: [docs/README.fa.md](docs/README.fa.md) · [فارسی کامل](docs/README.fa.md)

</div>

---

## 1. Overview

SalviaVPN is a cross-platform project for managing secure connections and routing traffic through a network tunnel. It provides a unified experience on mobile and desktop, and beyond the Android client it also includes Linux-side installation and management tools.

This repository should be evaluated as an independent software project with its own dependencies and open-source components. SalviaVPN is not dependent on Mozilla's approval or support; names of external services and infrastructure are used only as technical dependencies, under those providers' terms.

## 2. Key Features

### Connection and routing
- Transport protocols used by the connection core, including HTTP/1.1, HTTP/2 and HTTP/3 on compatible paths
- Server selection with latency testing to help choose the best route
- Split tunneling: decide which domains or apps bypass the tunnel
- IPv4, IPv6 and dual-stack modes on compatible settings
- MTU adjustment and advanced connection options
- Encrypted DNS via DNS-over-HTTPS

### Restricted-network compatibility
- TLS fragmentation and upstream SOCKS5 proxy options on supported paths
- Relay support for specific network scenarios
- Event logging and status display for connection troubleshooting

### Backup and management
- Backup and restore of settings and account data
- Multilingual UI, including Persian; light and dark themes
- Android TV build with remote-control support
- Desktop clients and a web admin panel for Linux deployments

## 3. Platforms and Distribution

| Platform | Available packages |
| --- | --- |
| Android | Universal APK and ABI-specific packages |
| Android TV | Android package compatible with remote control |
| Windows | Installer and portable version |
| macOS | DMG package |
| Linux Desktop | Packages for supported architectures |
| Linux Server | Core service and web panel |
| Docker | Linux core image with persistent data |

Always download the right file from the [latest release page](https://github.com/SaliSalvia/SalviaVPN/releases/latest).

## 4. Installation

For Android and Windows, use the release files. For Linux and macOS, follow the installation documentation in the repository. A sample Linux install with the official repository script:

~~~bash
curl -fsSL https://raw.githubusercontent.com/SaliSalvia/SalviaVPN/main/install.sh | bash
~~~

Before running the script, review its contents and use only a source you trust.

## 5. Linux Server and Web Panel

The Linux deployment includes a web panel for account management, server selection, latency checking, connection status and settings. The repository documentation covers the installation path, panel and proxy ports, service-management commands and the Docker workflow.

Related guides:
- [Docker guide](docs/DOCKER.md)
- [OpenWrt guide](docs/OPENWRT.md)
- [Relay guide](docs/relay/README.md)

## 6. Architecture and Components

The project combines a multi-platform user interface with a separate connection core. The client, network core, install scripts, web panel and release workflows should be evaluated together with the documentation of the same version.

Network capabilities such as the tunnel, encryption, routing and traffic management depend on the core and upstream components; when making a technical evaluation, distinguish the share of custom development, applied changes and upstream dependencies.

## 7. Security and Privacy

- Keep credentials and connection settings in a secure place.
- Backup files may contain sensitive data — do not share them without proper protection.
- Using a VPN does not guarantee full anonymity or immunity from tracking.
- Data-retention policies and terms of external services belong to those providers.
- The project license and legal notices for derived components and open-source dependencies are kept in the repository's license files; preserve them when using or redistributing.

## 8. Network Limitations

Connection behavior depends on the protocol, ports, server policy and destination network. Some ports and UDP traffic may be restricted by the upstream service, so the passing of every app, game, call or protocol must not be considered guaranteed. Read the Known Limitations guide and the core documentation of the current version for details.

## 9. Contributing and Bug Reports

Bug reports should include the operating system, CPU architecture, app version, connection type, status of other VPN/proxy software, and sanitized logs. Remove identifiers, IPs and account data before posting logs publicly.

## 10. License

GPL-3.0. This project is independent and must not be presented as an official Mozilla or Fastly product. See [LICENSE](LICENSE) and the repository's license files for the notices of derived open-source components.

## خلاصه فارسی

**SalviaVPN** یک ابزار متن‌باز چندسکویی برای مدیریت اتصال امن و عبور ترافیک از مسیر تونل شبکه است. از Android، Windows، macOS و Linux با مسیریابی انتخابی، DNS رمزنگاری‌شده (DoH)، سازگاری با شبکه‌های محدود (fragmentation تکه‌سازی TLS و پراکسی بالادستی SOCKS5)، پشتیبان‌گیری تنظیمات، رابط چندزبانه (از جمله فارسی)، نسخه Android TV و پنل مدیریتی وب برای استقرار Linux پشتیبانی می‌کند. این پروژه مستقل است و وابسته به تأیید یا پشتیبانی رسمی Mozilla یا Fastly نیست؛ عبور همه پروتکل‌ها تضمین‌شده نیست و مسئولیت رعایت قوانین محلی بر عهده کاربر است. نسخه کامل فارسی: [docs/README.fa.md](docs/README.fa.md)

---

<div align="center">

**SalviaVPN — multi-platform connection management with advanced network controls.**

[GitHub repository](https://github.com/SaliSalvia/SalviaVPN) · [Latest release](https://github.com/SaliSalvia/SalviaVPN/releases/latest)

</div>
