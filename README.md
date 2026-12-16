<p align="center">
  <b>简体中文</b> · <a href="README.en.md">English</a> · <a href="README.ja.md">日本語</a>
</p>

# 梁山聚义（Liangshan Card RPG）

一套 **100% 原创开源（MIT）** 的《水浒传》题材 2.5D（HD-2D）自动回合制卡牌手游全栈工程，涵盖 **Golang 分布式游戏后端 + Godot 4.7.2 双端（Android/PC）客户端 + 独立策划 GM 平台 & 运维版本发布平台**。

## 仓库结构

| 目录 | 技术栈 | 核心能力 |
| :--- | :--- | :--- |
| `card-game-server/` | Go 1.22 + Protobuf + MySQL + Redis | 单进程 `allinone` & 分布式 4 节点（`login`/`gate`/`game`/`cross`）、PlayerActor 串行防刷、**原子效果管线自动回合制战斗引擎**、10 槽位装备/词条/3&6件套、全员 R→SR→SSR 升品 & 1~5 星、插件化 8 模块 + 线上热开关、无停服数据表热更新 |
| `card-game-client/` | Godot 4.7.2（GDScript） | Android + PC 双端自适应（`1280×720`）、HD-2D 2.5D 5vN 战场播片（1x/2x/跳过 + 4 套技能演出模板）、零依赖纯 GDScript Protobuf、武将待机动作、8 模块完整 UI、线上资源热替换 `AssetManager` |
| `card-game-ops/` | Go 1.22 标准库（零第三方依赖） | **策划 GM 平台（`:9090`）**（表格在线编辑/无停服热更新/失败自动回滚/模块热开关）与 **运维版本发布平台（`:9091`）**（多节点探活、SHA256 发包、目标机 `deploy-agent` 白名单更新/回滚），两套平台权限严格物理隔离 |

## 快速体验

### 1. 启动游戏后端（零外部依赖单进程模式）
```bash
cd card-game-server
go run ./cmd/allinone
```

### 2. 启动策划 GM 平台（`:9090`）与运维发布平台（`:9091`）
```bash
cd card-game-ops
go run ./cmd/gm-panel -addr :9090 -configs ../card-game-server/configs -admin-url http://127.0.0.1:8080
go run ./cmd/release-panel -addr :9091
```

### 3. 启动 Godot 4.7.2 客户端
用 Godot 4.7.2 打开 `card-game-client/project.godot`，按 `F5` 即可运行（支持离线演示与连接本地 Go 后端双模式）。

## 开源与合规说明
- 全部代码均为原创实现，遵循 **MIT License**。
- 《水浒传》人物为公版古典文学题材；`card-game-client/assets/art/` 中的示例武将立绘为 AI 辅助生成的占位/演示资源。

## 后续路线图
- 中 / 日 / 英 三语国际化（客户端、GitHub 三语 README、GM 多语言表）：详见 [docs/I18N_PLAN.md](docs/I18N_PLAN.md)
- 美术补齐：剩余 3 位好汉透明立绘 + 墨玉鎏金 UI 与技能特效贴图

