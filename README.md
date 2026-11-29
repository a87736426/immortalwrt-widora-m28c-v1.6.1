<div align="center">

# Widora MangoPi M28C v1.6.1 · ImmortalWrt 25.12

**专为 Widora MangoPi M28C（RK3528 5G CPE）打造的开箱即用 ImmortalWrt 云编译固件**

[![Build](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml/badge.svg)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml)
[![Latest Release](https://img.shields.io/github/v/release/loveliveao/immortalwrt-widora-m28c-v1.6.1?label=Release&color=brightgreen)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases/latest)
[![Google Antigravity](https://img.shields.io/badge/Maintained%20by-Google%20Antigravity-4285F4)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[**下载最新固件**](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases/latest) · [**查看构建日志**](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions)

</div>

---

## 适用设备与特性

> 本项目针对 **Widora MangoPi M28C v1.6.1**（Rockchip RK3528 + AIC8800D80 Wi-Fi 6 + USB 3.0 5G 模组）实机调优，每周日凌晨自动拉取上游 [ImmortalWrt 25.12](https://github.com/immortalwrt/immortalwrt) 与 [FUjr/QModem](https://github.com/FUjr/QModem) 编译并通过解包校验后自动发布。

| 项目 | 说明 |
|---|---|
| **目标设备** | Widora MangoPi M28C v1.6.1（`rockchip/armv8`，RK3528） |
| **固件基线** | ImmortalWrt `openwrt-25.12`（Linux 6.12 / `apk` / `squashfs` / `512 MiB` rootfs） |
| **核心驱动** | `QModem`（厂商 `qmi_wwan_q` 原生 RawIP + `luci-app-qmodem-next`）、`aic8800` Wi-Fi 6、`kmod-hwmon-pwmfan` |
| **预装主题** | `Argon v3.2`（默认）、`Vantage`（含实时仪表盘）、`Aurora`（含配置面板），全部带中文 |
| **默认访问** | 后台 `http://192.168.1.1` · 账号 `root`（无密码）· Wi-Fi `MangoPi-M28C` / `12345678` |

## 版本选择（Lite vs Full）

| 版本 | 推荐人群 | 内置功能 |
|---|---|---|
| **`lite`** | 追求精简稳定的日常 5G CPE | 5G `QModem` + `aic8800` Wi-Fi 6 + `Tailscale` + `BBR` + 三款最新主题 + `ttyd` + `UPnP` + 磁盘扩容工具 |
| **`full`** | 一步到位的全功能 5G 主路由 | 包含 `lite` 全部内容 + **`OpenClash`** + **网易 UU 加速器**（防抖动专项适配）+ `iperf3` / `tcpdump` / `mtr` + USB 3.0 存储自动挂载 |

## 快速刷机

1. 前往 [**Releases**](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases/latest) 下载 `*-squashfs-sysupgrade.img.gz` 与对应 `.sha256` 并校验完整性。
2. 使用 [**balenaEtcher**](https://etcher.balena.io/) 将 `.img.gz` 直接写入 TF 卡（**请勿使用 Rufus**）。
3. 插入 TF 卡，接入 Type-C 电源开机，连接 `MangoPi-M28C` 或网线访问 `http://192.168.1.1`。

> [!WARNING]
> 插入 TF 卡且已接外部供电时，请勿同时将正面 Type-C 数据口接到电脑，避免 VBUS 供电冲突导致主板保护断电。

---

## 技术细节与小巧思（点击展开）

<details>
<summary><b>🎮 full 版网易 UU 加速器专项防抖动适配</b></summary>

在 `firewall4`（nftables）和 5G CPE 环境下跑 UU 加速器，常见三大痛点：**混源污染、加速跳 Ping 丢包、PS5/主机开加速即断网**。本项目在 `full` 版做了四层闭环处理：

1. **`sparse-checkout` 精准提取，零污染官方源**：ImmortalWrt 25.12 官方源不含 `uugamebooster`。`scripts/prepare.sh` 仅稀疏检出 `uugamebooster`（`fw4` 适配版，含 `xtables-nft-multi` 与 procd 托管规则）和 `luci-app-uugamebooster` 两个目录独立编译，不引入整个第三方大杂烩源。
2. **默认关闭与策略路由冲突的流量分载**：实机取证表明，UU 靠 `XU_ACC_MAIN_mangle` 打 `fwmark` 并经 `table 163/179` 送入 `tun163` 隧道；一旦 `fw4` 开启 `flow_offloading` / `flow_offloading_hw`，内核 fastpath（`flow add @ft`）会绕过 `mangle` 和策略路由，导致同一路流量一半走隧道、一半直连，引发严重抖动或断流；`fullcone` 亦会干扰 UDP 中继。本固件默认关闭三者（实测 RK3528 开 UU 加速给 PS5 联网时平均负载仅 `0.02 ~ 0.04`）。
3. **底层 5G USB 稳态护航**：UU 隧道异常时不自动回退直连，故固件配套内置 `99-m28c-wwan0.conf`（仅禁 QMAP 父口 `wwan0` 无用 IPv6，消除 `qmi_wwan_q` 凌晨刷屏 `NETDEV WATCHDOG`，不影响上网口 `wwan0_1`）与 `20-m28c-usb-wakeup`（禁止 USB 3.0 根控制器、板载 Hub `05e3:0626` 与 5G 模组空闲自动休眠）。
4. **CI 解包实检与使用建议**：发布前 `scripts/verify.sh` 会自动解压 SquashFS 验证 `/usr/bin/uugamebooster` 存在。若 PS5 同时配过有线和 Wi-Fi，请在 UU App 中核对当前在线网口 IP；不加速时可随手关闭开关（待机态不劫持流量）。

</details>

<details>
<summary><b>⚙️ 原生 OpenWrt 接口设计与构建红线</b></summary>

- **告别土脚本**：主机名、时区、国家码和默认 Wi-Fi 全部通过 OpenWrt 原生 `/etc/board.d/99-m28c` 写入 `/etc/board.json`，由 ImmortalWrt 25.12 的 `mac80211.uc` + `10-wifi-detect` 自动拉起 `aic8800` 无线（默认启用、无竞态、保留配置升级不覆盖）。
- **5G 拨号与 IPv6 优化**：默认使用 QModem 厂商驱动 `qmi_wwan_q` 原生 RawIP；CI 强校验禁止编入 `wwan` / `uqmi` / `luci-proto-qmi` 防止抢占 AT 口；首启自动清理 `apk` 里会 404 的自定义 `qmodem` 源并关闭 M28C 无用的 PCIe 模组扫描；附带 `99-m28c-ipv6` 清理蜂窝口残留的 `unreachable` 路由。
- **三层缓存加速**：按 `tools/` + `toolchain/` + `target/linux/rockchip/Makefile` 的 Git Tree Hash 精确缓存预编译工具链，配合 `dl/` 与 `.ccache`，日常复编可压缩至约 25~45 分钟，上游更新工具链时自动失效重编不出脏缓存。
- **自动解包验收**：`scripts/verify.sh` 在发布前自动验证 gzip 流完整、扫描 SquashFS 偏移并核验 `qmi_wwan_q.ko`、`aic8800_fdrv.ko`、固件、overlay 与 manifest 红线。

</details>

<details>
<summary><b>🛠️ Fork 自定义云编译 / 本地编译指南</b></summary>

**GitHub Actions 云编译：**
1. Fork 本仓库，并在 **Settings → Actions → General → Workflow permissions** 开启 **Read and write permissions**。
2. 按需修改 `configs/lite.config`、`configs/full.config` 或 `files/etc/board.d/99-m28c`。
3. 进入 **Actions → Build M28C Firmware → Run workflow**：
   - 改完配置建议先勾选 `dry_run: true`（约 4~5 分钟）验证依赖与红线；
   - 可通过 `extra_packages` 临时增删包（加 `-` 移除，如 `luci-app-homeproxy -luci-app-upnp`）；
   - 取消 `dry_run` 即可正式编译并自动发布为最新 Release。

**Ubuntu 24.04 本地编译：**
```bash
bash scripts/install-deps.sh
VARIANT=full bash scripts/prepare.sh
VARIANT=full bash scripts/build.sh
VARIANT=full bash scripts/verify.sh
```
个人私有覆盖可写入 `configs/local.config`（已在 `.gitignore` 中忽略）。

</details>

<details>
<summary><b>📁 仓库目录结构</b></summary>

```text
.
├── .github/workflows/
│   ├── build.yml                        # Matrix 并行构建（lite / full）+ 三层缓存 + 验收 + Latest Release
│   └── cleanup.yml                      # 定时清理过期缓存与旧自动构建 Release
├── configs/
│   ├── base.config                      # M28C 硬件基线、QModem（qmi_wwan_q）、Wi-Fi、三款主题与红线守卫
│   ├── lite.config                      # 精简版软件包
│   └── full.config                      # 全功能版附加软件包（OpenClash + UU 加速器 + 测速/存储）
├── files/etc/
│   ├── board.d/99-m28c                  # OpenWrt 原生默认配置（主机名 / 时区 / 国家码 / Wi-Fi）
│   ├── sysctl.d/99-m28c-wwan0.conf      # 禁用 QMAP 父口 wwan0 无用 IPv6，消除内核 TX 超时刷屏
│   ├── uci-defaults/99-m28c-defaults    # 极简幂等首启（清 404 distfeeds、关 PCIe 扫描与冲突分载）
│   ├── hotplug.d/usb/20-m28c-usb-wakeup # 禁用 USB 3.0 根控制器、板载 Hub 与 5G 模组自动休眠
│   └── hotplug.d/iface/99-m28c-ipv6     # 5G 蜂窝口 IPv6 unreachable 路由清理与 odhcpd 重载
└── scripts/
    ├── install-deps.sh                  # Ubuntu 24.04 宿主编译依赖（含 python3-dev / pyelftools）
    ├── prepare.sh                       # 拉取 ImmortalWrt 25.12 + QModem + 最新主题 + UU、同步 overlay
    ├── build.sh                         # 合并分层配置、defconfig、红线校验、编译与失败重打 V=s 日志
    └── verify.sh                        # 自动化镜像解压、SquashFS 内容与 Manifest 验收
```

</details>

---

## 维护与致谢

- **构建与维护**：本项目完全由 **Google Antigravity（谷歌反重力）** 主导构建、排障优化与持续维护。
- **上游致谢**：[ImmortalWrt](https://github.com/immortalwrt/immortalwrt) · [FUjr/QModem](https://github.com/FUjr/QModem) · [Argon](https://github.com/jerrykuku/luci-theme-argon) · [Vantage](https://github.com/anothaDev/luci-theme-vantage) · [Aurora](https://github.com/eamonxg/luci-theme-aurora) · [laozhoubuluo](https://github.com/laozhoubuluo/immortalwrt-m28c-auto-build) · [VIKINGYFY](https://github.com/VIKINGYFY/OpenWRT-CI)
- **免责声明**：本仓库构建脚本与配置采用 MIT 协议开源，固件按“现状（as-is）”提供，刷机风险请自行承担。
