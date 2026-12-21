# 前端研发里程碑与 Codex 执行任务单（TASKS — Godot 4.7.2）

> **协作说明**：前端在本次目标客户端根目录（含 `project.godot`）独立开发和验收，可与同一套目录下的后端 `../card-game-server` 并行推进。每个里程碑完成后需通过 Godot 无头自动化测试验收。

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
要求：所有 GDScript 必须带静态类型标注；完成后用 Godot 4.7.2 console 运行 `--headless --quit` 和 `--headless --script res://tests/run_tests.gd` 验证零报错后汇报结果。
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


---

## F6（视觉升级）：接入全部 33 张国风水墨成品美术资产

### 目标交付物
美术总监已完成首批 33 张国风水墨厚涂成品资产并归档至 `assets/art/`，本里程碑负责将其全部通过 `AssetManager` 接入 Godot 场景（严禁自绘替代图，仍保持 `user://asset_cache/` 热替换优先 + 缺图极简占位回退）：
1. **10 位好汉透明立绘**（`assets/art/heroes/hero_1001.png` ~ `hero_1010.png`）：
   - `BattleUnit3D`（2.5D 战场 `Sprite3D`）与 `HeroPanel`（武将主页待机立绘）全部加载透明底 `.png`，移除旧的去白底 Shader（因已是真透明 PNG，直接开启 `alpha_cut` / `transparent` 渲染即可，避免误伤林冲/卢俊义的白披风）。
2. **2.5D 梁山擂台地面与 4 套透明特效**（`assets/art/env/arena_floor.jpg`、`assets/art/vfx/vfx_slash.png` / `vfx_lightning.png` / `vfx_whirlwind.png` / `vfx_pillar.png`）：
   - `stage.gd` 将 `arena_floor.jpg` 作为 3D 擂台地面 `StandardMaterial3D.albedo_texture`（合理 UV 平铺 + 暖色火把光）。
   - `skill_vfx_player.gd` 使用 `Sprite3D` 加载对应透明 VFX 贴图：近战/斩击用 `vfx_slash.png`、雷法用 `vfx_lightning.png`、群体旋风用 `vfx_whirlwind.png`、全队加攻光环用 `vfx_pillar.png`（配合缩放/淡出 Tween 动效）。
3. **墨玉鎏金 UI 主题统一换装**（`assets/art/ui/ui_frame_gold.png`、`slot_frame_gold.png`、`btn_primary_gold.png`、`btn_battle_crimson.png`）：
   - 构建共享 `Theme` / `StyleBoxTexture`（合理设置九宫格 `texture_margin`），统一应用到大厅、武将页、7 大玩法面板的弹窗框体、主按钮（鎏金）与出战/挑战按钮（朱红鎏金）。
4. **10 把专属武器与饰品图标**（`assets/art/weapons/weapon_1001.png` ~ `weapon_1010.png`、`assets/art/equips/slot_7_ring.png` / `slot_8_necklace.png` / `slot_9_bracelet.png`）：
   - 武将 10 槽位界面、装备背包、神兵卡池、商店统一通过 `AssetManager` 加载对应透明图标并叠放在 `slot_frame_gold.png` 上（尚未出图的 `slot_1~6` 防具槽保持极简文字占位，等明日补图后自动生效）。
5. 补齐 `tests/run_tests.gd` 校验全部 33 张美术资产均可被 `AssetManager` 正常加载且无头运行零报错。


---

## F7（主界面 3D 化）：2.5D 宋代梁山主城 + 交互 NPC + 实时 3D 竞技场排名板

### 目标交付物
美术/技术美术已使用 Blender 5.2 导出 `res://assets/models/song_town.glb`（内置 8 个精准定位锚点 `Anchor_Campaign`, `Anchor_Hero`, `Anchor_Shop`, `Anchor_Gacha`, `Anchor_ArenaNPC`, `Anchor_ArenaBoard`, `Anchor_CrossBoss`, `Anchor_Pass`），本里程碑将主大厅 `scenes/lobby/lobby_scene.tscn` 升级为 **3D 宋代主城 2.5D 交互场景**：
1. **3D 宋代主城场景挂载（`scripts/lobby/town_3d.gd`）**：
   - 将 `res://assets/models/song_town.glb` 实例化到主大厅背景 3D 视口（或直接将 `lobby_scene.tscn` 根改为 3D + CanvasLayer HUD）。
   - 配置 **2.5D 斜俯视相机**（固定仰角约 48°~52°，默认纵览全城），支持 PC 鼠标左键拖拽 / 安卓单指滑动小范围平移浏览小城（限位在城墙范围内），以及滚轮/双指微调缩放；配置黄昏暖色 `DirectionalLight3D` + 阴影 + 广场灯笼暖光。
2. **城内可交互 NPC（6 位功能 NPC）**：
   - 读取 `.glb` 中对应 `Anchor_*` 节点的世界坐标，放置 2.5D 纸片立绘 NPC（优先复用 `AssetManager` 的透明好汉立绘如宋江/鲁智深/吴用/花荣/武松或简洁宋装 NPC 标牌，带持续呼吸律动 + 每 4 秒微动作）+ 头顶墨玉鎏金浮动名牌（`Label3D` 或 2D 投影标签）：
     - `Anchor_Shop` → **珍宝阁掌柜**（点击打开 `shop` 商店）
     - `Anchor_Gacha` → **招贤说书人**（点击打开 `gacha` 抽卡）
     - `Anchor_Campaign` → **聚义出征官**（点击打开 `campaign` 主线）
     - `Anchor_Hero` → **点将台教头**（点击打开 `hero` 武将 10 槽位）
     - `Anchor_ArenaNPC` → **演武总教头**（点击打开 `arena` 竞技场）
     - `Anchor_CrossBoss` → **战鼓传令官**（点击打开 `crossboss` 跨服 BOSS）
     - `Anchor_Pass` → **梁山账房**（点击弹出月卡 / 通行证快捷选择或打开 `battlepass` / `monthlycard`）
   - 每个 NPC 配 `Area3D` / `StaticBody3D` 碰撞盒，通过相机 Raycast 检测 PC 鼠标点击与安卓触屏点击（区分拖拽与点击，位移 < 10px 视为点击），点击时播放轻弹缩放反馈并打开对应模块（严格经过 `FeatureGate` 模块开关检查，关闭时弹出「该玩法暂未开放」）。
3. **3D 立体竞技场排名板（`Anchor_ArenaBoard`）**：
   - 在 `Anchor_ArenaBoard` 锚点正面挂载一块 `Sprite3D` / `MeshInstance3D`（尺寸贴合榜面约 `3.2m × 1.85m`），纹理绑定至 `SubViewport`！
   - `SubViewport` 实时渲染墨玉鎏金样式的 **「梁山演武英雄榜」**：标题 + 当前本服竞技场 **Top 3 玩家名、积分与战力**（自动从 `GameState` / `arena` 排行数据刷新），点击榜面本身同样直接打开 `arena` 竞技场面板！
4. **HUD 兼容保留**：
   - 顶部常驻资源栏（昵称 + 7 天称号徽章 + 战力 + 金币 + 钻石）与底部折叠/精简快捷按钮保留，既能逛 3D 小城点 NPC，也能一键直达任意模块。
5. **无头测试（`tests/f7.gd` 接入 `run_tests.gd`）**：
   - 验证 `song_town.glb` 成功加载且 8 个 `Anchor_*` 节点全部存在；
   - 验证所有 NPC 与 3D 排名板均正确绑定碰撞体与模块路由；
   - 验证点击 `shop` NPC 在开启/关闭模块开关时的正确行为，以及竞技场积分变化后 3D 排名板文本实时更新。


---

## F8（国际化与美术终版接入）：中日英三语切换 + 第三批 15 张成品美术接入

### 目标交付物
1. **中日英三语国际化（`zh_CN` / `en_US` / `ja_JP`）**：
   - 美术/策划已生成标准 Godot CSV 翻译表：`res://assets/i18n/ui.csv` 与 `res://assets/i18n/content.csv`（涵盖全部 UI、错误码、10 好汉、专属武器、10 槽位、4 套装、主线 5 关、招牌大招与 7 天称号）。
   - 在 `project.godot` 注册这两份 CSV 编译后的 `.translation`（或在 `GameState`/`I18n` Autoload 中支持 CSV 直接加载与 `TranslationServer.set_locale()` 切换，确保无头模式也能 100% 生效）。
   - 登录页与主城顶部设置提供 **三语切换按钮（简体中文 / English / 日本語）**，切换后即时刷新所有界面文案（含 3D 主城 NPC 浮标与 3D 竞技场英雄榜标题），并持久化保存到 `user://settings.cfg`。
   - 复用 `AssetManager` 支持线上热更新替换 `ui.csv` / `content.csv`。
2. **接入第三批 15 张成品美术资产**（均已归档至 `res://assets/art/`）：
   - 登录页背景接入 `env/bg_login.jpg`
   - 武将 10 槽位防具图标接入 `equips/slot_1_helmet.png` ~ `slot_6_boots.png`（10/10 装备槽图标全齐！）
   - 跨服 BOSS 战界面与 2.5D 战场敌方 BOSS 接入 `enemies/boss_cross_1.png`
   - 主线 PVE 战场敌方怪物接入 `enemies/enemy_shield.png`、`enemy_archer.png`、`enemy_captain.png`
   - 顶部 HUD 与运营面板接入 `ui/icon_diamond.png`、`icon_gold.png`、`icon_pass_token.png`、`title_plaque_gold.png`
3. **无头测试（`tests/f8.gd` 接入 `tests/run_tests.gd`）**：
   - 校验 `ui.csv` 与 `content.csv` 所有 Key 在 `zh_CN` / `en_US` / `ja_JP` 三列均非空；
   - 校验运行时切换三语后 `tr("APP_TITLE")`、`tr("ERR_MODULE_DISABLED")`、`tr("HERO_1007_NAME")` 返回正确译文；
   - 校验新增 15 张成品美术资产全部可被 `AssetManager` 正常加载。


