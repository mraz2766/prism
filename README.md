<div align="center">
  <img src="docs/assets/prism-logo-source.png" width="88" height="88" alt="Prism Logo" />
  <h1>Prism</h1>
  <p><strong>轻量、克制、本地优先的 macOS 菜单栏网络出口与路由洞察工具</strong></p>
  <p>
    实时感知公网 IPv4 / IPv6 与中国大陆直连出口变化 · 光学分光台低流量测速与 WebRTC 检测 · 12 种创意国旗风格
  </p>
  <p>
    <code>macOS 14 Sonoma+</code> · <code>Apple Silicon &amp; Intel</code> · <code>Swift 6</code> · <code>App Sandbox</code> · <code>零账号 · 零遥测</code>
  </p>
</div>

<p align="center">
  <img src="docs/assets/screenshots/overview.png" width="760" alt="Prism 概览窗口：展示日本东京公网出口、上海国内独立出口与网络基础设施详情" />
</p>

> **设计原则**：Prism 只做网络出口观察与诊断，不接管系统代理、不控制 VPN 节点、不运行带宽测速，也不包含账号系统、广告、埋点统计或云端同步。

---

## 核心特色

### 1. 常驻菜单栏，一眼看清双出口分流

规则代理场景下，海外请求与国内流量往往走不同链路。Prism 在一轮观察中独立探测**海外公网出口（IPv4 / IPv6）**与**中国大陆端点看到的国内出口 IPv4**：

- **智能合并展示**：公网 IPv4 与国内出口相同时自动合并为一行，减少视觉冗余；分流时清晰对照两条路径及判断说明。
- **单手快捷交互**：左键点击菜单栏图标展开/收起面板，点击任意 IP 行即刻复制地址；右键支持快捷复制、手动刷新与直达详情页。
- **断网与降级语义明确**：真实断网时立即隐藏旧国家与国旗，避免产生“仍处于某节点”的错觉；海外链路连续两次不可达而国内畅通时，自动切换展示已确认的国内出口，并在海外恢复后自动切回。

<p align="center">
  <img src="docs/assets/screenshots/popover.png" width="380" alt="Prism 菜单栏弹窗：对照显示公网 IPv4 与国内独立出口 IPv4" />
</p>

---

### 2. 光学分光台：低流量响应测试与 WebRTC 检测

按下 `⌘T` 或点击弹窗底部仪表图标，即可进入单卡「**光学分光台**」网络测试页：

- **只测响应，不跑带宽**：向百度、Google、Gemini（`/robots.txt`）和 OpenAI（`chatgpt.com/robots.txt`）各发起 3 次全新会话请求（并发上限 2 站点），收到响应头即结束读取，精准统计中位延迟、最小/最大耗时与波动区间，并以光束、光带与光珠呈现各站点表现。
- **静默 WebRTC 一致性校验**：同轮测试通过系统 WebKit `RTCPeerConnection`（联系 Cloudflare 与 Google STUN）收集 ICE 候选，静默比对公网候选与已确认的同族 HTTP 出口是否一致；全程不加载第三方检测页面，不申请摄像头或麦克风权限。
- **全应用统一秒级读数**：菜单栏弹窗、概览、诊断与分光台均统一使用保留两位小数的秒级读数（例如 `0.14 s`）。
- **过期自动感知**：网络环境或同一地址族已确认出口发生变化时，结果自动标记失效，防止误读过时数据。结果仅留存在内存中，不污染出口历史。

<p align="center">
  <img src="docs/assets/screenshots/network-test.png" width="760" alt="Prism 光学分光台网络测试页：四条站点光轨展示中位延迟与波动区间" />
</p>

---

### 3. 13 种创意国旗风格与自由菜单栏排版

让菜单栏状态既醒目又贴合桌面审美，所有国旗均随应用本地打包或代码实时绘制，**绝不联网拉取图标资源**：

