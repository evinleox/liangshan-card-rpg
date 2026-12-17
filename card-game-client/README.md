# 梁山聚义 · Godot 客户端

## F5 运行、联调与导出

以下命令使用 Windows PowerShell。前后端放在同一父目录。未安装导出模板时仍可从编辑器运行和执行无头测试。

### PC 运行

在 `card-game-client` 根目录设置控制台路径。首次打开请先导入资源，也可以用 Godot 4.7.2 编辑器导入 `project.godot`，按 F5 运行。

```powershell
$Godot = 'D:\Godot_v4.7.2\Godot_v4.7.2-stable_win64_console.exe'
& $Godot --headless --path . --import
& $Godot --path .
```

离线登录无需启动服务。默认一区点击「踏入江湖」进入五将演示。点击「切换账号 → 新手启程」可从首通赠将开始。两种离线存档在重新登录时重置。

### 本地真实后端

在单独的 PowerShell 窗口从客户端目录执行以下命令。需要 Go 1.22+ 以及已下载的模块依赖。

```powershell
Set-Location ..\card-game-server
go mod download
go run ./cmd/allinone -config configs -http 127.0.0.1:9000 -tcp 127.0.0.1:9001 -ws 127.0.0.1:9002
```

保持服务运行。点击选服条选择二区，再通过「切换账号」输入账号和密码。默认服务根地址为 `http://127.0.0.1:9000`。其他地址在选服弹窗底部展开「开发者自定义地址」填写并确认，不要附加登录路径。首次使用新账号自动注册。客户端 POST 到 `/api/v1/login`，使用响应的 `ws_addr`（默认 `ws://127.0.0.1:9002/ws`）完成二进制鉴权。客户端使用 WebSocket，无需连接 9001。此入口使用内存存储，Ctrl+C 结束后数据不保留。

**协议与回归检查**（回到客户端根目录，使用 Python 3.9+，无需 pip 依赖）

```powershell
python tools/sync_protocol.py --check
& $Godot --headless --path . --quit
& $Godot --headless --path . --script res://tests/run_tests.gd
python tools/test_allinone.py --godot $Godot
```

若 Python 不在 PATH，请用 `& '解释器完整路径' tools/sync_protocol.py --check` 等方式调用。协议变化时执行 `python tools/sync_protocol.py`，审阅生成的 `scripts/net/pb_messages.gd` 后再跑检查。客户端只使用公开的 common.proto 与 client.proto。Login HTTP JSON 在 NetClient 处理，套装规则取自 sets.json，状态由服务端 Equip、Hero、UnitSnap 和 BattleReport 提供。internal.proto 属于节点内部 RPC。

最后一条命令会单独编译并启动仅监听本机随机端口的 Go allinone，无需手动启动服务。工具在临时目录复制配置，向临时商店加入固定养成材料，使用随机管理令牌关闭并恢复测试商店。它会验证抽卡、首通、十槽套装、合成、升品升星、布阵、竞技场、首领等真实请求，以及 `ERR_MODULE_DISABLED` 对应的「该玩法暂未开放」弹窗。测试结束后自动关闭该实例并清理临时文件。新账号没有上周战绩，真实服务验证周奖为空，离线测试验证领取和佩戴。

### Windows x64 与 Android APK

先在 Godot 的「编辑器 → 管理导出模板」安装与引擎匹配的 **4.7.2.stable** 模板。旧版 4.2.2 模板不能替用。进入「项目 → 导出」可查看 `export_presets.cfg` 的 Windows Desktop 和 Android 两个预设。

```powershell
New-Item -ItemType Directory -Force -Path build | Out-Null
& $Godot --headless --path . --export-release "Windows Desktop" build/Liangshan.exe
```

Windows 使用 x86_64 并内嵌 PCK，默认未配置代码签名。Android 使用 Gradle APK，包名 `com.liangshan.cardrpg`，含 arm64-v8a 与 x86_64。横屏由 project.godot 的 `display/window/handheld/orientation=0` 固定，预设开启 INTERNET 权限。

**Android 环境**（本机 Microsoft OpenJDK 21 与 D 盘 SDK）