---

## F9（商业级视觉与交互深度重构）：登录页重做 + 沉浸式 2.5D 宋城与自由漫步好汉 + 伪 Live2D Shader + 专属图标 HUD

### 背景与重构目标（彻底告别页游/白盒感，对标商业国风手游）
美术总监已完成商业级核心资产替换与全部角色封闭白洞重抠：
- `res://assets/art/ui/logo_title.png`（《梁山聚义》鎏金毛笔书法主 Logo）
- `res://assets/art/env/town_panorama_25d.jpg`（商业原画级 2.5D 沉浸式宋代主城全景，前景为开阔青石大道）
- `res://assets/art/ui/icon_mod_hero.png`, `icon_mod_campaign.png`, `icon_mod_arena.png`, `icon_mod_gacha.png`, `icon_mod_shop.png`, `icon_mod_monthlycard.png`, `icon_mod_battlepass.png`, `icon_mod_crossboss.png`（8 枚专属圆形鎏金功能图标）

### 目标交付物
1. **登录页商业级重构（`scenes/login/login_scene.tscn` & `scripts/login.gd`）**：
   - 全屏展示 `env/bg_login.jpg`，叠加轻柔飘动的暖金灯火星光粒子。
   - 上方居中展示 `ui/logo_title.png` 鎏金书法艺术字 Logo（严禁用普通系统文字当游戏主标题！）。
   - **彻底移除“服务器地址”直白输入框**，改为商业手游标准的**选服条**（默认显示 `一区 · 水泊梁山 [流畅]`，点击弹出选服列表：`一区 · 水泊梁山 (离线演示)`、`二区 · 聚义忠义堂 (本地后端)`，仅在选服弹窗底部折叠「开发者自定义地址」里保留自定义 URL 入口）。
   - 底部居中一颗大气朱红鎏金主按钮（`btn_battle_crimson.png` + 「踏入江湖」），账号密码收进右上角精致「切换账号」小按钮弹窗，语言切换器置于右上角。
2. **沉浸式 2.5D 宋代主城与自由漫步好汉（重构主城场景 `scenes/lobby/lobby_scene.tscn` & `scripts/lobby/town_25d.gd`）**：
   - **彻底解决“人物站屋顶 / 低模粗糙 / 树不真实”**：采用商业 2.5D 沉浸式宋城视差全景（`env/town_panorama_25d.jpg` 铺底，支持 PC 鼠标拖拽 / 安卓单指左右平滑浏览 + 轻微景深视差 + 暖色灯火与飘落秋叶粒子）。
   - **所有角色严格锚定在前景青石板街道可行走区域内（`y ∈ [0.64, 0.88]` 视口比例，脚底锚点 `bottom-center`，按 `y` 坐标自动透视缩放 + `z_index` 遮挡排序，脚下配柔和半透明椭圆地面接触阴影）**，绝对不可能出现站在屋顶上！
   - **固定交互 NPC 站在对应店铺门口地面上**：珍宝阁掌柜（左侧商店门口）、招贤说书人（右侧酒肆门口）、演武总教头（右侧演武榜旁）、聚义出征官（中央台阶前）、战鼓传令官与梁山账房，头顶精致半透明浮标，点击打开对应模块（走 `FeatureGate`）。
   - **实时 3D/2.5D 竞技场英雄榜**：精准嵌在右侧演武场亭台内，实时显示当前 Top 3 玩家名与积分，点击打开竞技场。
   - **玩家已拥有的梁山好汉在城内街道自由巡逻漫步**：读取 `GameState` 中玩家已拥有的最多 5 位好汉，自动在前景青石街道随机选点平滑步行（带柔和步伐微起伏 + 朝向自动左右翻转），到达后驻足 2.5~5 秒做待机呼吸，点击任意漫步好汉弹出原著风台词气泡（如「洒家这禅杖可不是吃素的！」）并可快捷跳转该武将详情页。
3. **伪 Live2D 呼吸衣袂 + 兵器扫光 Shader（`scripts/shaders/hero_live2d.gdshader`）**：
   - **彻底删除所有机械的 `rotation` / 左右平移生硬抖动代码**！
   - 编写 2D `canvas_item` Shader：严格锁死脚底 `UV.y == 1.0` 不动，上半身随 `sin(TIME)` 做细腻呼吸缩放与衣摆柔和风动正弦微摆；每隔 3.5~5.5 秒触发一次**斜向金色高光扫光（Metallic Sweep）+ 聚气星光粒子**（同时应用于武将主页立绘与主城驻足好汉）。
4. **商业级沉浸式 HUD（告别机械文字横排条）**：
   - 画面中央 80% 留给沉浸式宋城与漫步好汉。
   - 左上角：主角头像 + 昵称 + 7 天称号鎏金牌匾（`title_plaque_gold.png`）+ 战力。
   - 右上角：元宝/铜钱胶囊条（`icon_diamond.png` / `icon_gold.png`）+ 语言/设置紧凑图标。
   - 右下角 & 右侧：全部替换为 **8 枚专属圆形鎏金图标按钮（`ui/icon_mod_*.png`）+ 下方精致小字功能名**（`武将`/`招贤`/`珍宝`/`演武`/`跨服BOSS`/`月卡`/`通行证`，以及右下角放大突出的「出征」图标按钮），支持模块开关灰态与红点预留。
5. **无头测试（`tests/f9.gd` 接入 `tests/run_tests.gd`）**：
   - 校验登录页使用 `logo_title.png` 与选服列表（非裸服务器地址框）；
   - 校验主城 NPC 与自由漫步好汉的脚底坐标全部严格落在街道可行走区域内；
   - 校验 `hero_live2d.gdshader` 编译无错、8 枚 `icon_mod_*.png` 与 `town_panorama_25d.jpg` 全部加载成功。


---

## F10（骨骼动画与主城精简）：1 号位唯一展示 + 清除黄色粒子 + Godot 原生 `Skeleton2D` 骨骼动画

### 目标交付物
1. **主城只展示 1 位自有武将（严格读取 1 号位 `Pos 1`）**：
   - 修改 `scripts/lobby/town_25d.gd`：不再投放 5 名自有好汉，只投放玩家当前出战阵容 **1 号位（`Pos 1`）** 的武将（若 1 号位为空则取已拥有的第一位好汉）；当玩家在布阵页更换 1 号位武将时，主城中的展示武将自动刷新为新的 1 号位好汉。
2. **彻底清除武将身上的黄色粒子效果**：
   - 移除主城好汉（`street_actor.gd` / `town_25d.gd`）与武将主页（`portrait.gd` / `hero_panel.gd`）上所有附着在武将身上的黄色聚气粒子 / 黄色火星粒子节点，保持角色轮廓清爽干净（保留主城大环境的微弱飘叶/远处灯火即可）。
3. **真正的 Godot 4 原生 `Skeleton2D` 骨骼动画系统（`scripts/hero/hero_rig_2d.gd`）**：
   - 为主城 1 号位武将（并可复用于武将主页）构建真正的 **2D 骨骼蒙皮组件 `HeroRig2D`（`Node2D`）**：
     - **网格蒙皮 `Polygon2D`**：根据透明立绘纹理自动生成细分网格（至少 `10×14` 顶点网格与三角剖分），避免单矩形生硬变形。
     - **9 根 `Bone2D` 骨骼层级（`Skeleton2D`）**：
       - `Root`（锚定脚底中心）→ `Pelvis`（骨盆）→ `Torso`（胸腹）→ `Head`（头部）、`ArmL`（左臂）、`ArmR`（右臂/持兵侧）
       - `Pelvis` → `LegL`（左腿）、`LegR`（右腿）
     - **平滑顶点蒙皮权重**：基于顶点到各骨骼线段距离的高斯/反距离软权重归一化绑定至 `Polygon2D.bones`，确保骨骼弯曲时人物自然柔顺、无撕裂。
     - **`AnimationPlayer` 3 套真实关键帧骨骼动画**（设置 `playback_default_blend_time = 0.25` 平滑过渡）：
       1. `idle`：胸腹与肩膀柔和呼吸起伏、头部微幅顾盼、手臂持兵自然垂摆、双腿稳踩地面。
       2. `walk`：在主城青石大道巡逻移动时播放——**双腿交替迈步摆动、骨盆自然微起伏、双臂反向摆动、躯干微前倾**，随移动方向自动水平翻转。
       3. `flourish`（每 4~6 秒待机或玩家点击时触发）：**抬臂举兵亮招 + 挺胸抬头**的真实骨骼招牌动作，播放完毕平滑过渡回 `idle`。
4. **无头测试（`tests/f10.gd` 接入 `tests/run_tests.gd`）**：
   - 验证主城中玩家自有漫步武将数量严格等于 `1`，且其 `hero_id` 等于阵容 1 号位（更改 1 号位后自动切换）；
   - 验证武将节点子树中不存在任何黄色粒子（`CPUParticles2D` / `GPUParticles2D` 数量为 0）；
   - 验证 `HeroRig2D` 包含真实的 `Skeleton2D`（≥ 8 根 `Bone2D`）、带权重的细分 `Polygon2D` 蒙皮网格、以及 `AnimationPlayer` 的 `idle` / `walk` / `flourish` 三套动画均可正常播放且驱动骨骼旋转/位移变化。


---

## F11（3D 骨骼战斗与必杀技特写切屏）：真 3D 骨骼动作 + 必杀技全屏立绘与艺术字技能名

