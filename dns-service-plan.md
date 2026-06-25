# Self-Hosted DNS Service — NextDNS Replacement Plan

## Overview

Replace NextDNS with a self-hosted DNS stack using open-source components deployed via Docker Compose. The system must match or exceed the protection level of the current NextDNS profile while removing monthly query limits and third-party data dependency.

### Architecture

```
Clients (DoH / DoT / DoQ / UDP:53)
         │
         ▼
   AdGuard Home         ← filtering, analytics, client management
         │
         ▼
      Unbound            ← recursive resolution, DNSSEC validation, caching
         │
         ▼
   Root / TLD servers    ← direct recursive queries (no forwarding)
```

Unbound operates as a **full recursive resolver** — it queries root and authoritative servers directly. No upstream forwarder (Cloudflare, Quad9, etc.) is used by default. Forwarding to Cloudflare (`1.1.1.1`) or Quad9 (`9.9.9.9`) may be configured as an **optional fallback only**, disabled in the default deployment.

---

## 1. Core DNS — Unbound

| Capability | Detail |
|---|---|
| Resolution mode | Full recursive (iterative queries to root → TLD → authoritative) |
| DNSSEC | Validation enabled at Unbound level with auto trust anchor management (`auto-trust-anchor-file`) |
| Cache | Aggressive caching with `prefetch: yes`, `serve-expired: yes`, `serve-expired-ttl: 86400` |
| Protocols inbound | TCP/UDP on port 53 (listens only for AdGuard Home, not exposed to clients) |
| IPv4 + IPv6 | `do-ip4: yes`, `do-ip6: yes` for outbound queries |
| Hardening | `harden-glue: yes`, `harden-dnssec-stripped: yes`, `harden-below-nxdomain: yes`, `harden-referral-path: yes` |
| Privacy | `qname-minimisation: yes`, `hide-identity: yes`, `hide-version: yes` |
| Performance tuning | `num-threads` matched to CPU cores, `msg-cache-size` and `rrset-cache-size` sized to available RAM |

---

## 2. Client-Facing Protocols — AdGuard Home

AdGuard Home handles all client connections and exposes the following protocols:

| Protocol | Port | Notes |
|---|---|---|
| DNS (UDP/TCP) | 53 | Traditional plaintext DNS |
| DNS-over-HTTPS (DoH) | 443 | Requires TLS certificate |
| DNS-over-TLS (DoT) | 853 | Requires TLS certificate |
| DNS-over-QUIC (DoQ) | 853/udp | Supported natively by AdGuard Home |

AdGuard Home forwards all queries to Unbound (`127.0.0.1:5335` or container address) as its sole upstream.

---

## 3. Security — Threat Protection

### Enabled

| Protection | Implementation |
|---|---|
| Threat Intelligence / Malware | AdGuard Home built-in blocklists + HaGeZi Threat Intelligence Feeds |
| Phishing | HaGeZi Multi NORMAL (includes phishing domains) + AdGuard DNS filter |
| Cryptomining | HaGeZi Multi NORMAL (includes cryptomining) |
| IDN Homograph attacks | AdGuard Home built-in IDN homograph protection |
| Typosquatting | HaGeZi Multi NORMAL coverage; supplement with dedicated typosquatting list if needed |
| DGA (Domain Generation Algorithm) | HaGeZi DGA blocklist or equivalent maintained list |
| CSAM blocking | Project Arachnid / CSAM domain blocklist (e.g., `ut1` or IWF list via DNS blocklist) |
| DNSSEC validation | Handled by Unbound (not AdGuard Home, to avoid double validation) |

### Explicitly Disabled

Do **not** enable the following:

- AI-based threat detection (not applicable to self-hosted)
- Newly Registered Domains (NRD) blocking
- Dynamic DNS (DDNS) blocking
- Parked Domains blocking
- Global TLD blocking
- DNS Rebinding Protection
- SafeSearch enforcement
- YouTube Restricted Mode
- Parental control categories

---

## 4. Privacy — Ad, Tracker & Telemetry Blocking

