# immortalwrt-widora-m28c-v1.6.1

[![Build M28C Firmware](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml/badge.svg)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

面向 **Widora MangoPi M28C v1.6.1**（Rockchip RK3528 5G CPE）的自动化固件构建项目，基于上游 [ImmortalWrt](https://github.com/immortalwrt/immortalwrt)（`openwrt-25.12` 分支）与 [FUjr/QModem](https://github.com/FUjr/QModem)，通过 GitHub Actions 每周定时或手动一键云编译并自动验收发布。

## 设计原则

- **优先使用 OpenWrt 原生接口**：主机名、时区、国家码及默认 Wi-Fi 全部通过 `/etc/board.d/99-m28c`（`ucidef_set_*`）注入 `/etc/board.json`，由 ImmortalWrt 25.12 原生 `mac80211.uc` + `10-wifi-detect` 自动拉起 `aic8800` 无线（默认启用、无竞态），不再依赖脆弱的开机轮询脚本或 `sed` 魔改。
- **分层精简配置**：不维护动辄 8000 行的整份 `.config`，而是拆分为 `configs/base.config`、`configs/lite.config` 和 `configs/full.config`，清晰易读，Fork 后增删插件零门槛。
- **5G 拨号开箱即用**：默认启用 QModem 的厂商 QMI 驱动 `qmi_wwan_q`（`vendor-qmi-wwan`）与新一代纯 JS 界面 `luci-app-qmodem-next`，在驱动层原生支持 RawIP，彻底规避主线 `qmi_wwan` 的 `raw_ip` 有 IP 无流量问题；CI 强校验禁止编入 `wwan` / `uqmi` / `luci-proto-qmi` 防止抢占 AT 口。
- **发布前自动解包验收**：每次构建完成后 `scripts/verify.sh` 都会真正解压 `.img.gz` 并扫描 SquashFS 分区内容，校验 `qmi_wwan_q.ko`、`aic8800_fdrv.ko`、无线固件、`board.d` 以及 `.manifest` 红线全部通过后才发布 Release。

## 固件变体

| 变体 | 适用场景 | 主要内置软件 |
|---|---|---|
| **`lite`** | 精简稳定的日常 5G CPE | `QModem`（`qmi_wwan_q` + `luci-app-qmodem-next`）、`aic8800` Wi-Fi 6（`wpad-openssl`）、`kmod-hwmon-pwmfan`、`Tailscale`、`BBR` + `FullCone` + 软件流量分载、三款最新上游主题（`Argon` / `Vantage` + 仪表盘 / `Aurora` + 配置页）、`ttyd`、`UPnP`、`parted`/`lsblk` |
| **`full`** | 一步到位的全功能 5G 路由 | 包含 `lite` 全部内容 + `OpenClash`（官方 feed，已关闭 `RUBY_ENABLE_YJIT` 避免触发 Rust 宿主机编译）、网易 **UU 加速器**（`luci-app-uugamebooster`，默认关闭流分载防冲突）、`iperf3`、`tcpdump`、`mtr`、USB 3.0 存储与 `ext4`/`exfat`/`ntfs3`/`vfat` 自动挂载 |

> 两个变体均仅输出 `squashfs-sysupgrade.img.gz`，rootfs 分区默认 **512 MiB**（支持恢复出厂与 overlayfs），使用 `apk` 包管理器。

## 默认访问信息

- **后台地址**：`http://192.168.1.1`
- **SSH / LuCI 账号**：`root`（首次开机无密码，请登录后第一时间设置密码）
- **默认 Wi-Fi 名称**：`MangoPi-M28C`
- **默认 Wi-Fi 密码**：`12345678`

## 刷机步骤

1. 前往 [Releases](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases) 页面，下载对应变体的 `*-squashfs-sysupgrade.img.gz` 与 `.sha256` 文件。
2. 校验文件完整性：
   ```bash
   sha256sum -c *.sha256
   ```
3. 使用 **[balenaEtcher](https://etcher.balena.io/)** 将 `.img.gz` 直接写入 TF 卡（**请勿使用 Rufus**）。
4. 将 TF 卡插入 M28C，连接 Type-C 电源启动。

> **供电安全提示**：插入 TF 卡且外部已供电时，请勿同时将正面 Type-C 数据口接入电脑，避免 VBUS 供电冲突导致板子保护断电。

## 自定义编译指南

### 方式一：GitHub Actions 云编译（推荐）

1. Fork 本仓库到你的账号。
2. 打开仓库 **Settings → Actions → General → Workflow permissions**，勾选 **Read and write permissions** 并保存。
3. 按需修改 `configs/lite.config`、`configs/full.config` 或 `files/etc/board.d/99-m28c`。
4. 进入 **Actions → Build M28C Firmware → Run workflow**：
   - 首次修改配置建议先勾选 **`dry_run: true`**（约 4~5 分钟），快速验证依赖解析与红线校验是否通过；
   - 可通过 **`extra_packages`** 临时增删软件包（空格或换行分隔，加 `-` 前缀表示移除，例如 `luci-app-homeproxy -luci-app-upnp`）；
   - 取消 `dry_run` 即可正式编译并自动发布 Release（首次冷编译约 1.5~2 小时；命中 `toolchain` + `dl` + `ccache` 三层缓存后约 25~45 分钟）。

### 方式二：本地 Ubuntu 24.04 编译

```bash
bash scripts/install-deps.sh
VARIANT=lite bash scripts/prepare.sh
VARIANT=lite bash scripts/build.sh
VARIANT=lite bash scripts/verify.sh
```

如需添加个人专属配置且不提交进 Git，可新建 `configs/local.config`（已在 `.gitignore` 中忽略）。

## 仓库目录结构

```text
.
├── .github/workflows/
│   ├── build.yml                       # Matrix 并行构建（lite / full）+ 验收 + 自动 Release
│   └── cleanup.yml                     # 定时清理过期缓存与旧预发布
├── configs/
│   ├── base.config                     # M28C 硬件基线、QModem（qmi_wwan_q）、Wi-Fi 与红线守卫
│   ├── lite.config                     # 精简版软件包
│   └── full.config                     # 全功能版附加软件包
├── files/etc/
│   ├── board.d/99-m28c                 # OpenWrt 原生默认配置（主机名 / 时区 / 国家码 / Wi-Fi）
│   ├── sysctl.d/99-m28c-wwan0.conf     # 禁用 QMAP 父口 wwan0 无用 IPv6，消除内核 TX 超时刷屏
│   ├── uci-defaults/99-m28c-defaults   # 极简幂等首启（清 404 distfeeds、关 PCIe 扫描与冲突分载）
│   ├── hotplug.d/usb/20-m28c-usb-wakeup # 禁用 USB 3.0 根控制器、板载 Hub 与 5G 模组自动休眠
│   └── hotplug.d/iface/99-m28c-ipv6    # 5G 蜂窝口 IPv6 unreachable 路由清理与 odhcpd 重载
└── scripts/
    ├── install-deps.sh                 # Ubuntu 24.04 宿主编译依赖（含 python3-dev / pyelftools）
    ├── prepare.sh                      # 拉取 ImmortalWrt 25.12 + QModem、同步 overlay 与构建溯源
    ├── build.sh                        # 合并分层配置、defconfig、红线校验、编译与失败单线程重打日志
    └── verify.sh                       # 自动化镜像解压、SquashFS 内容与 Manifest 验收
```

## 常见问题与真机实战经验

- **使用游戏加速器（如 UU 加速器）或透明代理（OpenClash）出现跳 Ping / 丢包 / PS5 登录断流**：
  - 在 `firewall4`（nftables）下，如果开启了 **软件/硬件流量分载（Flow Offloading）** 或 **FullCone NAT**，已建立的连接会走内核 fastpath 直接绕过 `mangle / fwmark` 策略路由，导致同一路游戏流量一半走加速隧道、一半走直连，进而引发严重抖动或断网。
  - **本固件已默认关闭 `flow_offloading`、`flow_offloading_hw` 与 `fullcone`**（实测 RK3528 关闭后日常负载仍低于 `0.05`）；如果你手动开启过，请关闭并重启防火墙/路由器后再测试。
  - 若 PS5 等主机同时连接过网线和 Wi-Fi，请在加速器 App 中确认当前选中的是主机正在使用的那个 IP。
- **`qmi_wwan_q` 在 `qmap_mode=1` 下内核刷屏 `wwan0: NETDEV WATCHDOG: transmit queue 0 timed out`**：
  - QMAP 模式下真正承载业务流量的是子接口 `wwan0_1`，父口 `wwan0` 仅作封装通道；内核自动给 `wwan0` 配上 IPv6 link-local 地址或 USB 3.0 Hub 空闲自动休眠都容易触发父口告警。
  - 本固件已内置 `files/etc/sysctl.d/99-m28c-wwan0.conf`（仅关闭父口 `wwan0` 的 IPv6，不影响 `wwan0_1`）与 `files/etc/hotplug.d/usb/20-m28c-usb-wakeup`（保持 USB 3.0 根控制器、板载 Hub `05e3:0626` 与 5G 模组常醒）。

## 致谢与免责声明

- 上游固件：[ImmortalWrt](https://github.com/immortalwrt/immortalwrt)
- 5G 模组管理：[FUjr/QModem](https://github.com/FUjr/QModem)
- LuCI 主题：[jerrykuku/luci-theme-argon](https://github.com/jerrykuku/luci-theme-argon)、[anothaDev/luci-theme-vantage](https://github.com/anothaDev/luci-theme-vantage)、[eamonxg/luci-theme-aurora](https://github.com/eamonxg/luci-theme-aurora)
- 工程参考：[laozhoubuluo/immortalwrt-m28c-auto-build](https://github.com/laozhoubuluo/immortalwrt-m28c-auto-build)、[VIKINGYFY/OpenWRT-CI](https://github.com/VIKINGYFY/OpenWRT-CI)

本项目构建脚本与配置采用 MIT 协议开源，固件按“现状（as-is）”提供。刷写第三方固件存在一定风险，请自行承担硬件与数据责任。
