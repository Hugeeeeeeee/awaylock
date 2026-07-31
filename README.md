<div align="center">

# 🔒 AwayLock

### *Your Mac locks itself when you step away. Automatically.*

**Tired of forgetting to lock your screen when you grab coffee?**
**AwayLock watches your smartwatch's Bluetooth signal and locks your Mac the moment you leave your desk — in under 5 seconds.**

[中文文档 🇨🇳](README.zh.md) · [Why](#🤔-why-awaylock) · [Features](#✨-features) · [Quick Start](#🚀-quick-start) · [How It Works](#🧠-how-it-works) · [Roadmap](#🗺️-roadmap) · [License](#📄-license)

`macOS` `Swift` `CoreBluetooth` `BLE` `Security`

[![macOS](https://img.shields.io/badge/macOS-10.13+-lightgrey?logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Swift](https://img.shields.io/badge/Swift-5.7+-orange?logo=swift&logoColor=white)](https://swift.org/)
[![License](https://img.shields.io/badge/license-MIT-blue.svg)](LICENSE)
[![PRs Welcome](https://img.shields.io/badge/PRs-welcome-brightgreen.svg)](https://github.com/Hugeee/awaylock/pulls)
[![Made with ❤️](https://img.shields.io/badge/made%20with-%E2%9D%A4%EF%B8%8F-red)](https://github.com/Hugeee/awaylock)

</div>

> **💡 Like AwayLock? Hit the ⭐ button in the top right — it takes one second and helps others find this project!**

---

## 🤔 Why AwayLock?

You know the feeling — you're halfway to the coffee machine, and suddenly you remember: *"Did I lock my screen?"*

**Spoiler: you didn't.** 🙈

AwayLock removes that anxiety forever. Your smartwatch *is* the proximity sensor:

- 🚶 **Stand up and walk away** → screen locks in **~5 seconds**. Zero effort.
- 🔒 **No auto-unlock** → nobody can sneak in after you leave.
- 🪶 **One file, zero install weight** → no app store, no background daemons, no bloat.

**It's the "set and forget" screen lock you always wanted.**

## ✨ Features

| | Feature | Description |
|---|---|---|
| 🚪 | **Auto-lock on walk-away** | Step away → screen locks in ~5s |
| 💚 | **Heart Rate mode** | Uses HR broadcast (Huawei GT 4, chest straps) for smart presence detection |
| 🔵 | **Any BLE mode** | Works with *any* Bluetooth device — phones, earphones, tags |
| 🔌 | **Disconnect lock** | Locks when the BLE connection drops |
| 🔁 | **Re-lock protection** | Keeps scanning after lock; re-locks if you reconnect and leave again |
| 📊 | **Live status bar** | Real-time HR, signal bars, distance estimate |
| 📈 | **Block chart** | Heart rate trend printed every 10 readings |
| 🛡️ | **No auto-unlock** | Security-first: screen stays locked until *you* unlock it |
| 📦 | **Zero dependencies** | One Swift file. No frameworks, no pods, no app store |

---

## 🌍 Supported Devices

**💚 HR mode** *(auto-detect, no filter needed)* — any device broadcasting the **Heart Rate service (UUID `180D`)**:

- ⌚ **Huawei Watch GT 4** (enable *Heart Rate Broadcast* in settings)
- ⌚ Huawei Watch Fit / Watch GT series
- 💓 BLE chest straps (Polar, Wahoo, etc.)
- 💓 BLE armbands & fitness bands

**🔵 Any BLE mode** *(with a name filter)* — literally any Bluetooth LE device:

- 📱 iPhone / Android phones
- 🎧 AirPods & Bluetooth earphones
- 🏷️ Bluetooth trackers (AirTag, Tile)
- ⌚ Any smartwatch

> If it speaks Bluetooth Low Energy, AwayLock can track it. 🎯

---

## 🚀 Quick Start

### Install

```bash
git clone https://github.com/Hugeee/awaylock.git
cd awaylock
make
```

### Use

```bash
# 💚 HR mode — auto-detects heart rate devices
./awaylock

# 🔵 Any BLE — filter by device name
./awaylock HUAWEI
./awaylock "AirPods Pro"
```

### In action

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

*Walk away → lock screen in ~5 seconds. Walk back → nothing (no auto-unlock, by design).*

---

## 🧠 How It Works

```
┌────────────────────────────────────────────┐
│                AwayLock                     │
│  ┌──────────────────────────────────────┐  │
│  │      CBCentralManager (BLE)          │  │
│  │  Scan → Discover → Connect → Watch   │  │
│  └──────────────────┬───────────────────┘  │
│                     ▼                      │
│  ┌──────────────────────────────────────┐  │
│  │          State Machine               │  │
│  │   Scanning → Connecting → Monitoring │  │
│  │                ↓                     │  │
│  │              Locked                  │  │
│  └──────────────────┬───────────────────┘  │
│                     ▼                      │
│  ┌──────────────────────────────────────┐  │
│  │        Lock Triggers (parallel)      │  │
│  │  ┌────────┐ ┌─────────┐ ┌────────┐  │  │
│  │  │No HR   │ │Weak RSSI│ │Disconn │  │  │
│  │  │  5s    │ │  < -60  │ │   5s   │  │  │
│  │  └────────┘ └─────────┘ └────────┘  │  │
│  └──────────────────┬───────────────────┘  │
│                     ▼                      │
│  ┌──────────────────────────────────────┐  │
│  │      Lock Action (3-tier)            │  │
│  │  SACLockScreen → CGSession → Apple  │  │
│  │  Script                              │  │
│  └──────────────────────────────────────┘  │
└────────────────────────────────────────────┘
```

### Lock Triggers

| Trigger | Condition | Timeout |
|---------|-----------|---------|
| 💔 **No HR** | Heart rate data stops (HR mode) | 5s |
| 📡 **Weak RSSI** | Smoothed signal < -60 dBm | 5s |
| 🔌 **Disconnect** | BLE connection drops | 5s |

All three run in parallel — **whichever fires first locks the screen**.

### Why RSSI?

Bluetooth RSSI (signal strength) is the simplest proxy for "how far is my watch". We smooth it over 5 samples and lock when it drops below `-60 dBm`. It's not perfect (walls attenuate signal), but it's dead-simple and reliable in practice.

---

## ⚙️ Configuration

All tunables are constants at the top of `awaylock.swift`:

| Constant | Default | Meaning |
|----------|---------|---------|
| `discTimeout` | `5.0` | No-HR / disconnect timeout (seconds) |
| `proximityDelay` | `5.0` | How long RSSI must stay weak before locking |
| `proxThreshold` | `-60` | RSSI lock threshold (smoothed, 5 samples) |
| `chartWidth` | `40` | Data points in the block chart |

```bash
# Edit, then rebuild
make
```

---

## 🩹 Troubleshooting

<details>
<summary><b>No device found</b></summary>

- **HR mode:** Make sure your device broadcasts the Heart Rate service (UUID `180D`). On Huawei Watch GT 4: Settings → Heart rate → Heart rate broadcast → ON.
- **Any BLE mode:** Try a shorter name keyword, or run `./awaylock` with no filter to see what's discoverable.
- Confirm Bluetooth is on — you should see `✅ 蓝牙已就绪` on launch.

</details>

<details>
<summary><b>Frequent false locks</b></summary>

- Increase `discTimeout` (e.g. `10.0`) if HR data is intermittent.
- Raise `proxThreshold` (e.g. `-50`) if the watch stays on your wrist but signal fluctuates.
- Increase `proximityDelay` (e.g. `10.0`) to tolerate signal noise.

</details>

<details>
<summary><b>Permissions</b></summary>

**None needed beyond Bluetooth.** No Accessibility permission, no Full Disk Access. macOS grants Bluetooth automatically. (Unlike auto-unlock tools that need Accessibility.)

</details>

---

## 🔍 Why not BLEUnlock?

| | BLEUnlock | **AwayLock** |
|---|---|---|
| 🎯 Focus | General BLE presence | **HR-based presence + BLE** |
| 🖥️ Form | Menu bar app (Xcode) | **Single Swift file** |
| 🔓 Auto-unlock | ✅ | ❌ *(security-first)* |
| 📦 Deploy | Download .app | `make && ./awaylock` |
| 🔒 Lock method | SACLockScreenImmediate | SACLockScreenImmediate *(same)* |

AwayLock is **10× simpler**: one file, no GUI, no Keychain, no Accessibility. Just compile and go.

---

## 🤝 Contributing

Pull requests welcome! Ideas we'd love:

- `--any` flag to force any-BLE scanning without a filter
- `--interval` / `--threshold` CLI options (no recompile)
- System tray / menu bar variant
- Localization of runtime messages

---

## ⭐ Support AwayLock

If AwayLock saved you from one awkward "I left my screen unlocked" moment, here's how to give back:

<div align="center">

### ⭐ **Star this repository** — it's free and helps others find it
### 🐛 **Report a bug** — if something feels off, [open an issue](https://github.com/Hugeee/awaylock/issues)
### 🚀 **Contribute** — check out the [roadmap](#-roadmap) below and send a PR
### ☕ **Share it** — tell your team / post on X, Reddit, or your blog

</div>

---

## 🗺️ Roadmap

- [x] HR mode (Heart Rate service, UUID `180D`)
- [x] Any-BLE mode (name-filtered RSSI tracking)
- [x] 3-tier lock fallback (SACLockScreenImmediate → CGSession → osascript)
- [x] Multi-language docs (EN / 中文)
- [ ] `--any` flag (scan all BLE without a name filter)
- [ ] `--interval` / `--threshold` CLI options (no recompile)
- [ ] Menu bar variant
- [ ] Homebrew tap (`brew install awaylock`)

---

## 📄 License

[MIT](LICENSE) — free for personal and commercial use.

---

## 🙏 Acknowledgements

- [BLEUnlock](https://github.com/ts1/BLEUnlock) — inspiration for `SACLockScreenImmediate` and any-BLE scanning
- The macOS CoreBluetooth team — for a beautifully simple API
- **You** — for reading this far. Now go star the repo! ⭐
