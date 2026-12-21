<p align="center">
  <a href="README.md">简体中文</a> · <b>English</b> · <a href="README.ja.md">日本語</a>
</p>

<h1 align="center">Liangshan Card RPG（梁山聚义）</h1>

<p align="center">
  A <b>100% original, MIT open-source</b> full-stack 2.5D (HD-2D) auto turn-based card RPG inspired by <i>Water Margin</i><br/>
  <b>Distributed Go Game Server</b> · <b>Godot 4.7 (PC / Android) Client</b> · <b>Physically Isolated GM &amp; Release Ops Panels</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Go-1.22+-00ADD8?style=flat-square&logo=go&logoColor=white" alt="Go 1.22+" />
  <img src="https://img.shields.io/badge/Godot-4.7.2-478CBF?style=flat-square&logo=godotengine&logoColor=white" alt="Godot 4.7.2" />
  <img src="https://img.shields.io/badge/Protocol-WebSocket%20%2B%20Protobuf-10B981?style=flat-square" alt="WebSocket + Protobuf" />
  <img src="https://img.shields.io/badge/Go%20Tests-27%2F27%20-race%20PASS-22C55E?style=flat-square" alt="Go Race Tests" />
  <img src="https://img.shields.io/badge/Client%20Checks-3249%20PASS-22C55E?style=flat-square" alt="Client Checks" />
  <img src="https://img.shields.io/badge/License-MIT-F59E0B?style=flat-square" alt="MIT License" />
</p>

---

## System Architecture

<p align="center">
  <img src="docs/images/architecture.jpg" alt="Go Distributed Game Server Architecture" width="96%" />
</p>

## Live In-Game Previews

| 2.5D Turn-Based Battle Arena (5vN Skeletal Combat & HUD) | Song-Dynasty Town Lobby (NPCs & Live Arena Board) |
| :---: | :---: |
| <img src="docs/images/battle_25d.png" alt="2.5D Battle Arena" /> | <img src="docs/images/lobby_town.png" alt="Song Dynasty Town Lobby" /> |

| 2.5D Drag-and-Drop Formation & Real-Time Hero Bonds | 30-Floor Heavenly Star Tower (Bosses, Sweep & Ranking) |
| :---: | :---: |
| <img src="docs/images/formation_drag.png" alt="Immersive 2.5D Drag-and-Drop Formation with Hero Bonds" /> | <img src="docs/images/tower_pagoda.png" alt="30-Floor Heavenly Star Martial Pagoda" /> |

---

## Monorepo Layout

| Directory | Stack | Responsibilities |
| :--- | :--- | :--- |
| [`card-game-server/`](card-game-server/) | Go 1.22 · Protobuf · MySQL · Redis | Distributed backend (`login`, `gate`, `game`, `cross`) + single-binary `allinone` local runner |
| [`card-game-client/`](card-game-client/) | Godot 4.7.2 (Pure GDScript) | PC &amp; Android client, zero-dependency Protobuf codec, 2.5D skeletal battle, zh/en/ja i18n |
| [`card-game-ops/`](card-game-ops/) | Go 1.22 stdlib (Zero 3rd-party deps) | Physically separated **Designer GM Panel (`:9090`)**, **DevOps Release Panel (`:9091`)**, and **`deploy-agent`** |
| [`docs/`](docs/) | Markdown · Architecture Diagrams | i18n roadmap, architecture diagrams, and design docs |

---

## Backend Architecture (`card-game-server` & `card-game-ops`)

### 1. Distributed Multi-Node Topology + Single-Binary `allinone`
- **Stateless Edge & Auth (`cmd/login` + `cmd/gate`)**: `login` handles HTTP/JSON authentication and session token issuance; stateless `gate` clusters terminate WebSocket connections, handle binary Protobuf framing, heartbeats, and duplicate-login kick-outs for horizontal scale.
- **Sharded Single-Writer Actor Model (`cmd/game`)**: Every player UID maps to a single-writer Actor mailbox so state mutations execute serially without cross-goroutine lock contention or item-duplication races. Verified with **`go test -race` passing across all 27 Go packages**.
- **Cross-Server Service (`cmd/cross`)**: Hosts the weekly Cross-Server World Boss (Lord Fang La), global Top-50 damage rankings, Monday resets, and 7-day expiring titles.
- **Persistence (`internal/repo/sqlredis` & `internal/repo/memory`)**: Production MySQL + Redis write-through caching alongside an in-memory repository for zero-dependency local dev and CI.

### 2. Pure Deterministic Combat Engine — Atomic Effect Pipeline (`pkg/battle`)
- **Pure Integer Deterministic Simulation**: Given a fixed seed and 5vN formations, the server computes an exact, replayable turn-by-turn battle report—eliminating client-side combat tampering.
- **Composable Atomic Effect Pipeline**: 7 built-in pure effect handlers (`DAMAGE`, `HEAL`, `SHIELD`, `LIFESTEAL`, `CLEANSE`, `ADD_RAGE`, `BUFF`) let designers author complex multi-effect hero ultimates purely in JSON with zero engine code changes.
- **Deep RPG Progression**: 10 iconic Liangshan heroes (no-waste R → SR → SSR rarity ascension, 1–5 stars, 3 normal skills + 1 ultimate scaling with rarity/stars), 10 equipment slots (exclusive weapon + 6 armor pieces + 3 accessories with rolled affixes and 3/6-piece set bonuses), and 20-turn timeout resolution.

