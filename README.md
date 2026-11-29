<div align="center">

# Widora MangoPi M28C v1.6.1 · ImmortalWrt 25.12

**专为 Widora MangoPi M28C（RK3528 5G CPE）打造的开箱即用 ImmortalWrt 固件**

[![Build](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml/badge.svg)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml)
[![Latest Release](https://img.shields.io/github/v/release/loveliveao/immortalwrt-widora-m28c-v1.6.1?label=Release&color=brightgreen)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases/latest)
[![Google Antigravity](https://img.shields.io/badge/Maintained%20by-Google%20Antigravity-4285F4)](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[**下载最新固件**](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases/latest)

</div>

---

## 适用设备与开箱亮点

专为 **Widora MangoPi M28C v1.6.1**（RK3528）调优，基于 [ImmortalWrt 25.12](https://github.com/immortalwrt/immortalwrt) 每周自动更新：

- **5G 拨号开箱即用**：内置 [QModem](https://github.com/FUjr/QModem)（新一代纯 JS 界面 + 厂商 `qmi_wwan_q` 驱动原生 RawIP），避开主线驱动“有 IP 无流量”与 AT 口冲突问题。
- **板载 Wi-Fi 6 直接可用**：内置 `aic8800` 驱动与固件，首次开机自动启用无线，无需手动配置。
- **5G 长期运行稳定**：默认禁用 USB 3.0 Hub 与 5G 模组空闲自动休眠、消除 QMAP 父口 `wwan0` 无效告警，并适配蜂窝 IPv6 下发。
- **三套最新中文主题**：预装 `Argon`（默认）、`Vantage`（带实时网络仪表盘）、`Aurora`（带深度自定义面板），可在后台随时切换。
- **宽裕存储空间**：`squashfs` 只读底包 + **512 MiB** rootfs 分区，支持恢复出厂设置与 `apk` 在线装包。

## 版本选择（Lite vs Full）

| 版本 | 适合场景 | 包含软件 |
|---|---|---|
| **`lite`** | 精简稳定的日常 5G CPE | `QModem`、板载 Wi-Fi 6、PWM 风扇驱动、`Tailscale`、`BBR`、三款最新主题、`ttyd`、`UPnP`、分区扩容工具 |
| **`full`** | 一步到位的全功能主路由 | 包含 `lite` 全部内容 + **`OpenClash`**（内置最新 Mihomo Meta 内核，开箱即用）+ **网易 UU 加速器**（防抖动专项调优）+ `iperf3` / `tcpdump` / `mtr` + USB 3.0 移动硬盘自动挂载 |

## 默认信息与刷机步骤

- **管理后台**：`http://192.168.1.1`（账号 `root`，首次开机无密码，请尽快设置密码）
- **默认 Wi-Fi**：`MangoPi-M28C`（密码 `12345678`）

1. 前往 [**Releases**](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1/releases/latest) 下载对应版本的 `*-squashfs-sysupgrade.img.gz`（可对照发布页内附的 SHA-256 核对校验值）。
2. 使用 [**balenaEtcher**](https://etcher.balena.io/) 将 `.img.gz` 直接写入 TF 卡（**请勿使用 Rufus**）。
3. 插入 TF 卡，接入 Type-C 电源开机即可使用。

> [!WARNING]
> 插入 TF 卡且外部已供电时，请勿同时将正面 Type-C 数据口接到电脑，避免 VBUS 供电冲突导致主板保护断电。

---

## 使用说明与常见问题（点击展开）

<details>
<summary><b>🎮 full 版网易 UU 加速器 / PS5 主机使用提示</b></summary>

本固件已针对 5G CPE + `firewall4` 下的 UU 加速器做过专项稳定性调优，使用时请注意：

- **请勿开启防火墙的「流量分载（Flow Offloading）」或「FullCone NAT」**：开启后系统会通过 fastpath 绕过 UU 加速器的策略路由，导致同一路流量一半走加速隧道、一半走直连，引发跳 Ping、丢包甚至主机登录断流（本固件已默认关闭，且 RK3528 关闭后开启 UU 加速负载依然极低）。
- **已内置 5G 链路防抖优化**：固件已自动保持 USB 3.0 Hub 与 5G 模组常醒，减少底层抖动导致 UU 隧道僵死的概率。
- **多网口核对**：如果 PS5 等主机同时连接过网线和 Wi-Fi，请在 UU App 里确认选中的是当前正在上网的那个 IP；不玩需要加速的游戏时建议随手关掉加速开关（待机态完全不劫持流量）。

</details>

<details>
<summary><b>🛠️ 想自己增删软件？Fork 后 3 步自定义云编译</b></summary>

1. Fork 本仓库，在 **Settings → Actions → General → Workflow permissions** 开启 **Read and write permissions**。
2. 按需编辑 `configs/lite.config`、`configs/full.config` 或 `files/etc/board.d/99-m28c`（修改默认 Wi-Fi / 主机名）。
3. 进入 **Actions → Build M28C Firmware → Run workflow**，也可直接在 `extra_packages` 中临时加减包（加 `-` 移除，如 `luci-app-homeproxy -luci-app-upnp`），运行完即可在自己仓库的 Releases 下载成品固件。

</details>

---

## 维护与致谢

- **构建与维护**：本项目完全由 **Google Antigravity（谷歌反重力）** 主导构建、实机排障与持续维护。
- **上游致谢**：[ImmortalWrt](https://github.com/immortalwrt/immortalwrt) · [FUjr/QModem](https://github.com/FUjr/QModem) · [Argon](https://github.com/jerrykuku/luci-theme-argon) · [Vantage](https://github.com/anothaDev/luci-theme-vantage) · [Aurora](https://github.com/eamonxg/luci-theme-aurora) · [laozhoubuluo](https://github.com/laozhoubuluo/immortalwrt-m28c-auto-build) · [VIKINGYFY](https://github.com/VIKINGYFY/OpenWRT-CI)
- **免责声明**：本仓库配置与脚本采用 MIT 协议开源，固件按“现状（as-is）”提供，刷机风险请自行承担。