```powershell
$env:JAVA_HOME = 'C:\Program Files\Microsoft\jdk-21.0.13.102-hotspot'
$env:ANDROID_HOME = 'D:\AndroidDev\Sdk'
$env:ANDROID_SDK_ROOT = $env:ANDROID_HOME
$env:Path = "$env:JAVA_HOME\bin;$env:ANDROID_HOME\platform-tools;$env:Path"
& "$env:JAVA_HOME\bin\java.exe" -version
& "$env:JAVA_HOME\bin\javac.exe" -version
& "$env:ANDROID_HOME\cmdline-tools\latest\bin\sdkmanager.bat" --sdk_root=$env:ANDROID_HOME --list_installed
```

1. 在「编辑器设置 → Export → Android」将 **Java SDK Path** 指向上面的 JDK 根目录，**Android SDK Path** 指向 `D:\AndroidDev\Sdk`。检查编辑器中已保存的路径，不能只改终端环境变量。
2. 在 Android Studio 的 SDK Manager 选择同一 SDK 根目录，安装 Platform-Tools、Command-line Tools、Gradle 模板要求的 SDK Platform 和 Build-Tools，接受对应许可证。本机已检测到 android-36 平台，但 build-tools/36.0.0 缺少 aapt2.exe 和 apksigner.bat。若使用该版本，先通过 SDK Manager 重新安装并确认 zipalign.exe 等工具齐全。首次构建需要下载 Gradle 依赖。
3. 在「项目 → 安装 Android 构建模板」安装 Gradle 工程。使用调试签名导出测试 APK。若尚未安装构建模板，也可在首次导出命令前加入 `--install-android-build-template`。不要覆盖自行修改过的 Gradle 工程。
4. 在客户端根目录执行以下命令。设备需开启 USB 调试并授权。正式发布时在本机单独配置 release 密钥库、别名和密码，再改用 `--export-release`。不要提交密钥、密码或导出凭据。

```powershell
& $Godot --headless --path . --export-debug "Android" build/Liangshan.apk
adb devices
adb install -r build/Liangshan.apk
adb reverse tcp:9000 tcp:9000
adb reverse tcp:9002 tcp:9002
```

手机通过 USB 反向转发后，使用与 PC 相同的登录地址，HTTP 和服务端返回的 WebSocket 地址都能指向电脑上的回环服务。完成后执行 `adb reverse --remove tcp:9000` 和 `adb reverse --remove tcp:9002`。公网部署请改用 HTTPS/WSS。

仅验证资源收集时，可在导入后用 `--export-pack "Windows Desktop" build/windows.zip` 和 `--export-pack "Android" build/android.zip`。这些 ZIP 只包含项目数据，不能直接运行或安装。

## F8 语言与资源

登录页和主城右上角可切换简体中文、English、日本語。首次运行默认为简体中文。设置保存在 `user://settings.cfg` 的 `[i18n]` 下，键名为 `locale`。语言切换保留登录输入、玩家昵称和战报进度。

`assets/i18n/ui.csv` 与 `content.csv` 使用 `keys,zh_CN,en_US,ja_JP` 列。界面补充语句和普通技能在 `extra.csv` 中。请保持导出插件 `addons/i18n_export` 启用，确保导出包包含运行时需要的 CSV 原文。

使用下方清单工具发布 `ui.csv` 或 `content.csv`，清单键分别是 `ui` 和 `content`。每份覆盖表必须与对应内置表的键集合相同，三语均不可为空，大小不超过 1 MiB。客户端先验证 SHA256 和表结构，再切换整版缓存并刷新当前语言。清单包含所有需要保留的图片和表格，删除条目后恢复内置版本。补充表随客户端发布。

主线敌军按战报中的武将 ID 分配盾兵、弓手和统领外观，竞技场保留双方原武将立绘。此映射仅影响演出。

## F10 宋城与好汉巡游

在 Godot 4.7.2 编辑器中打开 `res://scenes/login/login_scene.tscn` 或 `res://scenes/lobby/lobby_scene.tscn`，按 F6 运行当前场景。直接运行主城会进入离线演示。PC 左键拖动或触屏单指滑动浏览，滚轮或双指调节缩放。移动满 10 像素判为拖动。

