# 四节点部署与验收

四个入口分别运行 Login、Gate、Game、Cross。默认使用内存存储。生产存储使用 MySQL 8 和 Redis 7。每个战区运行一个 Cross，每位玩家由一个 Game Actor 持有。以下命令从仓库根目录运行。

## 准备数据库

首次创建数据卷前，给 Compose 进程提供 `MYSQL_ROOT_PASSWORD` 和 `MYSQL_PASSWORD`。请通过密钥管理工具生成并保管这两个不同的密码。Compose 使用固定的业务库和用户名 `card_game`，服务仅需业务用户密码。端口仅映射到回环地址。

```sh
docker compose up -d --wait
docker compose ps
```

MySQL 官方镜像在空卷上自动执行 `migrations/001_init.sql`。已有数据卷需按实际版本单独执行迁移，修改环境变量不会修改已有用户的密码。Redis 开启 AOF。此 Compose 用于本机联调，Redis 默认没有密码，不能直接暴露到外网。

升级至 V1.2 时，Login 与 Game 连接 MySQL 后检查 `players` 表，自动为缺少的 `arena_coin`、`boss_coin` 列执行 `ADD COLUMN`，原玩家余额默认均为 0。首次升级需授予迁移账号 ALTER 权限，或由运维预先将这两列建为 `BIGINT NOT NULL DEFAULT 0`。已有列不会被重建。先升级 Cross、Game 再开放领奖，所有节点使用同一版配置和程序。升级前已经冻结的周榜奖励保留原有内容。

## 环境变量

| 变量 | 设置方式 |
|---|---|
| `STORAGE_DRIVER` | `memory` 或 `sqlredis`，四个进程保持一致 |
| `RPC_SECRET` | 四节点共享的随机高强度凭据，必填，独立于运维令牌 |
| `ADMIN_TOKEN` | Login 运维接口的 Bearer 令牌，生产环境请配置 |
| `CONFIG_DIR` | 默认 `configs`，Login、Game、Cross 需使用同一版配置文件 |
| `MYSQL_DSN` | sqlredis 模式下 Login、Game 必填，格式为 `user:password@host:port/database`，特殊字符需 URL 编码 |
| `REDIS_ADDR` | sqlredis 模式下所有节点必填，地址格式为 `host:port` |
| `REDIS_PASSWORD`、`REDIS_PREFIX` | 可选，同一部署使用相同密码和键前缀，不同战区使用独立命名空间 |
| `LOGIN_ADDR` | 默认 `127.0.0.1:9000`，内存模式下 Gate 也用此地址验证令牌 |
| `GATE_TCP_ADDR`、`GATE_WS_ADDR` | 默认 `127.0.0.1:9001`、`127.0.0.1:9002`，WebSocket 路径为 `/ws` |
| `PUBLIC_TCP_ADDR`、`PUBLIC_WS_URL` | Login 下发给客户端的可达地址，默认使用 Gate 地址。WS URL 需包含协议和路径 |
| `GAME_ADDR`、`CROSS_ADDR` | 默认 `127.0.0.1:9100`、`127.0.0.1:9200`，分别供 Gate 和 Login 访问 Game、Game 访问 Cross |
| `HEARTBEAT_TIMEOUT` | Gate 空闲超时，默认 `60s` |

Windows PowerShell 本机示例。先在当前会话设置好共享凭据与业务密码。内存模式只需共享凭据。

```powershell
$env:STORAGE_DRIVER = "sqlredis"
$encoded = [uri]::EscapeDataString($env:MYSQL_PASSWORD)
$env:MYSQL_DSN = "card_game:${encoded}@127.0.0.1:3306/card_game?timeout=5s&readTimeout=5s&writeTimeout=5s"
$env:REDIS_ADDR = "127.0.0.1:6379"
go test -count=1 -v ./internal/repo/sqlredis
```

使用隔离的测试库运行集成测试。MySQL 用例创建唯一测试账号，结束时按 UID 清理。Redis 用例用独立随机前缀并仅清理该前缀。未设置 `MYSQL_DSN` 或 `REDIS_ADDR` 时，对应真实服务用例自动跳过。默认测试仍使用 sqlmock 和 miniredis 检查事务与 Redis 脚本。

## 启动与停服

在四个继承相同配置的终端按顺序各执行一条命令。分机部署时，各进程的监听地址应绑定本机网卡，调用方应配置对应节点的可达地址。

```sh
go run ./cmd/cross
go run ./cmd/game
go run ./cmd/login
go run ./cmd/gate
```

节点间通过带 Bearer 鉴权的 HTTP 长连接 RPC 通信。Game 和 Cross 只应对可信服务网络开放。跨主机时请使用加密隧道或支持 TLS 的代理。对外 HTTP、WS 与 TCP 也应配置加密接入。不要向公网转发 `/internal/`、`/admin/` 或内部 RPC 端口。

登录、模块开关和配置重载沿用 README 中的接口。热更前先同步各节点的文件。Login 转发运维请求给 Game，Game 在 Redis 中保存模块开关，并在启动时恢复。配置切换在单个节点内原子完成，跨节点发布没有分布式事务。网络错误后应核对各节点配置并重新发布一致版本。

停服先停止 Login 和 Gate，再停止 Game，最后停止 Cross。各进程响应 SIGINT / SIGTERM，最多等待 30 秒。Game 排空已接受的请求并保存玩家，停服失败会返回非零退出码。发现版本冲突时旧 Actor 会拒绝后续请求，需排查重复持有同一 UID 的 Game 节点，核对审计后再恢复。

## 一致性边界

- MySQL 通过版本号防止覆盖，玩家和待写审计在同一个事务提交。正常运行按 Actor 定时、离线或停服触发保存。
- 竞技场以 Redis ZSET 的积分为准，防守阵容使用 Protobuf 快照。分布式模式下玩家在下一次加载或处理请求时按当前配置重新发布防守数据。
- Cross 启动时从 Redis 恢复当前周伤害、每日次数和上周结算结果。跨周时按 UTC+8 周一零点补结算。Redis 写入通过 WATCH 和事务检查战区版本。
- MySQL 和 Redis 之间没有跨库事务。异常断电可能丢失最近一次玩家保存之后的变动。跨服领奖等操作遇到不确定结果时应对照结算记录与资产审计核查，避免直接重放。
