# 前端研发里程碑与 Codex 执行任务单（TASKS — Godot 4.7.2）

> **协作说明**：前端在 `d:\Antigravity Projects\card-game-client` 独立开发，可与后端 `card-game-server` 并行推进。每个里程碑完成后需通过 Godot 无头自动化测试验收。

---

## F1：Godot 4.7.2 工程骨架 + 协议编解码器 + 双模式网络层

### 目标交付物
- `LICENSE`（MIT）、`.gitignore`、`README.md`、`project.godot`（`1280x720`, `canvas_items` + `expand`，注册 `NetClient`, `GameState`, `UIManager` 三个 Autoload）
- `scripts/net/codec.gd`：与 Go 后端完全一致的 Big-Endian 二进制封包拆包（`4B BodyLen + 2B CmdID + 4B Seq + Payload`，1MB 上限防护）
- `scripts/net/pb_wire.gd` & `scripts/net/pb_messages.gd`：零依赖纯 GDScript Protobuf v3 编解码器，先覆盖登录鉴权、心跳、错误码、`BattleReport`、英雄/装备基础消息
- `scripts/autoload/net_client.gd` & `scripts/net/mock_server.gd`：支持 `REAL`（HTTP Login + WebSocketPeer）与 `MOCK`（离线本地假数据）一键切换
- `tests/run_tests.gd`：无头验证 `codec.gd` 粘包/半包/超长包、`pb_wire.gd` 往返编解码一致性（含 `BattleReport` 完整嵌套结构）

### 可直接发给前端 Codex 的指令
```text
请先完整阅读根目录的 AGENTS.md、docs/FRONTEND_DESIGN.md 与 ../card-game-server/docs/TECH_DESIGN.md（第 3 节协议格式）。
现在开始执行前端里程碑 F1（Godot 4.7.2 工程骨架 + 二进制编解码 + 纯 GDScript Protobuf + 双模式网络层），严格按 docs/TASKS.md 中 F1 的交付物完成实现。
要求：所有 GDScript 必须带静态类型标注；完成后用 D:\Godot_v4.7.2\Godot_v4.7.2-stable_win64_console.exe 运行 `--headless --quit` 和 `--headless --script res://tests/run_tests.gd` 验证零报错后汇报结果。
```

---

## F2：HD-2D 2.5D 水浒 5vN 战场与战报播片 Demo（可立即运行试玩）

### 目标交付物
- `assets/configs/skill_vfx.json`：映射 10 位梁山好汉 40 个技能（`10011~10104`）的演出配置（`anim_type`, 颜色, 镜头震动）
- `scenes/battle/battle_25d.tscn` + `scripts/battle/battle_unit_3d.gd` + `scripts/battle/skill_vfx_player.gd` + `scripts/battle/battle_director.gd`：
  - 3D 梁山擂台场景 + 斜俯视 35° `Camera3D` + 暖色光照与地面阴影
  - 左侧 5 格我方 + 右侧 1~9 格动态排布敌方（支持 5v5 与 5v9）
  - 10 位好汉程序化 2D 纸片立绘（清晰标注姓名、定位色块、武器剪影）、3D 悬浮血条/怒气条/Buff 图标（眩晕/中毒/加攻）
  - 完整实现 4 套演出模板：`melee_dash`、`ranged_proj`、`aoe_sky`、`ally_aura` + 伤害飘字 + 死亡淡出
  - 战斗控制 HUD：当前回合数（如 `回合 3 / 20`）、`1x / 2x` 倍速切换、`跳过战斗` 按钮、结算弹窗（胜负 + 总伤害 `TotalDamage` + 奖励展示）
- 提供一个可直接按 F5 运行的离线 5v9 水浒战斗演示入口（内置完整多回合 Mock `BattleReport`，覆盖眩晕/中毒/加攻/大招/死亡），并在 `tests/run_tests.gd` 增加 `BattleDirector` 无头播片完整性测试。

### 可直接发给前端 Codex 的指令
```text
请阅读 AGENTS.md、docs/FRONTEND_DESIGN.md（第 2 节）与 ../card-game-server/docs/SKILLS_DESIGN.md，开始执行前端里程碑 F2（HD-2D 2.5D 水浒 5vN 战场与战报播片 Demo）。
确保在 Godot 4.7.2 编辑器中直接运行 battle_25d.tscn 就能看到 5 位梁山好汉对战 9 名敌军的完整 2.5D 播片（支持 1x/2x/跳过与 4 种技能演出），并在 tests/run_tests.gd 中补充无头播片逻辑测试。
```

---

## F3：登录 + 主城大厅 + 武将 10 槽位养成与 5 人布阵

### 目标交付物
- `scenes/login/login_scene.tscn`：账号输入、服务器地址配置、`离线演示 / 连接真实后端` 切换
- `scenes/lobby/lobby_scene.tscn`：顶部资源与 7 天称号栏、底部/侧边 7 大玩法入口（支持根据模块开关显示灰态，点击关闭模块弹出「该玩法暂未开放」）
- `scenes/modules/hero/hero_panel.tscn`（墨玉鎏金主题）：
  - 武将列表（已拥有高亮，未拥有显示碎片进度如 `20/30` 与「合成」按钮）
  - **武将主页待机动画**：主立绘持续轻微呼吸律动，每隔 3.5~5.5 秒自动触发一次招牌待机动作（亮兵/聚气粒子/光晕闪烁），点击立绘也可主动触发
  - **10 槽位装备面板**（左 5 右 5：武器 + 6 防具 + 3 饰品）、词条详情弹窗、已激活 3/6 件套效果高亮、专属武器合成入口
  - 「升品（R→SR→SSR）」与「升星（1→5 星）」面板
  - 4 技能详情卡（根据当前品质与星级实时计算并展示成长后的伤害倍率与 Buff 概率）
  - 5 人阵容布阵页（点击/交换 `Pos 1~5` 站位）

### 可直接发给前端 Codex 的指令
```text
请阅读 docs/FRONTEND_DESIGN.md（第 3 节）与 ../card-game-server/docs/PRD.md（2.1~2.4 节），开始执行前端里程碑 F3（登录、主城大厅、武将 10 槽位养成/升品/升星与 5 人布阵），并保证无头测试与编辑器运行零报错。
```

---

## F4：线上资源热替换（AssetManager）+ 本服 6 大模块 + 跨服 BOSS 战全量 UI

### 目标交付物
- **线上资源热替换系统（`AssetManager` Autoload + 清单打包工具）**：
  - `scripts/autoload/asset_manager.gd`：统一提供 `get_texture(asset_key: String, local_path: String)`，查找优先级：**线上热更缓存 `user://asset_cache/<sha256>.img` → 本地包内资源 `res://assets/art/...` → 极简纯色占位**。
  - 启动时异步拉取 `manifest.json`（`{"version": N, "overrides": {"shop_goods_101": {"url": "...", "sha256": "..."}}}`），下载变更图片并校验 SHA256 后落盘，支持运行时发出 `asset_updated(asset_key)` 信号无重启即时刷新商品图标/武将立绘。
  - `tools/build_asset_manifest.py`（或 GDScript 工具脚本）：传入图片覆盖目录即可一键生成带 SHA256 的 `manifest.json`，方便运营随时替换线上任意图标。
