# 产品需求文档（PRD）— 5vN 自动回合制卡牌手游后端（MVP v1.0）

## 1. 产品概述
本产品为一款 **5vN 自动回合制卡牌养成手游**。玩家通过抽卡获取角色碎片并合成角色，为角色穿戴 8 个部位的装备提升战力，编排 5 人阵容挑战 PVE 关卡与跨服异步 PVP 竞技场。

本 PRD 定义 **后端 MVP v1.0** 的全部业务规则、数值公式与边界条件。

---

## 2. 核心业务模块与规则

### 2.1 账号、登录与玩家基础数据
- **登录流程**：客户端通过 HTTP 向 Login 服提交账号凭据（MVP 支持游客/账号密码自动注册）→ 校验通过后返回：
  - `uid`（玩家全局唯一 ID）
  - `token`（一次性/有时效登录令牌，有效期 5 分钟）
  - `gate_addr`（分配的网关地址，支持 TCP / WebSocket）
- **长连接鉴权**：客户端连接 Gate 后，首包必须发送 `AuthReq(uid, token)`，校验通过后绑定会话；若同一 `uid` 重复登录，踢掉旧连接并下发 `KickNotify(REASON_DUPLICATE_LOGIN)`。
- **新手初始化与第一章渐进引导**：
  - 新角色创建时（`1-1` 关前）自动发放：初始钻石 `3000`、金币 `10000`、**1 名初始武将（`1002 鲁智深`）+ 配套专属武器（`水磨禅杖`）**，自动编入 `Pos 1` 并穿戴武器，解锁主线第 `1` 关。
  - 主线第一章共 **5 关（`stage_id = 1 ~ 5`）**：通关 `1-1` ~ `1-4` 首通奖励依次赠送其余 4 名引导武将与对应专属武器（`宋江+聚义令旗`、`林冲+丈八蛇矛`、`花荣+李广雕弓`、`公孙胜+松纹古定剑`），**在挑战第一章最终 BOSS（`1-5`）前恰好集齐 5 将 + 5 专武**；首通 `1-5` 赠送 2700 钻（十连抽）与防具。
  - 奖励类型为 `"hero"` 时，若玩家已拥有该武将，自动折算为 `30` 片同名碎片，避免浪费。

---

### 2.2 角色获取：抽卡与碎片兑换

#### A. 抽卡系统（Gacha / 聚义寻访）
- 支持 **单抽（1次）** 与 **十连抽（10次）**。
- 消耗配置表指定的货币/抽卡券（默认钻石：单抽 300，十连 2700）。
- **卡池掉落**：每次抽取按权重表产出 **梁山好汉碎片道具**（常规碎片包 5~10 片；精选大碎片包 30 片，标记 `pity_target: true`，具体由 `configs/gacha.json` 定义）。
- **保底机制（Pity）**：
  - 每个卡池独立记录玩家 `pity_count`（未出 `pity_target` 大碎片包的连续抽数）。
  - 达到配置阈值（如 `50` 抽）时，本次必定命中 `pity_target` 大碎片包，命中任意 `pity_target` 掉落后 `pity_count` 归零。
- **防重与原子性**：余额不足直接返回 `ERR_CURRENCY_NOT_ENOUGH`；十连抽要么全部成功扣费发奖，要么全部失败。

#### B. 碎片合成兑换角色（Synthesize）与不废将升品（UpgradeRarity）
- **全员初始 R**：108 将（MVP 首批 10 位代表性梁山好汉）初始品质均为 `R`，每个角色对应一种专属碎片道具（`200000 + hero_id`），碎片统一存放在背包道具中。
- 玩家发起 `SynthesizeHeroReq(hero_id)`：
  1. 校验该 `hero_id` 配置是否存在。
  2. 校验玩家是否**尚未拥有**该角色（已拥有则返回 `ERR_HERO_ALREADY_OWNED`，多余碎片用于升品）。
  3. 校验背包中对应碎片数量 ≥ `cfg.need_fragments`（30 个）。
  4. 原子扣减碎片，创建 `Hero` 实例（初始品质 `R`、1 级、1 星、8 个装备槽为空），重算属性并返回新角色数据。