### 目标交付物
美术/技术美术已使用 Blender 5.2 生成全部 12 个带真实 `Skeleton3D` 与 6 套骨骼动画（`idle` / `run` / `attack` / `skill` / `hit` / `die`）的 `.glb` 模型并归档至 `res://assets/models/heroes/`（`hero_1001.glb` ~ `hero_1010.glb`, `enemy_soldier.glb`, `boss_cross_1.glb`）。本里程碑将 `Battle25D` 战斗演出全面升级为 **真 3D 骨骼战斗 + 必杀技全屏特写切屏**：
1. **3D 骨骼战斗单位（升级 `scripts/battle/battle_unit_3d.gd`）**：
   - 将战场单位从 2D `Sprite3D` 升级为加载对应 3D 骨骼模型（我方加载 `hero_<id>.glb` 朝向 `+X` 敌阵，敌方普通怪加载 `enemy_soldier.glb` 朝向 `-X`，跨服 BOSS 加载 `boss_cross_1.glb` 朝向 `-X`；保留无模型时安全回退）。
   - 接入模型自带的 `AnimationPlayer`（设置 `playback_default_blend_time = 0.15` 并随战斗 `1x / 2x` 倍速同步调节 `speed_scale`）：
     - 待机循环播放 `idle`；
     - 近战冲锋移动时播放 `run`（彻底告别僵硬平移碰一下！）→ 到达目标前播放真实挥砍骨骼动画 `attack`（大招播放 `skill`）→ 命中点触发受击特效与飘字 → 回位播放 `run` 并切回 `idle`；
     - 远程/全屏技能原地播放 `attack` 或 `skill` 骨骼动作并同步发射弹道/天降 VFX；
     - 受击单位播放 `hit` 后仰受击骨骼动画；
     - 死亡单位播放 `die` 倒地骨骼动画（播完停留倒地姿态并轻微淡暗）。
2. **必杀技全屏立绘特写切屏 + 艺术字技能名（`scripts/battle/skill_cutin.gd`）**：
   - 当任意单位释放 **终极技能（`ULTIMATE`）** 时，在 3D 骨骼动作释放前，于屏幕中央弹出极具冲击力的**必杀技特写切屏层（`CanvasLayer`）**：
     - 暗色水墨斜切速度线背景横贯屏幕中央 + 金红流光边框；
     - 施法者高清国风 2D 透明立绘（`AssetManager.get_texture("hero_%d")` 或 `boss_cross_1`）从侧翼猛然冲入屏幕中央，配合爆发缩放（怒吼特写冲击感）+ 轻微震屏；
     - 立绘正下方/斜跨位置弹出**超大号国风艺术字技能名**（粗墨描边 + 鎏金高光 + 朱红投影 + 重击砸入弹跳动效，如「**倒拔垂杨**」「**风雪山神破**」「**五雷天心法**」「**替天行道**」，自动走三语 `I18n` 翻译！）；
     - 切屏持续约 `0.85s`（`2x` 倍速下自动缩短至 `0.45s`，点击「跳过战斗」立即关闭不卡顿），随后立刻衔接 3D 骨骼大招 `skill` 与全屏特效！
   - 普通技能（`NORMAL`）释放时，在屏幕上方/施法者头顶弹出紧凑优雅的**国风小技能名飘条**（不打断节奏），让玩家清晰看到 3 普技轮换的每一个招式名！
3. **无头测试（`tests/f11.gd` 接入 `tests/run_tests.gd`）**：
   - 校验全部 12 个 `.glb` 均可加载且包含 `Skeleton3D` 与 `idle/run/attack/skill/hit/die` 全部 6 套动画；
   - 校验 `BattleUnit3D` 在攻击/受击/死亡/大招事件中正确切换到对应 3D 骨骼动画；
   - 校验释放 `ULTIMATE` 时触发 `SkillCutin` 显示施法者立绘与正确本地化技能名，且跳过战斗时立即清理特写层。


---

## F12（商业级 2.5D 骨骼战斗定版）：国风水墨 2D 原画 + `HeroRig2D` 真骨骼战斗动画 + 擂台去积木化

### 目标交付物
已彻底移除低模乐高 3D 小人（`assets/models/heroes/*.glb`）。本里程碑将战场全面升级为商业 2.5D 国风卡牌标准方案（**高颜值国风水墨 2D 透明原画 + Godot 原生 `Skeleton2D` 细分蒙皮真骨骼动作 + 必杀技全屏立绘切屏**）：
1. **扩展 `HeroRig2D`（`scripts/hero/hero_rig_2d.gd`）支持全套战斗骨骼动画与敌军/BOSS**：
   - 支持 10 位梁山好汉（`1001~1010`）、PVE 3 兵种敌军（`enemy_shield`, `enemy_archer`, `enemy_captain`）与跨服大 BOSS（`boss_cross_1`）透明立绘（根据朝向自动翻转，敌方朝左、我方朝右）。
   - 在已有 `idle`、`walk`、`flourish` 基础上，新增 **5 套真实 9 骨骼关键帧战斗动画**（带 `0.15s` 平滑混合与倍速 `speed_scale` 同步）：
     - `run`：大步幅交替迈腿冲锋 + 躯干前倾 + 兵器后蓄；
     - `attack`：真实蓄力后仰抬臂 → 爆发前倾挥砍/刺出 → 收招归位（绝不再是僵硬平移碰一下！）；
     - `skill`：下蹲蓄势 → 高举兵器/令旗向天释放 → 强力下劈/前推；
     - `hit`：受击瞬间躯干与头部后仰受挫 + 轻微闪白受击反馈；
     - `die`：膝盖弯折、身体倾倒落地并轻微暗化。
2. **升级 `BattleUnit3D`（`scripts/battle/battle_unit_3d.gd`）使用 `SubViewport` + `HeroRig2D` 投影至 3D 擂台**：
   - 每个单位通过独立透明 `SubViewport` 实时渲染自己的 `HeroRig2D` 骨骼动画并贴至 3D `Sprite3D`（脚底精准贴地 + 柔和地面接触阴影 + 真实 3D 景深遮挡），100% 展现高颜值国风水墨厚涂立绘！
   - 完整衔接 F11 的 **必杀技全屏怒吼立绘切屏（`skill_cutin.gd`）**、普技小招式横幅与 4 套透明技能特效（`vfx_slash / vfx_lightning / vfx_whirlwind / vfx_pillar`）。
3. **擂台去积木化美化（`scripts/battle/stage.gd`）**：
   - 移除截图里违和的纯色三角锥火盆与粗糙方块旗杆，保留 `arena_floor.jpg` 高精青石板擂台地面 + 精致暗金石台边缘 + 柔和暖色氛围光与微弱漂浮火星，把视觉焦点 100% 留给高颜值的水墨好汉与华丽技能特效！
4. **无头测试（`tests/f12.gd` 接入 `tests/run_tests.gd`）**：
   - 验证 `HeroRig2D` 对 10 好汉 + 3 敌兵 + 1 BOSS 均能正常构建 `Skeleton2D` 并播放全部 8 套动画（`idle/walk/flourish/run/attack/skill/hit/die`）；
   - 验证 `BattleUnit3D` 使用 `HeroRig2D` + 2D 透明原画渲染、零乐高 GLB 依赖，且攻击/大招/受击/死亡/切屏/跳过流程全部通过。


---

## F13（商业级战斗 UI 全面换代）：精雕三层缓动血条 + 鎏金渐变艺术字切屏 + 底部 5 人实时战况栏 + 战绩结算页

### 目标交付物
美术总监已完成商业级战斗 UI 五大核心资产并归档至 `res://assets/art/ui/`：
- `battle_bar_frame.png`（精雕鎏金血条/怒气外框）
- `battle_round_banner.png`（顶部龙云鎏金回合牌匾）
- `battle_ctrl_btn.png`（右上角圆形鎏金倍速/跳过按钮底框）
- `battle_hero_frame.png`（底部 5 人实时状态头像战框）
- `cutin_banner_bg.png`（必杀技朱红水墨鎏金斜切横幅）

全面替换现有简陋战斗 UI，达到**商业一线国风卡牌手游标准**：
1. **角色头顶商业级「三层缓动血条 + 流光怒气条」（重构 `battle_unit_3d.gd` 头顶 HUD）**：
   - 彻底移除粗糙纯色方框，改用 `battle_bar_frame.png` 精雕鎏金外框。
   - **三层动态血条**：深墨底槽 → **白色延迟缓动扣血条（受击先瞬间扣真实绿/红血，白条延迟 `0.28s` 平滑缩进，打击感拉满！）** → 前景渐变翡翠绿（我方）/ 暗朱红（敌方）真实血条（含分段刻度线）。
   - 下方纤细鎏金怒气条：满 100 怒气时整条怒气槽金色脉冲发光提示大招就绪；下方精致小巧 Buff 徽章（眩晕/中毒/加攻 + 剩余回合数）。
2. **必杀技特写切屏与商业级艺术字技能名（重构 `scripts/battle/skill_cutin.gd`）**：
   - 切屏底图采用 `ui/cutin_banner_bg.png` 横贯屏幕中央（配合暗角压暗与轻微镜头震动）。
   - **彻底重做艺术字技能名（编写 `scripts/shaders/gold_calligraphy.gdshader`）**：
     - 对超大号技能名施加**金属鎏金垂直渐变 Shader**（顶部亮香槟金 `#FFF5C0` → 中部赤金 `#E6A825` → 底部古铜 `#7C4308` + 动态扫光高光条）+ 厚重水墨黑描边 + 深朱红立体投影 + 右侧配一枚精致朱红方印章（「必杀」/「绝技」），配合重击砸入弹性缩放与消散淡出！
   - 普通技能（`NORMAL`）释放时，在施法者上方弹出紧凑水墨金边小招式横幅，绝不生硬丑陋。
3. **商业级战斗全局 HUD（重构 `scripts/battle/battle_hud.gd`）**：
   - **顶部中央**：`battle_round_banner.png` 龙云牌匾展示「第 X / 20 回合」与双方存活人数对比（我方蓝玉点 vs 敌方朱红点）。
   - **右上角**：`battle_ctrl_btn.png` 圆形鎏金按钮展示 `1x/2x` 倍速与 `跳过`。
   - **底部中央（商业回合制卡牌灵魂）**：5 位我方出战好汉的**实时半身头像战况栏**（套用 `battle_hero_frame.png`，实时显示每人的血条 + 怒气条 + 满怒金框发光微上浮 + 阵亡灰态，大招释放瞬间对应头像高亮闪烁）。