### Filter Lists

Use **two** primary lists to balance coverage and performance (three large lists overlap significantly and waste memory):

| List | Purpose |
|---|---|
| **HaGeZi Multi NORMAL** | Primary list — ads, trackers, telemetry, phishing, cryptomining in one curated list |
| **OISD (Basic or Full)** | Secondary list — broad coverage, well-maintained, complements HaGeZi |

AdGuard DNS Filter is **not needed** alongside these two, as its domains are largely covered. Add it only if specific gaps are found.

### Disguised Third-Party Tracker Detection

Enable **AdGuard Home's built-in CNAME filtering** (resolves CNAME chains to detect disguised trackers). This is the self-hosted equivalent of NextDNS's disguised tracker feature.

### Not Required

- Native Tracking Protection (OS-level telemetry blocking per vendor) — out of scope
- Affiliate tracking exceptions — not needed

---

## 5. Custom Rules

### Denylist

```
api.revenuecat.com
```

### Allowlist

None (empty).

### Rule Format

AdGuard Home supports:

- Exact domain: `||example.com^`
- Wildcard: `||*.example.com^`
- Allowlist override: `@@||example.com^`
- Import/export via the web UI or direct file editing (`/opt/adguardhome/conf/`)
- Bulk import from URL or file

---

## 6. Local DNS

| Feature | Support |
|---|---|
| DNS Rewrites | AdGuard Home native (Settings → DNS Rewrites) |
| Local DNS Records | AdGuard Home native or Unbound `local-data` entries |
| Conditional Forwarding | AdGuard Home native — forward specific domains/subnets to a local DNS (e.g., router or Active Directory) |

---

## 7. Client Management

AdGuard Home supports client identification by:

- IP address
- IP range (CIDR)
- MAC address (when on the same L2 network)
- ClientID (embedded in DoH/DoT/DoQ path, e.g., `https://dns.example.com/dns-query/laptop`)
- Hostname (via DHCP or manual mapping)

Per-client configuration:

- Individual blocklist/allowlist overrides
- Enable/disable specific filter lists per client
- Separate safe browsing or parental settings per client
- Tagging for group policies

---

## 8. Analytics Dashboard

AdGuard Home provides a built-in dashboard covering:

| Metric | Available |
|---|---|
| Total queries | ✓ |
| Blocked queries (count + percentage) | ✓ |
| Top queried domains | ✓ |
| Top blocked domains | ✓ |
| Top clients | ✓ |
| Query timeline (chart) | ✓ |
| Block reasons / applied filters | ✓ via query log |
| DNS response latency | ✓ (average upstream response time) |
| Cache hit ratio | ✗ (not in default UI — available via Unbound stats or Prometheus exporter) |
| Top root domains | ✗ (not native — achievable via log analysis or Grafana) |

### Optional Enhancement

For cache hit ratio and deeper analytics, add:

- **Unbound** `extended-statistics: yes` → exposes cache stats
- **Prometheus + Grafana** stack for custom dashboards (optional, adds complexity)

---

## 9. Query Logs

AdGuard Home logs include:

| Field | Available |
|---|---|
| Timestamp | ✓ |
| Client (IP / name) | ✓ |
| Queried domain | ✓ |
| Query type (A, AAAA, MX, etc.) | ✓ |
| Upstream resolver used | ✓ |
| Response time | ✓ |
| Blocked (yes/no) | ✓ |
| Block reason / filter rule | ✓ |
| DNSSEC status | ✓ |

Logs are searchable and filterable via the web UI. Retention period is configurable (default 90 days). Logs can be stored in memory or on disk.

---

## 10. API

AdGuard Home exposes a REST API (documented at `/api/v1/`):

| Endpoint | Capability |
|---|---|
| `/stats` | Read query statistics |
| `/querylog` | Search and filter query logs |
| `/filtering/add_url`, `/filtering/remove_url` | Manage filter list subscriptions |
| `/filtering/set_rules` | Add/remove custom deny and allow rules |
| `/clients` | Manage client definitions and per-client policies |
| `/dns_config` | Read/write DNS configuration |

