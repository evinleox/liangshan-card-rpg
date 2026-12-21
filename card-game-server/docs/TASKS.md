# 后端研发里程碑与 Codex 执行任务单（TASKS）

> **协作工作流**：
> 1. 每次仅执行一个已授权里程碑，按下文顺序和依赖推进。阶段内常规实现、调试、修复和验证无需逐步确认。
> 2. Codex 完成后，必须附上 `go vet ./...` 和 `go test -race -count=1 ./...` 的结果。
> 3. 由 **产品经理 & 后端主程** 验收通过后，再进入下一个里程碑。
> 4. 以实际验收记录判断状态。下方提示词仅为示例，不代表任务授权或验收通过。等待审批期间可继续已授权且不依赖该审批的工作，不得提前进入下一里程碑。
> 5. 历史要求按阶段保留。M3 的 8 槽规则自 M4 起由 10 槽（0～9）替代。后续明确批准的变更按生效版本执行。

---

## M1：工程骨架、配置加载器、错误码与协议编解码

### 目标交付物
- `go.mod`（module 名称 `card-game-server`，仅使用 MIT/Apache-2.0/BSD 协议依赖）
- 开源基础文件：`LICENSE`（默认 MIT，可按需切换 Apache-2.0）、`.gitignore`（Go / IDE / 临时文件）、`README.md`（项目简介、架构图、快速启动与测试命令）
- `pkg/errcode/`：覆盖 PRD 所有业务错误码（余额不足、碎片不足、角色已拥有、槽位非法、关卡未解锁、Token 无效等）
- `configs/`：5 份完整可运行的示例配置 JSON（`heroes.json`, `skills.json`, `equips.json`, `gacha.json`, `stages.json`）
  - 至少包含 8 个英雄（含 SSR/SR/R）、配套普攻与大招（覆盖眩晕/中毒/加攻 3 种 Buff 与 4 种索敌）、覆盖 0~7 全部 8 个槽位的装备、1 个带 50 抽保底的卡池、至少 3 个 PVE 关卡（含 1v3、5v6、5v9 敌方数量不固定配置）
- `pkg/config/`：配置加载与启动期完整性校验（例如校验英雄引用的技能 ID 是否存在、装备槽位是否在 `0~7`）
- `api/proto/` + `pkg/pb/`：Protobuf 定义与生成的 Go 代码（如环境无 `protoc`，需先安装或提供等效的 `google.golang.org/protobuf` 消息结构，优先保证标准 `.proto` 可编译）
- `pkg/codec/`：TCP / WebSocket 通用二进制封包拆包（`BodyLen(4B) + CmdID(2B) + Seq(4B) + Payload`，含粘包/半包/超长包防护测试）

### 可直接发给 Codex 的指令
```text
请先完整阅读根目录的 AGENTS.md、docs/PRD.md 和 docs/TECH_DESIGN.md。
现在开始执行里程碑 M1（工程骨架、配置系统、错误码与协议编解码），严格按 docs/TASKS.md 中 M1 的交付物完成实现。
要求：
1. configs/*.json 的数值配置必须完整、自洽，且能通过 pkg/config 的启动校验。
2. pkg/codec 必须包含完整的粘包、半包、超长包（>1MB）单元测试。
3. 完成后运行 `go vet ./...` 和 `go test -race -count=1 ./...`，确保 100% 通过后汇报结果。
```

---

## M2：纯函数 5vN 自动回合制战斗引擎（`pkg/battle`）+ 水浒 10 将与不废将配置对齐

### 目标交付物
- **水浒 10 将与不废将配置/协议对齐**（参照 `docs/GAME_DESIGN_HERO_BATTLE.md` 与最新 `docs/PRD.md`）：
  - 更新 `configs/heroes.json` 为 10 位梁山好汉（1001 宋江 ~ 1010 李逵，全员初始 `rarity = "R"`，宋江与鲁智深为初始引导将），并同步更新 `skills.json`、`equips.json`、`gacha.json`（改用 `pity_target: true` 标记 30 片大碎片包保底）、`stages.json`（水浒 3 关：3/6/9 敌方单位）。
  - 更新 `pkg/config` 校验规则（允许全员初始 R，校验 `gacha.json` 至少包含 1 个 `pity_target: true` 掉落），并在 `api/proto/common.proto` 与 `client.proto` 中为 `Hero` 增加 `string rarity` 字段、新增 `UpgradeHeroRarityReq/Resp` 及错误码 `ERR_HERO_MAX_RARITY`，重新生成 `pkg/pb`。