4. **商业级伤害飘字与战绩结算面板**：
   - 伤害飘字区分普通（白金抛物线）、大招重击（超大赤金渐变 + 弹跳）、治疗（翠绿上浮）、护盾（冰蓝）、中毒（暗紫）。
   - 结算弹窗升级为商业水墨鎏金大横幅（胜利金光 / 惜败冷墨）+ **5 位好汉本场输出统计条（伤害数值与占比进度条）** + 战利品图标网格 + 鎏金「继续」按钮。
5. **无头测试（`tests/f13.gd` 接入 `tests/run_tests.gd`）**：
   - 验证 5 张新战斗 UI 资产与 `gold_calligraphy.gdshader` 全部加载/编译通过；
   - 验证受击时三层血条白条延迟缓动触发、底部 5 人头像栏实时同步血量/怒气/死亡态、必杀技切屏使用 `cutin_banner_bg.png` 与鎏金渐变艺术字、结算页正确展示输出占比统计。

---

## F14：战斗场景全 3D 实景化（宋代梁山演武擂台 + 体积暮色雾效 + 动态灯光）

美术总监已使用 Blender 5.2 建模完成统一 PBR 材质的 3D 宋代梁山演武实景擂台 `res://assets/models/battle_arena_3d.glb`（已通过 Godot 4.7.2 导入校验）：
- 包含前景青石板擂台（`y = 0` 战斗平面，宽 `15.6m` × 深 `9.0m`）、雕花望柱石栏杆、石阶、4 座宋代石灯笼；
- 中景二层飞檐聚义厅、左右箭楼、城垣战旗、宋画古松；
- 远景 3 层环形 3D 梁山山峦（`Mtn_Near` / `Mtn_Mid` / `Mtn_Far`）。

彻底移除此前「裸地板 + 扁平 2D 背景图」的割裂方案，升级为全 3D 实景演武战场：
1. **接入 3D 实景演武擂台（重构 `scripts/battle/stage.gd` 与 `scenes/battle/battle_25d.tscn`）**：
   - 在 `stage.gd` 中实例化 `res://assets/models/battle_arena_3d.glb` 作为主战场容器（命名为 `Arena3D`），移除旧版程序化堆叠方盒子地台与裸 `PlaneMesh`（保留 `AssetManager` 对 `arena_floor` 贴图的热替换能力：若线上热更了 `arena_floor`，动态覆盖 `Arena_FightDeck` 网格的 `albedo_texture`）。
   - 彻底移除 `scenes/battle/battle_25d.tscn` 中的 2D `Sky/Mountains`（`CanvasLayer` 扁平背景图），改用真正的 3D 天空与远山景深。
2. **商业级 3D 环境光、暮色天空盒与指数深度雾效（`WorldEnvironment`）**：
   - 将 `WorldEnvironment` 升级为 `background_mode = BG_SKY`，配置 `ProceduralSkyMaterial` 打造宋画暮色渐层天穹（天顶深青墨 `#182230` → 地平线暖赭金 `#704b38`）。
   - 开启 **指数深度雾效（`fog_enabled = true`，`fog_mode = FOG_MODE_EXPONENTIAL`）**，雾色与地平线暮色衔接（`#2a303c`），雾密度 `0.016–0.022`、`fog_sky_affect = 0.45`，让中景聚义厅与 3 层 3D 远山自然呈现国画空气透视与远景消融感。
   - 开启柔和 `glow_enabled = true`（仅作用于灯笼自发光与技能特效的高亮泛光），开启 `tonemap_mode = TONE_MAPPER_ACES` 提升整体电影级质感。
3. **动态灯笼暖光与落日方向阴影**：
   - 在 4 座 3D 石灯笼位置（Godot 坐标系：`(-7.5, 2.0, -4.45)`、`(7.5, 2.0, -4.45)`、`(-2.2, 2.1, -4.65)`、`(2.2, 2.1, -4.65)`）放置 4 盏暖橘色 `OmniLight3D`（带轻微随机摇曳呼吸动画，模拟真实烛火摇曳），照亮擂台边缘与角色背光轮廓。
   - 保留并微调漂浮火星粒子 `CPUParticles3D`，与暖橘灯笼和暮色方向光 `Sun`（开启阴影 `shadow_enabled = true`）融为一体。
4. **镜头构图与 5vN 站位微调（确保前景战阵 + 中景聚义厅 + 远景群山同框）**：
   - 微调 `Camera3D` 视角（建议 `position = Vector3(0.0, 6.2, 12.8)`、`rotation_degrees = Vector3(-23.5, 0, 0)`、`fov = 36.0`），既保证 5v9 双方全部武将/血条清晰无遮挡，又能完整展现石栏杆、石灯笼、聚义厅飞檐、箭楼与 3D 远山轮廓！
   - 同步校验 `battle_unit_3d.gd` 的脚底接触阴影紧贴 `y = 0.02` 青石板表面，不穿模不悬空。
5. **无头测试（`tests/f14.gd` 接入 `tests/run_tests.gd`）**：
   - 验证 `battle_arena_3d.glb` 成功实例化且包含关键 3D 节点（`Arena_FightDeck`、`Mid_JuyiHall`、`Mtn_Near`/`Mtn_Mid`/`Mtn_Far` 等）；
   - 验证旧 2D `Sky/Mountains` 扁平背景已移除、`WorldEnvironment` 已启用 `BG_SKY` 与深度雾效 `fog_enabled == true`；
   - 验证 4 盏灯笼 `OmniLight3D` 存在且与 5vN 战斗流程、F1–F13 全部既有测试 0 回归。

---

## F15：战斗场景旗舰级 2.5D 手绘实景化 + 顶栏商业级阵营总血槽（彻底消灭低模与圆点）

美术总监已绘制商业一线水准的**一体化透视 2.5D 宋代梁山演武全景图** `res://assets/art/env/battle_arena_stage_25d.jpg`（下半幅为开阔青石板演武石台与铜鼎火光倒影，中景为雕花石栏、4 座燃烧青铜火盆、朱漆飞檐聚义厅、古松与战旗，远景为水墨暮色群山），并已从工程彻底删除低精度 `battle_arena_3d.glb` 与 `tools/build_battle_arena.py`。

彻底重构战斗场景渲染与顶部 HUD，全面对齐一线商业国风回合制卡牌手游标准：
1. **一体化 2.5D 商业手绘战场（重构 `scenes/battle/battle_25d.tscn` 与 `scripts/battle/stage.gd`）**：
   - 彻底移除对 `battle_arena_3d.glb` 的加载与任何低模 3D 地板/建筑网格，杜绝低精度建模穿帮。
   - 在 `Battle25D` 底层 `CanvasLayer`（`layer = -1`）铺设全屏 `TextureRect` 加载 `battle_arena_stage_25d.jpg`（通过 `AssetManager.get_texture("battle_arena_stage_25d", "res://assets/art/env/battle_arena_stage_25d.jpg")` 支持线上热替换，`expand_mode = EXPAND_IGNORE_SIZE`，`stretch_mode = STRETCH_KEEP_ASPECT_COVERED`）；`WorldEnvironment` 设为 `background_mode = BG_CANVAS`（`background_canvas_max_layer = -1`），让 3D 角色层无缝叠合在 2.5D 手绘青石板擂台之上。
   - **严密透视对位与活体氛围**：
     - 微调 `Camera3D` 俯仰角与 5vN 站位投影区域，确保全部我方 5 人与敌方 1–9 人**精准脚踏画面下半幅青石板演武区内**（绝不踩上石栏杆、石阶或火盆），脚底保留柔和椭圆接触阴影紧贴地面。
     - 在画面 4 座手绘青铜火盆对应位置叠加柔和动态**暖橘火光呼吸光晕 + 漂浮火星粒子（`CPUParticles3D`）**，并保持角色受击/大招时的轻微镜头震动与背景微联动（无穿帮黑边，背景预留约 `4%` 缩放安全边距以配合震屏）。
2. **商业级战斗顶栏「双翼阵营总血量条」（重构 `scripts/battle/battle_hud.gd`）**：
   - **彻底删除 `_dots()` 及所有圆形点数（`draw_circle`）！**
   - 保留中央 `battle_round_banner.png` 鎏金龙云牌匾与书法「第 X / 20 回合」。
   - 在中央牌匾左右两侧对称绘制**商业级斜切鎏金边框「阵营总血量对比条」**：
     - 左侧（我方「梁山」）：深墨底槽 + 白色延迟缓动扣血条 + 翡翠青绿渐变总血量条（向右汇向中央牌匾），条上方精致呈现阵营名「梁山」与简洁存活数 `5/5`（纯数字文本，绝无圆点！）。
     - 右侧（敌方「官军」/ 跨服 BOSS 战显示「方腊」）：镜像对称的暗朱红渐变总血量条 + 延迟白条缓动，条上方呈现阵营名与简洁存活数（或 BOSS 血量百分比）。
   - 实时根据 `director.units` 双方当前总血量与最大总血量平滑更新，战斗态势一目了然。
3. **测试更新（新增 `tests/f15.gd` 并更新 `tests/run_tests.gd`）**：
   - 将 `tests/run_tests.gd` 中依赖已删除 `battle_arena_3d.glb` 的旧 F14 断言替换为 `tests/f15.gd`；
   - `tests/f15.gd` 验证：`battle_arena_stage_25d.jpg` 正常加载且支持 `AssetManager` 热替换、场景中无低模 `Arena3D` 网格、5v9 全部单位屏幕投影落在下半幅青石板安全区内、`battle_hud.gd` 中无圆点绘制且左右阵营总血条随战斗实时扣减；
   - 运行 Godot 4.7.2 无头全量测试确保 0 报错通过。

---

## F16：登录页与武将养成/行囊背包界面商业级精修

对标一线国风卡牌手游（《三国志幻想大陆》《逆水寒》）UI 品质，全面重构登录页（`scripts/login.gd`）与武将养成/背包系统（`scripts/modules/hero/hero_panel.gd`），彻底消除纯文本列表、黑底方盒子与简陋弹窗感：

