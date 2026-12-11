<div align="center">

<img src="docs/assets/logo.webp" width="112" alt="Prism 应用图标：四色叶片鹿角的小鹿线稿" />

# Prism

**在 macOS 菜单栏，一眼看清你的网络从哪里出去。**

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-1f2328?style=flat-square&logo=apple&logoColor=white)
![Swift 6](https://img.shields.io/badge/Swift-6-1f2328?style=flat-square&logo=swift&logoColor=white)
![Universal](https://img.shields.io/badge/Apple%20Silicon%20%26%20Intel-1f2328?style=flat-square)

[快速开始](#快速开始) · [功能](#功能) · [界面](#界面) · [隐私](#隐私)

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/assets/hero-dark.webp" />
  <img src="docs/assets/hero-light.webp" width="860" alt="Prism 概览窗口：公网出口位于日本东京，国内出口为独立 IPv4，下方是运营商、ASN 与最近的出口变化" />
</picture>

</div>

## 简介

开着规则代理时，海外请求和国内流量往往走不同的路。Prism 分别探测这两条出口，把当前国家、IP 和变化记录放进菜单栏。

它只观察，不干预：不接管系统代理，不控制 VPN 节点，没有账号，也没有遥测。

## 功能

### 双出口对照

公网 IPv4 / IPv6 与国内出口并列显示，相同时自动合并。点击地址即可复制。

海外链路中断时自动切换到国内出口；离开你设定的地区时立即提醒。

<p align="center">
  <img src="docs/assets/popover-light.webp" width="400" align="top" alt="浅色弹窗：公网出口在日本东京，国内出口为另一个独立的 IPv4 地址" />
  <img src="docs/assets/popover-fallback.webp" width="400" align="top" alt="深色弹窗：已回退到中国大陆上海出口，并标记“不在期望地区”" />
</p>

### 光学分光台

一次测试，看清常用站点的响应延迟与稳定性，同时检查 WebRTC 是否暴露了另一条出口。每站采样三次，不跑带宽。

<p align="center">
  <img src="docs/assets/interaction-demo.webp" width="860" alt="动图：点击开始测试后，光束依次抵达百度、Google、Gemini 与 OpenAI，并给出延迟与评级" />
</p>

### 出口历史

每次切换从哪里来、到哪里去、停留多久，都有记录。支持搜索与 CSV 导出，短时间的来回抖动会自动折叠。

<p align="center">
  <img src="docs/assets/exit-history.webp" width="860" alt="出口历史：左侧是各地区之间的切换时间线，右侧是选中的新加坡出口详情" />
</p>

### 18 种国旗风格

从圆角旗面到景泰蓝、黑胶唱片与拍立得。菜单栏内容可自由组合，设置中实时预览。

<p align="center">
  <img src="docs/assets/flag-styles.webp" width="49%" alt="浅色菜单栏设置：选中景泰蓝彩釉国旗，同组还有液态玻璃、孔版印刷、磨砂亚克力与厚涂油画" />
  <img src="docs/assets/custom-template.webp" width="49%" alt="深色菜单栏设置：黑胶唱片国旗搭配城市与状态点的自定义布局" />
</p>

## 界面

逐次采样明细，展开即看。

<p align="center">
  <img src="docs/assets/network-test-samples.webp" width="860" alt="浅色网络测试页：展开 Google 一行，显示三次采样的延迟与 HTTP 状态" />
</p>

检测灵敏度、地区守护与全局快捷键；浅色、深色外观与 6 种强调色。

<p align="center">
  <img src="docs/assets/region-guard.webp" width="49%" alt="浅色通用设置：五档检测灵敏度，地区守护设为日本与新加坡" />
  <img src="docs/assets/appearance.webp" width="49%" alt="深色外观设置：深色模式与极光紫强调色" />
</p>

<sub>截图均来自实际运行的 Prism。IP 地址、运营商与测试结果为内置演示数据。</sub>

## 快速开始

需要 macOS 14 Sonoma 或更高版本，以及支持 Swift 6 的完整 Xcode。目前未提供预编译版本，请从源码构建：

```bash
git clone https://github.com/mraz2766/prism.git
cd prism
xcodebuild -project Prism.xcodeproj -scheme Prism -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath .derivedData build
ditto .derivedData/Build/Products/Release/Prism.app /Applications/Prism.app
open /Applications/Prism.app
```

Prism 常驻菜单栏，不在 Dock 显示图标。左键打开面板，右键打开快捷菜单。

| 快捷键 | 操作 | 快捷键 | 操作 |
| :-- | :-- | :-- | :-- |
| `⌘O` | 概览 | `⌘R` | 刷新出口 |
| `⌘T` | 网络测试 | `⌘F` | 搜索历史 |
| `⌘Y` | 出口历史 | `⌘,` | 设置 |

<details>
<summary>国内出口为什么显示海外地址？</summary>
<br />

这一行是中国大陆端点实际看到的来源。使用全局代理或全隧道 VPN 时，国内流量也会经过代理，因此显示代理的出口地址。

</details>

<details>
<summary>为什么有时只有国家，没有城市和运营商？</summary>
<br />

国家可由内置离线库直接给出，城市与运营商依赖在线查询。查询超时或受限时，Prism 先显示国家，再在后台补全。各服务的状态可在「诊断」页查看。

</details>

## 隐私

出口历史、归属地缓存与设置只保存在本机的应用沙盒内。Prism 没有自建服务器，所有请求直达下列公开服务：

<details>
<summary>查看全部外部服务</summary>
<br />

| 用途 | 服务 |
| :-- | :-- |
| 公网出口 | `api.ipify.org`、`api6.ipify.org` |
| 国内出口 | `myip.ipip.net` |
| 归属地与运营商 | `ipwho.is`、`ip.guide`、`api.ip.sb`、`myip.ipip.net` |
| 代理分类 | `api.ipapi.is` |
| 网络测试（手动触发） | `www.baidu.com`、`www.google.com`、`gemini.google.com`、`chatgpt.com` |
| WebRTC 检测（随网络测试） | `stun.cloudflare.com`、`stun.l.google.com` |

IP 归属地与代理分类为近似估算，仅供参考。

</details>

## 技术栈

**Swift 6** · **SwiftUI** 与 **AppKit** 构建界面 · **Network.framework** 感知网络变化 · **WebKit** 采集 WebRTC 候选

无第三方代码依赖。

## 开发

运行单元测试：

```bash
xcodebuild -project Prism.xcodeproj -scheme Prism \
  -destination 'platform=macOS' ENABLE_HARDENED_RUNTIME=NO test
```

<details>
<summary>项目结构与维护脚本</summary>
<br />

```text
Prism/App          入口、生命周期与依赖组装
Prism/Models       网络状态、历史与设置模型
Prism/Services     出口探测、归属地查询、网络测试与 WebRTC
Prism/StatusBar    菜单栏渲染与弹窗
Prism/Views        概览、网络测试、历史、诊断与设置
PrismTests         单元测试
PrismUITests       UI 自动化测试
scripts            发布与资源构建脚本
```

更新内置的离线国家库：

```bash
python3 scripts/build-country-database.py YYYY-MM
```

维护者发布：脚本会递增版本号、运行测试、构建 Release，并替换 `/Applications/Prism.app`。

```bash
./scripts/release.sh small
```

</details>

## 贡献

欢迎通过 [Issues](https://github.com/mraz2766/prism/issues) 反馈问题或提出建议。提交 Pull Request 前，请先运行单元测试；涉及界面的改动请附上截图。

## 许可证

本仓库尚未附带开源许可证，源代码的权利归作者所有。随附的第三方资源遵循各自许可：

| 资源 | 来源 | 许可 |
| :-- | :-- | :-- |
| 离线国家库 | [DB-IP Country Lite](https://db-ip.com/db/download/ip-to-country-lite) | [CC BY 4.0](Prism/Resources/GeoIP/DB-IP-LICENSE.txt) |
| 卡通国旗 | [OpenMoji](https://github.com/hfg-gmuend/openmoji) | [CC BY-SA 4.0](Prism/Resources/CartoonFlags/LICENSE.openmoji.txt) |
| 圆角国旗 | [FlagKit](https://github.com/madebybowtie/FlagKit) | [MIT](Prism/Resources/FlagKitFlags/LICENSE.flagkit.txt) |
| 方形国旗 | [flag-icons](https://github.com/lipis/flag-icons) | [MIT](Prism/Resources/SquareFlags/LICENSE.flag-icons.txt) |
| 圆形国旗 | [Circle Flags](https://github.com/HatScripts/circle-flags) | [MIT](Prism/Resources/CircleFlags/LICENSE.circle-flags.md) |

站点图标仅用于标识测试目标，商标归各自权利人所有，详见[图标来源](docs/assets/network-test-icons.md)。