- **`pkg/battle/` 完整实现**（严禁依赖 DB/Redis/网络/全局随机/系统时间）：
  - `types.go`：`BattleInput`, `UnitSnap`, `SkillSpec`, `BuffSpec`, `BattleReport`, `RoundLog`, `ActionEvent`, `EffectLog`
  - `engine.go`：完整回合制主循环（开场 → 回合前中毒结算 → 速度排序 → 眩晕跳过/怒气大招/普攻 → 4 种索敌 → 整数伤害公式 → 概率挂 Buff → 死亡判定 → 回合末 Buff 递减 → 20 回合超时判攻方负）
  - `engine_test.go`：必须覆盖以下测试场景：
    1. **确定性回放**：相同 `BattleInput` + `Seed` 连续运行 20 次，`BattleReport` 完全一致
    2. **5v5 PVP** 与 **5v9 PVE**（敌方数量不固定）均能正常结算
    3. **怒气大招**：普攻 +50、受击 +25，满 100 触发大招并清零
    4. **3 种 Buff**：眩晕跳过出手、中毒每回合开始扣血、加攻提升伤害且到期移除
    5. **超时判负**：双方高血量低攻击打满 20 回合，必须判攻方负

### 可直接发给 Codex 的指令
```text
M1 验收已通过！产品现已拍板题材为《水浒传》108 将（首批 10 位好汉）+ 全员初始 R、支持 R→SR→SSR 不废将升品玩法。
请先阅读更新后的 docs/GAME_DESIGN_HERO_BATTLE.md、docs/PRD.md 与 docs/TASKS.md 中 M2 的交付物，开始执行里程碑 M2：
1. 先将 configs/*.json、pkg/config 校验、api/proto 与 pkg/pb 对齐到水浒 10 将与不废将升品（Hero.rarity + UpgradeHeroRarityReq/Resp + gacha pity_target）。
2. 完成 pkg/battle 自动回合制战斗引擎，严格遵守 AGENTS.md 红线（100% 纯函数、零外部依赖、局部 Seed 随机数、纯整数伤害运算），并补全 M2 列出的全部 5 类单元测试。
完成后运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）汇报结果。
```

---

## M3：3 普技+1 终极技升级 + 插件化模块框架与热开关 + 核心养成与抽卡模块

### 目标交付物
- **技能系统与战斗引擎升级**（严格参照 `docs/SKILLS_DESIGN.md`）：
  - 更新 `configs/skills.json`（40 个水浒专属技能 `10011~10104`）、`configs/heroes.json`（`normal_skill_ids` 长度 3 + `ultimate_skill_id`）及 `pkg/config` 校验。
  - 升级 `pkg/battle`：支持 3 普通技能按 `0→1→2→0` 轮换 + 满怒放终极技；新增纯函数 `ScaleSkill(base, rarity, star)` 计算品质/星级技能倍率与概率成长；在 `BattleReport` 中增加 `TotalDamage int64`（攻方对守方造成的总伤害，供跨服 BOSS 战使用）。
  - 更新 `api/proto/` 与 `pkg/pb`：补齐 `UpgradeHeroStarReq/Resp`、`ERR_HERO_MAX_STAR`、`ERR_MODULE_DISABLED`、`ERR_ALREADY_CLAIMED`、`ERR_DAILY_LIMIT_REACHED` 等错误码与协议。
- **插件化模块框架 + 线上热开关（FeatureGate）**：
  - `configs/modules.json`：定义 7 个可开关模块默认状态（`campaign`, `arena`, `gacha`, `battlepass`, `monthlycard`, `shop`, `cross_boss`）。
  - `internal/game/router/`：`FeatureGate`（并发安全读写 + 动态 `SetEnabled`）与 `Router`（自动按路由绑定的 `ModuleName` 拦截关闭模块，统一返回 `ERR_MODULE_DISABLED`）。
  - `internal/game/module/module.go`：统一 `Module` 接口与 `Registry`，为后续所有模块提供标准“照着抄”范式。
