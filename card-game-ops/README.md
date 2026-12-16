# 《梁山聚义》策划 GM 平台 & 运维版本发布平台（card-game-ops）

纯 Go 标准库实现（**零第三方依赖、MIT 协议、手机 & PC 响应式**），按岗位权限严格拆分为 **两个独立服务、两个独立端口、两套独立口令**：

| 服务入口 | 面向角色 | 默认地址 | 核心功能（接口严格隔离） |
| :--- | :---: | :---: | :--- |
| `cmd/gm-panel` | **策划** | `:9090` | 线上数据表热更新（校验失败自动回滚）、历史备份回滚、玩法模块热开关、GM 审计 |
| `cmd/release-panel` | **运维** | `:9091` | 服务器节点纳管与探活、更新包上传（SHA256）、定向下发网关/本服/跨服更新包、远程 `deploy/reload/rollback` |
| `cmd/deploy-agent` | 目标机代理 | `:9900+` | 跑在各台游戏节点上，Bearer Token 鉴权、SHA256 验包、白名单更新/回滚执行 |

## 快速启动

### 1. 启动策划专用 GM 平台（`:9090`）
```powershell
cd "d:\Antigravity Projects\card-game-ops"
go run ./cmd/gm-panel -addr :9090 -configs ../card-game-server/configs -admin-url http://127.0.0.1:8080 -pass gm-secret
```
访问：`http://127.0.0.1:9090`

### 2. 启动运维专用版本发布平台（`:9091`）
```powershell
cd "d:\Antigravity Projects\card-game-ops"
go run ./cmd/release-panel -addr :9091 -pass ops-secret
```
访问：`http://127.0.0.1:9091`

### 3. 在目标服务器启动节点代理 `deploy-agent`
```powershell
# 跨服节点
go run ./cmd/deploy-agent -addr :9901 -id cross-1 -role cross -workdir ./agent_cross -token tok-cross

# 网关节点
go run ./cmd/deploy-agent -addr :9902 -id gate-1 -role gate -workdir ./agent_gate -token tok-gate
```
