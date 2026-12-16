# 前端技术架构与 HD-2D 2.5D 战斗设计（FRONTEND_DESIGN）

## 1. 整体目录结构

```text
card-game-client/
├── AGENTS.md
├── LICENSE                         # MIT
├── .gitignore                      # 忽略 .godot/、build/
├── project.godot                   # 1280x720, canvas_items + expand, Autoloads
├── docs/
│   ├── FRONTEND_DESIGN.md
│   └── TASKS.md
├── assets/
│   └── configs/
│       └── skill_vfx.json          # 前端技能演出表（anim_type, vfx_key, camera_shake）
├── scripts/
│   ├── autoload/
│   │   ├── net_client.gd           # HTTP Login + WebSocket 二进制长连接 + 心跳 + 断线重连
│   │   ├── game_state.gd           # 本地玩家状态缓存（英雄/10槽装备/背包/阵容/称号/模块开关）
│   │   └── ui_manager.gd           # 场景切换、全局 Toast 提示（含 ERR_MODULE_DISABLED 统一弹窗）
│   ├── net/
│   │   ├── codec.gd                # 4B BodyLen + 2B CmdID + 4B Seq + Payload（Big-Endian）
│   │   ├── pb_wire.gd              # 纯 GDScript Protobuf v3 线协议编解码器（零依赖）
│   │   ├── pb_messages.gd          # 与后端 api/proto/*.proto 一一对应的消息序列化
│   │   └── mock_server.gd          # 离线本地 Mock（供无后端时单机试玩与 UI 调试）
│   ├── battle/
│   │   ├── battle_director.gd      # 战报播片导演（1x/2x/跳过，驱动回合与事件序列）
│   │   ├── battle_unit_3d.gd       # HD-2D 纸片武将单位（Sprite3D + 阴影 + 3D血条/怒气/Buff）
│   │   └── skill_vfx_player.gd     # 4 套演出模板：melee_dash / ranged_proj / aoe_sky / ally_aura
│   └── modules/                    # 与后端一一对应的插件化 UI 模块
│       ├── hero/                   # 武将列表、10槽位装备/词条/套装高亮、升品(R->SR->SSR)、升星、技能面板
│       ├── gacha/                  # 聚义寻访（武将池）+ 神兵寻访（专武池）
│       ├── campaign/               # 主线第一章 5 关地图 + 渐进解锁好汉/专武弹窗
│       ├── arena/                  # 本服 5v5 竞技场
│       ├── shop/                   # 商店（限购标记）
│       ├── monthlycard/            # 月卡（剩余天数 + 每日领奖）
│       ├── battlepass/             # 通行证（免费/进阶双线）
│       └── crossboss/              # 跨服 BOSS 战（周榜 + 7天称号展示）
├── scenes/
│   ├── login/login_scene.tscn
│   ├── lobby/lobby_scene.tscn
│   ├── battle/battle_25d.tscn      # HD-2D 2.5D 水浒 5vN 战场
│   └── modules/<name>/<name>_panel.tscn
└── tests/
    └── run_tests.gd                # Godot --headless 自动化测试入口
```

---

## 2. HD-2D 2.5D 战场设计（`scenes/battle/battle_25d.tscn`）

### 2.1 3D 场景与镜头
- **地面舞台**：3D 石板/木质梁山聚义擂台（`MeshInstance3D` + 暖色点光源火把 + 柔和方向光阴影 + 远景剪影山峦）。
- **相机**：`Camera3D` 固定斜俯视 `35°`，FOV `38°`（兼顾 2.5D 纵深感与前后排清晰遮挡关系），支持技能重击时的轻量 `camera_shake`。
- **5vN 站位坐标布局**：
  - **我方 5 格（画面左侧）**：前排 `Pos 1, 2`（`x = -2.2`），后排 `Pos 3, 4, 5`（`x = -4.2`）。
  - **敌方 1~9 格（画面右侧）**：自动按 3×3 网格排布（前排 `1~3` 在 `x = +2.2`，中排 `4~6` 在 `x = +3.8`，后排 `7~9` 在 `x = +5.4`），天然适配 5v1、5v5、5v9！

### 2.2 纸片人单位（`BattleUnit3D`）
- `Sprite3D` 开启 `billboard = Y`（始终面向镜头，保留 3D 景深与地面接触阴影）。
- 脚底光环区分敌我（我方金/蓝，敌方红），头顶悬浮简洁 HUD（HP 绿/红条 + 怒气黄条 + Buff 图标：`眩晕`/`中毒`/`加攻`）。
- 行动时高亮脚底光环，受击闪烁白光 + 3D 空间弹出伤害/治疗/暴击飘字，死亡时播放淡出倒下动画。

### 2.3 4 套技能演出模板（对接 `../card-game-server/docs/SKILLS_DESIGN.md`）
| `anim_type` | 适用好汉示例 | 2.5D 播片动作 |
| :--- | :--- | :--- |
| `melee_dash` | 鲁智深、林冲、关胜、卢俊义、武松 | Tween 冲锋至目标身前 → 挥击特效 + 顿帧/微震屏 → 飘字扣血 → 跃回原位 |
| `ranged_proj` | 花荣、吴用、宋江、公孙胜普攻 | 原地蓄力 → 3D 弹道（箭矢/风刃/令符）飞向目标 → 命中爆裂特效 + 飘字 |
| `aoe_sky` | 公孙胜五雷、李逵黑旋风、花荣箭雨 | 施法特写文字横幅 → 敌阵中央降下青雷/旋风/箭雨粒子 → 全体同步受击飘字 |
| `ally_aura` | 宋江替天行道、吴用奇谋定策 | 举旗/八卦阵展开 → 我方全体脚底亮起金色光柱 → 飘字「攻击提升」 |

---

## 3. 双端（PC + Android）交互与 UI 规范
- **顶部常驻栏**：玩家昵称 + 当前佩戴的 7 天限时称号徽章、战力、金币、钻石。
- **武将详情页（10 槽位布局 + 墨玉鎏金主题）**：
  - 整体视觉风格：国风水墨厚涂 + 墨玉鎏金（深墨底色 `#12161A`、鎏金细边框 `#D4AF37`、玄青点缀 `#1F3A3D`）。
  - 中央：武将 2.5D 纸片立绘 + 品质徽章（`R / SR / SSR`）+ `1~5` 星标 + 4 维属性（生命/攻击/防御/速度）与战力。
  - **武将主页待机动作**：立绘在主页待机时保持柔和呼吸律动（微幅缩放/衣袂摆动），并且**每隔 3.5 ~ 5.5 秒自动触发一次招牌待机动作**（例如微微跃起亮兵、武器寒光一闪、周身聚气粒子飘起，点击立绘也可主动触发一次）。
  - 左侧 5 槽：`0 专属武器`、`1 头盔`、`2 盔甲`、`3 护腕`、`4 护裆`。
  - 右侧 5 槽：`5 护腿`、`6 鞋`、`7 戒指`、`8 项链`、`9 手镯`（已激活套装槽位带金色流光边框）。
  - 底部/侧栏：已激活套装提示（如「梁山聚义 3/6」「天罡神行 3/3」）+ 4 技能动态数值卡片（随星级/品质实时显示当前倍率）+「升品」「升星」鎏金按钮。