- **存储抽象 + PlayerActor + 首批 2 个核心模块**：
  - `internal/repo/`（接口 + `memory` 实现）
  - `internal/game/attr/`（全量属性重算：含 `R/SR/SSR` 品质倍率 + `1~5` 星级倍率 + 8 槽位装备 + 技能参数缩放）
  - `internal/game/actor/`（`PlayerActor` 单玩家串行邮箱、脏标记定时落库、优雅 `Shutdown`）
  - `internal/game/module/hero/`：碎片合成、不废将升品（R→SR→SSR）、升星（1→5 星）、8 槽位穿脱装备、5 人布阵
  - `internal/game/module/gacha/`：单抽/十连、50 抽大碎片包保底、资产审计日志
- **核心单元测试**：
  - `pkg/battle`：3 普技轮换、品质/星级技能成长、`TotalDamage` 统计单测
  - `FeatureGate`：动态关闭 `gacha` 模块后，抽卡请求必须被外层 Router 拦截并返回 `ERR_MODULE_DISABLED`，重新开启后恢复正常
  - 并发连点 20 次碎片合成/升品/升星，仅 1 次成功、资产不为负（`-race` 通过）
  - 50 抽保底与 8 槽位反复穿脱/跨角色换装属性一致性

### 可直接发给 Codex 的指令
```text
M2 验收已通过！产品现已敲定两个重要升级：
1. 每个武将改为「3 普通技能轮换 + 1 终极技能」，且技能倍率与 Buff 数值/概率随品质(R/SR/SSR)与星级(1~5星)成长（详见 docs/SKILLS_DESIGN.md）。
2. 游戏采用「插件化模块架构 + 线上模块热开关（FeatureGate）」，支持单个玩法线上关闭并返回 ERR_MODULE_DISABLED（详见 docs/TECH_DESIGN.md 第 6 节）。

请阅读更新后的 docs/SKILLS_DESIGN.md、docs/PRD.md、docs/TECH_DESIGN.md 与 docs/TASKS.md 中的 M3 交付物，开始执行里程碑 M3。
要求：模块代码严格按 internal/game/module/<name>/ 独立目录组织，结构清晰、无耦合，方便 M4 直接照着抄。
完成后运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）汇报结果。
```

---

## M4：10 槽位装备/词条/套装 + 第一章渐进 5 将专武 + 本服 5 大玩法模块

### 目标交付物
- **10 槽位装备、词条、套装与专属武器升级**：
  - 装备槽位升级为 **10 槽（`0~9`）**：`0` 武器、`1~6` 防具组（头盔/盔甲/护腕/护裆/护腿/鞋，带词条 + 3/6 件套）、`7~9` 饰品组（戒指/项链/手镯，带词条 + 3 件套）；更新 `api/proto/`（`Equip` 增加 `set_id`、`affixes`；`Hero.equip_uids` 长度 10）与 `pkg/pb`。
  - 新增 `configs/sets.json`（2 套 6 件防具套 + 2 套 3 件饰品套）与 `pkg/config` 校验；`internal/game/attr/` 全量重算纳入词条与 3/6 件套属性加成，并将激活的套装战斗技（开场怒气加成 / 开场 `StartBuffs`）注入 `UnitSnap`；`pkg/battle` 支持开场挂载 `StartBuffs`。
  - 更新 `configs/heroes.json`（仅 `1002 鲁智深` 标记 `starter: true`），新玩家初始化自动发放 `1002 鲁智深` + 配套专属武器 `水磨禅杖` 并自动上阵穿戴。
  - 更新 `configs/equips.json` 覆盖 0~9 全部 10 槽位（含 10 位好汉专属武器 `exclusive_hero_id`, `fragment_id = 300000+hero_id`, `need_fragments = 30`）；更新 `configs/gacha.json` 增加**神兵卡池**（抽专武碎片 + 50 抽保底）；在 `hero` 模块补齐 `SynthesizeWeaponReq/Resp` 与穿戴专属校验（非对应好汉返回 `ERR_EQUIP_HERO_MISMATCH`）。
  - 更新 `configs/stages.json` 为主线第一章 **5 关（`stage_id = 1~5`）**，支持首通奖励 `"kind": "hero"`（已拥有则自动折算 30 同名碎片）与 `"kind": "equip"`，按 `docs/GAME_DESIGN_HERO_BATTLE.md` 在 `1-1 ~ 1-4` 首通依次送完其余 4 将 + 4 专武，确保打 `1-5` 第一章 BOSS 前集齐 5 将 + 5 专武。