Full configuration can also be exported/imported via the YAML config file.

---

## 11. Backup & Configuration

| Method | Detail |
|---|---|
| Primary config | `AdGuardHome.yaml` — single YAML file containing all settings, clients, filters, rewrites |
| Unbound config | `unbound.conf` — single config file |
| Export | Copy config files, or use API to dump settings |
| Import | Replace config files and restart containers |
| Backup strategy | Mount config directories as Docker volumes; back up volumes via host-level cron/script |
| Filter lists | Auto-updated on configurable interval (default: every 24h) |

---

## 12. Deployment — Docker Compose

### Container Layout

| Container | Image | Role |
|---|---|---|
| `adguardhome` | `adguard/adguardhome:latest` | Filtering, UI, client protocols |
| `unbound` | `mvance/unbound:latest` or `klutchell/unbound:latest` | Recursive resolution |

### Network

- Unbound listens on an internal Docker network only (not exposed to host).
- AdGuard Home is exposed to the host/LAN on ports 53, 443, 853, 3000 (web UI).
- Use a macvlan or host network if the server must appear as a distinct IP on the LAN.

### Volumes

- `./adguardhome/conf` → `/opt/adguardhome/conf`
- `./adguardhome/work` → `/opt/adguardhome/work`
- `./unbound/conf` → `/opt/unbound/etc/unbound/`

### TLS

For DoH/DoT/DoQ, provide a valid TLS certificate:

- Self-signed (internal use only)
- Let's Encrypt via ACME (if publicly reachable)
- Reverse proxy (Caddy, Traefik) handling TLS termination for DoH

---

## 13. Performance Targets

| Target | Approach |
|---|---|
| Low memory | Unbound cache sized to available RAM; AdGuard Home filter lists kept to 2 curated lists instead of 5+ overlapping ones |
| Fast cache responses | Unbound prefetch + serve-expired; AdGuard Home's own DNS cache layer |
| Stability | Both containers are stateless beyond config files; restart policies set to `unless-stopped` |
| No query limits | Self-hosted — no artificial caps |
| Filter freshness | Auto-update every 12–24 hours |

---

## 14. Reference — NextDNS Profile Mapping

| NextDNS Feature | Self-Hosted Equivalent | Status |
|---|---|---|
| Threat Intelligence Feeds | HaGeZi TIF blocklist | ✓ Matched |
| Google Safe Browsing | AdGuard Home Safe Browsing (uses same data source) | ✓ Matched |
| Cryptomining Protection | HaGeZi Multi NORMAL | ✓ Matched |
| IDN Homograph Protection | AdGuard Home built-in | ✓ Matched |
| Typosquatting Protection | HaGeZi Multi NORMAL | ⚠ Partial (no dedicated engine) |
| DGA Protection | HaGeZi or dedicated DGA list | ⚠ Partial (list-based, not algorithmic) |
| CSAM Blocking | Dedicated CSAM blocklist | ✓ Matched |
| Ads & Trackers | HaGeZi Multi NORMAL + OISD | ✓ Matched |
| Disguised Tracker (CNAME) | AdGuard Home CNAME filtering | ✓ Matched |
| DNSSEC | Unbound validation | ✓ Matched |
| Analytics dashboard | AdGuard Home UI | ⚠ Partial (cache ratio needs extra setup) |
| Query logs | AdGuard Home logs | ✓ Matched |
| Per-client policies | AdGuard Home clients | ✓ Matched |
| REST API | AdGuard Home API | ✓ Matched |

### Known Gaps

1. **Typosquatting** — NextDNS uses algorithmic detection; self-hosted relies on curated lists. Coverage is good but not identical.
2. **DGA** — NextDNS uses heuristic/ML detection; self-hosted uses known-DGA domain lists. Most common DGA families are covered, but novel ones may slip through until lists update.
3. **Cache hit ratio in UI** — requires Prometheus/Grafana or manual Unbound stats queries.

These gaps are acceptable trade-offs for full data ownership and no query limits.
