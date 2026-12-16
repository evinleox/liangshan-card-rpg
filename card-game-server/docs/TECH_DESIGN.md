# 后端技术架构设计文档（TECH_DESIGN）

## 1. 总体架构与部署形态

系统采用 **分层解耦 + 双模式运行** 设计：
- **开发/测试模式（`cmd/allinone`）**：单进程启动 `Login + Gate + Game + Cross`，内部节点间通过内存接口直接调用，配合 `memory` 存储引擎，零外部依赖即可跑完整条端到端链路。
- **生产分布式模式（`cmd/login`, `cmd/gate`, `cmd/game`, `cmd/cross`）**：各模块独立进程部署，Gate ↔ Game / Game ↔ Cross 通过内部 gRPC（或长连接 RPC）通信，数据落 MySQL + Redis。

```mermaid
flowchart LR
    C[Client] -->|HTTP JSON/PB| Login[Login Service]
    C -->|TCP / WebSocket + Protobuf| Gate[Gate Service<br/>Conn / Heartbeat / Codec]
    Gate -->|Session Router| Game[Game Service<br/>PlayerActor Pool]
    Game <-->|CrossClient RPC| Cross[Cross Service<br/>Rank / PVP Snapshot]
    Game --- Battle[pkg/battle<br/>纯函数战斗引擎]
    Game --> Repo[(PlayerRepo<br/>Memory / MySQL)]
    Cross --> CrossRepo[(CrossRepo<br/>Memory / Redis)]
```

---

## 2. 项目目录结构

```text
card-game-server/
├── AGENTS.md
├── go.mod
├── docker-compose.yml              # MySQL 8 + Redis 7（生产/联调用）
├── docs/
│   ├── PRD.md
│   ├── TECH_DESIGN.md
│   └── TASKS.md
├── configs/
│   ├── heroes.json                 # 角色基础属性、碎片ID、所需碎片数、普攻/大招ID
│   ├── skills.json                 # 技能倍率、索敌类型、附带Buff与概率
│   ├── equips.json                 # 8槽位装备配置
│   ├── gacha.json                  # 卡池消耗、权重表、保底次数
│   └── stages.json                 # PVE 关卡（1~N 敌方阵型、首通/普通奖励）
├── api/
│   └── proto/
│       ├── common.proto            # 公共结构（Hero/Equip/Item/BattleReport/Error）
│       ├── client.proto            # 客户端 <-> 服务端全量消息定义
│       └── internal.proto          # Gate <-> Game / Game <-> Cross 内部 RPC
├── migrations/
│   └── 001_init.sql                # MySQL 建表脚本
├── pkg/
│   ├── errcode/                    # 统一业务错误码
│   ├── config/                     # 配置表结构与只读加载器（支持校验）
│   ├── codec/                      # TCP 封包拆包（Length + CmdID + Seq + Payload）
│   ├── pb/                         # protoc 生成的 Go 代码
│   └── battle/                     # 【纯函数】5vN 自动回合制战斗引擎
├── internal/
│   ├── repo/
│   │   ├── interfaces.go           # AccountRepo / PlayerRepo / CrossRepo 接口
│   │   ├── memory/                 # 内存实现（线程安全，供单测与 allinone）
│   │   └── sqlredis/               # MySQL + Redis 生产实现
│   ├── login/                      # HTTP 登录、Token 签发/校验、分配 Gate
│   ├── gate/                       # TCP & WebSocket 接入、心跳、Session 管理、转发
│   ├── game/
│   │   ├── actor/                  # PlayerActor（单玩家串行邮箱、空闲回收、脏数据落库）
│   │   ├── attr/                   # 全量属性重算管道 & 战力计算 & 技能成长计算 & 快照生成
│   │   ├── router/                 # 统一协议分发器 + 模块开关拦截器（FeatureGate）
│   │   └── module/                 # 【插件化玩法模块】每个模块独立目录，新增模块直接照抄
│   │       ├── module.go           # Module 接口与 Registry 注册表
│   │       ├── hero/               # 基础：武将合成/升品/升星/8槽位装备/5人布阵
│   │       ├── campaign/           # 本服可开关：主线关卡（PVE）
│   │       ├── arena/              # 本服可开关：本服竞技场（异步 PVP）
│   │       ├── gacha/              # 本服可开关：抽卡（含保底）
│   │       ├── battlepass/         # 本服可开关：通行证
│   │       ├── monthlycard/        # 本服可开关：月卡
│   │       ├── shop/               # 本服可开关：商店
│   │       └── crossboss/          # 跨服可开关：跨服 BOSS 战入口（调用 CrossClient）
│   └── cross/                      # 跨服 BOSS 战服务（伤害累计、排行榜、赛季/周期管理）
└── cmd/
    ├── allinone/main.go
    ├── login/main.go
    ├── gate/main.go
    ├── game/main.go
    └── cross/main.go
```

