# card-game-server

Go 实现的 5vN 自动回合制卡牌游戏后端。M7 支持单进程运行或独立部署 Login、Gate、Game 和 Cross，支持 10 位梁山好汉、40 个专属技能、确定性战斗、武将养成、抽卡、本服玩法和跨服 BOSS 战。运行期间可切换玩法开关、更新配置表。

```mermaid
flowchart LR
    Client -->|HTTP| Login
    Client -->|TCP / WebSocket| Gate
    Gate --> Game
    Game --> Cross
    Game --> Battle
    Game --> PlayerRepo
    Cross --> CrossRepo
```

## V1.3 每日功课、邮件与世界传音

[社交与留存接口说明](docs/SOCIAL.md) 涵盖每日任务、邮件发奖、系统跑马灯、世界聊天、战报分享和回放。升级时请同步发布 `configs/quests.json` 和 `configs/modules.json`，并更新客户端对异步推送的处理。

## V1.2 四货币与兑换商行

`PlayerInfoResp` 中的 `gold`、`diamond`、`arena_coin` 和 `boss_coin` 分别表示铜钱、金锭、演武令和忠义勋，均为 int64。竞技场胜负奖励见 `configs/arena.json`。讨伐按基础奖励加最高命中的单个伤害档计算，周榜沿用周一冻结的奖励，详见 `configs/cross_boss.json`。

`ShopListReq.tab` 留空返回所有商品，也可指定 `general`、`arena` 或 `crossboss`。商品未配置 tab 时归入综合商行。客户端以 `ShopGoods.name` 展示名称，按 `currency` 识别扣款余额。购买只提交商品 ID 与数量，由服务器按当前配置计价。限购记录按商品 ID 保存。

## 四节点与生产存储

[部署与验收说明](docs/DEPLOYMENT.md) 包含 MySQL 8、Redis 7、环境变量、四个独立进程入口和集成测试。设置数据库密码后运行 `docker compose up -d --wait` 初始化空卷。无需外部服务时可直接使用下方单进程入口。

## 本地启动与运维

在仓库根目录运行 `go run ./cmd/allinone`。默认 HTTP 入口为 `http://127.0.0.1:9000`，TCP 为 `127.0.0.1:9001`，WebSocket 为 `ws://127.0.0.1:9002/ws`。可用 `-http`、`-tcp`、`-ws`、`-config` 和 `-heartbeat` 覆盖默认值。按 Ctrl+C 停服时会断开连接并将玩家状态写回内存仓库。进程退出后数据不保留。

以下 PowerShell 示例使用本机默认设置。将 `enabled` 改回 `true` 可重新开放商店。

```powershell
$base = 'http://127.0.0.1:9000'
$login = Invoke-RestMethod -Method Post -Uri "$base/api/v1/login" -ContentType application/json -Body '{"guest":true}'
Invoke-RestMethod -Method Post -Uri "$base/admin/module/toggle" -ContentType application/json -Body '{"module":"shop","enabled":false}'
Invoke-RestMethod -Method Post -Uri "$base/admin/config/reload" -ContentType application/json -Body '{}'
```

正式账号登录传入 `account` 和 `password`，首次登录自动注册。选择返回的 `tcp_addr` 或 `ws_addr`，首包使用 `AuthReq` 提交 `uid` 和 `token`。令牌五分钟有效且只能成功使用一次。WebSocket 使用二进制消息，每条承载一个完整的 `pkg/codec` 数据包。空闲时请在默认 60 秒超时前发送 `HeartbeatReq`。

未设置 `ADMIN_TOKEN` 时，运维接口仅接受来自回环地址且无 Origin 的请求。若使用反向代理，请先设置该环境变量并限制运维路径访问。设置后每次运维调用需携带 `Authorization: Bearer <令牌>`。

更新启动目录指定的配置表后调用 reload。全量校验失败时返回 HTTP 400 并保留旧表。成功时刷新跨服规则、竞技场快照和模块开关。仅修改业务数值时保留手动开关，模块默认值发生变化时采用新值。

## 快速验证

在项目根目录使用 Go 1.22+ 运行。测试无需数据库。竞态检测需要启用 CGO 并在 PATH 中提供兼容的 C 编译器。

```sh
go mod download
go test -count=1 -run TestSample -v ./pkg/config
go vet ./...
go test -race -count=1 ./...
```

