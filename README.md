# immortalwrt-widora-m28c-v1.6.1

[![Build M28C Firmware](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml/badge.svg)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml)
[![Latest Release](https://img.shields.io/github/v/release/loveliveao/immortalwrt-widora-m28c-v1.6.1)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases/latest)
[![Built with Google Antigravity](https://img.shields.io/badge/Built%20%26%20Maintained%20by-Google%20Antigravity-4285F4)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

面向 **Widora MangoPi M28C v1.6.1**（Rockchip RK3528 5G CPE）的自动化固件构建项目，基于上游 [ImmortalWrt](https://github.com/immortalwrt/immortalwrt)（`openwrt-25.12` 分支）与 [FUjr/QModem](https://github.com/FUjr/QModem)，通过 GitHub Actions 每周定时或手动一键云编译并自动验收发布。

> 🤖 **项目维护说明**：本仓库的整体架构设计、原生 OpenWrt 适配、排障修复、自动化 CI/CD 流水线与文档均由 **Google Antigravity（谷歌反重力）** 主导构建与维护，并结合 Widora MangoPi M28C v1.6.1 实机长期运行验证持续打磨。

## 设计原则

- **优先使用 OpenWrt 原生接口**：主机名、时区、国家码及默认 Wi-Fi 全部通过 `/etc/board.d/99-m28c`（`ucidef_set_*`）注入 `/etc/board.json`，由 ImmortalWrt 25.12 原生 `mac80211.uc` + `10-wifi-detect` 自动拉起 `aic8800` 无线（默认启用、无竞态），告别脆弱的开机轮询脚本与 `sed` 魔改。
- **分层精简配置**：不维护动辄 8000 行的整份 `.config`，拆分为 `configs/base.config`、`configs/lite.config` 和 `configs/full.config`，清晰易读，Fork 后增删插件零门槛。
- **5G 拨号开箱即用**：默认启用 QModem 的厂商 QMI 驱动 `qmi_wwan_q`（`vendor-qmi-wwan`）与新一代纯 JS 界面 `luci-app-qmodem-next`，在驱动层原生支持 RawIP，彻底规避主线 `qmi_wwan` 的 `raw_ip` 有 IP 无流量问题；CI 强校验禁止编入 `wwan` / `uqmi` / `luci-proto-qmi` 防止抢占 AT 口。
- **三层缓存极速云编译**：按 `tools/` + `toolchain/` 的 Git Tree Hash 精确缓存预编译交叉工具链，叠加 `dl/` 源码缓存与 `.ccache`，上游未变更工具链时自动跳过约 40 分钟的工具链构建，且绝不产生脏缓存。
- **发布前自动解包验收**：每次构建完成后 `scripts/verify.sh` 都会真正解压 `.img.gz` 并扫描 SquashFS 分区内容，校验 `qmi_wwan_q.ko`、`aic8800_fdrv.ko`、无线固件、`board.d`、稳定性配置、`uugamebooster`（`full` 版）以及 `.manifest` 红线全部通过后才发布 Release。

## 固件变体

| 变体 | 适用场景 | 主要内置软件 |
|---|---|---|
| **`lite`** | 精简稳定的日常 5G CPE | `QModem`（`qmi_wwan_q` + `luci-app-qmodem-next`）、`aic8800` Wi-Fi 6（`wpad-openssl`）、`kmod-hwmon-pwmfan`、`Tailscale`、`BBR` + `FullCone` + 软件流量分载支持、三款最新上游主题（`Argon` / `Vantage` + 仪表盘 / `Aurora` + 配置页）、`ttyd`、`UPnP`、`parted`/`lsblk` |
| **`full`** | 一步到位的全功能 5G 路由 | 包含 `lite` 全部内容 + `OpenClash`（官方 feed，已关闭 `RUBY_ENABLE_YJIT` 避免触发 Rust 宿主机编译）、**网易 UU 加速器**（`uugamebooster` + `luci-app-uugamebooster`，含多项防抖动专项适配）、`iperf3`、`tcpdump`、`mtr`、USB 3.0 存储与 `ext4`/`exfat`/`ntfs3`/`vfat` 自动挂载 |

> 两个变体均仅输出 `squashfs-sysupgrade.img.gz`，rootfs 分区默认 **512 MiB**（支持恢复出厂与 overlayfs），使用 `apk` 包管理器。

## `full` 版 UU 加速器专项适配与小巧思

很多人在 OpenWrt / ImmortalWrt（`firewall4` + `nftables`）及 5G CPE 上跑网易 UU 加速器时，都会遇到**污染软件源、加速后跳 Ping 丢包、甚至 PS5/主机开启加速即断网**的问题。本项目在 `full` 变体里专门做了四层闭环处理：

1. **只取所需，零污染官方源（`sparse-checkout` 精准提取）**
   - ImmortalWrt `openwrt-25.12` 官方源默认不含 `uugamebooster`。如果把整套第三方大杂烩源直接塞进 `feeds.conf`，极易覆盖官方主题和系统基础包，引发依赖冲突或打包报错。
   - `scripts/prepare.sh` 通过 `git clone --depth=1 --filter=blob:none --sparse` **仅精确检出 `uugamebooster`（`fw4`/`nftables` 适配版，含 `xtables-nft-multi` 与 procd 防火墙托管规则）与 `luci-app-uugamebooster` 两个目录**，放到 `package/custom-packages/` 独立编译，既拉取极快，又 100% 保持官方 feeds 纯净。
2. **默认关闭与 UU 策略路由打架的防火墙加速项**
   - 实机取证发现：UU 加速器依赖 `XU_ACC_MAIN_mangle` 给目标主机打 `fwmark`，再由策略路由（`table 163` / `table 179`）把流量导进 `tun163` 隧道。
   - 一旦 `firewall4` 开启了 **软件/硬件流量分载（`flow_offloading` / `flow_offloading_hw`）**，已建立的连接会被 `flow add @ft` 拉进内核 fastpath，**直接绕过 `mangle` 标记与策略路由**——导致同一路流量一半走 `tun163`、一半直连出网，进而引发剧烈抖动、丢包或主机登录断流；`fullcone` 的全局 UDP 改写也会干扰 UU 中继映射。
   - 本固件在 `files/etc/uci-defaults/99-m28c-defaults` 中**默认关闭 `flow_offloading`、`flow_offloading_hw` 与 `fullcone`**。在 M28C（RK3528）上实测，关闭后开启 UU 加速给 PS5 登录/联网时 CPU 平均负载仅 `0.02 ~ 0.04`，温度平稳且几乎无额外性能负担。
3. **底层 5G USB 链路防休眠 + 消除父口告警，守住 `tun163` 稳定性**
   - UU 主机加速隧道在遭遇底层链路长时间卡顿后不会自动直连回退，因此 5G 通道稳态格外关键。
   - 本固件配套内置了 `files/etc/sysctl.d/99-m28c-wwan0.conf`（`qmap_mode=1` 下仅关闭父承载口 `wwan0` 无用的 IPv6 link-local，不影响真正上网口 `wwan0_1`，彻底消除 `qmi_wwan_q` 凌晨刷屏 `NETDEV WATCHDOG: transmit queue timed out`）与 `files/etc/hotplug.d/usb/20-m28c-usb-wakeup`（强制保持 USB 3.0 根控制器、板载 GenesysLogic Hub `05e3:0626` 与 5G 模组 `power/control=on`，防止空闲自动休眠唤醒异常）。
4. **CI 解包实检 + 实用小贴士**
   - 每次打包 `full` 镜像后，`scripts/verify.sh` 会自动解压 SquashFS 验证 `/usr/bin/uugamebooster` 真实落盘才允许发布 Release。
   - **日常使用建议**：PS5 等主机如果同时连接过网线和 Wi-Fi，请在 UU App 中核对当前在线网口对应的 IP；平时不需要加速时可随手关闭主机加速开关（待机态完全不劫持任何流量）。

## 默认访问信息

- **后台地址**：`http://192.168.1.1`
- **SSH / LuCI 账号**：`root`（首次开机无密码，请登录后第一时间设置密码）
- **默认 Wi-Fi 名称**：`MangoPi-M28C`
- **默认 Wi-Fi 密码**：`12345678`

## 刷机步骤

1. 前往 [Releases（最新版）](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases/latest) 页面，下载对应变体的 `*-squashfs-sysupgrade.img.gz` 与 `.sha256` 文件。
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
   - 取消 `dry_run` 即可正式编译并自动发布为最新 Release（首次冷编译约 1.5~2 小时；命中 `toolchain` + `dl` + `ccache` 三层缓存后约 25~45 分钟）。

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
│   ├── build.yml                       # Matrix 并行构建（lite / full）+ 三层缓存 + 验收 + Latest Release
│   └── cleanup.yml                     # 定时清理过期缓存与旧自动构建 Release
├── configs/
│   ├── base.config                     # M28C 硬件基线、QModem（qmi_wwan_q）、Wi-Fi、三款主题与红线守卫
│   ├── lite.config                     # 精简版软件包
│   └── full.config                     # 全功能版附加软件包（OpenClash + UU 加速器 + 测速/存储）
├── files/etc/
│   ├── board.d/99-m28c                 # OpenWrt 原生默认配置（主机名 / 时区 / 国家码 / Wi-Fi）
│   ├── sysctl.d/99-m28c-wwan0.conf     # 禁用 QMAP 父口 wwan0 无用 IPv6，消除内核 TX 超时刷屏
│   ├── uci-defaults/99-m28c-defaults   # 极简幂等首启（清 404 distfeeds、关 PCIe 扫描与冲突分载）
│   ├── hotplug.d/usb/20-m28c-usb-wakeup # 禁用 USB 3.0 根控制器、板载 Hub 与 5G 模组自动休眠
│   └── hotplug.d/iface/99-m28c-ipv6    # 5G 蜂窝口 IPv6 unreachable 路由清理与 odhcpd 重载
└── scripts/
    ├── install-deps.sh                 # Ubuntu 24.04 宿主编译依赖（含 python3-dev / pyelftools）
    ├── prepare.sh                      # 拉取 ImmortalWrt 25.12 + QModem + 最新主题 + UU、同步 overlay
    ├── build.sh                        # 合并分层配置、defconfig、红线校验、编译与失败单线程重打日志
    └── verify.sh                       # 自动化镜像解压、SquashFS 内容与 Manifest 验收
```

## 维护者、致谢与免责声明

- **构建与维护**：本项目完全由 **Google Antigravity（谷歌反重力）** 主导生成、排障优化与持续维护。
- **上游固件**：[ImmortalWrt](https://github.com/immortalwrt/immortalwrt)
- **5G 模组管理**：[FUjr/QModem](https://github.com/FUjr/QModem)
- **LuCI 主题**：[jerrykuku/luci-theme-argon](https://github.com/jerrykuku/luci-theme-argon)、[anothaDev/luci-theme-vantage](https://github.com/anothaDev/luci-theme-vantage)、[eamonxg/luci-theme-aurora](https://github.com/eamonxg/luci-theme-aurora)
- **工程参考**：[laozhoubuluo/immortalwrt-m28c-auto-build](https://github.com/laozhoubuluo/immortalwrt-m28c-auto-build)、[VIKINGYFY/OpenWRT-CI](https://github.com/VIKINGYFY/OpenWRT-CI)

本项目构建脚本与配置采用 MIT 协议开源，固件按“现状（as-is）”提供。刷写第三方固件存在一定风险，请自行承担硬件与数据责任。
