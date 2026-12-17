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