- **不废将升品 `UpgradeHeroRarityReq(hero_id)`（R → SR → SSR）**：
  1. 校验玩家已拥有该角色且当前品质未达上限 `SSR`（满品返回 `ERR_HERO_MAX_RARITY`）。
  2. 按品质阶梯校验并原子扣减对应同名碎片与金币（`R → SR`：60 碎片 + 10000 金币；`SR → SSR`：120 碎片 + 30000 金币）。
  3. 提升角色 `rarity`，触发全量属性重算（`R=10000`, `SR=12500`, `SSR=16000` 万分比基础属性倍率），并自动同步 PVP 防守快照。
- **武将升星 `UpgradeHeroStarReq(hero_id)`（1 星 → 5 星）**：
  1. 校验玩家已拥有该角色且当前星级 `< 5`（满星返回 `ERR_HERO_MAX_STAR`）。
  2. 消耗同名碎片（1→2 星：20 片；2→3 星：40 片；3→4 星：60 片；4→5 星：80 片）与金币（每次 `5000 × 当前星级`）。
  3. 星级提升后同时提升基础属性（每升 1 星 `+8%` 万分比）与**所有技能参数**（详见 `docs/SKILLS_DESIGN.md` 第 1.2 节）。

---

### 2.3 角色养成与 10 槽位装备/词条/套装系统

#### A. 角色面板属性（标准 MVP 4 维）
每个角色拥有 4 项核心战斗属性：
- **生命（HP）**
- **攻击（ATK）**
- **防御（DEF）**
- **速度（SPD）**

#### B. 10 槽位装备（Equip）、词条与套装（Set）
- 每个角色有 **10 个固定装备槽位**（编号 `0 ~ 9`），分为 3 组：
  - **武器组（1 槽，专属神兵）**：`0` 武器
  - **防具套装组（6 槽，带词条，支持 3 件套 & 6 件套）**：`1` 头盔、`2` 盔甲、`3` 护腕、`4` 护裆、`5` 护腿、`6` 鞋
  - **饰品套装组（3 槽，带词条，支持 3 件套）**：`7` 戒指、`8` 项链、`9` 手镯
- 每件装备为独立实例（拥有唯一 `equip_uid`、`cfg_id`、`slot`、`set_id`、`level`、主属性、**词条属性列表 `affixes`**、当前穿戴者 `owner_hero_id`）。
- **穿戴装备 `EquipItemReq(hero_id, equip_uid)`**：
  - 校验角色存在、装备存在、装备属于当前玩家；若为专属武器校验 `hero_id == exclusive_hero_id`（否则返回 `ERR_EQUIP_HERO_MISMATCH`）。
  - 若该装备已被其他角色穿戴，先从原角色对应槽位卸下并重算原角色属性。
  - 若目标角色对应槽位已有旧装备，旧装备自动卸回背包（`owner_hero_id = 0`）。
  - 穿上新装备，触发目标角色**全量属性与套装重算**。
- **卸下装备 `UnequipItemReq(hero_id, slot)`**：
  - 校验 `slot ∈ [0, 9]` 且该槽位有装备 → 卸下回背包 → 触发角色全量属性与套装重算。
- **武将专属武器（Exclusive Weapon）**：
  - 每个武将拥有 1 件专属武器（占 `slot = 0` 武器槽，配置字段 `exclusive_hero_id = hero_id`），碎片道具 ID 为 `300000 + hero_id`。
  - 通过**神兵卡池**（`configs/gacha.json` 独立卡池，支持单抽/十连 + 50 抽保底）抽取专武碎片，攒满 `30` 片后调用 `SynthesizeWeaponReq(equip_cfg_id)` 合成独立装备实例。
  - **穿戴限制**：专属武器仅允许 `hero_id == exclusive_hero_id` 的武将穿戴，否则返回 `ERR_EQUIP_HERO_MISMATCH`。
