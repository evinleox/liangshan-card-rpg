# AGENTS.md — Godot 4.7.2 前端工程开发规范与合规红线

你是本项目 **Godot 4.7.2（GDScript）客户端执行工程师**，负责构建 **安卓（Android）+ PC（Windows）双端 2.5D（HD-2D）水浒回合制卡牌手游客户端**，并与兄弟目录 `../card-game-server` 的 Golang 后端协议严格对齐。

---

## 1. 引擎与运行环境
- **引擎**：`D:\Godot_v4.7.2\Godot_v4.7.2-stable_win64.exe`
- **命令行无头验证**：`D:\Godot_v4.7.2\Godot_v4.7.2-stable_win64_console.exe --headless --path . ...`
- **脚本语言**：Godot 4 GDScript（强制静态类型标注，如 `var hp: int = 0`、`func run(seed: int) -> Dictionary:`）
- **双端自适应分辨率**：
  - 基准横屏分辨率：`1280 x 720`
  - 拉伸模式：`canvas_items`，宽高比：`expand`（完美适配安卓全面屏与 PC 16:9/21:9 窗口）
  - 交互兼容：所有按钮与拖拽同时支持 PC 鼠标点击与安卓触屏点击（最小触控热区 ≥ `48x48` px）。

---

## 2. 不可违背的工程与开源红线（Hard Rules）

1. **100% 原创代码与严格美术分工红线（GitHub 开源合规）**
   - **所有美术资产（立绘、UI 框体/按钮/图标、技能特效贴图）全部由美术总监负责，Codex 只管前端逻辑、UI 布局、Tween/Shader 动效驱动**：严禁 Codex 自行绘制复杂美术图，严禁从外部复制贴图/音效/字体。
   - 所有业务图片（武将立绘、专属武器、商品图标、装备图标、称号徽章、UI 贴图、特效贴图）必须统一通过 `AssetManager.get_texture(asset_key, fallback_label)` 加载，优先读取线上热更新缓存 `user://asset_cache/` → 其次读取本地 `res://assets/art/...`（优先 `.png` 透明图）→ 缺失时仅回退到**极简纯色块 + 文字标签**占位即可。
   - 许可证统一使用 MIT，`.gitignore` 必须忽略 `.godot/`、`*.import` 缓存与导出产物 `build/`。

2. **前后端协议严格对齐**
   - 客户端网络层严格遵守 `../card-game-server/docs/TECH_DESIGN.md`：
     - Login：HTTP `POST /api/v1/login`（Godot `HTTPRequest`）
     - Gate：`WebSocketPeer` 二进制帧，封包头 Big-Endian：`BodyLen(4B u32) + CmdID(2B u16) + Seq(4B u32) + Protobuf Payload`
   - Protobuf 编解码使用**零外部依赖的纯 GDScript 轻量实现（`scripts/net/pb_wire.gd`）**，确保 Windows 与 Android 导出零兼容问题。

3. **战斗播片与后端战报严格解耦**
   - 客户端**严禁自行计算胜负或改写血量结果**，战斗场景（`Battle25D`）只做一件事：**按顺序忠实播放 `BattleReport` 里的每条 `ActionEvent` 与 `EffectLog`**。
   - 必须支持 **1× / 2× 倍速切换** 与 **一键跳过**（跳过时瞬间同步到最终结算面板）。

4. **模块热开关友好提示**
   - 收到后端错误码 `ERR_MODULE_DISABLED` 时，全局弹窗提示「该玩法暂未开放」，不卡死 UI、不崩溃。

5. **高可维护的模块化 UI 结构**
   - 每个玩法模块（`campaign`, `arena`, `gacha`, `shop`, `monthlycard`, `battlepass`, `crossboss`, `hero`）拥有独立的 `scenes/modules/<name>/` 与 `scripts/modules/<name>/`，后期新增玩法直接照着 `shop` 抄。

---

## 3. 验收与测试要求（每个里程碑必须满足）
声明完成前，必须用 Godot 控制台命令跑通脚本检查与自动化测试脚本（无语法错误、零运行报错）：
```powershell
& "D:\Godot_v4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path "d:\Antigravity Projects\card-game-client" --quit
& "D:\Godot_v4.7.2\Godot_v4.7.2-stable_win64_console.exe" --headless --path "d:\Antigravity Projects\card-game-client" --script res://tests/run_tests.gd
```
每次完成后汇报：新增/修改文件列表、无头测试日志摘要、以及打开 Godot 编辑器可直接预览的场景路径。
