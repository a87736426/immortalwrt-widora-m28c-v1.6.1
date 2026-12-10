<div align="center">

# Widora MangoPi M28C v1.6.1 · ImmortalWrt 25.12

**专为 Widora MangoPi M28C（RK3528 5G CPE）打造的开箱即用 ImmortalWrt 固件**

[![Build](https://github.com/a87736426/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml/badge.svg)](https://github.com/a87736426/immortalwrt-widora-m28c-v1.6.1/actions/workflows/build.yml)
[![Latest Release](https://img.shields.io/github/v/release/a87736426/immortalwrt-widora-m28c-v1.6.1?label=Release&color=brightgreen)](https://github.com/a87736426/immortalwrt-widora-m28c-v1.6.1/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

> **本仓库为定制 fork**（上游：[loveliveao/immortalwrt-widora-m28c-v1.6.1](https://github.com/loveliveao/immortalwrt-widora-m28c-v1.6.1)）。
> 在上游基础上新增：**OAF 行为管理**、**3 套额外主题（Material / Bootstrap / Footstrap）**、**FM350-GL 拨号修复**。

[**下载最新固件**](https://github.com/a87736426/immortalwrt-widora-m28c-v1.6.1/releases/latest)

</div>

---

## 适用设备与开箱亮点

专为 **Widora MangoPi M28C v1.6.1**（RK3528）调优，基于 [ImmortalWrt 25.12](https://github.com/immortalwrt/immortalwrt) 每周自动更新：

- **5G 拨号开箱即用**：内置 [QModem](https://github.com/FUjr/QModem)（新一代纯 JS 界面 + 厂商 `qmi_wwan_q` 驱动原生 RawIP），避开主线驱动“有 IP 无流量”与 AT 口冲突问题。
- **板载 Wi-Fi 6 直接可用**：内置 `aic8800` 驱动与固件，首次开机自动启用无线，无需手动配置。
- **5G 长期运行稳定**：默认禁用 USB 3.0 Hub 与 5G 模组空闲自动休眠、消除 QMAP 父口 `wwan0` 无效告警，并适配蜂窝 IPv6 下发。
- **FM350-GL 专项修复**：全局启用 `at_tool=1`（改用 `sms_tool_q` 轮询 AT 口），解决 FM350「有信号但连接状态 NO」的问题；并严格禁用 `wwan`/`uqmi`/`umbim`/`luci-proto-qmi` 等抢 AT 口的冲突包。详见下方「FM350 说明」。
- **OAF 行为管理**：内置 `OpenAppFilter`（应用识别/上网行为管理，支持游戏/视频/社交等数百种应用），默认关闭流量分载以保证识别生效。
- **五套中文主题**：预装 `Argon`（默认）、`Vantage`（带实时网络仪表盘）、`Material`、`Bootstrap`、`Footstrap`，可在后台随时切换。
- **宽裕存储空间**：`squashfs` 只读底包 + **512 MiB** rootfs 分区，支持恢复出厂设置与 `apk` 在线装包。

## 版本选择（Lite vs Full）

| 版本 | 适合场景 | 包含软件 |
|---|---|---|
| **`lite`** | 精简稳定的日常 5G CPE | `QModem`、板载 Wi-Fi 6、PWM 风扇驱动、`Tailscale`、`BBR`、两款最新主题、`ttyd`、`UPnP`、分区扩容工具 |
| **`full`** | 一步到位的全功能主路由 | 包含 `lite` 全部内容 + **`OpenClash`**（内置最新 Mihomo Meta 内核，开箱即用）+ **网易 UU 加速器**（防抖动专项调优）+ `iperf3` / `tcpdump` / `mtr` + USB 3.0 移动硬盘自动挂载 |

## 默认信息与刷机步骤

- **管理后台**：`http://192.168.10.1`（账号 `root`，首次开机无密码，请尽快设置密码）
- **默认 Wi-Fi**：`MangoPi-M28C`（密码 `12345678`）

1. 前往 [**Releases**](https://github.com/a87736426/immortalwrt-widora-m28c-v1.6.1/releases/latest) 下载对应版本的 `*-squashfs-sysupgrade.img.gz`（可对照发布页内附的 SHA-256 核对校验值）。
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

<details>
<summary><b>📶 FM350-GL「有信号但连不上」说明（本 fork 已修复）</b></summary>

FM350-GL 在 QModem 下出现「信号正常、连接状态 NO / 反复重播拿不到 IP」的根因有两个，本固件均已处理：

1. **AT 口串包误判（主因）**：默认 `tom_modem` 高频轮询 FM350 的 AT 口会偶发串包/返回空，被误判为断线。修复 = 全局 `at_tool=1`（改用 `sms_tool_q` 轮询）。本固件已把 `sms-tool_q` 编入，并在 `99-m28c-defaults` 里**每次开机/升级都强制设置** `at_tool=1`。
2. **AT 口被其他包抢占**：`wwan` / `uqmi` / `umbim` / `luci-proto-qmi` 会和 QModem 抢同一个 AT 口。本固件 base.config 已明确禁用它们（build.sh 有 guardrail 强制校验）。
3. **pdp_index 保持默认**：FM350-GL 的 `pdp_index` 应留上游默认 `0`；**不要改成 1**（拿不到 IP），也不要沿用旧固件残留的 PDP 上下文。前几版固件反复拨号失败，正与这些冲突包和错误的 pdp_index 有关。

**如需现场微调**（SSH 登录路由器）：
```sh
uci show qmodem            # 查看当前配置
uci get qmodem.main.at_tool   # 应返回 1
# 若某张 SIM 卡仍拿不到 IP，可尝试清掉旧 PDP 上下文后重启：
uci -q delete qmodem.@modem-device[0].pdp_index
uci commit qmodem && /etc/init.d/qmodem restart
```
> 提示：FM350-GL 建议确认模组处于 USB RNDIS 模式（`AT+GTUSBMODE?` 查询；非 41 时 `AT+GTUSBMODE=41` 后重启模组）。FM650 走的是 USB MBIM/ECM 路径，所以不受这些 AT 口问题影响 —— 这也解释了为什么 FM650 能直接上网而 FM350 不行。

</details>

<details>
<summary><b>🎨 主题与 OAF 行为管理</b></summary>

- **主题**：系统 → 系统 → 语言与主题，可在 `Argon`（默认）/`Vantage`/`Material`/`Bootstrap`/`Footstrap` 间切换。
- **OAF**：菜单「控制」→「上网行为管理」（OpenAppFilter），支持按应用（游戏/视频/社交等）限速/拦截/定时。注意：**不要开启防火墙流量分载**，否则 DPI 识别会失效（本固件已默认关闭）。

</details>

---

## 维护与致谢

- **构建与维护**：本项目完全由 **Google Antigravity（谷歌反重力）** 主导构建、实机排障与持续维护。
- **上游致谢**：[ImmortalWrt](https://github.com/immortalwrt/immortalwrt) · [FUjr/QModem](https://github.com/FUjr/QModem) · [Argon](https://github.com/jerrykuku/luci-theme-argon) · [Vantage](https://github.com/anothaDev/luci-theme-vantage) · [laozhoubuluo](https://github.com/laozhoubuluo/immortalwrt-m28c-auto-build) · [VIKINGYFY](https://github.com/VIKINGYFY/OpenWRT-CI)
- **免责声明**：本仓库配置与脚本采用 MIT 协议开源，固件按“现状（as-is）”提供，刷机风险请自行承担。
