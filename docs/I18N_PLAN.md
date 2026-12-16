# 中 / 日 / 英 三语国际化（i18n）规划与明日任务单

> **目标语言**：简体中文（`zh-CN`）、日语（`ja-JP`）、英语（`en-US`）  
> **排期**：明日（V1.2）开始落地

---

## 1. GitHub 仓库三语文档
- `README.md`（中文主文档，顶部提供语言切换导航：`中文 | English | 日本語`）
- `README.en.md`（完整英文介绍、架构图与 Quickstart）
- `README.ja.md`（完整日文介绍、架构図与 Quickstart）

---

## 2. 客户端（Godot 4.7.2）国际化架构
1. **内置 `TranslationServer` + CSV 翻译表（零外部依赖）**：
   - `card-game-client/assets/i18n/ui.csv`：UI 固定文案、错误码提示（如 `ERR_MODULE_DISABLED` → `该玩法暂未开放` / `この機能は現在開放されていません` / `This feature is currently unavailable`）。
   - `card-game-client/assets/i18n/content.csv`：武将名/绰号、40 个专属技能名与描述、专属武器名、套装名、关卡名、7 天称号名（如 `梁山第一猛将` / `梁山泊一番槍` / `Supreme Champion of Liangshan`）。
2. **动态语言切换与持久化**：
   - 登录页与大厅设置弹窗新增语言选择器（`中文 / 日本語 / English`），切换后调用 `TranslationServer.set_locale(locale)` 即时刷新界面并保存到 `user://settings.cfg`。
   - 首次启动自动根据 `OS.get_locale()` 匹配默认语言（日区默认 `ja_JP`，中文区默认 `zh_CN`，其余默认 `en_US`）。
3. **字体合规（开源可商用）**：
   - 统一采用 **Noto Sans CJK（思源黑体，SIL OFL-1.1 免费商用）**，一套字体同时覆盖中/日/英三语字符，绝不使用 Windows 系统闭源字体。
4. **线上文案热更新**：
   - 复用 F4 已建好的 `AssetManager` 热替换机制，支持线上热更 `ui.csv` / `content.csv` 修正翻译，无需重新发包。

---

## 3. 后端与 GM 平台配合要点
- **游戏后端（`card-game-server`）**：保持语言无关设计，所有协议仅返回 `ErrorCode` 枚举与配置 ID（无需改动核心战斗与业务协议）。
- **策划 GM 平台（`card-game-ops/cmd/gm-panel`）**：
  - 后续在表格热更新中增加对多语言翻译表的在线编辑与校验支持，方便策划直接修正中日英三语文案。

---

## 4. 明日可执行任务拆分
- **I1（GitHub 三语文档）**：生成 `README.en.md` 与 `README.ja.md`，在 `README.md` 顶部添加三语切换徽章。
- **I2（Godot 客户端 i18n 落地）**：建立 `ui.csv` + `content.csv`、接入 `TranslationServer`、补齐登录/大厅语言切换开关与无头三语覆盖率检查（确保所有 Key 在三语中均无空缺）。
- **I3（GM 平台多语言表支持）**：支持在 GM 后台查看/热更三语翻译配置。
