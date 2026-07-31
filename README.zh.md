<div align="center">

# 🔒 AwayLock

### *离座自动锁屏，就这么简单。*

**经常忘锁屏就去泡咖啡？**
**AwayLock 通过手表蓝牙信号感知你的存在，你刚离开座位，5 秒内屏幕自动锁定。**

[English 🇬🇧](README.md) · [为什么](#🤔-为什么用-awaylock) · [功能](#✨-功能) · [快速开始](#🚀-快速开始) · [工作原理](#🧠-工作原理) · [路线图](#🗺️-路线图) · [许可证](#📄-许可证)

`macOS` `Swift` `CoreBluetooth` `BLE` `Security`

[![macOS](https://img.shields.io/badge/macOS-10.13+-lightgrey?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.7+-orange?logo=swift&logoColor=white)](https://swift.org/)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](https://github.com/Hugeee/awaylock/pulls)
[![Made with ❤️](https://img.shields.io/badge/made%20with-%E2%9D%A4%EF%B8%8F-red)](https://github.com/Hugeee/awaylock)

</div>

> **💡 喜欢 AwayLock？点一下右上角的 ⭐ —— 一秒时间，帮更多人发现这个项目！**

---

## 🤔 为什么用 AwayLock？

你有过这种经历吗？走到咖啡机前，突然想起：*"我刚才锁屏了吗？"*

**答案是：没有。** 🙈

AwayLock 让你永远告别这种焦虑。你的智能手表就是**人体感应器**：

- 🚶 **起身离开** → 约 **5 秒**自动锁屏。零操作。
- 🔒 **纯锁不自动解锁** → 离开后没人能偷偷溜进来。
- 🪶 **单文件零负担** → 无应用商店、无后台守护进程、无臃肿安装。

**这就是你一直想要的「设好就忘」的屏幕锁。**

## ✨ 功能

| | 功能 | 说明 |
|---|---|---|
| 🚪 | **离座自动锁屏** | 离开座位 → 约 5 秒内锁定 |
| 💚 | **心率模式** | 使用心率广播（华为 GT 4、心率胸带等）智能判断 |
| 🔵 | **通用 BLE 模式** | 支持**任何**蓝牙设备 — 手机、耳机、标签 |
| 🔌 | **断线锁屏** | 蓝牙连接断开自动锁定 |
| 🔁 | **锁后持续防护** | 锁屏后保持扫描，重新连接后又离开会再次锁定 |
| 📊 | **实时状态栏** | 心率、信号强度、距离估算实时显示 |
| 📈 | **柱状图** | 每 10 条心率打印一次趋势图 |
| 🛡️ | **纯锁不自动解锁** | 安全第一：屏幕保持锁定，直到**你**亲自解锁 |
| 📦 | **零依赖** | 一个 Swift 文件。无框架、无 Pod、无应用商店 |

---

## 🌍 支持的设备

**💚 心率模式** *（自动发现，无需过滤）* — 任何支持**心率服务（UUID `180D`）**的设备：

- ⌚ **华为 Watch GT 4**（设置 → 心率 → 心率广播 → 开启）
- ⌚ 华为 Watch Fit / GT 系列
- 💓 BLE 心率胸带（Polar、Wahoo 等）
- 💓 BLE 心率臂带、运动手环

**🔵 通用 BLE 模式** *（需设备名过滤）* — 任何蓝牙低功耗设备：

- 📱 iPhone / Android 手机
- 🎧 AirPods 及蓝牙耳机
- 🏷️ 蓝牙追踪器（AirTag、Tile）
- ⌚ 任意智能手表

> 只要是蓝牙低功耗设备，AwayLock 就能追踪。🎯

---

## 🚀 快速开始

### 安装

```bash
git clone https://github.com/Hugeee/awaylock.git
cd awaylock
make
```

### 使用

```bash
# 💚 心率模式 — 自动发现心率设备
./awaylock

# 🔵 通用 BLE — 按设备名过滤
./awaylock HUAWEI
./awaylock "AirPods Pro"
```

### 效果演示

```
╔═══════════════════════════════════════════════╗
║              🔒 AwayLock / 离座锁屏            ║
║     ⏱ No HR: 5s | Disc: 5s | Dist: 5s      ║
║     📡 Lock when RSSI < -60                   ║
╚═══════════════════════════════════════════════╝
[09:19:37] ✅ 蓝牙已就绪
[09:19:37] 📡 扫描中
💚 72 bpm  [55–142]  📶■■■□~1m -52
```

*离开座位 → 约 5 秒自动锁屏。走回来 → 不自动解锁（安全设计）。*

---

## 🧠 工作原理

```
┌────────────────────────────────────────────┐
│                AwayLock                     │
│  ┌──────────────────────────────────────┐  │
│  │      CBCentralManager (蓝牙)         │  │
│  │  扫描 → 发现 → 连接 → 监控           │  │
│  └──────────────────┬───────────────────┘  │
│                     ▼                      │
│  ┌──────────────────────────────────────┐  │
│  │            状态机                    │  │
│  │  扫描中 → 连接中 → 监控中             │  │
│  │                ↓                     │  │
│  │              已锁屏                  │  │
│  └──────────────────┬───────────────────┘  │
│                     ▼                      │
│  ┌──────────────────────────────────────┐  │
│  │       锁屏触发器（并行运行）           │  │
│  │  ┌────────┐ ┌─────────┐ ┌────────┐  │  │
│  │  │无心率  │ │信号弱   │ │断线    │  │  │
│  │  │  5s    │ │  < -60  │ │   5s   │  │  │
│  │  └────────┘ └─────────┘ └────────┘  │  │
│  └──────────────────┬───────────────────┘  │
│                     ▼                      │
│  ┌──────────────────────────────────────┐  │
│  │     锁屏方式（三级回退）               │  │
│  │  SACLockScreen → CGSession → Apple  │  │
│  │  Script                              │  │
│  └──────────────────────────────────────┘  │
└────────────────────────────────────────────┘
```

### 锁屏触发条件

| 触发器 | 条件 | 超时 |
|---------|------|------|
| 💔 **无心率** | 心率数据停止（心率模式） | 5s |
| 📡 **信号弱** | 平滑信号 < -60 dBm | 5s |
| 🔌 **断线** | 蓝牙连接断开 | 5s |

三个触发器并行运行 — **谁先触发谁锁屏**。

### 为什么用 RSSI？

蓝牙信号强度（RSSI）是判断「手表离我多远」最简单的代理指标。我们对 5 个样本做平滑处理，低于 `-60 dBm` 即锁定。虽然不完美（墙壁会衰减信号），但实现简单、实际可靠。

---

## ⚙️ 配置参数

所有可调参数都是 `awaylock.swift` 顶部的常量：

| 常量 | 默认值 | 含义 |
|------|--------|------|
| `discTimeout` | `5.0` | 无心率 / 断线超时（秒） |
| `proximityDelay` | `5.0` | 信号弱持续多久后锁定 |
| `proxThreshold` | `-60` | RSSI 锁屏阈值（5 样本平滑） |
| `chartWidth` | `40` | 柱状图显示的数据点数 |

```bash
# 修改后重新编译
make
```

---

## 🩹 常见问题

<details>
<summary><b>找不到设备</b></summary>

- **心率模式：** 确认设备支持心率服务（UUID `180D`）。华为 Watch GT 4 需在设置中开启心率广播。
- **通用模式：** 尝试更短的设备名关键词，或先用 `./awaylock`（无过滤）看看能发现什么。
- 确认蓝牙已开启 — 启动时应有 `✅ 蓝牙已就绪` 提示。

</details>

<details>
<summary><b>频繁误锁</b></summary>

- 增大 `discTimeout`（如 `10.0`）如果心率数据不稳定。
- 提高 `proxThreshold`（如 `-50`）如果手表在手腕上但信号波动。
- 增大 `proximityDelay`（如 `10.0`）以容忍信号噪声。

</details>

<details>
<summary><b>权限问题</b></summary>

**除蓝牙外无需任何权限。** 无需辅助功能（Accessibility）权限，无需完全磁盘访问。macOS 自动授予蓝牙权限。（不同于需要辅助功能的自动解锁工具。）

</details>

---

## 🔍 为什么不用 BLEUnlock？

| | BLEUnlock | **AwayLock** |
|---|---|---|
| 🎯 定位 | 通用 BLE 存在感知 | **心率感知 + BLE** |
| 🖥️ 形态 | 菜单栏应用（Xcode 工程） | **单个 Swift 文件** |
| 🔓 自动解锁 | ✅ | ❌ *（安全优先）* |
| 📦 部署 | 下载 .app | `make && ./awaylock` |
| 🔒 锁屏方式 | SACLockScreenImmediate | SACLockScreenImmediate *（相同）* |

AwayLock **简单 10 倍**：一个文件、无 GUI、无 Keychain、无辅助功能权限。编译即用。

---

## 🤝 参与贡献

欢迎提交 Pull Request！我们期待的想法：

- `--any` 参数：无需过滤强制扫描所有 BLE 设备
- `--interval` / `--threshold` 命令行选项（免重新编译）
- 菜单栏版本
- 运行时提示信息的本地化

---

## ⭐ 支持 AwayLock

如果 AwayLock 帮你避免了一次「忘锁屏」的尴尬，可以这样回报：

<div align="center">

### ⭐ **给仓库点个 Star** — 免费，帮更多人发现它
### 🐛 **报告 Bug** — 发现异常，[提一个 issue](https://github.com/Hugeee/awaylock/issues)
### 🚀 **参与贡献** — 看看下方的[路线图](#🗺️-路线图)，发个 PR
### ☕ **分享出去** — 推荐给同事 / 发到 X、Reddit 或博客

</div>

---

## 🗺️ 路线图

- [x] 心率模式（心率服务，UUID `180D`）
- [x] 通用 BLE 模式（按名称过滤的 RSSI 追踪）
- [x] 三级锁屏回退（SACLockScreenImmediate → CGSession → osascript）
- [x] 多语言文档（EN / 中文）
- [ ] `--any` 参数（无需名称过滤扫描所有 BLE 设备）
- [ ] `--interval` / `--threshold` 命令行选项（免重新编译）
- [ ] 菜单栏版本
- [ ] Homebrew tap（`brew install awaylock`）

---

## 📄 许可证

[MIT](LICENSE) — 免费用于个人和商业用途。

---

## 🙏 致谢

- [BLEUnlock](https://github.com/ts1/BLEUnlock) — 参考了 `SACLockScreenImmediate` 和任意 BLE 扫描思路
- macOS CoreBluetooth 团队 — 一个简洁优雅的 API
- **你** — 读到这里了。现在去给仓库点个 star 吧！⭐
