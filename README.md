# EpDNS native DNS stack

This repository builds the DNS stack from `dns-service-plan.md` without Docker.

Runtime architecture:

```text
Clients -> AdGuard Home (:53, :3000, optional TLS ports) -> Unbound (127.0.0.1:5335) -> root/TLD/authoritative DNS
```

## Requirements

- Windows PowerShell 5.1+ or PowerShell 7+
- Administrator shell for binding port 53 and managing services/tasks
- AdGuard Home Windows binary, downloaded by `scripts/Install-DnsStack.ps1`
- Unbound for Windows from NLnet Labs, installed separately or passed with `-UnboundExePath`

Unbound is not bundled because the official Windows package format changes over time. Install it from NLnet Labs, then point the installer script at `unbound.exe` if it is not in the default location.

## Quick start

Open PowerShell as Administrator:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\scripts\Install-DnsStack.ps1
.\scripts\Start-DnsStack.ps1
.\scripts\Test-DnsStack.ps1
```

If Unbound is installed outside the default paths:

```powershell
.\scripts\Install-DnsStack.ps1 -UnboundExePath "C:\Program Files\Unbound\unbound.exe"
```

To refresh generated runtime configs after changing files under `config/`:

```powershell
.\scripts\Install-DnsStack.ps1 -SkipDownloads -OverwriteConfig
```

AdGuard Home UI:

```text
http://127.0.0.1:3000
```

DNS service:

```text
127.0.0.1:53
```

## Files

- `config/adguardhome/AdGuardHome.yaml` - AdGuard Home base config
- `config/unbound/unbound.conf` - Unbound recursive resolver config
- `config/adguardhome/user-rules.txt` - custom denylist
- `scripts/Install-DnsStack.ps1` - prepares runtime directories and downloads AdGuard Home
- `scripts/Start-DnsStack.ps1` - starts both processes without Docker
- `scripts/Stop-DnsStack.ps1` - stops processes started by the stack
- `scripts/Test-DnsStack.ps1` - validates local resolution

## TLS

TLS for DoH/DoT/DoQ is intentionally not enabled by default. Add a certificate/key pair and enable encryption in the AdGuard Home UI after the base resolver works.

## Notes

- The generated runtime lives in `runtime/`.
- Logs live in `runtime/logs/`.
- AdGuard Home listens on port 53 for clients.
- Unbound listens only on `127.0.0.1:5335`.
- Optional upstream forwarding is not configured; Unbound performs full recursive resolution.