1. **商业级旗舰登录页重构（`scripts/login.gd`）**：
   - **活体电影感背景**：为登录页背景 `bg_login.jpg` 增加极缓镜头微呼吸缩放（Ken Burns `1.00 ↔ 1.05` 循环缓动）+ 底部深墨暗角渐层遮罩（稳稳托住底部交互区，不破坏中上幅山水构图）+ 飘散金墨流萤粒子。
   - **主标题与「进入江湖」按钮**：保留 `logo_title.png` 书法艺术字并叠加细腻呼吸微光；底部「进入江湖」主按钮（`btn_battle_crimson.png`）复用 `gold_calligraphy.gdshader` 金属鎏金动态扫光与柔和脉冲光晕，按下具干脆弹性缩放反馈。
   - **商业化区服选择条与选服弹窗**：
     - 彻底移除生硬方框与 `[ 流畅 ]` ASCII 拼接文本，改用半透明墨玉鎏金卷轴条：左侧内置**翠玉绿/琥珀黄呼吸状态灯珠**、居中展示区服名、右侧配精致鎏金「换区 ▸」角标。
     - 选服弹窗升级为**商业双列区服卡片**（清晰标注「推荐」「流畅」「本地联调」彩色徽章 + 选中态鎏金描边 + 折叠式自定义服入口）。
   - **顶部极简胶囊功能键 & 底部合规微标**：
     - 右上角「切换账号」「语言切换」收束为精致半透明墨玉鎏金圆角胶囊按钮，绝不抢主视觉；
     - 底部居中极细半透明版本与开源微标（`v1.0.0 · 梁山聚义 · MIT Open Source`）。
   - **商业级账号弹窗**：清晰区分「离线试玩（免密一键开玩）」与「联机登录」，支持密码显隐切换与直观错误提示。

2. **武将养成主界面商业化重做（`scripts/modules/hero/hero_panel.gd`）**：
   - **聚义殿景深舞台（`scripts/shaders/hero_stage_bg.gdshader`）**：
     - 彻底移除居中粗糙黑底方盒子，全屏底层接入 `AssetManager.get_texture("hero_hall_bg", "res://assets/art/env/battle_arena_stage_25d.jpg")`，通过 `hero_stage_bg.gdshader` 实现**电影级背景柔焦景深 + 中央演武石台暖金天光聚光 + 左右边缘深墨玉渐暗压边**，让中间站立的 `HeroRig2D` 骨骼动画武将如置身实景大殿！
   - **左侧「好汉名录」升级为商业头像卡片流**：
     - 彻底告别纯文字按钮！每张卡片使用 `battle_hero_frame.png` 渲染武将半身头像（支持 `battle_portrait.gdshader` 精准裁切与未拥有灰态）+ 稀有度色标（`SSR` 鎏金 / `SR` 紫玉 / `R` 青铜）+ 姓名 + 星级或碎片进度条（集齐可合成时金色边框脉冲提示），选中态带鎏金外发光。
   - **中央「聚义石台 + 10 槽装备环绕 + 战力面板」**：
     - 武将 `HeroRig2D` 直接站立于中央聚光演武石台（带柔和脚底投影，点击挥舞武器动作）；
     - 左右各 5 个精雕 `slot_frame_gold.png` 装备槽（空槽显示半透明对应部位图标底纹而非粗糙大加号；已穿戴展示精致装备图 + 品质边框 + 3/6 件套激活流金扫光）；
     - 武将脚下悬浮**鎏金战力横牌** + 4 维属性（生命/攻击/防御/速度）精美墨玉胶囊格 + 简洁套装激活标签（点击弹窗查看完整 3/6 件套说明）。
   - **右侧「分栏养成面板（技能展示 + 升品升星）」**：
     - 顶部快捷入口「行囊（背包）」「布阵」升级为精致鎏金图标胶囊按钮；
     - 4 张技能卡（3 普通技 + 1 终极技）采用商业排版：终极技加朱红「必杀」方印与鎏金边框，动态高亮显示随星级/稀有度成长的倍率数值；
     - 底部「升品」「升星」区配备**直观碎片进度条（`当前/需求`）**、金币消耗预览与可升级脉冲金光提示。

3. **「行囊（背包）」全面重构为商业级左右分栏大面板**：
   - **顶部 5 大分类标签页**：`全部` / `专属武器` / `防具` / `饰品` / `碎片`（终于支持在行囊内完整查看已拥有的全部好汉碎片与专属武器碎片，并支持一键合成/跳转）。
   - **左侧 4 列精雕网格**：每个格子套用 `slot_frame_gold.png`，显示道具/装备/碎片图标、右下角数量或已穿戴归属角标、选中态鎏金高亮。
   - **右侧实时详情卡片**：点击左侧任意装备或碎片，右侧即时渲染大图预览、品名、归属武将、主属性、全部随机词条、所属 3/6 件套效果进度，以及底部醒目的一键「穿戴 / 卸下 / 换装 / 合成」商业主按钮。

4. **无头测试（`tests/f16.gd` 接入 `tests/run_tests.gd`）**：
   - 验证 `hero_stage_bg.gdshader` 编译通过、登录页无 ASCII `[` 拼接区服文本且选服/账号弹窗工作正常；
   - 验证武将页左侧头像卡流包含 10 张带头像的卡片、中央无丑陋黑盒遮挡、装备 10 槽与技能/升品升星交互正常；
   - 验证行囊大面板 5 大分类标签页（含「碎片」页）切换筛选、右侧实时详情联动与穿戴/合成按钮工作正常，且 F1–F15 全量测试 0 回归。

---

## F17：其余 7 大核心功能模块全面商业化统一精修（零纯色 AI 方框 + 统一雕金水墨手绘 UI 与国风字体）

全面对齐登录页、武将养成页与战斗界面的商业旗舰标准，将**抽卡、主线关卡、竞技场、跨服 BOSS、商店、通行证、月卡**全部 7 大模块一次性升级为商业可发布级国风界面。

### 全局硬性规范（所有 7 个模块必须严格遵守）
- **严禁纯色深绿 `StyleBoxFlat` 方框或圆角胶囊**：将 `scripts/modules/gameplay.gd` 改为继承 `res://scripts/ui/jade_page.gd`，所有顶栏返回键、刷新键、页签、卡片、列表行（`row_panel`）、排行榜（`ranking`）、奖励弹窗（`rewards_popup`）全部统一使用 `jade_page.gd` 的手绘九宫格纹理（`ui_card_ink`、`ui_card_crimson`、`ui_bar_scroll`、`ui_frame_gold`、`slot_frame_gold`、`btn_primary_gold`、`btn_battle_crimson`、`battle_round_banner`）！
- **统一国风双字体**：所有模块大标题、卡池名、章节名、BOSS 名、商品/特权标题与主按钮使用 `InkTheme.brush_font()`（马善政毛笔楷书）；所有正文与数值继承 `InkTheme.body_font()`（思源宋体 SemiBold）。
- **统一实景景深背景**：告别单一深色纯底！按模块氛围复用 `hero_stage_bg.gdshader` 电影级柔焦景深：
  - 抽卡 / 主线 / 月卡：水墨梁山全景（`bg_login.jpg` 柔焦聚光）；
  - 竞技场 / 跨服 BOSS：梁山演武实景擂台（`battle_arena_stage_25d.jpg` 柔焦聚光）；
  - 商店 / 通行证：宋代汴京街市全景（`town_panorama_25d.jpg` 柔焦聚光）；
  - 同时保留 `AssetManager` 按模块 key（`ui_gacha` / `ui_campaign` 等）的线上热替换能力。

### 分模块商业化重构清单
1. **聚义招贤 / 神兵阁（`scripts/modules/gacha/gacha_panel.gd`）**：
   - 顶部「好汉招贤」「专属神兵」采用 `framed(..., 12)` 雕金/朱红切换页签；
   - 主舞台展示主打 5 位好汉立绘卡（`ui_card_ink` + `battle_hero_frame.png` + 姓名书法字）或 10 把专属神兵（`slot_frame_gold.png` 精雕网格）；
   - 底部雕金保底进度条（`保底 X / 60`）+ 左侧雕金「单抽」+ 右侧朱红鎏金「十连抽」（叠加 `gold_calligraphy.gdshader` 动态扫光）；
   - 抽卡结果弹窗升级为「招贤金榜 / 神兵出世」仪式感十连网格弹窗（`ui_frame_gold` + 精雕碎片/装备卡 + 渐次金光显现动画）。
2. **主线关卡地图（`scripts/modules/campaign/campaign_panel.gd`）**：
   - 5 个第一章关卡以错落山路节点排布，节点之间绘制**鎏金虚线征战路线**串联；
   - 当前推进关卡采用 `ui_card_crimson` 朱红高亮 + 呼吸光晕，已通关关卡加朱红「已破」印章，未解锁关卡墨灰锁定态；
   - 清晰展示首通赠送的好汉/神兵图标奖励，点击「迎战 / 挑战」无缝进战。
3. **本服竞技场（`scripts/modules/arena/arena_panel.gd`）**：
   - 顶部雕金横牌展示「我的积分 · 当前排名」；
   - 左侧对手列表每行使用 `ui_card_ink` 战帖卡片（带战力/积分徽标 + 朱红「挑战」主按钮）；
   - 右侧 Top 50 榜单升级为 `ui_card_ink` 雕金榜单，**第 1/2/3 名配备金/银/铜专属名次徽章与高亮底纹**，玩家自身行高亮标出。
4. **跨服 BOSS 战（`scripts/modules/crossboss/crossboss_panel.gd`）**：
   - 左侧霸主讨伐台：`ui_card_crimson` 暗金朱红主卡，高燃展示 `boss_cross_1.png`（方腊大统领）+ 聚光光晕 + 实时倒计时牌匾 + 累计伤害/排名/剩余次数雕金条 + 朱红「讨伐魔头」主按钮 + 底部「领取周榜奖励」「7 日称号阁」雕金按钮；
   - 右侧跨服 Top 50 伤害榜共用金银铜前三名商业排版；「称号阁」弹窗同步使用雕金卡片与 `title_plaque_gold.png`。