### 3. 12 Pluggable Modules, Runtime `FeatureGate`, and Zero-Downtime Hot-Reload
- **12 Pluggable Gameplay Modules**: `hero` (progression, formation, Water Margin hero bonds, `+1~+15` equipment enhancement & affix lock/reforge), `campaign`, `tower` (30-floor PVE pagoda, named Boss every 5 floors, daily one-click sweep & server leaderboard), `arena`, `gacha`, `shop`, `battlepass`, `monthlycard`, `crossboss`, `quest` (daily missions & 20/50/80/100 activity chests), `mail` (single/global inbox with live push badges), and `chat` (world chat, system marquee broadcasts & deterministic battle replay archive/sharing).
- **Runtime `FeatureGate`**: Any gameplay module can be toggled off live without redeploying, returning `ERR_MODULE_DISABLED` gracefully.
- **Zero-Downtime JSON Config Hot-Reload**: Config edits are validated atomically before swapping live in-memory snapshots (with automatic rollback on validation error) without dropping active WebSocket sessions.
- **4-Currency Song-Dynasty Economy**: Copper Cash (`gold`), Gold Ingot (`diamond`), Arena Token (`arena_coin`), and Loyalty Crest (`boss_coin`) wired end-to-end across rewards and a 3-tab exchange shop.

### 4. Physically Isolated Ops Control Planes (`card-game-ops`, Pure Go stdlib)
- **Designer GM Panel (`cmd/gm-panel`, `:9090`)**: Web console (mobile + desktop) for live JSON table editing, atomic validation, zero-downtime hot-reloads, backup rollback, `FeatureGate` toggles, **single/all-server mail reward delivery, and live world marquee broadcasts**.
- **DevOps Release Panel (`cmd/release-panel`, `:9091`) + `deploy-agent`**: Separate binary & port for node health probing, SHA256-verified package distribution, and whitelisted rolling node updates/rollbacks.

---

## Frontend Architecture (`card-game-client`)

- **Zero-Dependency Pure GDScript Networking (`scripts/net/`)**: Hand-written Protobuf wire codec (`pb_wire.gd` / `pb_messages.gd`) and resilient WebSocket client supporting both offline Mock demo mode and live Go server mode.
- **HD-2D Skeletal Combat & Interactive 2.5D UI (`scripts/battle/` & `scripts/hero/`)**:
  - High-resolution painterly 2D sprites bound to native Godot `Skeleton2D` rigs (`HeroRig2D`, 9 bones, 8 animation clips) projected into a 2.5D painted Song battle arena with rotating Bagua runic ground auras, delayed-white-bar HP HUDs, gilded shader ultimate cut-ins, and damage-share battle summaries.
  - Full-screen 2.5D drag-and-drop formation editor reusing the live battle stage.
- **Live Asset Hot-Replacement (`AssetManager`)**: All character art, equipment icons, UI frames, and stage backdrops load through a unified key-based registry supporting runtime hot-swapping.
- **Adaptive Audio (`AudioManager`)**: 5 original Song-style pentatonic looping BGMs (Login, Town, Hero/Gear, Cross-Server Boss, Battle) with 0.55s dual-player crossfading + 9 battle/UI SFX over a 6-voice concurrent pool and persistent mute/volume settings.
- **Trilingual Localization (`zh_CN`, `en_US`, `ja_JP`) & Chapter 1 Story**: 696 × 3 localized keys plus an 11-scene *Water Margin* Chapter 1 visual-novel dialogue system with typewriter playback, skip, persistence, and replay.
- **Automated Verification**: **3,249 headless Godot 4.7.2 checks passing with 0 failures** across all 22 frontend milestones.

---

## Quick Start

### 1. Run the Go Backend (Zero External Dependencies)
```bash
cd card-game-server
go run ./cmd/allinone
```
Run backend race tests (with CGO enabled):
```bash
cd card-game-server
go vet ./...
go test -race -count=1 ./...
```

### 2. Run the Isolated GM Panel & Release Panel
```bash
cd card-game-ops
go run ./cmd/gm-panel -addr :9090 -configs ../card-game-server/configs -admin-url http://127.0.0.1:8080
go run ./cmd/release-panel -addr :9091
```

### 3. Run the Godot 4.7.2 Client
1. Open `card-game-client/project.godot` in Godot 4.7.2 and press `F5` (runs immediately in offline demo mode, or switch realm to `http://127.0.0.1:9000` on the login screen to connect to your local Go server).
2. Run the full headless automated client test suite:
```bash
godot --headless --path card-game-client --script res://tests/run_tests.gd
```

---

## License & Attribution
- **Code**: 100% original implementation released under the [MIT License](LICENSE).
- **Open-Source Fonts**: Bundles Google Fonts **Ma Shan Zheng** (`MaShanZheng-Regular.ttf`) and **Noto Serif SC** (`NotoSerifSC.ttf`) under the **SIL Open Font License 1.1**.
- **Theme & Demo Assets**: *Water Margin* characters and classical storylines are in the public domain; art and pentatonic audio assets under `card-game-client/assets/` are original / AI-assisted demo assets.