- **本服 5 大玩法模块**（严格遵循 M3 的 `Module` 接口与 `internal/game/module/<name>/` 独立目录规范，照着 `gacha` 抄，每个模块自带开关关闭拦截测试）：
  - `configs/shop.json`, `configs/monthlycard.json`, `configs/battlepass.json` + `pkg/config` 加载与校验
  - `internal/game/module/campaign/`：主线关卡（5vN PVE、首通/普通掉落、推进进度、加通行证经验）
  - `internal/game/module/arena/`：本服异步 5v5 竞技场（防守快照、对手匹配与机器人兜底、积分结算、本服 TopN 排行）
  - `internal/game/module/shop/`：商店列表、购买与每日/终身限购校验、审计日志
  - `internal/game/module/monthlycard/`：月卡查询、激活/续期叠加天数、每日领奖（自然日防重领）
  - `internal/game/module/battlepass/`：通行证经验累积与升级、解锁进阶线、免费/进阶奖励防重领取

### 可直接发给 Codex 的指令
```text
请阅读更新后的 docs/PRD.md（2.1、2.3、2.6 节）、docs/GAME_DESIGN_HERO_BATTLE.md 与 docs/TASKS.md 中 M4 的交付物，开始执行里程碑 M4：
1. 先升级 10 槽位装备系统（0武器 + 1~6防具带词条与3/6件套 + 7~9饰品带词条与3件套）、configs/sets.json、开场套装战斗技支持、10 位好汉专属武器（神兵卡池抽碎片 + 30片合成 + 仅限对应好汉穿戴）以及主线第一章 5 关渐进引导（建号送鲁智深+水磨禅杖，1-1~1-4 首通依次送完其余 4 将 + 4 专武）。
2. 严格复用 M3 的插件化 Module 接口与 FeatureGate 机制，依次实现 campaign、arena、shop、monthlycard、battlepass 5 个独立模块目录，并补全对应配置表、Protobuf 协议及每个模块的单元测试（含套装 3/6 件套触发、专属武器限制、模块关闭返回 ERR_MODULE_DISABLED 测试）。
完成后运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）汇报结果。
```

---

## M5：跨服 BOSS 战（`cross_boss`，每周一刷新 + 7 天称号结算）

### 目标交付物
- `configs/cross_boss.json` + `pkg/config` 校验（跨服大 BOSS 超高血量、每日 3 次挑战、参与奖励、周榜名次奖励与 7 天限时称号配置）
- `internal/cross/`：跨服 BOSS 服务（按自然周周一 `00:00` UTC+8 划分 `week_id`，支持注入 `Clock` 便于测试；接收各服 `TotalDamage` 累加排行；跨周一自动锁定上周榜并幂等生成名次结算奖励 + 7 天称号）
- `internal/game/module/crossboss/`：本服入口模块（受 `FeatureGate("cross_boss")` 控制、校验每日次数 → 跑 `pkg/battle` 算 `TotalDamage` → 上报 Cross → 发参与奖；支持领取上周结算奖励与 7 天称号；在 `hero`/基础玩家状态支持佩戴未过期称号 `EquipTitleReq/Resp`，过期自动失效）
- 单元测试：多玩家跨服打 BOSS 伤害累加与排行、每日次数上限拦截、模拟跨周一刷新排行榜并幂等发放 7 天称号、称号 7 天后自动过期、`cross_boss` 开关热关闭拦截

### 可直接发给 Codex 的指令
```text
请阅读更新后的 docs/PRD.md（第 2.7 节）与 docs/TASKS.md 中 M5 的交付物，开始执行里程碑 M5（跨服 BOSS 战 + 每周一刷新 + 7 天称号结算）。
实现 configs/cross_boss.json、internal/cross 跨服 BOSS 伤害累计/周榜刷新/幂等结算、以及 internal/game/module/crossboss 与玩家限时称号佩戴，补全全部单元测试（使用注入 Clock 覆盖跨周一刷新与称号 7 天过期）。
完成后运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）汇报结果。
```

