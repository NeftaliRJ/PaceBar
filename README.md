<p align="center">
  <img src="assets/icon.png" width="96" height="96" alt="PaceBar Icon" />
</p>

<h1 align="center">PaceBar</h1>

<p align="center">
  <strong>Ultra-lightweight native macOS Menu Bar AI usage meter.</strong><br/>
  Track <code>5h</code> session + <code>7d</code> weekly quotas and real API balances — at <strong>0.0% CPU</strong> and <strong>~38 MB RAM</strong>.
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-black?style=flat-square" />
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5.10%2B-F05138?style=flat-square&logo=swift&logoColor=white" />
  <img alt="RAM" src="https://img.shields.io/badge/RAM-~38%20MB-2ea44f?style=flat-square" />
  <img alt="CPU" src="https://img.shields.io/badge/Idle%20CPU-0.0%25-2ea44f?style=flat-square" />
  <img alt="License" src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" />
</p>

<p align="center">
  <a href="https://portfolio.neftalirj.com/projects/pacebar"><b>Project page and demo</b></a> ·
  <a href="#features">Features</a> ·
  <a href="#quick-start">Quick start</a> ·
  <a href="#how-the-numbers-are-calculated">How it calculates</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="#contributing">Contributing</a>
</p>

---

## Why PaceBar?

AI coding tools limit usage by session and by week, and it is easy to hit a limit in the middle of a task. PaceBar keeps an estimate of what you have left in the menu bar, next to the clock.

Most menu bar utilities ship an embedded Chromium/Electron runtime that eats **200–350 MB of RAM** just to draw a tiny icon.

**PaceBar** is built in **100% native Swift (AppKit + CoreGraphics + lazy SwiftUI)**:

| Metric | PaceBar (Native Swift) | Typical Electron Bar |
| :--- | :--- | :--- |
| **Idle CPU** | **`0.0%`** | `1–4%` |
| **Memory (RSS)** | **`~38 MB`** | `200–350 MB` |
| **Menu Bar Render** | Pure CoreGraphics (`NSImage`) | WebView / Chromium |
| **Popover Lifecycle** | Created on click, released on close | Always resident in RAM |
| **Battery Impact** | 60s timer with 10s macOS coalescing | Frequent JS timers |

---

## Features

- **Dynamic Concentric Menu Bar Icon (`18×18pt`)**:
  - **Outer ring**: current session (`5h` / `24h` / API balance).
  - **Inner ring**: weekly (`7d`) cap for dual-window providers.
  - **Center spark (`✦`)**: monochrome by default, shifts to orange (`≥75%`) or red (`≥90%`) when approaching limits.
- **Dual-Window Clarity (`5h` + `7d`)**: shows both session and weekly bars plus the **effective remaining quota**, which is the lower of the two (`min(5h left, 7d left)`).
- **Local Zero-Auth Log Reader**: reads `~/.claude/projects` and `~/.codex/sessions` directly on your Mac to estimate usage, reset times, and API-equivalent value. Your logs are never uploaded.
- **Daily Spend & Subscription ROI**: tracks estimated daily spend, API-equivalent value vs. your monthly plan (`1.6×` break-even badge), and automatic daily DeepSeek spend (`Hoy: -$X.XX`) using zero extra network calls.
- **Native macOS Bottleneck Alerts (`🔔`) & Launch at Login**: optional `UNUserNotificationCenter` alert at `≥85%` or `<$1.00` balance, plus native `SMAppService` Launch at Login.
- **Live DeepSeek Balance**: connects directly to `https://api.deepseek.com/user/balance` using your API key (from the in-app `🔑` panel or `DEEPSEEK_API_KEY` env var).
- **Zero Dock Clutter**: runs as a native `LSUIElement` accessory app with manual reload (`↻`) and last-updated timestamp.

---

## Quick Start

### Requirements
- macOS 14.0+ (Apple Silicon or Intel)
- Swift 5.10+ (Xcode or Command Line Tools)