5. **梁山商行（`scripts/modules/shop/shop_panel.gd`）**：
   - 彻底告别单列长条！重构为 **3 列商业货架商品卡片网格**（每张商品卡用 `ui_card_ink`，内含大号 `slot_frame_gold` 图标、书法商品名、限购角标、铜钱/元宝价格牌与雕金「购买」按钮 / 「已售罄」灰态印章）。
6. **聚义通行证（`scripts/modules/battlepass/battlepass_panel.gd`）**：
   - 顶部赛季等级横幅采用 `ui_card_crimson`（赛季徽标 + `icon_pass_token.png` + 鎏金经验进度条 + 朱红「解锁豪侠令」按钮）；
   - 下方每级奖励行用 `ui_card_ink` 清晰划分「免费江湖轨」与「豪侠金令轨（未解锁加锁标，可领取高亮金光）」。
7. **月卡特权（`scripts/modules/monthlycard/monthlycard_panel.gd`）**：
   - 左右对称两张尊享特权御赐令牌大卡：左卡「梁山月卡」（`ui_card_ink` 墨玉雕金），右卡「至尊豪侠卡」（`ui_card_crimson` 朱红鎏金）；
   - 清晰展示大号元宝/令旗图标、立得元宝 + 每日返还高亮条款、剩余天数鎏金牌匾、底部「激活/续费」+「今日领取」双主按钮。
8. **无头测试与全模块截屏终审（`tests/f17.gd` 接入 `tests/run_tests.gd`）**：
   - 验证全部 7 个模块正常加载实景景深背景、零 `StyleBoxFlat` 退化卡片、`InkTheme.brush_font()` 生效、核心交互（抽卡/主线/竞技场/跨服BOSS/商店/通行证/月卡）0 回归；
   - 运行 Godot 4.7.2 无头全量测试（F1–F17 全绿）并顺手渲染 `build/f17-gacha.png`、`build/f17-campaign.png`、`build/f17-arena.png`、`build/f17-crossboss.png`、`build/f17-shop.png`、`build/f17-battlepass.png`、`build/f17-monthlycard.png` 供美术总监逐张终审！

---

## F18：宋代 4 货币体系全面接入 + 全场景国风背景音乐（5 首 BGM）与战斗音效系统（AudioManager）

美术与音频总监已完成全部新资源制作、超精抠图并导入 Godot 4.7.2：
- **新货币图标**：`res://assets/art/ui/icon_arena_coin.png`（演武令）、`res://assets/art/ui/icon_boss_coin.png`（忠义勋），与既有 `icon_gold.png`（铜钱）、`icon_diamond.png`（金锭）构成完整宋代 4 货币图标套件；
- **5 首原创宋风五声调式循环 BGM（`res://assets/audio/bgm/`）**：
  - `bgm_login.wav`（登录界面）
  - `bgm_town.wav`（主城 / 聚义厅主界面）
  - `bgm_hero.wav`（武将养成 / 装备行囊界面）
  - `bgm_crossboss.wav`（跨服 BOSS 讨伐界面）
  - `bgm_battle.wav`（2.5D 战斗界面）
- **9 个战斗与交互音效（`res://assets/audio/sfx/`）**：
  - `sfx_slash.wav`（挥砍出招）、`sfx_hit.wav`（命中打击）、`sfx_crit.wav`（暴击/重击）、`sfx_ult_cutin.wav`（必杀切屏战鼓铜锣）、`sfx_heal.wav`（治疗清铃）、`sfx_buff.wav`（增益号角）、`sfx_victory.wav`（战斗胜利）、`sfx_defeat.wav`（战斗惜败）、`sfx_click.wav`（界面点击）。

请完成以下全部功能开发与接入：

### 一、宋代 4 货币体系与三分类商行（对齐后端 M9）
1. **全局三语货币统一改名（`assets/i18n/ui.csv` + `assets/i18n/extra.csv` + `.translation` 重新编译）**：
   - 将所有界面文案中的「金币 / Gold / ゴールド」统一改为 **「铜钱 / Copper Cash / 銅銭」**；
   - 将所有界面文案中的「钻石 / 钻 / Diamond / ダイヤ」统一改为 **「金锭 / Gold Ingot / 金錠」**（含抽卡按钮「300 金锭 / 2700 金锭」、月卡、通行证、首通奖励等全部文案！）；
   - 新增三语词条：**演武令**（`Arena Token` / `演武令`）、**忠义勋**（`Loyalty Crest` / `忠義勲`）以及商行三页签名称（`综合商行` / `演武兑换` / `征剿兑换`）。
2. **协议与状态扩展（`pb_messages.gd` / `game_state.gd` / `mock_gameplay.gd` / `assets/configs/shop.json`）**：
   - `PlayerInfo` 解码与 `GameState.player` 新增 `arena_coin` 与 `boss_coin`（兼容后端 M9 新增 proto tag，Mock 模式初始给玩家 `arena_coin = 800`、`boss_coin = 600` 便于直接体验兑换）；
   - `mock_gameplay.gd` 竞技场挑战产出 `arena_coin`，跨服 BOSS 讨伐与周榜产出 `boss_coin`；
   - 同步更新 `assets/configs/shop.json` 增加 `tab`（`general` / `arena` / `crossboss`）与 `arena_coin` / `boss_coin` 兑换商品，清理掉裸编号占位商品 `501001`（保证商行零占位方块！）。
3. **UI 货币展示与商行三页签**：
   - `gameplay.gd` / `reward_icon` / `reward_name` 完整支持 `arena_coin`（`icon_arena_coin.png`）与 `boss_coin`（`icon_boss_coin.png`）；
   - **竞技场顶栏**额外展示 `icon_arena_coin.png` + `演武令` 实时余额；**跨服 BOSS 顶栏**额外展示 `icon_boss_coin.png` + `忠义勋` 实时余额；
   - **梁山商行（`shop_panel.gd`）**顶部增加 3 个手绘雕金/朱红分类页签（`综合商行` / `演武兑换` / `征剿兑换`），切换页签时动态刷新对应货架与顶栏高亮货币余额！

### 二、全局音频管理器 `AudioManager`（5 场景 BGM 平滑淡入淡出 + 战斗与点击音效）
1. **新建 Autoload 单例 `scripts/autoload/audio_manager.gd`（在 `project.godot` 注册为 `AudioManager`）**：
   - 双 `AudioStreamPlayer` 交叉淡入淡出（`crossfade = 0.55s`）播放循环 BGM（为 WAV 开启 `AudioStreamWAV.LOOP_FORWARD` 循环模式，`loop_end` 自动设为采样帧尾，切换同首 BGM 不重头打断）；
   - 内置 6 声道 `AudioStreamPlayer` 对象池播放并发 SFX（`play_sfx(key, pitch_jitter)`），避免多段连击音效互相截断；
   - 支持 BGM / SFX 独立静音开关与音量设置持久化到 `user://settings.cfg`；在登录页、主城 HUD 与战斗 HUD 角落提供精致小巧的雕金静音/声音开关按钮。
2. **5 大场景 BGM 自动映射**：
   - 登录界面（`login.gd`）→ `bgm_login`
   - 主城 / 聚义厅及通用模块（`lobby.gd` / `shop` / `gacha` / `campaign` / `arena` / `battlepass` / `monthlycard`）→ `bgm_town`
   - 武将养成 / 装备行囊界面（`hero_panel.gd`）→ `bgm_hero`
   - 跨服 BOSS 界面（`crossboss_panel.gd`）→ `bgm_crossboss`
   - 战斗界面（`battle_25d.gd`）→ `bgm_battle`
3. **战斗音效精准卡点接入（`battle_25d.gd` / `skill_cutin.gd` / `battle_hud.gd`）**：
   - 必杀技切屏弹出瞬间 → `sfx_ult_cutin`
   - 角色挥砍/出招起手 → `sfx_slash`
   - 普通伤害命中 → `sfx_hit`；暴击 / 大招重击命中 → `sfx_crit`
   - 治疗回血 → `sfx_heal`；护盾/加攻增益 → `sfx_buff`
   - 战斗结算弹出 → 胜利播 `sfx_victory`，失败播 `sfx_defeat`
   - 通用按钮点击 → `sfx_click`

### 三、无头测试（`tests/f18.gd` 接入 `tests/run_tests.gd`）
- 验证 4 种货币图标、三语新文案（零残留「金币/钻石」字样）、商行 3 分类页签与 `arena_coin` / `boss_coin` 购买扣款、竞技场/跨服 BOSS 货币产出；
- 验证 `AudioManager` Autoload 存在、5 首 BGM 与 9 个 SFX 文件全部无损加载、5 大场景切换时 `AudioManager.current_bgm` 精准切换到对应曲目、战斗动作触发对应 SFX 播放记录、静音开关持久化正常；
- 运行 Godot 4.7.2 无头全量测试确保 F1–F18 全部 0 报错通过，并顺手输出 `build/f18-shop-arena.png`、`build/f18-shop-boss.png` 供终审。

---

## F19：16 项实机体验与商业级精修总攻（登录/主城/战斗动作/头像/拖拽式实景布阵/行囊入口）

美术总监已先行完成并导入 Godot 4.7.2 的新资产与精抠修复（覆盖需求 `#9`、`#11`、`#12`、`#15`）：
- **内部镂空深度精抠（#9、#12）**：已彻底清空 `battle_round_banner.png` 龙颈白洞、全部防具/首饰（含玉镯/玉戒内部白洞与底影）及 10 把专属武器的内部白洞。
- **10 位好汉头部特写头像（#11）**：`res://assets/art/avatars/avatar_1001.png` ~ `avatar_1010.png`（256×256 头部+少部分上半身特写）。
- **宋风八卦云纹脚底战阵光印（#15）**：`res://assets/art/vfx/aura_ally.png`、`aura_enemy.png`、`aura_active.png`。

请前端 Codex 逐项落实其余全部代码、UI、音频、动画与交互修复（严禁遗漏任何一条）：