Windows PowerShell 使用 LLVM-MinGW 时，可在当前会话中设置以下变量。将工具的 bin 目录加入 PATH 后执行上述命令。

```powershell
$env:CGO_ENABLED = "1"
$env:CC = "clang"
```

## 配置约定

启动时调用 `config.Load("configs")`，返回错误时应终止启动。成功后通过 Hero、Skill、Equip、Pool、Stage 等方法按 ID 查询只读快照。新玩家以鲁智深和水磨禅杖开局，第一章前四关首通依次赠送宋江、林冲、花荣、公孙胜及对应专武。引导优先使用 guide_pos 和空武器槽，不替换现有布阵与武器。重复武将转为同名碎片。

- 技能倍率、触发概率、装备百分比和敌方属性缩放 scale 均以万分比表示。中毒使用施法者攻击力，加攻使用目标攻击力。
- 卡池以专属碎片 ID 关联英雄，保底从标记 `pity_target: true` 的 30 片大包中按相对权重抽取。示例池权重合计 10000，第 50 抽保底。
- 关卡敌方按 pos 递增排列，hero_id 指定模板。货币奖励 ID 为 0，装备和碎片奖励使用对应配置 ID。

- 全员初始 R，合成消耗 30 片。rarities.json 配置进入各品质所需的同名碎片、金币和基础属性倍率。growth.json 配置初始资产、升星材料与属性加成。基础属性乘品质、星级倍率后统一取整，再汇总装备、词条和套装的固定值与百分比。
- 每名武将有 10 个装备槽。槽 0 专武由神兵池（pool_id 2）提供碎片，槽 1～6 的防具累加 3 件与 6 件效果，槽 7～9 的饰品激活 3 件效果。开场怒气累加至 100，两个开场加攻效果相加。

## 本服玩法

| 目录 | 请求与响应编号 | 规则 |
| --- | --- | --- |
| hero | 3013～3014 | 30 片合成对应专武 |
| campaign | 4001～4002 | 复用 PveChallenge，MaxStageId 表示下一未通关关卡，第一章完成后为 6 |
| arena | 5101～5106 | 使用本服独立存储实例，负 UID 为机器人。挑战方胜加 20，负扣 10，最低 0。相同积分按 UID 升序排列 |
| shop | 6001～6004 | 不限购、每日限购、终身限购 |
| monthlycard | 6101～6106 | 模拟激活，过期时间为 Unix 秒，续期保留当天领取状态 |
| battlepass | 6201～6206 | 每次主线胜利、竞技场结算和抽卡按配置累计经验，免费与进阶奖励分别记录 |

商店和月卡按 UTC+8 自然日重置。模块开关拦截该模块的请求，通行证关闭期间其他模块仍会累计经验。月卡激活和进阶解锁只适用于模拟支付环境。竞技场存储需实现 repo.RankedSnapshots，结算时一次提交防守快照和积分并取得排名。

## 接入玩法模块

从 `internal/game/module/gacha` 的 module.go、handler.go、module_test.go 开始。组装示例见 [路由测试](internal/game/router/router_test.go)。

```go
db := memory.New()
actors := actor.NewManager(db, db, cfg)
gate := router.NewFeatureGate(cfg.Modules())
r := router.New(gate, actors)
module.RegisterAll(r, cfg)

gate.SetEnabled("gacha", false)
resp, code := r.Dispatch(ctx, uid, pb.CmdID_CMD_GACHA_DRAW_REQ,
    &pb.GachaDrawReq{PoolId: 1, Count: 1})
// code == errcode.ERR_MODULE_DISABLED，resp 为字段 1 携带错误码的 pb.Error。
gate.SetEnabled("gacha", true)
```

1. 在 `internal/game/module/<name>/` 实现 New、Name 和 Register。使用 `router.Bind(r, cmd, m.handler)` 注册写操作，使用 `router.BindQuery` 注册只读查询。注册仅在启动阶段进行。
2. 在 modules.json 声明开关默认值，Name 必须与键名一致。hero 是常开基础模块。新增持久化字段时同步更新 PlayerState.Clone，避免切片和映射共享。
3. 在 `module.RegisterAll` 增加 `reg.Register(newmod.New(c))`。模块不互相导入。Registry 自动绑定模块名，Router 在入邮箱前拦截关闭的模块。运行时开关只作用于本进程，新请求立即生效，已入队的请求继续处理。

