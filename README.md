<p align="center">
  <b>简体中文</b> · <a href="README.en.md">English</a> · <a href="README.ja.md">日本語</a>
</p>

<h1 align="center">梁山聚义（Liangshan Card RPG）</h1>

<p align="center">
  一套 <b>100% 原创 MIT 开源</b> 的《水浒传》题材 2.5D（HD-2D）自动回合制卡牌 RPG 全栈工程<br/>
  <b>Go 分布式游戏后端</b> · <b>Godot 4.7 双端（PC / Android）客户端</b> · <b>物理隔离 GM 策划平台 & 运维发布平台</b>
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

## 系统架构总览

<p align="center">
  <img src="docs/images/architecture.jpg" alt="Go Distributed Game Server Architecture" width="96%" />
</p>

## 实机画面预览

| 2.5D 梁山演武战斗（5vN 骨骼动作 + 商业 HUD） | 宋代水墨主城（聚义厅 + NPC 交互 + 演武榜） |
| :---: | :---: |
| <img src="docs/images/battle_25d.png" alt="2.5D Battle Arena" /> | <img src="docs/images/lobby_town.png" alt="Song Dynasty Town Lobby" /> |

| 沉浸式 2.5D 拖拽布阵 + 水浒好汉羁绊 | 天罡演武塔（30 层爬塔 + 名将镇守 + 扫荡榜） |
| :---: | :---: |
| <img src="docs/images/formation_drag.png" alt="Immersive 2.5D Drag-and-Drop Formation with Hero Bonds" /> | <img src="docs/images/tower_pagoda.png" alt="30-Floor Heavenly Star Martial Pagoda" /> |

---

## 仓库目录结构

| 目录 | 技术栈 | 核心职责 |
| :--- | :--- | :--- |
| [`card-game-server/`](card-game-server/) | Go 1.22 · Protobuf · MySQL · Redis | 分布式游戏服务端（`login` / `gate` / `game` / `cross` + 本地单进程 `allinone`） |
| [`card-game-client/`](card-game-client/) | Godot 4.7.2（纯 GDScript） | PC / Android 双端客户端、零依赖 Protobuf 编解码、2.5D 战斗与中英日三语 |
| [`card-game-ops/`](card-game-ops/) | Go 1.22 标准库（零第三方依赖） | 物理隔离的 **策划 GM 平台（`:9090`）**、**运维发布平台（`:9091`）** 与 **节点 `deploy-agent`** |
| [`docs/`](docs/) | Markdown · Architecture Diagrams | 多语言规划、架构图与设计文档 |

---

## 后端架构详解（`card-game-server` & `card-game-ops`）

### 1. 分布式四层节点拓扑 + 本地一键 `allinone`
- **无状态接入层（`cmd/login` + `cmd/gate`）**：`login` 负责 HTTP/JSON 账号鉴权与 Session Token 签发；`gate` 集群承载海量 WebSocket 长连接、自定义二进制帧编解码、心跳保活与异地顶号踢线，自身无业务状态，可水平扩展。
- **游戏核心层（`cmd/game`）**：采用 **分片单写 Player Actor 模型**，同一玩家 UID 的所有请求串行投递到专属邮箱执行，从架构层面彻底消除并发锁竞争、刷道具与数据竞态（全仓 27 个 Go 包均通过 `go test -race` 严格竞态测试）。
- **跨服服务层（`cmd/cross`）**：承载跨服世界 BOSS（方腊）每周一刷新、全服 Top 50 伤害实时排行与 7 日限时称号结算。
- **持久化层（`internal/repo/sqlredis`）**：MySQL 关系表持久化 + Redis 写穿缓存，并内置内存仓储（`internal/repo/memory`），支持零外部依赖一键启动开发与 CI 自动化测试。

### 2. 原子效果管线确定性战斗引擎（`pkg/battle`）
- **100% 纯函数确定性整数引擎**：输入固定随机种子与双方阵容，输出完整可回放的逐行动战报，客户端按战报精确播片，彻底杜绝外挂篡改伤害。
- **可插拔原子效果管线（Atomic Effect Pipeline）**：内置 `DAMAGE`、`HEAL`、`SHIELD`、`LIFESTEAL`、`CLEANSE`、`ADD_RAGE`、`BUFF` 七大原子处理器，新增任意复合大招只需配置 JSON，无需修改战斗核心循环。
- **完整数值成长体系**：10 位水浒好汉（初始 R → SR → SSR 不废将升品、1~5 星成长、3 普通技 + 1 终极技按品阶/星级缩放）、10 槽位装备（专属神兵 + 6 件防具 + 3 件饰品随机词条与 3/6 件套套装技）、最高 20 回合判胜规则。