### 一、登录页与音频修复（#1、#2）
1. **（#1）消除登录页背景抖动**：移除 `scripts/login.gd` 中对 `backdrop` 施加的 `scale` 循环缩放 Tween（避免亚像素取整导致画面持续抖动），保持高清 `bg_login.jpg` 稳态铺满，仅保留柔和金墨流萤粒子与底部渐层暗角。
2. **（#2）修复登录页首次启动听不到 BGM**：在 `scripts/autoload/audio_manager.gd` 的 `_ready()` 末尾增加 `call_deferred("_scene")`（Godot 4 的 `SceneTree.scene_changed` 不会对初始 `main_scene` 触发），确保一启动进入 `login_scene.tscn` 立即淡入播放 `bgm_login.wav`（同时校验默认 `bgm_volume >= 0.65` 确保清晰可闻）。

### 二、主城（聚义厅）全面精修（#3、#4、#5、#6、#16）
3. **（#3）主城移除玩家自有武将巡逻，只保留 NPC**：从 `scripts/lobby.gd` / `scripts/lobby/town_25d.gd` 移除 1 号位自有武将实体生成与巡逻逻辑，主城街道干净纯粹、仅保留各功能 NPC（同步调整旧 `tests/f10.gd` / `tests/f9.gd` 断言以匹配此新需求）。
4. **（#4、#16）主城底部功能栏严格水平对齐 + 补齐「行囊（背包）」独立入口**：
   - 将主城底部入口栏规范排布为：`武将`、`行囊`（点击进入 `hero_panel.tscn` 并自动展开 F16 商业行囊大面板，或直接打开行囊弹窗）、`招贤`、`珍宝`、`演武`，右侧配大号主按钮 `出征`；
   - **严格对齐**：左侧 5 个常规圆形入口图标尺寸完全一致、中心 Y 坐标严格同一水平线，下方文字标签基线严格同一水平线；右侧大号 `出征` 图标底部与文字基线严格与左侧文字对齐，绝不高低错落！
5. **（#5）彻底消除主城深绿/深蓝纯色方框与胶囊**：将主城左上角玩家信息条（头像+昵称+战力）、右上角铜钱/金锭余额条、以及场景中所有 NPC 头顶名牌（如「梁山勘定方」「珍宝阁店主」「出阵军师」「演武总教头」等）全部改为统一的雕金水墨九宫格纹理（`ui_bar_scroll.png` / `ui_card_ink.png`）与国风双字体，彻底告别深绿/深蓝 `StyleBoxFlat` 胶囊！
6. **（#6）主城演武榜改为清晰入口 + 二级详情弹窗**：移除右下角塞满极小看不清文字的迷你榜，改为精致清晰的**「梁山演武榜」雕金入口牌匾**（仅展示醒目标题 + 「榜首：xxx」或「点击查看全榜 ▸」），点击后直接弹出清晰大字体的二级排行榜弹窗（复用金/银/铜前三名商业雕金榜单样式，并附「前往竞技场」快捷按钮）。

### 三、战斗表现与 HUD 精修（#7、#8、#15）
7. **（#7）大幅强化战斗武将骨骼动作幅度与张力（`scripts/hero/hero_rig_2d.gd` & `battle_unit_3d.gd`）**：
   - 重调动作关键帧与冲锋/打击感：`attack` 增加明显**蓄力后仰 → 大步前倾猛挥斩击（躯干前倾 `18°+`、武器臂挥动幅度 `55°+`、轻微挤压拉伸 `scale` + 刀光残影）→ 回身收势**；`skill` 增加**聚气下蹲 → 跃起爆发释放 + 镜头微震**；`hit` 增加**明显受击后仰击退位移 + 瞬时白闪**；`idle` 保持舒展自然的呼吸与兵器轻摆，彻底告别僵硬微小抖动！
8. **（#8）修复战斗右上角圆形按钮文字未居中**：修复 `scripts/battle/battle_hud.gd` 中 `1×`、`跳过`（及静音键）圆形 `battle_ctrl_btn.png` 按钮文字偏移问题，显式将按钮 `StyleBoxTexture` 的四边 `content_margin` 归零并使用精准水平+垂直居中对齐。
9. **（#15）战斗脚底光圈升级为宋风八卦云纹战阵光印**：在 `battle_unit_3d.gd` 中彻底替换旧单调纯色圆圈，加载 `aura_ally.png`（我方）、`aura_enemy.png`（敌方）、`aura_active.png`（当前行动高亮），贴合地面缓慢自转并在轮到行动时脉冲放大。

### 四、武将养成页与沉浸式实景拖拽布阵重做（#10、#11、#13、#14）
10. **（#10、#11）全局切换新头部特写头像 + 好汉名录改为单列**：
    - 全局所有头像展示处（主城左上角、好汉名录、战斗底部 5 人战况栏、结算输出榜、布阵底部候选栏、行囊碎片）优先加载 `AssetManager.get_texture("avatar_%d" % id, "res://assets/art/avatars/avatar_%d.png" % id)`；
    - 武将养成界面左侧「好汉名录」改为**单列可滚动列表（`ScrollContainer` + 单列宽卡）**，每行清晰展示大号新头部头像 + 书法姓名 + 稀有度雕花标 + 星级/碎片进度条。
11. **（#14）统一武将定位与稀有度字体**：武将养成页顶部「护卫 / 猛将 / 军师」定位与「R / SR / SSR」稀有度、名录卡片稀有度角标全部统一使用 `InkTheme.brush_font()`（马善政毛笔楷书）+ 鎏金/紫玉/青铜古风徽章样式，告别生硬字体。
12. **（#13）沉浸式实景拖拽布阵重做（沿用战斗实景舞台！）**：
    - 废弃旧版纯文本布阵弹窗！点击「5人布阵」进入全屏沉浸式布阵界面（可独立场景或全屏覆盖层），**底层直接沿用战斗实景舞台 `battle_arena_stage_25d.jpg` + 5 个透视排布的我方发光八卦站位阵眼（1~5 号位）**，已上阵武将以活体站姿立于对应阵眼上（脚踏 `aura_ally.png` + 槽位序号牌）；
    - **底部横向滚动条陈列玩家全部已拥有武将的新特写头像卡**（标注「已上阵」状态）；
    - **完整支持鼠标/触屏拖拽（Drag & Drop）**：从底部拖起武将卡片拖放到任意 1~5 号阵眼即可上阵/替换；拖动场上已有武将到另一阵眼可直接互换站位；拖回底部区即可下阵（同样保留点击快捷上下阵兜底）；顶部保留「主线 PVE 阵容 / 竞技场 PVP 阵容」切换页签、实时总战力与「保存布阵」主按钮。

### 五、全量无头测试与终审截屏（`tests/f19.gd` 接入 `tests/run_tests.gd`）
- 覆盖校验：登录页无背景抖动且启动即播 `bgm_login`、主城无自有武将且底部含「行囊」入口严格对齐、主城无深绿纯色胶囊、演武榜点击开二级榜单、战斗 `1×/跳过` 居中与八卦光印加载、好汉名录单列与 `avatar_1001..1010.png` 加载、实景拖拽布阵（拖拽上阵/换位/下阵/保存）全部通过；
- 运行 Godot 4.7.2 无头全量测试确保 **F1–F19 全部 0 报错通过**，并输出 `build/f19-lobby.png`、`build/f19-hero.png`、`build/f19-formation.png`、`build/f19-battle.png` 供终审！

---

## F20：主线第一章《水泊聚义》国风剧情对话演出系统（基于《水浒传》原著剧本）