- **套装加成与套装技能（`configs/sets.json`）**：
  - 防具套装（`group = "armor"`，对应槽位 `1~6`）：同 `set_id` 穿满 **3 件** 激活 3 件套加成，穿满 **6 件** 激活 6 件套加成/套装战斗技能（如开场加怒 `+50` 或开场获得 `ATK_UP`）。
  - 饰品套装（`group = "accessory"`，对应槽位 `7~9`）：同 `set_id` 穿满 **3 件** 激活 3 件套加成/套装战斗技能。

#### C. 属性重算公式（全量重算）
$$\text{ScaledBase}[k] = \left\lfloor \text{BaseAttr}[k] \times \frac{\text{RarityScale}(\text{rarity})}{10000} \times \frac{10000 + (\text{star} - 1) \times 800}{10000} \right\rfloor$$
$$\text{FinalAttr}[k] = \left\lfloor (\text{ScaledBase}[k] + \text{EquipFlat}[k] + \text{AffixFlat}[k] + \text{SetFlat}[k]) \times \left(1 + \frac{\text{EquipPct}[k] + \text{AffixPct}[k] + \text{SetPct}[k]}{10000}\right) \right\rfloor$$
*(百分比统一用万分比整数表示，例如 `1500` 代表 `15%`，彻底避免浮点数精度问题。)*

战力（Power）公式（用于展示与排行参考）：
$$\text{Power} = \text{HP} \times 1 + \text{ATK} \times 10 + \text{DEF} \times 8 + \text{SPD} \times 5$$

---

### 2.4 5 人阵容布阵（Formation）
- 我方出战阵容固定最多 **5 个阵位**（`Pos 1 ~ 5`，其中 `1~2` 可视为前排，`3~5` 可视为后排，用于技能索敌）。
- 规则校验：
  - 至少上阵 1 名角色，最多 5 名。
  - 同一名角色不能在阵容中重复出现。
  - 上阵的所有角色必须为玩家已拥有。
- 阵容区分两种用途（MVP 可共用一套默认阵容，也支持单独设置 PVP 防守阵容）：
  - `FORMATION_PVE`（推图出战阵容）
  - `FORMATION_PVP_DEF`（PVP 防守阵容：每次修改阵容或阵容内角色属性变化时，自动同步一份**战斗快照**到 Cross/Redis）。

---

### 2.5 自动回合制战斗规则（5v5 PVP / 5vN PVE）

#### A. 阵型与单位
- **攻方（我方）**：1 ~ 5 个单位（阵位 `1 ~ 5`）。
- **守方（敌方）**：
  - **PVP**：对手防守快照的 1 ~ 5 个单位。
  - **PVE**：关卡配置的 `1 ~ N` 个怪物单位（例如 3 个、6 个、9 个，支持多排阵位，按 `pos` 升序排列）。

#### B. 怒气（Rage）与 3 普技 + 1 终极技
- 每个武将拥有 **3 个专属普通技能（`normal_skill_ids`，长度固定为 3）+ 1 个专属终极技能（`ultimate_skill_id`）**。
- 每个单位初始怒气 `0`（或配置值），怒气上限 `100`。
- 施放普通技能后自身 `+50` 怒气；受到伤害时自身 `+25` 怒气（封顶 100）。
- **自动施法规则**：轮到单位行动且未被眩晕时：
  - 若 `Rage >= 100`：释放**终极技能**并清空怒气（归 0）。
  - 否则：按 **普技 1 → 普技 2 → 普技 3 → 普技 1** 顺序轮换释放普通技能。
- **技能参数随品质与星级成长**：战斗引擎根据单位快照中的 `rarity` 与 `star` 动态计算实际技能倍率、Buff 数值与触发概率（详见 `docs/SKILLS_DESIGN.md` 第 1.2 节）。