### 3. 插件化 12 大业务模块 + `FeatureGate` + 零停服热更新
- **统一模块契约**：`hero`（养成/布阵/好汉羁绊/装备+1~+15强化与锁定洗练）、`campaign`（主线 5 关新手引导与 5 将 5 神兵解锁）、`tower`（天罡演武塔 30 层爬塔/每 5 层名将 Boss/每日扫荡/本服爬塔榜）、`arena`（本服竞技场）、`gacha`（好汉/神兵双池保底抽卡）、`shop`（宋代 4 货币三分类商行）、`battlepass`（双轨通行证）、`monthlycard`（双档月卡）、`crossboss`（跨服 BOSS）、`quest`（每日功课与 20/50/80/100 活跃度宝箱）、`mail`（飞鸽传书单人/全服邮件与在线红点推送）、`chat`（世界传音/全服跑马灯/战报存盘分享回放）全部按统一插件接口注册，新模块可照模板快速扩展。
- **`FeatureGate` 线上热熔断**：任意模块支持不停服在线关闭，关闭后优雅返回 `ERR_MODULE_DISABLED` 提示「暂未开放」。
- **数据表零停服原子热更新**：修改 `configs/*.json` 后经完整性校验原子替换内存快照，校验失败自动回滚，在线玩家不断线即刻生效。
- **宋代 4 货币经济闭环**：铜钱（`gold`，免费通用）、金锭（`diamond`，付费高级）、演武令（`arena_coin`，竞技场产出）、忠义勋（`boss_coin`，跨服 BOSS 产出）。

### 4. 物理隔离的双运维控制面（`card-game-ops`，零第三方依赖）
- **策划 GM 平台（`cmd/gm-panel`, `:9090`）**：面向策划，提供配置表在线编辑、原子校验、无停服热更新、备份一键回滚、模块热开关，以及**飞鸽传书单人/全服发奖与全服走马灯公告推送**。
- **运维发布平台（`cmd/release-panel`, `:9091`）+ 节点探针（`cmd/deploy-agent`）**：面向运维，提供集群节点健康探活、SHA256 校验更新包上传、按节点白名单分批灰度/滚动更新与版本回滚；两套平台路由与进程物理隔离。

---

## 前端架构详解（`card-game-client`）

- **零依赖纯 GDScript 网络层（`scripts/net/`）**：原生实现 Protobuf Wire Format 编解码器（`pb_wire.gd` / `pb_messages.gd`）与 WebSocket 自动重连会话管理，支持一键切换「离线 Mock 演示模式」与「连接真实 Go 后端模式」。
- **2.5D 实景战斗与骨骼动画（`scripts/battle/` & `scripts/hero/`）**：
  - 高精度 2D 水墨厚涂立绘驱动 Godot 原生 `Skeleton2D`（`HeroRig2D`，9 骨骼蒙皮网格 + 8 套动作剪辑）投影至 3D 透视空间，脚踏宋风八卦云纹光印，配合三层缓动血条、鎏金扫光必杀切屏、伤害飘字与输出占比结算；
  - 沉浸式实景 2.5D 拖拽布阵（沿用演武大殿舞台，支持鼠标/触屏拖拽上阵、互换与下阵）。
- **线上美术资源热替换（`AssetManager`）**：所有立绘、装备、UI 框与场景背景均通过统一资源管理器按 key 加载，支持线上单文件热替换。
- **全场景原声音乐与战斗音效（`AudioManager`）**：内置 5 首原创宋风五声调式循环 BGM（登录/主城/武将/跨服BOSS/战斗，双播放器 0.55s 交叉淡入淡出）与 9 个战斗/交互音效（6 声道并发对象池 + 本地静音持久化）。
- **中 / 英 / 日三语国际化（`I18n`）& 《水浒传》原著第一章剧情**：覆盖 696 × 3 三语词条与第一章《水泊聚义》11 段战前/战后立绘对话演出。
- **全链路自动化测试**：Godot 4.7.2 无头自动化测试覆盖全部 22 个里程碑，共 **3,249 项断言 0 失败**。

---

## 快速启动

### 1. 启动游戏后端（零外部依赖单进程模式）
```bash
cd card-game-server
go run ./cmd/allinone
```
运行后端竞态测试（需开启 CGO）：
```bash
cd card-game-server
go vet ./...
go test -race -count=1 ./...
```

### 2. 启动策划 GM 平台与运维发布平台
```bash
cd card-game-ops
go run ./cmd/gm-panel -addr :9090 -configs ../card-game-server/configs -admin-url http://127.0.0.1:8080
go run ./cmd/release-panel -addr :9091
```

### 3. 启动 Godot 4.7.2 客户端
1. 用 Godot 4.7.2 打开 `card-game-client/project.godot`，按 `F5` 运行（支持直接离线体验，也可在登录页「换区」切换到本地 Go 后端 `http://127.0.0.1:9000` 联调）。
2. 运行前端无头全量测试：
```bash
godot --headless --path card-game-client --script res://tests/run_tests.gd
```

---

## 开源协议与合规声明
- **代码协议**：全部服务端、客户端与运维平台代码均为 100% 原创实现，基于 [MIT License](LICENSE) 开源。
- **开源字体**：客户端内嵌 Google Fonts 开源商用字体 **马善政毛笔楷书（`MaShanZheng-Regular.ttf`）** 与 **思源宋体（`NotoSerifSC.ttf`）**，遵循 **SIL Open Font License 1.1**。
- **题材与演示素材**：《水浒传》人物与故事为公版古典文学题材；`card-game-client/assets/art/` 与 `assets/audio/` 中的立绘、UI 与五声调式音频为原创/AI 辅助生成的演示资产。