---

## 3. 网络协议与封包格式

### 3.1 Login HTTP 接口
- `POST /api/v1/login`
  - Request: `{"account": "player1", "password": "xxx"}`
  - Response: `{"code": 0, "uid": 10001, "token": "uuid...", "tcp_addr": "127.0.0.1:9001", "ws_addr": "ws://127.0.0.1:9002/ws"}`

### 3.2 TCP / WebSocket 二进制封包格式
TCP 与 WebSocket Binary Frame 共用同一套二进制协议头（Big-Endian）：

```text
+------------------+------------------+------------------+--------------------+
| BodyLen (4B u32) |  CmdID (2B u16)  |   Seq (4B u32)   | Protobuf Payload   |
+------------------+------------------+------------------+--------------------+
```
- `BodyLen` = `2 + 4 + len(Payload)`，单包上限 `1MB`（防恶意大包攻击）。
- `CmdID`：消息协议号（请求与响应按约定配对，如 `1001` 为 `AuthReq`，`1002` 为 `AuthResp`）。
- `Seq`：客户端递增序号，服务端原样回传，用于请求/响应匹配与幂等排查。

### 3.3 核心 CmdID 清单

| 范围 | 模块 | 核心消息 |
| :--- | :--- | :--- |
| `1000~1099` | 会话/基础 | `AuthReq/Resp`, `HeartbeatReq/Resp`, `KickNotify`, `PlayerInfoReq/Resp` |
| `2000~2099` | 抽卡/背包 | `GachaDrawReq/Resp`, `SynthesizeHeroReq/Resp`, `BagListReq/Resp` |
| `3000~3099` | 角色/装备 | `HeroListReq/Resp`, `EquipItemReq/Resp`, `UnequipItemReq/Resp`, `SetFormationReq/Resp` |
| `4000~4099` | PVE 战斗 | `PveChallengeReq/Resp`（返回 `BattleReport` + 奖励） |
| `5000~5099` | PVP 跨服 | `PvpListOpponentsReq/Resp`, `PvpChallengeReq/Resp`, `PvpRankReq/Resp` |

---

## 4. 并发模型：PlayerActor 设计

```go
type PlayerActor struct {
    uid       int64
    state     *PlayerState          // 仅允许当前 goroutine 读写，零锁竞争
    mailbox   chan Envelope         // buffered channel (例如容量 64)
    dirty     bool                  // 脏标记，用于定时/退出异步落库
    lastActive time.Time
    stopCh    chan struct{}
}
```

**生命周期规则**：
1. 玩家在 Gate 鉴权通过后，由 `ActorManager.GetOrLoad(uid)` 加载玩家数据并启动 `PlayerActor` goroutine。
2. 所有发给该 `uid` 的请求通过 `actor.Send(ctx, env)` 投递到 `mailbox`，在 Actor 主循环中**严格串行处理**。
3. **落库策略**：
   - 普通状态变更设置 `dirty = true`，每 `30s` 定时触发一次 `Save`。
   - 高价值资产变更（抽卡、碎片合成）可选择立即触发 `Save`（或标记 `dirty` + 写审计日志），并保证在玩家离线或服务收到 `SIGTERM` 优雅停服时，**强制全量同步落库完成后再退出**。
4. **空闲回收**：玩家离线超过 `5 分钟` 且无脏数据时，自动释放内存并关闭 goroutine。

---

## 5. 数据存储设计（Repository 抽象 + MySQL / Redis）