#### C. 回合流程（最大回合数 `MaxRounds = 20`）
1. **回合开始**：对所有存活单位结算持续型 Buff（如中毒扣血），结算后检查死亡与胜负。
2. **行动排序**：将所有存活单位按 `SPD` **降序**排序；`SPD` 相同时，攻方优先于守方，同阵营按 `Pos` 升序。
3. **逐个行动**：
   - 若单位已死亡，跳过。
   - 若单位持有 **眩晕（STUN）** Buff，跳过本次行动并记录 `SKIP_STUNNED` 事件。
   - 选择技能（大招/普攻）→ 按技能索敌类型选目标：
     - `TARGET_FRONT_SINGLE`：优先敌方 `Pos` 最小的存活目标
     - `TARGET_LOWEST_HP`：敌方当前血量最低的存活目标
     - `TARGET_ENEMY_ALL`：敌方全体存活目标
     - `TARGET_ALLY_ALL`：我方全体存活目标（用于加攻/治疗类技能）
   - **伤害计算公式**（纯整数运算，保底 1 点伤害）：
     $$\text{EffectiveATK} = \left\lfloor \text{ATK} \times \left(1 + \frac{\text{AtkBuffPct}}{10000}\right) \right\rfloor$$
     $$\text{Mitigation} = \frac{\text{EffectiveATK} \times 1000}{\text{EffectiveATK} + \text{DEF} \times 2}$$
     $$\text{Damage} = \max\left(1,\ \left\lfloor \frac{\text{EffectiveATK} \times \text{SkillRatio}}{10000} \times \frac{\text{Mitigation}}{1000} \right\rfloor\right)$$
   - 应用 Buff（按技能配置的概率 `prob` 万分比，使用确定性 `Seed` 判定是否命中）：
     - **眩晕（STUN）**：持续 N 回合，跳过出手
     - **中毒（POISON）**：每回合开始扣除施法者攻击力一定万分比（或目标最大生命值万分比）的伤害
     - **加攻（ATK_UP）**：攻击力提升指定万分比，持续 N 回合
   - 记录原子事件到 `BattleReport`。
   - 若任意一方全灭，立即结束战斗。
4. **回合结束**：所有单位身上的 Buff 剩余回合数 `-1`，归 0 的 Buff 移除并记录移除事件。
5. **超时判定**：20 回合结束双方均未全灭，判**攻方负**（PVP/PVE 通用防拖平规则）。

---

### 2.6 本服玩法模块（均可单独线上开关）

所有本服玩法模块受 `FeatureGate` 控制，任意模块线上关闭时，请求该模块协议统一返回 `ERR_MODULE_DISABLED`（「该玩法暂未开放」）。

#### A. 主线关卡（`campaign`）
- 关卡按顺序解锁（`stage_id = 1, 2, 3...`），挑战未解锁关卡返回 `ERR_STAGE_LOCKED`。
- 挑战成功：首次通关发放首通奖励（钻石/装备/碎片）并推进 `max_stage_id`；重复挑战发放普通掉落奖励。
- 服务端直接跑完 `pkg/battle`，结算奖励并返回 `BattleReport` + 奖励列表，同时自动增加通行证经验。

#### B. 本服竞技场（`arena`）
- 本服异步 5v5 PVP：玩家拉取本服对手列表（按积分附近匹配 3~5 名玩家，人数不足时自动补充配置表机器人快照）。
- 发起挑战 `ArenaChallengeReq(target_uid)`：读取对手防守阵容快照 → 跑 `pkg/battle` → 胜 `+20` 分、负 `-10` 分（保底 0 分）→ 更新本服排行榜并返回 `BattleReport` 与最新排名。

#### C. 抽卡（`gacha`，见 2.2 节）
- 支持单抽/十连 + 50 抽大碎片包保底，支持独立线上关闭。

#### D. 商店（`shop`）
- 配置表 `configs/shop.json` 定义商品（道具/碎片/装备、消耗货币与价格、限购类型 `none / daily / lifetime` 与限购次数）。
- 支持 `ShopListReq/Resp`（拉取商品与已购次数）与 `ShopBuyReq(goods_id, count)/Resp`（校验限购与余额 → 原子扣费发奖并记审计日志）。