### Build & Run
```bash
git clone https://github.com/NeftaliRJ/PaceBar.git
cd PaceBar
./build_and_run.sh
```

This compiles a release binary, bundles `PaceBar.app` (with `AppIcon.icns` and `LSUIElement = true`), and launches it directly in your Menu Bar.

### Interface language
The interface is currently in Spanish. This guide shows the Spanish label with its English meaning where you need it.

---

## How the numbers are calculated

| Provider | Source | What to expect |
| :--- | :--- | :--- |
| **Claude Code** | Token counts in `~/.claude/projects`, last 7 days (up to the 40 most recent files under 25 MB) | **Estimate.** Percentages compare your tokens with fixed budgets calibrated for a Claude Max plan, so they can differ from the official limits, especially on other plans. |
| **Codex** | The latest `rate_limits` entry in `~/.codex/sessions` | Percentages and reset times reported by Codex in its own log. They update after you use Codex. Spend and value are estimates. |
| **DeepSeek** | `https://api.deepseek.com/user/balance` | Your account balance. Today's spend is the drop in balance since PaceBar's first check of the day. |
| **Gemini** | None yet | **Placeholder values.** The row is not connected to a data source. |

- Dollar values are estimates based on prices written in the source code. They are not your bill.
- Until Claude Code logs are found, its row shows sample values. Its bonus list is also fixed in the source code and does not come from your account.
- Data refreshes every 5 minutes, when you press `↻`, and when you open the popover with data older than a minute.

---

## Privacy

- Claude Code and Codex logs are read on your Mac and never uploaded.
- The only network request goes to DeepSeek, and only if you add an API key.
- There is no analytics or telemetry.
- The DeepSeek key is stored in `UserDefaults`, which is **not encrypted**. Use a key you can revoke.

---

## DeepSeek API Balance Setup

1. Click the PaceBar icon in your Menu Bar.
2. Click the key icon (`🔑`) or **`Configurar API key →`** (Set up API key) on the DeepSeek row.
3. Paste your `sk-...` key and click **Guardar** (Save), or export `DEEPSEEK_API_KEY` in the environment that launches the app.

The key is only sent to `https://api.deepseek.com/user/balance`.

---

## Project Structure

```text
PaceBar/
├── Package.swift                  # Swift Package Manager manifest (zero external deps)
├── build_and_run.sh               # Release build + PaceBar.app bundler
├── assets/
│   ├── icon.png                   # 1024x1024 icon
│   └── AppIcon.icns               # macOS bundle icon
├── scripts/
│   └── generate_icon.swift        # Reproducible CoreGraphics icon generator
└── Sources/PaceBar/
    ├── main.swift                 # App entry point
    ├── AppDelegate.swift          # NSStatusItem + lazy NSPopover lifecycle
    ├── StatusBarView.swift        # CoreGraphics concentric ring renderer + SimpleMeterBar
    ├── PopoverView.swift          # Minimalist expanded popover UI
    ├── QuotaStore.swift           # State store + coalesced timer
    ├── Models.swift               # QuotaWindow & ProviderQuota models
    ├── DeepSeekService.swift      # Live DeepSeek balance API client
    ├── LocalUsageService.swift    # Claude Code and Codex log reader
    ├── NotificationService.swift  # Usage and low balance alerts
    └── LaunchAtLoginService.swift # Launch at Login
```

---

## Project page and related apps

See the [PaceBar project page](https://portfolio.neftalirj.com/projects/pacebar) for a video demo and an overview. Other open source Mac apps by the same author:

- [Nido](https://github.com/NeftaliRJ/Nido): run Windows 11 ARM64 in a native Mac window
- [SwissKit](https://github.com/NeftaliRJ/SwissKit): private image and document tools for Mac
- [Action123](https://github.com/NeftaliRJ/action123): screen recorder with automatic zooms and an MCP server

## Contributing

Contributions are welcome! See [CONTRIBUTING.md](CONTRIBUTING.md) for how to add new provider integrations or submit PRs.

## License

MIT — see [LICENSE](LICENSE).