### 5.1 Repository 接口
```go
type AccountRepo interface {
    GetOrCreate(ctx context.Context, account, passwordHash string) (uid int64, err error)
}

type PlayerRepo interface {
    Load(ctx context.Context, uid int64) (*PlayerState, error)
    Save(ctx context.Context, state *PlayerState) error
}

type CrossRepo interface {
    SaveSnapshot(ctx context.Context, snap *PvpSnapshot) error
    GetSnapshot(ctx context.Context, uid int64) (*PvpSnapshot, error)
    UpdateScore(ctx context.Context, uid int64, score int64) error
    GetTopRank(ctx context.Context, limit int) ([]*RankEntry, error)
    MatchOpponents(ctx context.Context, selfUID int64, selfScore int64, count int) ([]*PvpSnapshot, error)
}
```

### 5.2 MySQL 表结构（`migrations/001_init.sql`）
为兼顾开发效率与可维护性，采用**核心字段独立列 + 复杂背包/养成模块 JSON 列**（单玩家按 `uid` 主键读写，无复杂多表 Join）：

- `accounts (uid BIGINT PK, account VARCHAR(64) UNIQUE, password_hash VARCHAR(128), created_at TIMESTAMP)`
- `players (uid BIGINT PK, nickname VARCHAR(64), diamond BIGINT, gold BIGINT, max_stage_id INT, pvp_score BIGINT, heroes_json MEDIUMTEXT, items_json MEDIUMTEXT, equips_json MEDIUMTEXT, formations_json TEXT, gacha_pity_json TEXT, version BIGINT, updated_at TIMESTAMP)`
  - 使用 `version` 乐观锁防止异常双写覆盖。
- `asset_audit_logs (id BIGINT AI PK, uid BIGINT, reason VARCHAR(64), detail_json TEXT, created_at TIMESTAMP)`

### 5.3 Redis Key 规划（Cross 跨服）
- `cross:pvp:rank` — `ZSET`（member = `uid`, score = `pvp_score`）
- `cross:pvp:snap:{uid}` — `STRING`（Protobuf 序列化后的 `PvpSnapshot`）
- `login:token:{token}` — `STRING`（value = `uid`，TTL = 300s）

---

## 6. 插件化模块架构与线上热开关（FeatureGate）

为保证高可维护性、支持单个模块线上紧急关闭，且让后期新增玩法可以“照着前面的模块直接抄”，所有玩法必须遵循统一的 **Module + Router + FeatureGate** 契约：

### 6.1 模块接口规范
```go
// internal/game/module/module.go
type Module interface {
    Name() string           // 唯一模块名，如 "campaign", "arena", "gacha", "battlepass", "monthlycard", "shop", "cross_boss"
    Register(r *Router)     // 将本模块的 CmdID 绑定到 Router（自动关联 ModuleName）
}
```

### 6.2 线上模块开关（FeatureGate）
- 启动时从 `configs/modules.json` 加载默认开关状态，内存中使用 `sync.RWMutex`（或 `atomic.Value` 拷贝写）维护 `map[string]bool`。
- 提供运行时动态切换接口 `SetEnabled(moduleName string, enabled bool)`（支持管理 HTTP 端点或 Redis 广播热更新，**无需重启服务**）。
- **统一拦截**：`Router.Dispatch` 在将请求投递给具体模块 Handler 之前，先检查 `gate.IsEnabled(route.ModuleName)`：
  - 若为 `false`，直接返回业务错误码 `ERR_MODULE_DISABLED`（前端统一提示「该玩法暂未开放」），**业务 Handler 内部完全不需要写任何 `if !enabled` 判断**。

### 6.3 新增模块的 3 步标准流程（照着抄模板）
1. 在 `internal/game/module/<new_mod>/` 下新建目录，复制 `shop` 模块结构（`module.go` + `handler.go` + `module_test.go`）。
2. 在 `configs/modules.json` 增加 `"<new_mod>": true`，并在 `PlayerState` 增加对应的模块子状态字段。
3. 在组装入口 `module.RegisterAll(...)` 中追加一行 `newmod.New(deps)` 注册即可。

---

## 7. 优雅停服（Graceful Shutdown）
监听 `SIGINT` / `SIGTERM`：
1. Login & Gate 停止接收新连接，并向在线客户端发送停服维护通知后关闭连接。
2. Game 的 `ActorManager.Shutdown(ctx)` 依次向所有在线 `PlayerActor` 发送停止信号，等待每个 Actor 将未落库的 `dirty` 数据全部 `Save` 成功。
3. 关闭 MySQL / Redis 连接池后进程安全退出。