产品经理已完成忠实《水浒传》原著脉络且与 5 关新手引导严格对齐的完整剧本：[docs/STORY_CHAPTER_1.md](file:///d:/Antigravity%20Projects/card-game-client/docs/STORY_CHAPTER_1.md)（含楔子《天罡降世》+ 第 `1-1` 至 `1-5` 关战前/战后全套对白）。

请在客户端完整落地**商业级国风剧情对话演出系统**：
1. **结构化剧情配置与三语支持（`assets/configs/story_ch1.json` + `assets/i18n/extra.csv`）**：
   - 将 `docs/STORY_CHAPTER_1.md` 中的楔子（`prologue`）及 1-1 至 1-5 的战前（`pre`）/ 战后（`post`）共 11 段演出结构化为 `assets/configs/story_ch1.json`（每句含 `speaker_id` / `side` (`left`/`right`/`center`) / `name_key` / `text_key` / `portrait_key`）；
   - 将全部对白与角色名接入 `assets/i18n/extra.csv`（补齐地道 `zh_CN`、`en_US`、`ja_JP` 三语翻译并重编 `.translation`）。
2. **国风立绘剧情对话演出组件（`scripts/ui/story_dialogue.gd`）**：
   - 全屏半透明墨色氛围遮罩 + 顶部水墨场景名浮标 + 左右交替登场的高清角色立绘（`heroes/hero_1001..1010.png` / `enemies/enemy_captain.png`，当前说话方高亮略放大，非说话方柔和压暗）；
   - 旁白/说书人段落采用居中半透明水墨卷轴样式；
   - 底部半透明古风对话卷轴框（采用 `ui_silk_card` / `ui_frame_gold` + 说话人鎏金书法名牌 `InkTheme.brush_font()` + 思源宋体对白打字机逐字显现动画）；
   - 支持点击任意处加速补全当前句 / 推进下一句，右上角提供精致「跳过」按钮，翻页触发 `AudioManager.play_sfx("sfx_click")`。
3. **主线关卡无缝触发与已读持久化（`scripts/modules/campaign/campaign_panel.gd`）**：
   - 玩家首次进入第一章主线页自动播放楔子《天罡降世》；
   - 首次挑战 `1-1` 至 `1-5` 点击「出战挑战」时先播放该关战前剧情，播完（或跳过）后自动发包进战斗；
   - 首次通关返回主线页时播放该关战后收将剧情，播完后衔接首通奖励弹窗；
   - 已读记录持久化至 `user://story_progress.cfg`（同一段落不重复强弹），同时在已解锁关卡卡片或主线顶部提供「重温剧情」按钮可随时重播。
4. **无头测试与截屏终审（`tests/f20.gd` 接入 `tests/run_tests.gd`）**：
   - 校验 `story_ch1.json` 完整覆盖楔子 + 5 关战前/战后共 11 段剧情、三语翻译无缺失、打字机推进与跳过回调正常、已读持久化生效且「重温剧情」可重播；
   - 运行 Godot 4.7.2 无头全量测试确保 **F1–F20 全部 0 报错通过**，并输出 `build/f20-story.png` 供终审！


---

## F21：每日功课（活跃度宝箱）+ 飞鸽传书邮件 + 世界聊天/跑马灯 + 战报一键分享与 2.5D 回放（对齐后端 M10）

美术总监已绘制完成并导入 Godot 4.7.2 两枚全新主城圆形入口图标（温润熏墨暖褐底 + 雕金云纹外环，与现有主城 100% 风格统一）：
- `res://assets/art/ui/icon_mod_quest.png`（每日功课：竹简毛笔朱砂印）
- `res://assets/art/ui/icon_mod_mail.png`（飞鸽传书：蜡封信札白鸽羽）

请严格对齐后端 **M10** 锁定的 Protobuf 协议（`CmdID 8001–8006, 8101–8107, 9001–9005, 9013–9014` 及战斗响应 `replay_id = 10`），在客户端完整落地以下商业级功能（严格沿用现有轻透温润熏墨 UI 体系与马善政毛笔楷书/思源宋体双字体，严禁回退到纯色深绿 `StyleBoxFlat`）：

1. **网络协议、Push 监听与离线 Mock 闭环（`scripts/net/pb_messages.gd` / `net_client.gd` / `mock_gameplay.gd` / `game_state.gd`）**：
   - `pb_messages.gd` 注册 M10 全部新 CmdID 与消息字段（tag 号与服务端 100% 一致），`PveChallengeResp` / `ArenaChallengeResp` / `CrossBossChallengeResp` 补齐 `10: ["replay_id", "string", false]`；
   - `net_client.gd` 支持接收服务端主动推送（`CMD_MAIL_NOTIFY = 8107`、`CMD_CHAT_NOTIFY = 9005`）并向 `GameState` 发射实时信号；
   - `mock_gameplay.gd` 完整实现离线演示模式：初始送 1 封「梁山聚义迎新礼」未读附件邮件、6 个每日任务自动计数、预置 4 条江湖世界聊天与 1 条可点击回放的示范战报，每次战斗自动生成 `replay_id` 并缓存战报供分享与回放！

2. **主城入口、红点联动、世界聊天条与顶部系统跑马灯（`scripts/lobby.gd`）**：
   - 主城右上角功能列加入「功课（`icon_mod_quest.png`）」与「飞鸽（`icon_mod_mail.png`）」圆形入口（与月卡/通行证/跨服 BOSS 整齐排列，**当有可领任务/宝箱或未读邮件时亮起醒目朱红红点**！）；
   - **主城左下角半透明水墨世界聊天缩略条**：固定显示最近 2 条世界发言/战报分享（不遮挡底部功能按钮与街道 NPC），点击展开左侧滑出式「江湖传音」完整聊天抽屉（支持输入发言、查看历史、点击战报分享卡直接进入 2.5D 回放！）；
   - **顶部半透明水墨系统跑马灯（`scripts/ui/marquee_bar.gd`）**：收到 `channel == "system"` 广播时在屏幕顶部平滑横向滚动播报（如登顶竞技场、GM 公告），播完自动渐隐。

3. **每日功课界面（`scripts/modules/quest/quest_panel.gd`）**：
   - 顶部鎏金活跃度进度条（`0 → 100`）与 `20 / 50 / 80 / 100` 四座可点击宝箱（达标脉冲金光，领取弹出奖励并同步增加通行证经验）；
   - 下方单列 6 张每日功课卡（`ui_silk_card` 轻透熏墨底），显示任务名、进度条（如 `1/1`）、活跃度与道具奖励、以及「前往 / 领取 / 已完成」状态按钮。

4. **飞鸽传书邮件弹窗（`scripts/modules/mail/mail_panel.gd`）**：
   - 商业级左右分栏设计（对齐行囊大面板风格）：左侧邮件列表（清晰区分未读红点、有附件礼盒标、剩余有效期），右侧展示完整书信正文、底部精雕附件格子网格与「领取附件 / 删除」按钮；
   - 底部提供「一键全部领取」与「一键清理已读」快捷雕金按钮。

5. **战斗结算「分享战报」与 2.5D 原样回放（`scripts/battle/battle_hud.gd` & `battle_25d.gd`）**：
   - 战斗结算弹窗增加「分享战报」雕金按钮，点击将本次 `replay_id` 发送至世界聊天（附带摘要如「梁山客 在 1-1 景阳初遇 大获全胜」）；
   - 点击聊天窗内的战报卡片，调用 `CMD_REPLAY_GET_REQ` 拉取 `BattleReport` 并直接跳入 `battle_25d.tscn` 以「回放模式」原样播放整场 2.5D 战斗（结算页显示「战报回放结束 · 返回主城」）。

6. **三语支持与全量无头测试（`assets/i18n/extra.csv` + `tests/f21.gd` 接入 `tests/run_tests.gd`）**：
   - 所有新增 UI 文案补齐 `zh_CN / en_US / ja_JP` 三语并重编 `.translation`；
   - `tests/f21.gd` 校验每日任务计数/领奖/活跃宝箱、邮件列表/红点/一键全领/清理、世界聊天发言/跑马灯、战报分享与 2.5D 回放完整闭环，运行 Godot 4.7.2 无头全量测试确保 **F1–F21 全部 0 报错通过**，并输出 `build/f21-quest.png`、`build/f21-mail.png`、`build/f21-chat.png` 供终审！


---

## F22：水浒好汉羁绊 + 装备强化/词条洗练 + 天罡演武塔（Proposal B + C）

### 1. 锁定协议与资源
- 严格对齐后端 M11 协议号与字段编号：
  - 装备强化：`3017/3018`（`EquipEnhanceReq/Resp`）；词条洗练：`3019/3020`（`EquipReforgeReq/Resp`）
  - 好汉羁绊：`3021/3022`（`BondListReq/Resp`，含 `BondInfo`）
  - 天罡演武塔：`7101–7108`（`TowerInfo` / `TowerChallenge(replay_id=10)` / `TowerSweep` / `TowerRank`）
  - 同步在 Mock 与联机（RealNet）双模式下完整跑通。
- 新美术资源已就位并导入 Godot 4.7.2：
  - 演武塔圆形 HUD 图标：`assets/art/ui/icon_mod_tower.png`
  - 演武塔场景背景图：`assets/art/env/bg_tower_pagoda.jpg`

### 2. 视觉红线（严格延续 F19/F20/F21 商业标准）
- 全界面统一 **半透明温润熏墨暖褐底色 + 古铜金角框描边 + 开源双字体（`InkTheme.brush_font()` / `InkTheme.body_font()`）**。
- 严禁出现纯深青色 `StyleBoxFlat`、绿色残留、套娃双边框、生硬大红选中底。

### 3. 四大 UI 与交互实现
1. **实景拖拽布阵 —— 水浒好汉羁绊栏**：
   - 在 `formation_stage.gd` 顶部/侧边新增精炼的**好汉羁绊条**：实时根据当前上阵的 5 人阵容点亮已激活的羁绊徽章（古铜金高亮发光 + 悬浮/点击查看加成详情，如「替天行道：全队攻击+10% 生命+8% 开场怒气+15」），未激活羁绊以半透明暗金色显示所需武将进度（如 `2/3`）。
   - 拖拽换将时羁绊状态**即时刷新**并同步更新界面总战力/提示。
2. **行囊 & 武将装备详情 —— 装备强化（+1~+15）与词条洗练**：
   - 在装备详情弹窗/养成面板新增「**强化**」与「**洗练**」两个操作页签/按钮：
     - **强化**：展示当前强化等级（`+0` ~ `+15`）、强化前后主属性对比、铜钱消耗与一键强化按钮（满级灰显「已满级」）。
     - **洗练**：展示当前装备词条列表，每条词条右侧提供「锁定/解锁」小印章按钮（锁定消耗金锭，基础洗练消耗铜钱），点击「洗练词条」即时刷新未锁定词条并播放音效反馈。
3. **天罡演武塔独立场景（`tower_view.gd` / `tower_scene.tscn`）**：
   - 主城新增「**演武塔**」入口（使用 `assets/art/ui/icon_mod_tower.png`，放在右侧活动栏或底部快捷栏，确保不拥挤、不重叠），同时受 `FeatureGate("tower")` 控制。
   - 使用 `assets/art/env/bg_tower_pagoda.jpg` 为背景：左侧展示当前进度（如 `第 1 / 30 层`）、逐层塔阶预览（每 5 层标注「名将镇守」金印与 Boss 头像）、推荐战力与首通奖励；右侧展示「挑战当前层」「今日一键扫荡」（已扫荡置灰）与「本服爬塔榜」切换页签。
   - 演武塔战斗沿用 2.5D 战场表现，胜利结算页同样支持「**分享至江湖**」（复用 F21 `replay_id` 战报分享与点击回放闭环）。
4. **中日英三语本地化**：
   - 所有新增羁绊名、强化/洗练文案、演武塔层名与按钮接入三语表。

### 4. 自动化测试与截图导出
- 新增 `tests/f22.gd` 并接入 `tests/run_tests.gd`，覆盖：羁绊实时点亮与属性加成、装备强化升级与扣费、词条锁定洗练、天罡演武塔挑战/首通/扫荡/排行/战报分享回放、三语切换。
- 导出 3 张实机验证截图：
  - `build/f22-bonds.png`（布阵界面的好汉羁绊实时点亮）
  - `build/f22-forge.png`（装备强化/词条洗练界面）
  - `build/f22-tower.png`（天罡演武塔主界面）
- 确保 Godot 4.7.2 全量测试 0 失败。