- **13 种国旗风格**：卡通国旗、圆角国旗（默认）、方形国旗、折角贴纸、像素国旗、胶片画幅、航空票签、黑胶唱片、显像管电视、拍立得相纸、双联胶囊、国旗色标、小印章。所选风格同步应用于菜单栏、弹窗、概览、历史与详情视图。
- **5 种菜单栏显示模式**：国旗和国家代码（默认）、国旗和城市、仅国家代码、仅国旗，以及支持 `{flag} {country} {code} {city} {status}` 拖拽排序与文本编辑的**自定义模板**。
- **所见即所得仿真预览**：在设置中可即时切换「网络正常 / 确认中 / 已断开」状态、样本国家与浅/深色菜单栏外观，预览实际菜单栏渲染效果。

<p align="center">
  <img src="docs/assets/screenshots/settings-menu-bar.png" width="640" alt="Prism 菜单栏设置页：实时仿真预览与 13 种国旗风格分组" />
</p>

---

### 4. 可检索的出口历史与抖动折叠

Prism 在本机记录最多 **500 条** 已确认的出口变更记录，帮你回溯代理线路变化规律：

- **变化脉络与停留时长**：清晰列出 `来源 → 去向`、公网 IPv4 / IPv6、自治域 ASN、路线与探针来源，并自动统计每个出口的持续停留时长。
- **90 秒往返抖动折叠**：短时间内在节点间来回切换（`A → B → A`）时自动折叠为“出口不稳定”分组，展开即可逐条核查，避免刷屏淹没主历史。
- **全文检索与 CSV 导出**：支持按国家、中文/英文城市、IP 或 ASN 即时过滤（`⌘F`），支持单条删除或一键拷贝为标准 CSV。

<p align="center">
  <img src="docs/assets/screenshots/history.png" width="760" alt="Prism 出口历史页：展示跨地区切换时间线与右侧常驻详情栏" />
</p>

---

### 5. 自适应探测、地区守护与严密的稳定性保障

- **5 档检测灵敏度 + 低电量降频**：支持在 2–12 秒之间调节稳定期探测节奏，开启低电量模式时自动降频省电；监听到 `NWPath`、系统代理配置变更、唤醒或候选地址出现时，短暂切换至 `0.100–0.500 s` 确认节拍，平时安静低耗，切换瞬间敏捷响应。
- **防误报与防抖机制**：
  - 海外探针单次请求超时 3 秒并复用 TLS 会话（60 秒轮换兜底，路由变更立即废弃旧连接），避免短促波动引发假切换；
  - IPv6 瞬时缺失或 IPv4 单族超时退化至同机 IPv6 时，自动保持当前出口稳定，不误记历史或弹窗打扰；
  - 新出口连续两轮确认后才更新主界面，再稳定 3 秒才写入历史记录。
- **期望地区守护**：填入允许的 ISO 国家代码（如 `JP, SG`），当确认出口离开目标地区时发出系统提醒并在菜单栏图标上显示红色角标警示。
- **外观与无障碍**：支持跟随系统 / 浅色 / 深色外观与 6 套自适应强调色，完整支持中英文、键盘导航、Reduce Motion 与 VoiceOver。

<p align="center">
  <img src="docs/assets/screenshots/settings-general.png" width="640" alt="Prism 通用设置页：检测灵敏度、定期资料校验与地区守护" />
</p>

---

## 快速开始

### 系统要求

- macOS 14 Sonoma 或更高版本（Apple Silicon / Intel）
- 从源码构建需安装支持 Swift 6 与 macOS 14 SDK 的完整 Xcode

### 安装与交互

将签名后的 `Prism.app` 放入 `/Applications` 后启动（应用以纯菜单栏模式运行，不占用 Dock 空间）：

```bash
open /Applications/Prism.app
```

| 操作方式 | 效果 |
| --- | --- |
| **左键点击菜单栏图标** | 展开弹窗；再次点击同一图标或点击外部收起 |
| **右键菜单栏图标** | 查看出口摘要、复制公网/国内 IP、刷新、打开详细信息、历史或设置 |
| **点击任意 IP 所在行** | 一键复制对应 IPv4 / IPv6 地址 |
| **全局快捷键（可选）** | 在设置中绑定 `⌥⌘P` 等快捷键，在任意应用中呼出面板 |