主城使用 `env/town_panorama_25d.jpg` 全景。六位固定 NPC 与一位巡游好汉共用透明立绘。巡游好汉随出战阵容 1 号位更新，空位时显示首位已拥有的好汉，防守阵容不影响展示，脚底锚点按街道位置排序。点击人物或名牌进入对应玩法，梁山账房可选月卡或通行证。点击正在漫步的好汉可查看台词并通过「查看武将」进入该武将详情。武将主页与街道立绘共用 `scripts/hero/hero_rig_2d.gd`。原生 Skeleton2D 通过九根骨骼驱动 16×22 格蒙皮网格，巡逻时切换步态，点击立绘可触发亮招。武将身上无粒子，环境飘叶独立播放。

右侧演武亭显示竞技场前三名，进入主城及每 10 秒请求一次，收到响应立即刷新。点榜面进入竞技场，右上角菜单可看大榜、观战和退出登录。原 `song_town.glb` 保留归档，旧锚点独立回归测试。登录 Logo 使用 `ui/logo_title.png`，快捷入口使用 `ui/icon_mod_*.png`，支持现有 AssetManager 清单覆盖。

## F4 玩法入口与资源发布

F5 运行登录页。离线「新手启程」从鲁智深和水磨禅杖开始，按顺序打通第一章。「五将演示」预置养成材料、钻石和两级通行证进度。客户端不计算战斗结果。离线战报是 Go 战斗引擎预先生成的固定样本，换装或调整阵容不会改变样本。在线挑战使用服务器实时返回的战报。离线周奖预置了上周第一名，领取称号的有效期从周一零时（UTC+8）开始计算。

在聚义厅进入七个玩法，或直接 F6 运行 `scenes/modules/<name>/<name>_panel.tscn`。目录名为 campaign、gacha、arena、shop、monthlycard、battlepass、crossboss。各面板共用 `scripts/modules/gameplay.gd` 的请求、刷新和战报返回流程。通行证进阶和月卡仅调用后端模拟激活接口。当前协议没有登录时读取各池保底计数的接口，真实模式首次抽取前显示「待抽取同步」，此后按服务器响应分池显示。

### F6 美术资源接入

业务图统一使用 `AssetManager.get_texture(asset_key, local_path)`。本地路径以 `res://assets/art/` 为根，按 PNG、JPG、JPEG、WebP 顺序查找。无图时使用色块与界面文字。美术文件由美术总监提供。

| 用途 | 键示例 | 本地相对路径 |
| --- | --- | --- |
| 武将主页与战斗 | hero_1002 | heroes/hero_1002.png |
| 专武（所属武将 ID） | weapon_1002 | weapons/weapon_1002.png |
| 饰品 | slot_7_ring、slot_8_necklace、slot_9_bracelet | equips/slot_7_ring.png 等 |
| 防具（槽位 1～6） | slot_1_helmet 至 slot_6_boots | equips/slot_1_helmet.png 等 |
| 装备单品覆盖 | equip_4002 | equips/equip_4002.png |
| 擂台地面 | arena_floor | env/arena_floor.jpg |
| 主题框体 | ui_frame_gold、slot_frame_gold | ui/ui_frame_gold.png、ui/slot_frame_gold.png |
| 按钮 | btn_primary_gold、btn_battle_crimson | ui/btn_primary_gold.png、ui/btn_battle_crimson.png |
| 商品（按 goods_id） | shop_goods_1 | shop/shop_goods_1.png |
| 材料与货币 | fragment_201002、gold、diamond | items/fragment_201002.png、items/gold.png、items/diamond.png |
| 月卡 | monthlycard_1 | monthlycard/monthlycard_1.png |
| 首领 | boss_cross_1 | enemies/boss_cross_1.png |
| 主线敌军 | enemy_shield、enemy_archer、enemy_captain | enemies/ 同名 PNG |
| 货币与通行证 | icon_gold、icon_diamond、icon_pass_token | ui/ 同名 PNG |
| 称号 | title_plaque_gold | ui/title_plaque_gold.png |
| 登录背景 | bg_login | env/bg_login.jpg |
| 技能贴图 | vfx_slash、vfx_lightning、vfx_whirlwind、vfx_pillar | vfx/vfx_slash.png 等 |

首批目录共 33 张图片。32 张用于场景，另有一张 `vfx/vfx_sheet_2x2.jpg` 合集预览，仅参与加载测试。技能配置中 thunder、rain 使用雷光，cyclone 使用旋风，seal 使用光柱，斩击和箭矢使用刀光。立绘直接使用 PNG 的透明通道。