---

## M6：数据表热更新 + Login + Gate（TCP/WS 双接入）+ 运维热开关 + All-in-One 端到端测试

### 目标交付物
- **后端数据表热更新（无停服原子切换）**：
  - `pkg/config/store.go`：提供并发安全的 `config.Store`（底层 `atomic.Pointer[Config]`），支持 `Current() *Config` 与 `Reload(dir string) error`。
  - `Reload` 必须先在临时对象中加载并跑完**全量 `validate()` 校验**，校验失败直接返回错误并保持线上旧配置零影响；校验通过后原子切换指针，并支持回调通知刷新 `FeatureGate` / 缓存。
  - 将各业务模块切换为通过 `*config.Store` 动态获取最新配置，补齐热更新单测（含：热改武将数值立即生效、热更非法配置被拦截且旧配置不受损、高并发读+热更 `-race` 零竞争）。
- `internal/login/`：HTTP `POST /api/v1/login`（自动注册/校验、签发 TTL 5 分钟 Token、下发 TCP/WS 网关地址）以及内部运维接口：
  - `POST /admin/module/toggle`（运行时热开关任意玩法模块，无需重启）
  - `POST /admin/config/reload`（运行时无停服热更新 `configs/*.json` 数据表）
- `internal/gate/`：同时监听 TCP 与 WebSocket、复用 `pkg/codec`、`AuthReq` 鉴权、顶号下发 `KickNotify`、心跳超时断开、转发至 Game
- `cmd/allinone/main.go`：单进程拉起 `Login + Gate + Game + Cross`，支持 `SIGINT/SIGTERM` 优雅停服（全量落库后退出）
- `tests/e2e_test.go`：真实启动 `allinone`，跑完端到端全链路：
  `HTTP 登录 → TCP/WS 鉴权 → 抽卡 → 合成好汉 → 升品/升星 → 穿装备 → 布阵 → 商店购买 → 月卡激活领奖 → 主线推图 → 领通行证奖励 → 本服竞技场 → 跨服 BOSS 战 → 线上热关闭 shop 模块验证返回 ERR_MODULE_DISABLED → 线上热更新配置表验证新数值立即生效`

### 可直接发给 Codex 的指令
```text
M5 验收已通过！请阅读 docs/TECH_DESIGN.md（第 3、6、7 节）与更新后的 docs/TASKS.md 中 M6 的交付物，开始执行里程碑 M6：
1. 实现 pkg/config/store.go（atomic.Pointer[Config] 无停服数据表热更新：先全量 validate，失败回滚保留旧表，成功原子切换），并将游戏模块接入 *config.Store，补齐并发读+热更与非法配置回滚单测。
2. 实现 Login HTTP 服务、运维接口（POST /admin/module/toggle 与 POST /admin/config/reload）、Gate（TCP+WS 双接入、顶号踢人、心跳）、cmd/allinone 优雅停服，并编写 tests/e2e_test.go 跑通全部本服与跨服模块的端到端测试、模块热关闭与配置热更新验证。
完成后运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）汇报结果。
```

---

## M7：MySQL + Redis 生产存储实现与分布式部署入口

### 目标交付物
- `migrations/001_init.sql`：MySQL 建表脚本（`accounts`, `players`, `asset_audit_logs`）
- `docker-compose.yml`：一键拉起 MySQL 8 + Redis 7（自动执行初始化 SQL）
- `internal/repo/sqlredis/`：完整实现 `AccountRepo`（MySQL）、`PlayerRepo`（MySQL 含乐观锁 `version`）、`ArenaRepo` / `CrossBossRepo`（Redis ZSET 排行 + Snapshot）与 Token/FeatureGate 存储
- `cmd/login/main.go`, `cmd/gate/main.go`, `cmd/game/main.go`, `cmd/cross/main.go`：独立部署入口与环境变量配置（`STORAGE_DRIVER=memory|sqlredis`）
- `sqlredis` 集成测试（未设置 DB/Redis 环境变量时自动 `t.Skip`，不影响默认 `go test ./...`）