### 窗口快捷键

| 快捷键 | 操作 | 快捷键 | 操作 |
| --- | --- | --- | --- |
| `⌘R` | 手动刷新出口信息 | `⌘,` | 打开设置窗口 |
| `⌘O` | 打开详细信息（概览） | `⌘F` | 在历史页聚焦搜索 |
| `⌘T` | 打开光学分光台（网络测试） | `⌘W` / `⌘Q` | 关闭当前窗口 / 退出 Prism |

---

## 检测机制与隐私边界

### 本地优先的归属地架构

1. **毫秒级国家兜底**：出口 IP 确认后，优先命中本机最近 30 天内同一 IP 的成功记录；未命中则查询随应用内置的 **DB-IP Country Lite** 离线索引（约 7.73 MiB，纯二分查找、零网络请求），即使在线 GeoIP 全部超时也能秒级显示正确国家。
2. **后台异步丰富**：随后以 1.5 秒超时在后台并发/熔断查询在线 GeoIP（并自动本地化为中文城市名）与尽力而为的风险分类，任何元数据超时都不会把正常出口标记为异常。
3. **本机留存原则**：出口历史（最多 500 条）、最近 256 个 IP 的成功归属地与隐私分类仅保存在当前 Mac 的应用沙盒容器内；国内出口 IPv4 仅驻留运行内存。

### 外部服务清单

Prism 仅在必要时直接向以下公开端点发起请求，无任何自建中继服务器：

| 用途 | 外部端点 | 说明 |
| --- | --- | --- |
| 公网出口探测 | `api.ipify.org`、`api6.ipify.org` | 并发观测 IPv4 与 IPv6，单次超时 3 秒 |
| 国内独立探测与回退 | `myip.ipip.net/json` | 独立识别中国大陆端出口；海外两轮确认失败时提供主出口回退 |
| 地理位置与运营商 | `ipwho.is`、`ip.guide`、`api.ip.sb/geoip/{ip}`、`ipip.net` | 按健康度与冷却状态调度，单次超时 1.5 秒 |
| 代理/数据中心分类 | `ipapi.is` | 对新确认的出口执行尽力而为的风险分类 |
| 网络响应测试 | `www.baidu.com`、`www.google.com`、`gemini.google.com`、`chatgpt.com` | 仅在用户点击开始测试时请求小型路径，收到响应头即停 |
| WebRTC ICE 采集 | `stun.cloudflare.com:3478`、`stun.l.google.com:19302` | 仅在用户主动网络测试时采集自身 WebKit ICE 候选 |

### 更新内置离线国家库