- **全量玩法面板**（严格按 `scenes/modules/<name>/` 独立目录实现，所有图标统一走 `AssetManager`，均在 Mock 与真实协议双模式下可交互）：
- `campaign`：主线第一章 5 关地图（`1-1 ~ 1-5`）+ 首通渐进送好汉与专属武器的惊喜获得弹窗 + 点击挑战跳转 `Battle25D`
- `gacha`：聚义寻访（武将池）& 神兵寻访（专武池）双页签、单抽/十连、50 抽保底进度条、抽卡结果展示
- `arena`：本服竞技场对手列表、发起 5v5 挑战播片、积分与 TopN 排行榜
- `shop`：商店列表、每日/终身限购标记与购买确认
- `monthlycard`：普通/至尊月卡卡片、剩余天数、激活与每日领奖
- `battlepass`：通行证等级经验条、免费/进阶双线领奖与进阶解锁
- `crossboss`：跨服 BOSS 战界面（大 BOSS 展示、本周剩余时间、今日剩余次数、发起挑战跳转 `Battle25D` 统计总伤害、跨服伤害榜、上周结算奖励与 7 天限时称号领取/佩戴）

### 可直接发给前端 Codex 的指令
```text
请阅读 ../card-game-server/docs/PRD.md（2.6~2.7 节）与 docs/TASKS.md 中 F4 的交付物，开始执行前端里程碑 F4（全量本服与跨服玩法 UI）。
所有模块严格放在 scenes/modules/<name>/ 与 scripts/modules/<name>/ 下，保持结构统一、可维护，并补全无头测试。
```

---

## F5：前后端真机联调 + Windows PC & Android APK 导出配置

### 目标交付物
- 补全 `pb_messages.gd` 中与后端 `card-game-server` 全量协议的映射并跑通联调（连接本地运行的 Go `allinone` 服务完成从登录到抽卡、养成、主线、竞技场、跨服 BOSS 战与模块热关闭提示的全链路）。
- 生成 `export_presets.cfg` 模板（配置 Windows Desktop 64-bit 与 Android Gradle/APK 导出参数、应用包名 `com.liangshan.cardrpg`、横屏锁定 `landscape`、网络权限 `INTERNET`）。
- 更新 `README.md`：写明 PC 运行与 Android APK 打包步骤（含 JDK 21 与 Android SDK 路径配置说明）。

### 可直接发给前端 Codex 的指令
```text
请阅读 docs/TASKS.md 中 F5 的交付物，完成前端与 Go 后端 allinone 的全量协议对齐联调、PC/Android 导出预设模板 export_presets.cfg 与 README 打包文档。
```