### 可直接发给 Codex 的指令
```text
请阅读 docs/TECH_DESIGN.md（第 1、5 节）与 docs/TASKS.md 中 M7 的交付物，开始执行里程碑 M7（MySQL + Redis 生产存储与分布式部署入口）。
确保在无外部 DB/Redis 环境下 `go test -race -count=1 ./...` 依然全部通过。
完成后运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）汇报结果。
```


---

## M8（V1.1 进阶）：战斗引擎原子效果管线（Atomic Effect Pipeline）

### 目标交付物
将 `pkg/battle` 从固定「单伤害 + 单 Buff」升级为**可插拔的原子效果管线**，让未来 108 将任意复合技能（如「打全体 + 自身吸血 + 给队友套护盾 + 驱散负面」）均可通过 JSON 自由拼装、零核心代码改动：
- `pkg/battle/effects.go`：
  - 定义 `EffectSpec`（`Kind`, `Target`, `Ratio`, `Value`, `Prob`, `Duration`, `Buff`）与 `EffectHandler` 注册表（`RegisterEffect(kind, handler)`，仍保持 100% 纯函数、零全局可变状态）。
  - `SkillSpec` 新增 `Effects []EffectSpec`（**完全向后兼容**：若旧配置未填 `Effects`，自动按原有 `Target + Ratio + Buff` 编译为等效原子效果列表）。
  - 内置 7 种标准原子效果处理器（全部纯整数运算 + 受 `ScaleSkill` 品质/星级缩放）：
    1. `DAMAGE`：按 `Target` 造成伤害（经过护盾吸收后再扣 HP，累计 `TotalDamage`，受击 `+25` 怒）
    2. `HEAL`：按施法者攻击力万分比回复目标生命（不超过初始最大生命 `MaxHP`，记录 `HEAL` 事件）
    3. `SHIELD`：给目标施加护盾值（抵挡后续伤害，记录 `SHIELD` 事件）
    4. `LIFESTEAL`：按本次技能刚刚造成总伤害的万分比回复施法者自身生命（记录 `HEAL` 事件）
    5. `CLEANSE`：移除目标身上 `N` 个负面 Buff（如 `STUN` / `POISON`，记录 `BUFF_REMOVE` 事件）
    6. `ADD_RAGE`：直接增减目标怒气（封顶 100、保底 0，记录 `RAGE` 事件）
    7. `BUFF`：按概率挂 `STUN` / `POISON` / `ATK_UP`
- `configs/skills.json` & `pkg/config`：
  - 兼容并校验 `effects[]` 配置数组；给现有水浒好汉示范升级 2~3 个复合招牌大招（例如：宋江「替天行道」= 我方全体加攻 + 全体回血；鲁智深「倒拔垂杨」= 前排重击 + 眩晕 + 自身套护盾；李逵「黑旋风乱舞」= 敌方全体伤害 + 撕裂中毒 + 自身吸血）。
- 单元测试（`pkg/battle/effects_test.go`）：
  - 覆盖全部 7 种原子效果与多效果复合技能顺序执行（伤害 → 护盾吸收 → 吸血 → 治疗不超上限 → 净化驱散眩晕/中毒 → 确定性回放 `-race` 100% 通过）。

### 可直接发给后端 Codex 的指令
```text
M7 验收已通过（23 个测试包 100% PASS）！现在进入 V1.1 升级里程碑 M8（战斗引擎原子效果管线）。
请阅读 docs/TASKS.md 中的 M8 交付物，将 pkg/battle 升级为可插拔的原子效果管线（EffectSpec[] + 7 种内置原子处理器：DAMAGE / HEAL / SHIELD / LIFESTEAL / CLEANSE / ADD_RAGE / BUFF），严格保持 pkg/battle 100% 纯函数与向后兼容。
同步更新 pkg/config 校验与 configs/skills.json（为宋江、鲁智深、李逵升级复合大招示范），补齐全部原子效果与复合技能单元测试。
完成后运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）汇报结果。
```


---

## M9（V1.2 经济扩展）：宋代 4 货币体系（铜钱 / 金锭 / 演武令 / 忠义勋）与三分类兑换商行