武将页「装备背包」可查看装备和持有人。点击专武会定位到对应武将的装备详情。商店和奖励会优先使用商品或碎片专图，再查找装备单品图和专武或槽位图。

### 发布与回退

1. 把需要覆盖的图片放进独立的发布目录。文件名去掉扩展名就是全局唯一的键，只用字母、数字、下划线和连字符。支持子目录。每张图片最多 16 MiB、16777216 像素。
2. 使用 Python 3.9+ 在客户端根目录执行 `python tools/build_asset_manifest.py ./overrides`。工具在该目录写入 `manifest.json`，默认版本为毫秒时间戳，URL 相对于清单。可用 `--version 42` 指定递增版本，或用 `--base-url https://cdn.example.com/assets/` 指定图片前缀。
3. 先发布图片，最后发布清单。为客户端配置项目设置 `assets/manifest_url`，或在启动前设置环境变量 `CARD_ASSET_MANIFEST`。未设置时只使用已有缓存和本地资源。线上使用直连 HTTPS URL，本机测试也支持 HTTP localhost 或 127.0.0.1。清单不超过 1 MiB。
4. 启动异步拉取，默认每 300 秒检查一次。修改 `assets/refresh_seconds` 可调整周期，设为 0 关闭轮询。运行时可调用 `await AssetManager.refresh()`，也可传入清单地址立即更新。刷新结果由 `refresh_finished(success)` 返回。
5. 图片和表格缓存分别为 `user://asset_cache/<sha256>.img` 和 `<sha256>.csv`。整份清单校验和图片解码通过后才切换索引，并向在场控件发送 `asset_updated(key)`。失败保留原索引。每版清单描述全部覆盖项，撤销时从清单移除对应条目并发布更高版本。旧摘要文件可复用。

## F3 登录与武将

使用 Godot 4.7.2 导入 `project.godot` 后按 F5，默认进入登录页。离线演示无需密码。进入聚义厅后点击「武将」，或直接运行 `res://scenes/modules/hero/hero_panel.tscn`。直接运行大厅或武将页时，无会话会自动建立离线演示会话。

- 离线演示每次登录重置，提供五将、十槽装备、合成材料与七天示例称号。鲁智深可直接升至 SSR 五星。卢俊义有 30 片，可合成。点击装备位可查看主属性与词条、穿脱或转移装备，专武位可合成，点击套装栏查看各档加成。
- 点击「五人布阵」后选阵位，再选另一位置交换或从候补中替换。推图与防守阵容分开保存。切换阵容类型会放弃尚未保存的更改。
- 首页和战场使用相同的武将键，优先选择热更缓存及本地透明 PNG。点击或轻触立绘可立即触发动作，也会每 4～6 秒自动触发。
- 登录页选择二区，输入账号和密码。真实模式使用服务器返回的玩家、英雄与装备数据。模块灰态来自 `assets/configs/modules.json`，服务器返回禁用错误时仍会提示。七个入口均可直接进入相应面板。
- `assets/configs/` 中的 heroes、skills、equips、sets、growth、rarities、modules 是后端同名表的快照，配置变更时需同步。

## F15 梁山手绘擂台与骨骼战斗

在主城右上角菜单点击「观战」，或打开 `res://scenes/battle/battle_25d.tscn` 按 F6。默认播放梁山五将迎战九名守寨军的四回合战报。右上角可切换 1× / 2× 或跳过战斗。结算后可重播。无需网络、插件或 Go 服务。

- `Backdrop/Arena` 使用手绘全景 `assets/art/env/battle_arena_stage_25d.jpg`，通过 `battle_arena_stage_25d` 热更新。替换图请保持原图构图，以保持四座火盆与青石板站位对齐。
- 顶栏两翼按双方当前总血量与最大总血量显示战况。普通战显示存活人数，跨服战显示方腊剩余血量百分比。
- `scripts/battle/demo_report.gd` 内置由 Go 的 `pkg/battle.Run` 生成的战报（种子 2），连同示例奖励封装为 Protobuf `PveChallengeResp`。回合分母 20 为后端上限。
- `Battle25D` 场景入树后可调用 `play_response(data)`，传入解码后的响应，含 `report` 以及可选的 `rewards`。正数槽位表示我方，负数表示敌方。播放和跳过都顺序应用日志，直接读取 hp_after、rage_after 和战报结算字段。
- `assets/configs/skill_vfx.json` 包含十位好汉的四十项演出配置。立绘与首领通过 AssetManager 更新。血条左侧色块区分定位，蓝红光环区分阵营，状态标签显示晕、毒、↑。