#### E. 月卡（`monthlycard`）
- 配置表 `configs/monthlycard.json`（如普通月卡/至尊月卡：有效天数 30 天、激活立得钻石、每日可领钻石）。
- 支持 `MonthlyCardInfoReq/Resp`、`MonthlyCardActivateReq(card_id)/Resp`（激活或续期叠加剩余天数，MVP 由模拟支付/测试触发）、`MonthlyCardClaimReq(card_id)/Resp`（有效期内每自然日限领 1 次，重复领取返回 `ERR_ALREADY_CLAIMED`）。

#### F. 通行证（`battlepass`）
- 配置表 `configs/battlepass.json`（赛季 ID、每级所需经验、免费线奖励 + 进阶线奖励）。
- 玩家完成主线关卡、竞技场、抽卡等行为自动获得通行证经验 `bp_exp` 并提升等级。
- 支持 `BattlePassInfoReq/Resp`、`BattlePassUnlockPremiumReq/Resp`（解锁进阶线）、`BattlePassClaimReq(level, premium)/Resp`（领取已达等级的免费/进阶奖励，防重复领取）。

---

### 2.7 跨服玩法模块：跨服 BOSS 战（`cross_boss`，支持线上开关）
- **玩法机制**：全战区共享同一个周期性跨服大 BOSS（配置于 `configs/cross_boss.json`，如「高俅禁军统帅 / 方腊魔君」），BOSS 拥有超高血量（如 `10,000,000`），每名玩家每日可挑战 `3` 次（次数用尽返回 `ERR_DAILY_LIMIT_REACHED`）。
- **战斗与伤害结算**：
  1. 玩家用 5 人阵容发起 `CrossBossChallengeReq` → Game 校验模块开关与今日次数 → 调用 `pkg/battle` 跑满最多 20 回合，统计我方对 BOSS 造成的总伤害 `TotalDamage`（打满 20 回合或我方全灭均为正常结算，以伤害量计分）。
  2. Game 将 `TotalDamage` 上报至 `Cross` 服务，累加到该玩家本周的跨服 BOSS 总伤害并刷新跨服伤害排行榜（Redis ZSET）。
  3. 发放单次参与奖励，并返回 `BattleReport`、本场伤害、累计伤害与最新排名。
- **每周一 00:00 刷新与 7 天称号结算**：
  - 按自然周（每周一 `00:00:00` UTC+8，标识为 `week_id`）自动刷新新一期跨服 BOSS 与排行榜。
  - 结算上一期排行榜（按 `week_id` 幂等防重发），按名次档位发放 **7 天限时称号（`expire_at = settle_time + 7d`）+ 钻石/专武碎片奖励**：
    - 第 1 名：「梁山第一猛将」（7 天）+ 2000 钻 + 专武碎片包
    - 第 2~3 名：「天罡战神」（7 天）+ 1200 钻 + 专武碎片包
    - 第 4~10 名：「聚义先锋」（7 天）+ 800 钻
    - 第 11~50 名：「梁山好汉」（7 天）+ 400 钻
  - 玩家可查看已获得称号、佩戴未过期称号（`EquipTitleReq(title_id)`），过期自动失效。
- 支持 `CrossBossInfoReq/Resp`（BOSS 信息、当前周次、今日剩余次数、我的累计伤害与排名）、`CrossBossRankReq/Resp`（TopN 跨服伤害榜）与 `CrossBossClaimWeeklyRewardReq/Resp`（领取上周结算奖励与 7 天称号）。

---

## 3. MVP 边界（暂不做，留好扩展口）
- 不做实时手动操作 PVP（预留 Cross 接口）。
- 不做觉醒/羁绊/套装（属性重算管道已预留扩展位）。
- 不做真实第三方支付/渠道 SDK 对接（月卡/通行证进阶线保留模拟激活接口，后续直接对接支付回调）。
- 不做公会/世界聊天（Gate 已支持服务端主动 Push，后续可直接加）。