内置数据基于 [DB-IP Country Lite](https://db-ip.com/db/download/ip-to-country-lite)（当前随包版本为 `2026-11`），来源与 SHA-256 记录于 `Prism/Resources/GeoIP/country-dbip.source.json`。开发者可通过脚本更新：

```bash
python3 scripts/build-country-database.py YYYY-MM
# 或从本地压缩包离线生成：
python3 scripts/build-country-database.py YYYY-MM --source /path/to/dbip-country-lite-YYYY-MM.csv.gz
```

---

## 开发、测试与发布

### 从源码构建与运行测试

```bash
# 构建 Debug/Release 工程
xcodebuild -project Prism.xcodeproj -scheme Prism -destination 'platform=macOS,arch=arm64' clean build

# 运行单元测试（仅测试宿主关闭 Hardened Runtime 以加载临时签名 XCTest）
xcodebuild -project Prism.xcodeproj -scheme Prism -destination 'platform=macOS,arch=arm64' ENABLE_HARDENED_RUNTIME=NO test
```

### 一键发布与安装

项目提供原子化发布脚本，自动递增 `Prism.xcodeproj/project.pbxproj` 中的版本号、运行全量单元测试、生成并校验签名 Release 构建，并在确认启动成功后替换 `/Applications/Prism.app`：

```bash
./scripts/release.sh small   # 补丁版本 +0.0.1（逢 9 进位）
./scripts/release.sh major   # 主版本 +1.0.0
```

> 若新装 Xcode 尚未完成许可确认，请先运行 `sudo xcodebuild -license` 与 `sudo xcodebuild -runFirstLaunch`。

### 项目结构

```text
Prism/App          应用入口、生命周期与依赖组装
Prism/Models       网络状态、路由语义、历史与设置模型
Prism/Services     出口探测、稳定器、刷新调度、GeoIP、测速与 WebRTC 服务
Prism/Persistence  本地历史存储、归属地缓存与偏好设置
Prism/StatusBar    菜单栏渲染、图标工厂与 Popover 宿主
Prism/Views        概览、光学分光台、历史、诊断与设置界面
PrismTests         单元测试套件
PrismUITests       UI 自动化与视觉回归测试
scripts            版本发布、离线国家库与国旗资源构建脚本
```

---

## 常见问题

<details>
<summary><strong>为什么启动后 Dock 栏没有 Prism 图标？</strong></summary>

Prism 以 macOS 菜单栏辅助应用（`accessory`）形态运行，请查看屏幕顶部菜单栏的国旗或国家代码标签；再次从启动台或访达打开 Prism 可直接唤出详细信息窗口。

</details>

<details>
<summary><strong>为什么海外节点明明通畅，但国内出口 IPv4 却显示海外地址？</strong></summary>

国内出口行反映的是中国大陆端点实际收到的请求来源。规则分流代理通常会让国内域名直连，显示本地宽带 IP；若系统开启了全局代理或全隧道 VPN，国内端点也会看到代理出口，Prism 会据此提示“国内流量可能仍走代理”。

</details>

<details>
<summary><strong>为什么有时看到的是“历史缓存”或“离线国家库”，且没有城市/运营商？</strong></summary>

Prism 优先保证出口国家与 IP 的即时准确展示。若当前处于弱网或第三方 GeoIP 服务触发限流冷却，Prism 会先使用同 IP 缓存或离线国家库呈现国家与网络状态，并在后台按 `5s → 15s → 30s` 退避补全城市和运营商信息，具体服务健康度可在「诊断」标签页查看。

</details>

<details>
<summary><strong>为什么本地调试构建无法开启“登录时启动”？</strong></summary>

macOS `SMAppService` 要求应用已完成正式签名并位于 `/Applications` 等受支持目录。请运行 `./scripts/release.sh small` 完成安装后再验证登录启动。

</details>

---

## 第三方资源与许可说明

- **离线国家库**：转换自 [DB-IP Country Lite](https://db-ip.com/db/download/ip-to-country-lite)，采用 [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) 许可（IP Geolocation by DB-IP），许可副本见 `Prism/Resources/GeoIP/DB-IP-LICENSE.txt`。
- **圆形国旗**：来自 [Circle Flags](https://github.com/HatScripts/circle-flags)（提交 `379588b5da95`，MIT 许可），用于双联胶囊与兜底样式，见 `Prism/Resources/CircleFlags/LICENSE.circle-flags.md`。
- **卡通国旗**：基于 [OpenMoji](https://github.com/hfg-gmuend/openmoji) 17.0.0（CC BY-SA 4.0 许可）并补充旗杆与阴影，见 `Prism/Resources/CartoonFlags/LICENSE.openmoji.txt`。
- **圆角国旗**：来自 [FlagKit](https://github.com/madebybowtie/FlagKit)（提交 `f12111d91902`，MIT 许可），见 `Prism/Resources/FlagKitFlags/LICENSE.flagkit.txt`。
- **方形国旗**：来自 [flag-icons](https://github.com/lipis/flag-icons) 7.2.3（MIT 许可），由 `scripts/rasterize-flags.swift` 预栅格化随应用打包，见 `Prism/Resources/SquareFlags/LICENSE.flag-icons.txt`。
- **站点品牌图标**：百度、Google、Gemini 与 OpenAI 图标仅用于在测速界面标识对应站点，来源记录见 [网络测试图标来源](docs/assets/network-test-icons.md)，商标权利归各自权利人所有。