- 每个战斗单位通过独立的透明 `SubViewport` 将 `HeroRig2D` 九骨骼蒙皮动画投射到 `Sprite3D`。十位好汉、三类敌军与跨服首领共用八套动作。近战跑步接敌和回位，远程原地施法。阵亡后保持倒地姿态。
- 普技名随战报轮换。必杀特写使用本地化技能名和可热更的立绘，持续 0.85 秒，2× 时约 0.43 秒。特写期间可以切换倍速或跳过。

- 头顶与底部头像共用三层血条，白条在战报时间 0.28 秒后开始收缩。满怒头像发光上浮，阵亡后变灰。
- 结算总伤害取战报的 `total_damage`。各槽位统计该位置施放、命中敌方的 `DAMAGE` 日志，含中毒伤害。占比以各槽位合计为分母。跳过时也统计尚未播放的日志。

## 验证

在工程根目录运行以下命令。将 Godot 4.7.2 控制台程序放在 PATH 中，或用其完整路径替换程序名。

```powershell
Godot_v4.7.2-stable_win64_console.exe --headless --path . --quit
Godot_v4.7.2-stable_win64_console.exe --headless --path . --script res://tests/run_tests.gd
```

测试覆盖七个玩法、HTTP 清单替换、SHA256 失败保留、离线缓存、登录、立绘回退与待机、养成、布阵、战报逐条回放、跳过、倍速、结算、封包、Protobuf、离线会话和真实套接字。测试在本机回环地址临时监听随机端口，模拟 HTTP Login 与 WebSocket Gate，不访问外网。检查失败时测试脚本返回 1。

使用独立本机内存服务验证真实协议时，在测试命令尾部追加 `-- --f4-local http://127.0.0.1:9000`，地址使用实际 Login 端口。此可选测试会创建临时游戏账号，执行抽取、购买、挑战和模拟激活等写操作。仅用于独立测试服务。

## 接入

在场景脚本中先连接信号，再登录。离线模式提供上述七个玩法。离线模式支持鉴权、心跳、玩家信息、武将和背包查询、碎片合成、装备穿脱、升品升星与布阵。其他已定义请求返回 `ERR_MODULE_DISABLED`，由 UIManager 提示。

```gdscript
extends Node

const PB = preload("res://scripts/net/pb_messages.gd")

func _ready() -> void:
	NetClient.authenticated.connect(_load_player)
	NetClient.mode = NetClient.Mode.MOCK
	NetClient.login("访客")

func _load_player() -> void:
	var seq: int = NetClient.request(PB.CmdID.CMD_PLAYER_INFO_REQ)
	print("PlayerInfoReq #", seq)
```

接入服务时切换为 `NetClient.mode = NetClient.Mode.REAL`，调用 `NetClient.login(account, password, base_url)`。传入服务根 URL，客户端追加 `/api/v1/login`，再使用响应中的 `ws_addr` 和令牌鉴权。部署时使用 HTTPS 和 WSS。HTTP JSON 的数字 UID 限于 1 到 2^53−1，避免精度损失。二进制协议保留完整 int64。

- `request` 返回递增序号，返回 0 表示未发送。监听 `response(cmd, seq, data)` 获取匹配后的响应。成功的玩家、英雄和背包查询会先更新 GameState。
- 心跳间隔 10 秒，30 秒未收到成功心跳或连接中断时，按 1、2、4 秒间隔重试 Gate，重新鉴权后再次发出 `authenticated`。断线丢弃在途请求，不自动重放业务操作。
- 监听 `failed(code)`、`reconnecting(attempt)` 和 `kicked(reason)` 处理会话状态。切换模式或调用 `logout()` 清空本地会话。
- `scripts/net/pb_messages.gd` 保存后端 `common.proto` 与 `client.proto` 的字段表。按原始 snake_case 字段传入 Dictionary，重复字段使用 Array。解码补齐默认标量和空数组，未出现的嵌套消息不设键。非法数据返回 `{"_error": true}`。后端协议变化时需同步字段表和测试。

## 许可

MIT，见 [LICENSE](LICENSE)。