### 目标交付物
将游戏经济从 2 种通用货币扩展为 **4 种宋代水浒特色货币**：
- `gold`：**铜钱**（免费通用货币，沿用字段名保持完全向后兼容）
- `diamond`：**金锭**（付费高级货币，沿用字段名保持完全向后兼容）
- `arena_coin`：**演武令**（竞技场专属货币，新增 `int64`）
- `boss_coin`：**忠义勋**（跨服 BOSS 专属货币，新增 `int64`）

具体改造清单：
1. **数据模型、MySQL 表与 Protobuf（`proto/game.proto` + `internal/storage` + `internal/model`）**：
   - `Player` / `PlayerInfo` 新增 `int64 arena_coin` 与 `int64 boss_coin`（向后兼容新增 proto tag，不得修改已有字段 tag 号！）；同步更新 `pkg/pb` 与 wire 编解码，确保所有 RPC 返回的 `PlayerInfo` 包含 4 种货币实时余额。
   - MySQL `players` 表建表语句与自动迁移逻辑补充 `arena_coin BIGINT NOT NULL DEFAULT 0`、`boss_coin BIGINT NOT NULL DEFAULT 0`（内存存储与 MySQL 存储一致）。
2. **统一发奖管线（`internal/game` / `internal/reward`）**：
   - `Reward` 的 `kind` 新增支持 `"arena_coin"` 与 `"boss_coin"`，安全入账并持久化。
3. **竞技场与跨服 BOSS 产出接入**：
   - `internal/modules/arena`：每次竞技场挑战结算奖励增加 `arena_coin`（如胜场 `+120 演武令`，败场保底 `+50 演武令`），在战斗结算 `rewards` 中返回给前端。
   - `internal/modules/crossboss`：每次跨服 BOSS 讨伐挑战奖励增加 `boss_coin`（如基础 `+80 忠义勋` + 按伤害档位额外加成），周一跨服周榜结算奖励同步附带丰厚 `boss_coin`。
4. **商行支持 4 种货币与三分类货架（`configs/shop.json` + `pkg/config` + `internal/modules/shop`）**：
   - `shop.json` 每条商品支持 `tab` 字段（`"general"` 综合商行 / `"arena"` 演武兑换 / `"crossboss"` 征剿兑换，缺省 `"general"`）与 `currency` 取值 `"gold" | "diamond" | "arena_coin" | "boss_coin"`；
   - 为 `arena`（演武兑换）与 `crossboss`（征剿兑换）各补充 4~6 件高价值可兑换商品（如稀缺好汉碎片、专属神兵碎片、防具/饰品等），同时把旧的裸编号占位道具 `501001` 替换为清晰命名的商品；
   - `shop` 模块扣款与余额不足校验完整支持 4 种货币，支持热更新校验。
5. **单元测试与竞态检查**：
   - 补齐 `arena_coin` / `boss_coin` 发放、竞技场/跨服 BOSS 产出、4 货币商店购买与余额不足拒绝、Protobuf 编解码往返单测；
   - 运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）100% PASS。

### 可直接发给后端 Codex 的指令
```text
请阅读 docs/TASKS.md 中的「M9（V1.2 经济扩展）：宋代 4 货币体系与三分类兑换商行」，按要求完成全部改动：
1. 在 proto/game.proto（新增 tag，不改动已有字段号）、pkg/pb、Player 模型与 MySQL/内存存储中新增 arena_coin（演武令）与 boss_coin（忠义勋）两个 int64 字段。
2. 统一发奖管线支持 kind="arena_coin" 与 kind="boss_coin"；竞技场挑战结算产出 arena_coin，跨服 BOSS 讨伐与周榜奖励产出 boss_coin。
3. configs/shop.json 与 pkg/config、shop 模块支持 tab（general / arena / crossboss）与 4 种 currency（gold / diamond / arena_coin / boss_coin）校验与扣款，并为演武兑换与征剿兑换各补充 4-6 件商品（同时清理掉裸编号道具 501001）。
4. 补齐对应单元测试，运行 `go vet ./...` 与 `go test -race -count=1 ./...`（启用 CGO）确保全部通过后汇报结果。
```
