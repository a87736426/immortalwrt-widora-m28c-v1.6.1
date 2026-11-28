# immortalwrt-widora-m28c-v1.6.1

[![Build M28C Firmware](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml/badge.svg)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Automated GitHub Actions firmware builder for the **Widora MangoPi M28C v1.6.1** (Rockchip RK3528 5G CPE), built from upstream [ImmortalWrt](https://github.com/immortalwrt/immortalwrt) (`openwrt-25.12`) and [FUjr/QModem](https://github.com/FUjr/QModem).

## Design Principles

- **Native OpenWrt Interfaces First**: Defaults such as hostname, country code, and Wi-Fi SSID/encryption are configured via `/etc/board.d/99-m28c` (`ucidef_set_*`) instead of fragile boot-time polling scripts or `sed` hacks. On ImmortalWrt 25.12, `mac80211.uc` reads `/etc/board.json` directly and brings up `aic8800` Wi-Fi enabled (`disabled='0'`) without race conditions.
- **Minimal, Layered Config Fragments**: No 8,000-line `.config` blob. Shared hardware and safety guardrails live in `configs/base.config`, extended by `configs/lite.config` and `configs/full.config`.
- **Vendor QMI Driver (`qmi_wwan_q`) by Default**: QModem is pinned to `vendor-qmi-wwan` so RawIP is handled natively in the driver layer without fighting mainline `qmi_wwan`'s `raw_ip` sysfs toggle. Conflicting packages (`wwan`, `uqmi`, `luci-proto-qmi`) are explicitly blocked in CI.
- **Automated Post-Build Verification**: Every release image is unpacked in CI (`scripts/verify.sh`) to verify gzip integrity, SquashFS contents (`qmi_wwan_q.ko`, `aic8800_fdrv.ko`, firmware, `board.d`), and manifest guardrails before publishing.

## Variants

| Variant | Target Use Case | Key Packages Included |
|---|---|---|
| **`lite`** | Clean daily-driver 5G CPE | `QModem` (`qmi_wwan_q` + `luci-app-qmodem-next`), `aic8800` Wi-Fi 6 (`wpad-openssl`), `kmod-hwmon-pwmfan`, `Tailscale`, `BBR` + `FullCone` + `nft-offload`, `Argon` theme, `ttyd`, `UPnP`, `parted`/`lsblk` |
| **`full`** | All-in-one 5G router | Everything in `lite` + `OpenClash` (official feed, `RUBY_ENABLE_YJIT` disabled so no host Rust build), `iperf3`, `tcpdump`, `mtr`, USB 3.0 storage + `ext4`/`exfat`/`ntfs3`/`vfat` + `automount` |

> Both variants output `squashfs-sysupgrade.img.gz` with a **512 MiB** rootfs partition (`CONFIG_TARGET_ROOTFS_PARTSIZE=512`) and `apk` package manager (`CONFIG_USE_APK=y`).

## Default Credentials & Network

- **LAN IP**: `192.168.1.1`
- **SSH / LuCI**: `root` / *(no password on first boot — set one immediately)*
- **Wi-Fi SSID**: `MangoPi-M28C`
- **Wi-Fi Password**: `12345678`

## Flashing Instructions

1. Download `immortalwrt-m28c-<variant>-<date>-squashfs-sysupgrade.img.gz` and `.sha256` from the [Releases](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases) page.
2. Verify checksum:
   ```bash
   sha256sum -c *.sha256
   ```
3. Flash the `.img.gz` directly onto a TF card using **[balenaEtcher](https://etcher.balena.io/)** (do **not** use Rufus).
4. Insert the TF card into M28C and power on via Type-C.

> **Hardware Power Note**: Never plug a PC data cable into the front Type-C port while M28C is externally powered with a TF card inserted (VBUS backfeed conflict).

## Customizing & Building Your Own Firmware

1. Fork this repository.
2. Go to **Settings → Actions → General → Workflow permissions** and enable **Read and write permissions**.
3. Customize packages in `configs/lite.config` or `configs/full.config`, or defaults in `files/etc/board.d/99-m28c`.
4. Open **Actions → Build M28C Firmware → Run workflow**:
   - Use **`dry_run: true`** first to validate `.config` resolution and guardrails in a few minutes without compiling.
   - Use **`extra_packages`** to add or remove packages on the fly (e.g. `luci-app-homeproxy -luci-app-upnp`).

### Local Build (Ubuntu 24.04)

```bash
bash scripts/install-deps.sh
VARIANT=lite bash scripts/prepare.sh
VARIANT=lite bash scripts/build.sh
VARIANT=lite bash scripts/verify.sh
```

To add personal overrides without polluting git, create `configs/local.config` (gitignored).

## Repository Layout

```text
.
├── .github/workflows/
│   ├── build.yml              # Matrix CI build (lite & full) + verification + Release
│   └── cleanup.yml            # Scheduled cache & old pre-release pruning
├── configs/
│   ├── base.config            # M28C target, QModem(qmi_wwan_q), Wi-Fi, guardrails
│   ├── lite.config            # Clean 5G CPE packages
│   └── full.config            # Extra proxy/diagnostics/USB storage packages
├── files/etc/
│   ├── board.d/99-m28c        # Native OpenWrt board defaults (hostname/country/Wi-Fi)
│   ├── uci-defaults/99-m28c-defaults  # Minimal idempotent first-boot tweaks
│   └── hotplug.d/iface/99-m28c-ipv6   # Cellular IPv6 unreachable-route workaround
└── scripts/
    ├── install-deps.sh        # Host dependencies (includes python3-dev & pyelftools)
    ├── prepare.sh             # Source clone, QModem feed, overlay sync, provenance
    ├── build.sh               # Config merge, defconfig, guardrail checks, compile
    └── verify.sh              # Gzip/SquashFS/manifest automated verification
```

## Credits & Disclaimer

- Upstream firmware: [ImmortalWrt](https://github.com/immortalwrt/immortalwrt)
- 5G modem stack: [FUjr/QModem](https://github.com/FUjr/QModem)
- Workflow inspiration: [laozhoubuluo/immortalwrt-m28c-auto-build](https://github.com/laozhoubuluo/immortalwrt-m28c-auto-build) and [VIKINGYFY/OpenWRT-CI](https://github.com/VIKINGYFY/OpenWRT-CI)

Firmware is provided **as-is** under the MIT License (build scripts/configs). Flashing third-party firmware carries inherent risk; you are solely responsible for your hardware and data.
