<p align="center">
  <a href="README.md">简体中文</a> · <b>English</b> · <a href="README.ja.md">日本語</a>
</p>

# Liangshan Card RPG (梁山聚义)

A **100% original, MIT open-source** full-stack 2.5D (HD-2D) auto turn-based card RPG inspired by the classical Chinese novel *Water Margin* (*Shuihu Zhuan*), featuring a **distributed Golang backend**, a **Godot 4.7.2 cross-platform (Android / PC) 2.5D client**, and **role-isolated GM & DevOps Release web platforms**.

## Repository Structure

| Directory | Tech Stack | Highlights |
| :--- | :--- | :--- |
| `card-game-server/` | Go 1.22 + Protobuf + MySQL + Redis | Single-process `allinone` & 4-node distributed deployment (`login`/`gate`/`game`/`cross`), per-UID `PlayerActor` concurrency, **Atomic Effect Pipeline** auto turn-based combat engine, 10-slot equipment/affix/3&6-piece sets, R→SR→SSR progression for all heroes, 8 pluggable modules with live `FeatureGate` toggles, zero-downtime config hot-reload |
| `card-game-client/` | Godot 4.7.2 (GDScript) | Android + PC adaptive (`1280×720`), 3D Song-dynasty 2.5D main town (`song_town.glb`) with interactive NPCs & live 3D Arena board, HD-2D 5vN battle replay (1x/2x/Skip + 4 VFX templates), zero-dependency pure GDScript Protobuf, remote `AssetManager` hot-patching, `zh_CN`/`ja_JP`/`en_US` i18n |
| `card-game-ops/` | Go 1.22 stdlib (zero third-party deps) | Strictly isolated **Designer GM Panel (`:9090`)** (live JSON config hot-reload with auto-rollback & module toggles) and **DevOps Release Panel (`:9091`)** (multi-node health probe, SHA256 package distribution, whitelisted `deploy-agent` deploy/reload/rollback) |

## Quick Start

### 1. Start the Game Backend (zero-dependency `allinone` mode)
```bash
cd card-game-server
go run ./cmd/allinone
```

### 2. Start Designer GM Panel (`:9090`) & DevOps Release Panel (`:9091`)
```bash
cd card-game-ops
go run ./cmd/gm-panel -addr :9090 -configs ../card-game-server/configs -admin-url http://127.0.0.1:8080
go run ./cmd/release-panel -addr :9091
```

### 3. Run the Godot 4.7.2 Client
Open `card-game-client/project.godot` in Godot 4.7.2 and press `F5` (supports both offline demo mode and live connection to the local Go backend).

## Open-Source & Compliance
- All source code is written from scratch under the **MIT License**.
- *Water Margin* characters are public-domain classical literature; sample hero portraits and UI art in `card-game-client/assets/art/` are AI-assisted placeholder/demo assets.