处理函数接收当前玩家的独立状态副本。校验通过后修改副本并调用 `s.Record` 记录资产变化，返回业务错误时丢弃副本。不要在处理函数里再次向同一玩家投递请求。防守快照变化由 Actor 自动同步。

脏数据及待写审计每 30 秒保存一次，离线时调用 `a.Offline(ctx)` 强制保存，离线 5 分钟后回收。停服时调用 `actors.Shutdown(ctx)` 排空邮箱，检查返回错误，保存失败可重新调用。memory 存储只在进程内有效。

## 跨服 BOSS 战

单进程可直接使用 `module.RegisterAll`。多个 Game 节点在同一进程模拟跨服时，共享一个战区服务，玩家 UID 必须全局唯一。

```go
clock := cross.SystemClock{}
zone := cross.New(cfg, clock)
module.RegisterWithCross(routerA, cfg, zone, clock)
module.RegisterWithCross(routerB, cfg, zone, clock)
```

- `cross_boss` 控制 7001～7008 的信息、挑战、周榜和领奖协议。使用 5 人 PVE 阵容，每日 3 次。每场 BOSS 满血开局，超时和全灭都按实际伤害计分。相同伤害按 UID 升序排名。
- UTC+8 每日零点重置次数。week_id 为该周周一零点的 Unix 秒。系统时钟在首次记分时安排周一结算，所有访问也会检查跨周。跨日或跨周的旧战报会被拒绝，客户端应重新拉取信息。
- 周奖仅在下一周可领，传入明确的 week_id 可避免旧请求误领新奖。称号从结算边界起算 7 天，延迟领取不顺延。PlayerInfo 返回称号与到期时间，过期后有效佩戴 ID 为 0。3015～3016 由常开的 hero 模块处理，title_id 为 0 表示卸下。
- 内存模式下战区数据随 Cross 进程退出而清除。四节点 sqlredis 模式使用 Redis 持久化伤害榜、每日次数、周结算与领取记录。

## 战斗回放

V1.1 支持通过 [技能效果表](docs/SKILLS_DESIGN.md) 拼装伤害、治疗、护盾、吸血、净化、怒气变化与 Buff。调用 `battle.RegisterEffect(kind, handler)` 获得独立注册表，再用 `registry.Run(input)` 执行。继续注册时应使用返回的新注册表。自定义处理器只应使用本次调用的上下文和参数，不能捕获外部可变状态。

`attr.BattleUnit` 从快照和配置构造基础技能。每次出手由 `battle.ScaleSkill` 按品质、星级缩放一次。普通技能轮换，终极技能和眩晕不推进轮换。TotalDamage 统计攻方对守方实际扣除的生命，含中毒，不含溢出伤害。

调用 `battle.Run(input)`，传入 Seed 和双方按阵位标识的快照，包含最终属性与完整技能。攻方 1 到 5 人，守方人数随关卡变化。输入须已校验。同速时攻方优先，同阵营按阵位升序，最低生命相同也优先较小阵位。

同类状态再次命中会覆盖并刷新。中毒按施加时有效攻击力计算，从下一回合开始扣血并增加受击怒气。眩晕从首次能阻止出手的回合计时，加攻从施放回合计时。双方在回合开始同时全灭时攻方负。20 回合未分胜负时 Timeout 为真，攻方负。

运行 `go test -v ./tests` 可查看真实配置下每组 100 个种子的胜场和回合数。

## 协议

大端序 BodyLen(4) + CmdID(2) + Seq(4) + Protobuf。BodyLen 包括命令号和序号，范围为 6 至 1048576 字节。每次调用 `codec.Decode` 从流读取一帧，遇到非法长度或截断应关闭连接。错误码在 common.proto 中分配，Go 业务层使用 pkg/errcode。

生成文件已随项目提供。修改协议后使用 protoc 30.2 和 protoc-gen-go v1.36.6 重新生成，确保二者均在 PATH 中。

```sh
go install google.golang.org/protobuf/cmd/protoc-gen-go@v1.36.6
protoc -I api/proto --go_out=. --go_opt=module=card-game-server common.proto client.proto internal.proto
```

详见[产品需求](docs/PRD.md)与[技术设计](docs/TECH_DESIGN.md)。采用 [MIT 许可证](LICENSE)。
