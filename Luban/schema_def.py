# ============================================================================
# schema_def.py  --  KillToGrow Luban 两层数据表结构定义（唯一结构来源）
# ----------------------------------------------------------------------------
# 本文件描述《只要杀怪变强》Luban 配置表的结构（不含数据值）。
# build_excel.py 读取本文件 + seed_data.py 生成 Luban 原生 Excel 与打表输入；
# gen_data.py    读取本文件的字段类型信息，把 Excel 还原为 scripts/data.lua。
#
# 类型约定（与 Luban / Lua 对齐）：
#   int    -> 整数
#   分数值统一放大 10000 倍以整数存储（避免浮点误差）：0.05 = 500；代码读取处 ÷10000 还原为小数
#   bool   -> 布尔（true/false）
#   string -> 字符串（路径 / 名称 / 文本编号等）
#   json   -> 在 Excel 中以 JSON 文本存储的复杂结构（数组 / 子表），
#             gen_data 会解析为 Lua table；Luban 侧按 string 处理。
#
# 【主键规范】每张表第一列固定为 int 型 `id`（自增序号），是 Luban 表主键。
#
# 【键列规范】程序运行时使用的字符串业务键统一放在 `code` 列
#   （Text / Asset / Config 三张表的键列沿用更贴切的 `key`）。
#   运行时 data.lua 仍以该字符串作索引，gen_data 重建时由 int id 解析回 code。
#
# 【引用规范】跨表引用一律填「被引用表的 int id」。
#   列名约定：外键列一律以「被引用表名 + Id」命名，一眼可见指向哪张表；
#             同一表对同一目标表有多个引用时，前缀保留语义（fromQualityId/toQualityId）。
#   - 标量外键：Attr.assetId、Skill.qualityId、Skill.assetId、Monster.assetId、
#               Bot.modeId、Bot.assetId、QualityRule.fromQualityId/toQualityId、
#               QualityUnlock.maxQualityId、Layer.waveSwap 第二项（引用 Wave.id）
#   - 数组外键（JSON）：Config.eliteMons/strongEliteMons/bossMons
#   - 资源引用：以 assetId 命名，指向 Asset.id（Config.spine.* 内的资源键除外，
#              仍填 Asset.id 但键名沿用运行时结构 player/boss/ready/normal/elite）
#   完整外键清单见 FIELD_REFS；gen_data 会逐条校验 id 是否存在（不存在即报错）。
#   属性（Attr）在 JSON 中作为「字段名」使用的场景（stats / mul / powerWeights /
#   effects.power）保留属性 code（hp/atk/...），因为运行时按属性 code 取值
#   （battle.lua: theme.mul[k]、tmpl.stats 遍历），且填数字键不可读。
#
# 文件名约定：每张表输出为 首字母-中文名_原表名.xlsx（首字母取中文名拼音首字母，
#            对齐 C-常量表_GameConfig.xlsx 的命名风格）。参见 table_file_name()。
# ============================================================================

import os
import skill_effect_schema as skill_schema

HERE = os.path.dirname(os.path.abspath(__file__))
DATAS_DIR = os.path.join(HERE, "Datas")

MODULE = "ktg"  # Luban 模块名（命名空间）

# 每表公共首列：int 主键
_ID_FIELD = ("id", "序号", "int", "表内自增主键（Luban 表主键）")

# ---------------------------------------------------------------------------
# 数组列类型（策划手写的紧凑二维/一维数组，绝不用 JSON）
#   list  : 一维，分号分隔           1;2;3;4;5
#   pairs : 二维整数对，逗号分项/分号配对   1;3,2;3      = 怪物1出3只、怪物2出3只
#   pairf : 二维浮点对，同上              1;0.1,2;0.1  = 生命+10%、攻击+10%
#   留空 = 空数组。属性 id 与 Attr 表一致（1生命 2攻击 3防御 4速度 5暴击 6命中 7闪避）
# ---------------------------------------------------------------------------
_ARRAY_TYPES = ("list", "pairs", "pairf")

# 每个表：name(记录类型) / cn(中文全名) / file_cn(文件名短中文) / py(拼音首字母) /
#         group(base|func 决定子目录) / keyed(是否主键表) / comment /
#         fields[(en, cn, type, desc)] / role(打表时如何映射进 data.lua 顶层的角色)
TABLES = [
    dict(name="Task", cn="任务配置表", file_cn="任务", py="R", group="func", keyed=True,
         comment="任务系统配置：主线、击杀、技能和宝石引导",
         fields=[
             ("id", "接取顺序", "int", "任务全局顺序；暂不可接取的品质引导会跳过并保留"),
             ("code", "任务编号", "string", "唯一任务编号"),
             ("kind", "任务类型", "string", "layer/kill/skill/gem"),
             ("target", "目标值", "int", "层数、累计击杀数或品质序号"),
             ("reward", "属性点奖励", "int", "领取后获得的可分配属性点"),
             ("description", "任务描述", "string", "玩家显示文案"),
         ], role="tasks"),
    # ----------------------------- 基础表（跨功能复用公共对象） -----------------------------
    dict(name="Attr", cn="属性定义表", file_cn="属性", py="S", group="base", keyed=True,
         comment="七项可分配属性的公共定义，被技能/怪物/状态/界面共同引用",
         fields=[
             _ID_FIELD,
             ("code",    "属性编号",    "string", "运行时属性键 hp/atk/def/spd/crit/acc/evasion"),
             ("name",    "属性名称",    "string", "界面展示名"),
             ("assetId", "属性图标(id)","int",    "引用 Asset.id（type=image/group=attr）"),
             ("perPoint","每点收益",    "int",  "投入1点属性后增加的战斗属性量"),
             ("order",   "排序值",      "int",    "界面显示顺序"),
             ("base",    "基础值",      "int",    "角色初始该属性值"),
             ("desc",    "属性说明",    "string", "属性详情展示的作用说明"),
         ], role="attributes"),
    dict(name="Quality", cn="品质定义表", file_cn="品质", py="P", group="base", keyed=True,
         comment="技能品质公共定义，被掉落/合成/界面/解锁共同引用",
         fields=[
             _ID_FIELD,
             ("code",  "品质编号", "string", "运行时品质键 q1..q8"),
             ("name",  "品质名称", "string", "凡品/灵品/玄品..."),
             ("color", "品质主色", "string", "十六进制色值 #RRGGBB"),
             ("frameAssetId", "底框资源(id)", "int", "引用 Asset.id；技能背包与技能槽品质底框"),
             ("order", "排序值",   "int",    "白→彩顺序"),
             ("num", "兑换数量", "int", "兑换一组所需同品质物品数；空值表示不可兑换"),
             ("ER", "兑换属性点", "int", "兑换一组获得的属性点；空值表示不可兑换"),
         ], role="quality"),
    dict(name="Text", cn="多语言文本表", file_cn="文本", py="W", group="base", keyed=True,
         comment="所有玩家可见文本统一进入文本表，代码只保存文本编号",
         fields=[
             _ID_FIELD,
             ("key", "文本编号", "string", "运行时文本键（如 tab_attr）"),
             ("zh",  "简体中文", "string", "当前主要语言文案，可含 %d 等 format 参数"),
         ], role="texts"),
    dict(name="Asset", cn="美术资源表", file_cn="资源", py="Z", group="base", keyed=True,
         comment="全项目美术资源总表（静态图 + Spine 骨骼）；其它表一律引用本表 id，禁止散落路径",
         fields=[
             _ID_FIELD,
             ("key",   "资源编号", "string", "资源唯一键（运行时 data.assets 的键；spine 资源为内部标识）"),
             ("type",  "资源类型", "string", "image=静态图 / spine=Spine 骨骼动画"),
             ("group", "资源分组", "string", "attr/skill/monster/avatar/ui/spine_player/spine_monster"),
             ("path",  "资源路径", "string", "运行时加载路径（image/... 或 sprites/xxx/Xxx.skel）"),
             ("note",  "说明",     "string", "策划备注（中文）"),
         ], role="assets"),
    dict(name="Audio", cn="音效资源表", file_cn="音效", py="Y", group="base", keyed=True,
         comment="背景音乐、界面、技能、攻击、受击音效统一管理；业务代码只引用 code，不保存路径和音量",
         fields=[
             _ID_FIELD,
             ("code",          "音效编号",   "string", "运行时稳定键（如 bgm_main / ui_click）"),
             ("path",          "音频路径",   "string", "运行时资源路径（audio/...）"),
             ("category",      "音效分类",   "string", "bgm/ui/attack/skill/hit/environment"),
             ("volume",        "默认音量",   "float",  "播放音量 0..1"),
             ("loop",          "循环",       "bool",   "是否循环播放"),
             ("mixer",         "混音分组",   "string", "music / sfx"),
             ("enabled",       "启用",       "bool",   "是否允许加载与播放"),
             ("note",          "说明",       "string", "策划备注（中文）"),
         ], role="audio"),
    dict(name="TypeDefine", cn="业务类型定义表", file_cn="类型定义", py="L", group="base", keyed=True,
         comment="道具、掉落、Buff、技能增益事件/效果等数字类型码的统一语义映射；代码只使用生成后的语义键",
         fields=[
             _ID_FIELD,
             ("domain", "类型域", "string", "item / drop / buff / buff_event / buff_effect"),
             ("code",   "语义键", "string", "currency / skill_book / single / speed 等"),
             ("value",  "类型值", "int",    "业务类型码；Buff.eventTypeId/effectTypeId 引用本表 id，不填此值"),
             ("note",   "说明",   "string", "策划备注（中文）"),
         ], role="types"),

    # ----------------------------- 功能表（功能规则与业务数据） -----------------------------
    dict(name="Gem", cn="宝石表", file_cn="宝石", py="B", group="func", keyed=True,
         comment="技能槽宝石；同类型不同品质不可同时镶嵌同一槽。",
         fields=[_ID_FIELD,
             ("code", "宝石编号", "string", "宝石唯一业务编号"),
             ("kind", "宝石类型", "string", "zhuixing / lianzhan / pojia / shouhu / shisheng / lieshou"),
             ("name", "名称", "string", "宝石名称"),
             ("qualityId", "品质(id)", "int", "引用 Quality.id"),
             ("power", "效果万分比", "int", "追加伤害的攻击系数，或护盾、治疗、破甲、增伤的万分比"),
             ("assetId", "图标(id)", "int", "引用 Asset.id；正式宝石资源到位后替换"),
             ("dropWeight", "掉落权重", "int", "直接掉落权重；0 表示不直接掉落"),
         ], role="gems"),
    dict(name="GemDrop", cn="宝石掉落规则表", file_cn="宝石掉落", py="B", group="func", keyed=True,
         comment="按每次击杀独立判定宝石掉落。",
         fields=[_ID_FIELD,
             ("tier", "怪物类型", "string", "normal / elite / strong / boss"),
             ("chance", "掉落万分比", "int", "每只怪物独立判定"),
             ("guaranteedThroughLayer", "必掉层数", "int", "当前层不高于此层时必掉；0 表示不保底"),
         ], role="gem_drop"),
    dict(name="GemSettings", cn="宝石系统配置表", file_cn="宝石配置", py="B", group="func", keyed=True,
         comment="宝石独立背包容量和孔位开放层。",
         fields=[_ID_FIELD,
             ("unlockLayer", "技能宝石开放层", "int", "通关前一层后开启技能宝石入口及本层起的掉落"),
             ("bagCapacity", "背包容量", "int", "每颗宝石占一格"),
             ("secondSocketLayer", "二孔开放层", "int", "按本模式历史最高层判断"),
             ("thirdSocketLayer", "三孔开放层", "int", "按本模式历史最高层判断"),
             ("fourthSocketLayer", "四孔开放层", "int", "按本模式历史最高层判断"),
         ], role="gem_settings"),
    dict(name="QualityRule", cn="技能品质规则表", file_cn="品质规则", py="P", group="func", keyed=True,
         comment="白×2→绿×1 等合成规则；二合/三合分界、最低解锁层均配置化",
         fields=[
             _ID_FIELD,
             ("fromQualityId","源品质(id)", "int", "引用 Quality.id：参与合成的源品质"),
             ("count",        "合成数量",   "int", "合成目标所需源数量（2 或 3）"),
             ("toQualityId",  "目标品质(id)","int","引用 Quality.id：合成产出品质"),
             ("unlockLayer",  "解锁层",     "int", "该条合成规则开放所需历史最高层"),
         ], role="quality_synth"),
    dict(name="QualityUnlock", cn="品质层数解锁表", file_cn="品质解锁", py="P", group="func", keyed=True,
         comment="历史最高层数 -> 最高品质上限（掉落与合成共用）",
         fields=[
             _ID_FIELD,
             ("maxLayer",   "上限层",     "int", "达到该层数（含）前可用的最高品质"),
             ("maxQualityId","最高品质(id)","int", "引用 Quality.id：该区间允许的最高品质"),
         ], role="quality_unlock"),
    dict(name="SkillFamily", cn="技能原型表", file_cn="技能原型", py="J", group="func", keyed=True,
         comment="20 种技能原型；同一原型在 Skill 中各有八档品质。",
         fields=[_ID_FIELD,
             ("name", "技能名称", "string", "技能中文名"),
             ("statFocus", "加点方向", "string", "策划参考：主要属性加点方向，不打表"),
         ], role="skill_families"),
    dict(name="SkillBond", cn="技能羁绊表", file_cn="技能羁绊", py="J", group="func", keyed=True,
         comment="每对技能一条羁绊；双方达品质门槛后激活，强度取两者较低品质的 Skill.bondValue。",
         fields=[_ID_FIELD,
             ("name", "羁绊名称", "string", "中文显示名"),
             ("memberAId", "成员甲(id)", "int", "引用 SkillFamily.id"),
             ("memberBId", "成员乙(id)", "int", "引用 SkillFamily.id"),
             ("minQualityId", "开放品质(id)", "int", "双方均需达到该品质"),
             ("runtimeEffects", "羁绊运行规则(JSON)", "json", "Battle 读取的结构化羁绊规则。event=触发事件，type=效果规则，memberFamily/memberFamilies/healerFamily/targetFamily=技能原型ID，rateByBond=取双方较低品质的bondValue；所有事件、效果名称及剩余参数释义见设计稿第4节"),
             ("activation", "触发及效果", "string", "策划参考：完整中文触发及效果；正式执行器需读取结构化规则"),
             ("limits", "限制与上限", "string", "策划参考：单次/单回合限制及防自循环规则"),
             ("statFocus", "构筑方向", "string", "策划参考：羁绊主要加点方向"),
             ("unit", "数值单位", "int", "0=固定点数，1=万分比；当前均为 1"),
         ], role="skill_bonds"),
    dict(name="Skill", cn="技能表", file_cn="技能", py="J", group="func", keyed=True,
         comment="组件化技能：触发类型 + 目标 + 效果组；禁止一个技能一个脚本",
         fields=[
             _ID_FIELD,
             ("code",            "技能编号",   "string", "运行时技能键（存档 bag/equip/dex 使用）"),
             ("name",            "技能名称",   "string", "展示名"),
             ("familyId",        "技能原型(id)", "int", "引用 SkillFamily.id；每原型八档"),
             ("qualityId",       "品质(id)",   "int",    "引用 Quality.id"),
             ("assetId",         "技能图标(id)","int",   "引用 Asset.id（type=image/group=skill）"),
             ("desc",            "技能描述",   "string", "展示说明文案"),
             ("passive",         "被动",       "bool",   "是否常驻被动（如会心诀）"),
             ("trigger_type",    "触发类型",   "string", "填写中文触发类型；可选值见技能表字段说明"),
             ("trigger_cd",      "冷却回合",   "int",  "直接填写回合数（可空），例如5代表5回合"),
             ("trigger_count",   "触发次数",   "int",    "计数触发所需次数（可空）"),
             ("trigger_thresh",  "触发阈值",   "int",  "trigger_type=hp_below 时的生命比例阈值（可空）"),
             ("target",          "目标选择",   "string", "填写中文目标；可选值见技能表字段说明"),
             ("effectCount",     "效果段数", "int", "本技能在技能效果工作表中的效果段数量"),
             ("mainEffect",      "主效果设计", "string", "策划参考：该品质主效果完整中文数值与触发，不打表"),
             ("qualityMechanic", "品质机制", "string", "策划参考：本品质已获得的额外机制，不打表"),
             ("buff1Id",         "第一条增益(id)", "int", "引用 Buff.id"),
             ("buff1Value",      "第一条增益强度", "int", "按 Buff.unit 解释：0=点，1=万分比；未开放留空"),
             ("buff2Id",         "第二条增益(id)", "int", "引用 Buff.id"),
             ("buff2Value",      "第二条增益强度", "int", "按 Buff.unit 解释：0=点，1=万分比；未开放留空"),
             ("bondId",          "羁绊(id)", "int", "引用 SkillBond.id"),
             ("bondValue",       "羁绊强度", "int", "按 SkillBond.unit 解释：0=点，1=万分比；未开放留空"),
             ("executionStatus", "执行状态", "string", "ready=技能品质、条件增益与羁绊执行器已接入正式运行时；数值平衡状态见模拟报告"),
         ], role="skills", sheet="Skill"),
    dict(name="SkillEffect", cn="技能效果表", file_cn="技能", py="J", group="func", keyed=True,
         file_override="J-技能_Skill.xlsx", sheet="技能效果", comment="技能效果分段，单元格为独立策划字段",
         fields=[_ID_FIELD, ("skillId", "技能行ID", "int", "引用 Skill.id"),
                 ("skillName", "技能名称（参考）", "string", "策划参考名称，以 Skill 表为准"),
                 ("qualityName", "品质（参考）", "string", "策划参考品质，以 Skill 表为准"),
                 ("effectOrder", "效果顺序", "int", "从1开始"),
                 ("effectType", "效果类型", "string", "中文效果类型，见字段说明")]
                + [(skill_schema.field_name(path), label, skill_schema.field_type(path), label)
                   for path, label in skill_schema.PARAMS.items() if path != "type"]),
    dict(name="Monster", cn="怪物模板表", file_cn="怪物", py="G", group="func", keyed=True,
         comment="怪物基础属性按属性编号组织，禁止另起攻击甲/乙字段",
         fields=[
             _ID_FIELD,
             ("code",    "怪物编号", "string", "运行时怪物键 m_xxx（被 Wave.mons 按 id 引用）"),
             ("name",    "怪物名称", "string", "展示名"),
             ("assetId", "怪物形象(id)","int",  "引用 Asset.id：Spine 不可用时的静态回退图（group=monster）"),
             ("ranged",  "远程",     "bool",   "是否远程怪（可空）"),
             ("hp",      "生命",     "int",    "基础生命"),
             ("atk",     "攻击",     "int",    "基础攻击"),
             ("def",     "防御",     "int",    "基础防御"),
             ("spd",     "速度",     "int",    "基础速度"),
             ("crit",    "暴击",     "int",    "基础暴击值"),
             ("acc",     "命中",     "int",    "基础命中值"),
             ("evasion", "闪避",     "int",    "基础闪避值"),
             ("counter", "反击",     "int",    "基础反击属性值；空值按0处理，反击率由全局反击公式计算"),
         ], role="monsters"),
    dict(name="Drop", cn="掉落表", file_cn="掉落表", py="D", group="base", keyed=True,
         comment="掉落箱：BoxId 分箱；Type 1单抽1个 / 2独立roll多个；"
                 "Probability 为权重(0..10000)；Reward=ItemId;count 引用 Item；"
                 "RewardRandomCount=BoxId;min;max 自引用开嵌套箱；由 Wave.dropBoxId 按波引用",
         fields=[
             _ID_FIELD,
             ("BoxId",            "宝箱ID",     "int",  "运行时掉落箱键（Wave.dropBoxId 引用）"),
             ("Number",           "序号",       "int",  "箱内条目序号（同 BoxId 多条按 Number 排序）"),
             ("Type",             "类型",       "int",  "1=单抽1个 / 2=独立roll多个"),
             ("Probability",      "概率/权重",  "int",  "权重(0..10000)：Type1 单抽加权、Type2 独立roll判定"),
             ("Reward",           "奖励",       "list", "ItemId;count：本条目掉落的道具与数量"),
             ("RewardRandomCount","随机箱",     "list", "BoxId;min;max：开嵌套箱并随机次数"),
             ("DropUnlock",       "开启条件",   "list", "开启条件 [类型,参数]；类型1=历史最高层达到参数值"),
             ("MarqueeId",        "跑马灯ID",   "int",  "触发跑马灯表 id（表未建时仅透传至 onMarquee）"),
             ("beizhu",           "备注",       "string","策划参考（I 列，不打表）"),
         ], role="monsters_drop"),
    dict(name="Item", cn="道具总表", file_cn="道具表", py="D", group="base", keyed=True,
         comment="游戏内一切皆道具：货币(1)/技能书(2)/掉落包(3)/属性(4)/buff(5)；"
                 "parameter 多态外键随 type 指向 Skill.id / Drop.BoxId / Buff.id；"
                 "attributeIncome=[AttrId,value]；HeadResources 引用 Asset.id",
         fields=[
             _ID_FIELD,
             ("name",           "道具名",     "string","展示名"),
             ("type",           "类型",       "int",  "1货币/2技能书/3掉落包/4属性/5buff"),
             ("parameter",      "参数",       "int",  "多态外键：Type2→Skill.id / 3→Drop.BoxId / 5→Buff.id"),
             ("attributeIncome","属性收益",   "pairs","[AttrId,value]：Type4 道具的属性收益"),
             ("quality",        "品质(id)",   "int",  "引用 Quality.id"),
             ("desc",           "描述",       "string","展示说明"),
             ("HeadResources",  "图标(id)",   "int",  "引用 Asset.id"),
         ], role="items"),
    dict(name="Buff", cn="增益控制表", file_cn="Buff表", py="B", group="base", keyed=True,
         comment="增益/控制效果：BuffType 分功能/属性增减/百分比/眩晕/沉默/减防/混乱/技能条件增益；"
                 "AttrId 引用 Attr.id；Icon 引用 Asset.id",
         fields=[
             _ID_FIELD,
             ("BuffType",     "类型",     "int",  "类型码（101功能/201属性增减/202百分比/301眩晕/302沉默/303减防/304混乱/401技能条件增益）"),
             ("Param1",       "生效范围",  "int",  "1=跨战斗持续，2=仅本场战斗；与事件计数周期无关"),
             ("Param2",       "持续回合",  "int",  "持续状态的回合数；待下次技能兑现的效果填0表示不按回合过期，直到对应技能命中或本场结束"),
             ("AttrId",       "属性(id)", "int",  "引用 Attr.id（属性类 buff）"),
             ("BaseValue",    "基础属性值", "int", "旧有道具 Buff 的固定强度；技能条件增益逐品质读取 Skill.buff1Value/buff2Value，此列留空"),
             ("Maxlayer",     "层数上限", "int",  "BUFF 层数上限"),
             ("BuffTime",     "持续ms",  "int",  "Buff 持续时间(毫秒)"),
             ("SustainEffect","持续特效", "int",  "持续特效 id；运行时保留并由 activeSustainEffects 提供"),
             ("Icon",         "图标(id)", "int",  "引用 Asset.id"),
             ("familyId", "技能原型(id)", "int", "技能条件增益专用；引用 SkillFamily.id"),
             ("sequence", "增益序号", "int", "技能条件增益专用：1=第一条；2=第二条"),
             ("minQualityId", "开放品质(id)", "int", "技能条件增益专用；引用 Quality.id"),
             ("condition", "触发条件", "string", "策划参考：中文条件模板；实际判定读取结构化数值参数，不打表"),
             ("effect", "增益效果", "string", "策划参考：中文效果模板；逐品质强度读取 Skill.buff1Value/buff2Value，不打表"),
             ("unit", "数值单位", "int", "技能条件增益：0=固定点数，1=万分比（800=8%）"),
             ("eventTypeId", "触发事件(id)", "int", "引用 TypeDefine.id，且 domain=buff_event；不是 value"),
             ("countWindow", "计数周期", "int", "0=逐事件，1=本场，2=本回合，3=连续，4=单次护盾；与 Param1 生效范围不同"),
             ("eventCount", "门槛次数", "int", "计数周期内第几次事件触发；逐事件时填 1"),
             ("minTargets", "最少命中目标", "int", "0=不限制；其余为本次事件命中目标数下限"),
             ("selfHpMaxRate", "自身生命上限", "int", "0=不限制；其余为当前/最大生命的万分比上限"),
             ("targetStatusId", "目标Buff(id)", "int", "0=不要求；其余引用 Buff.id，检查目标是否持有该持续 Buff"),
             ("targetTypeId", "目标类型码", "int", "0=不限制，1=首领"),
             ("triggerControlBuffId", "触发控制Buff(id)", "int", "0=不筛选；其余引用本次成功施加的控制 Buff.id"),
             ("controlTypeId", "附加控制Buff(id)", "int", "0=不附加；其余引用 Buff.id，条件达成后按效果时机施加"),
             ("investAttr1Id", "投入属性甲(id)", "int", "加点门槛引用 Attr.id；无门槛留空"),
             ("investAttr2Id", "投入属性乙(id)", "int", "双属性投入合计时引用 Attr.id；否则留空"),
             ("investMinRate", "投入比例门槛", "int", "0=不限制；其余为投入属性占总加点的万分比下限"),
             ("effectTypeId", "效果类型(id)", "int", "引用 TypeDefine.id，且 domain=buff_effect；不是 value"),
             ("effectScope", "效果作用时机", "int", "0=当前/持续，1=下一技能，2=下一次本技能"),
             ("syncCurrentHp", "同步当前生命", "int", "0=否，1=最大生命提升时当前生命同比补齐"),
             ("internalCooldownRounds", "触发冷却", "int", "技能条件增益再次触发的间隔回合；与 Param2 持续回合不同，同源不叠层"),
             ("DES",          "描述",     "string","策划参考（I 列，不打表）"),
         ], role="buffs"),
    dict(name="Layer", cn="层主题配置表", file_cn="层主题", py="C", group="func", keyed=True,
         comment="统一层规则：base 行覆盖连续区间，tune 行对指定层微调；同一解析器生成实际波次与层加成。"
                 "endLayer 留空表示区间无上限；Wave 以 setCode+slot 复用，waveSwap 可逐波替换。",
         fields=[
             _ID_FIELD,
            ("type", "模式", "int", "1=主线，2=极限"),
            ("code", "规则编号", "string", "表内唯一业务键"),
            ("name", "备注", "string", "仅供策划阅读"),
            ("ruleKind", "规则类型", "string", "base=区间基础规则；tune=指定层覆写"),
            ("startLayer", "起始层", "int", "包含；tune 行为指定层"),
            ("endLayer", "终止层", "int", "包含；base 留空表示无上限，tune 必须等于起始层"),
            ("themeCodes", "主题循环", "string", "分号分隔 Wave.setCode；从本规则起始层开始循环；tune 留空则沿用"),
            ("waveCount", "实际波数", "int", "从选定主题按 wavePick 取前 N 波；tune 留空则沿用"),
            ("wavePick", "选波方式", "string", "all=全部；normal=仅普通波；tune 留空则沿用"),
            ("waveSwap", "逐波替换", "pairs", "波序;Wave.id，如 5;121；空则不替换"),
            ("hpLinear", "生命线性", "int", "从第1层起每层万分比增量；仅 base 必填"),
            ("hpQuad10", "生命二次×10", "int", "二次项万分比系数乘10；仅 base 必填，使用整数银行家舍入"),
            ("atkLinear", "攻击线性", "int", "同上"),
            ("atkQuad10", "攻击二次×10", "int", "同上"),
            ("defLinear", "防御线性", "int", "同上"),
            ("defQuad10", "防御二次×10", "int", "同上"),
            ("spdLinear", "速度线性", "int", "同上"),
            ("spdQuad10", "速度二次×10", "int", "同上"),
            ("hpAdd", "生命细调", "int", "在曲线结果上加万分比增量；base/tune 均可留空"),
            ("atkAdd", "攻击细调", "int", "同上"),
            ("defAdd", "防御细调", "int", "同上"),
            ("spdAdd", "速度细调", "int", "同上"),
            ("attrAdd", "其他属性细调", "pairs", "属性id;万分比增量；不得与四项核心字段重复"),
            ("normalAtkMultiplier", "普通怪攻击倍率", "int", "万分比；10000=×1，仅主线普通波应用"),
            ("eliteAtkMultiplier", "精英攻击倍率", "int", "万分比；10000=×1，仅主线精英波应用"),
            ("strongAtkMultiplier", "强精英攻击倍率", "int", "万分比；10000=×1，仅主线强精英波应用"),
            ("bossAtkMultiplier", "首领攻击倍率", "int", "万分比；10000=×1，仅主线首领波应用"),
            ("normalHpMultiplier", "普通怪生命倍率", "int", "万分比；10000=×1，仅主线普通波应用"),
            ("eliteHpMultiplier", "精英生命倍率", "int", "万分比；10000=×1，仅主线精英波应用"),
            ("strongHpMultiplier", "强精英生命倍率", "int", "万分比；10000=×1，仅主线强精英波应用"),
            ("bossHpMultiplier", "首领生命倍率", "int", "万分比；10000=×1，仅主线首领波应用"),
            ("normalDefMultiplier", "普通怪防御倍率", "int", "万分比；10000=×1，仅主线普通波应用"),
            ("eliteDefMultiplier", "精英防御倍率", "int", "万分比；10000=×1，仅主线精英波应用"),
            ("strongDefMultiplier", "强精英防御倍率", "int", "万分比；10000=×1，仅主线强精英波应用"),
            ("bossDefMultiplier", "首领防御倍率", "int", "万分比；10000=×1，仅主线首领波应用"),
        ], role="layers"),
    dict(name="Wave", cn="波数配置表", file_cn="波数", py="B", group="base", keyed=True,
         comment="波数表：一行 = 一波，是可复用的公共波定义（多个主题可引用同一波）；"
                 "mons 决定本波出什么怪、各几只；waveType 决定普通/精英/强精英/首领；"
                 "四项核心波加成独立配置，attrAdd 仅配置其余属性；"
                 "dropBoxId 决定本波掉落（小怪波同样可配）",
         fields=[
             _ID_FIELD,
            ("name",        "波名称",     "string", "策划备注名（如「第5波-精英兽人」）"),
            ("setCode",     "波组编号",   "string", "可复用波组键；逐层独立波可留空，仅由 waveSwap 引用"),
            ("slot",        "组内顺序",   "int", "同一 setCode 内从1递增；独立波可留空"),
            ("waveType",    "波类型",     "string", "normal普通 / elite精英 / strong强精英 / boss首领；由本波配置决定"),
            ("mons",        "怪物与数量", "pairs",  "怪物id;数量，逗号分隔多项：1;3,2;3 = 3只哥布林 + 3只骷髅"),
            ("hpAdd",       "生命增量",   "int", "生命波加成，万分比整数；1000=+10%"),
            ("atkAdd",      "攻击增量",   "int", "攻击波加成，万分比整数；1000=+10%"),
            ("defAdd",      "防御增量",   "int", "防御波加成，万分比整数；1000=+10%"),
            ("spdAdd",      "速度增量",   "int", "速度波加成，万分比整数；1000=+10%"),
            ("attrAdd",     "其他属性加成", "pairs", "属性id;增量，逗号分隔；仅用于非生命/攻击/防御/速度属性，"
                                                      "增量为万分比整数，不得与四项独立字段重复"),
            ("dropBoxId",   "掉落箱(id)", "int",    "引用 Drop.BoxId：本波清空后的掉落箱（留空=不掉）"),
         ], role="waves"),
    dict(name="Mode", cn="模式规则表", file_cn="模式", py="M", group="func", keyed=True,
         comment="主线/极限试炼的进入条件、死亡规则、是否继承属性/技能",
         fields=[
             _ID_FIELD,
             ("code",             "模式编号", "string", "运行时模式键 main / trial"),
             ("name",             "模式名称", "string", "展示名"),
             ("inheritAttrs",     "继承属性", "bool",   "死亡后是否保留属性"),
             ("inheritSkills",    "继承技能", "bool",   "死亡后是否保留技能"),
             ("attrPermanent",    "属性永久", "bool",   "属性是否永久保留"),
             ("deathRestartWave", "重开波",   "int",    "死亡后重开波（可空）"),
             ("deathEnds",        "死亡结束", "bool",   "死亡是否结束本次挑战（可空）"),
             ("trialBasePoints",  "试炼基础点","int",   "极限试炼初始属性点（可空）"),
             ("trialBaseLayer",   "试炼基础层","int",   "极限试炼初始层（可空）"),
             ("unlockLayer",      "解锁层",   "int",    "极限试炼解锁所需主线层（可空）"),
             ("backgroundWhileMain", "后台战斗", "bool", "主线时是否后台运行"),
             ("defaultSpeedCode", "默认速度", "string", "进入模式时的默认速度"),
         ], role="modes"),
    dict(name="SpeedRule", cn="战斗加速规则表", file_cn="加速规则", py="J", group="func", keyed=True,
         comment="X1/X2/X3 等加速档位的倍率、解锁、广告、Buff、资源和提示文本",
         fields=[
             _ID_FIELD,
             ("code",          "档位编号",      "string", "运行时稳定键 x1 / x2 / x3"),
             ("multiplier",    "速度倍率",      "float",  "战斗、动画与音效共同使用的倍率"),
             ("unlockLayer",   "解锁层",        "int",    "主线最高层门槛；0 表示无层数门槛"),
             ("requiresAd",    "需要广告",      "bool",   "进入该档位前是否必须拥有有效时长"),
             ("assetId",       "档位图标(id)",  "int",    "引用 Asset.id"),
             ("buffId",        "时长Buff(id)",  "int",    "引用 Buff.id；永久档位可空"),
             ("lockedTextId",  "锁定提示(id)",  "int",    "引用 Text.id；无提示可空"),
             ("grantedTextId", "获得提示(id)",  "int",    "引用 Text.id；无提示可空"),
             ("expiredTextId", "到期提示(id)",  "int",    "引用 Text.id；无提示可空"),
         ], role="speed_rules"),
    dict(name="RankRule", cn="排行榜规则表", file_cn="排行榜", py="P", group="func", keyed=True,
         comment="各模式排行榜的云变量键、分数编码与默认拉取数量",
         fields=[
             _ID_FIELD,
             ("modeId",    "模式(id)", "int",    "引用 Mode.id"),
             ("cloudKey",  "云榜键",   "string", "服务端云变量键"),
             ("scoreBase", "层编码基数","int",   "score = layer * scoreBase + power"),
             ("powerCap",  "战力上限", "int",    "编码进 score 的最大战力"),
             ("fetchLimit", "拉取数量", "int",    "默认读取排行榜前 N 名"),
             ("powerKey", "战力榜键", "string", "排行榜战力云变量键"),
         ], role="rank_rules"),
    dict(name="Bot", cn="榜单机器人表", file_cn="机器人", py="J", group="func", keyed=True,
         comment="本地榜回退用的机器人数据；mode 引用 Mode.id，各榜一份",
         fields=[
             _ID_FIELD,
             ("modeId", "所属榜(id)", "int",    "引用 Mode.id（1=主线 2=极限试炼）"),
             ("name",   "机器人名",   "string", "展示名"),
             ("assetId","头像(id)",   "int",    "引用 Asset.id（type=image/group=avatar）"),
             ("layer",  "层数",       "int",    "机器人最高层"),
             ("power",  "战力",       "int",    "机器人战力"),
         ], role="bots"),
    dict(name="Config", cn="零散参数配置表", file_cn="配置", py="P", group="func", keyed=True,
         comment="无法归入上述实体表的零散战斗/系统参数统一收口；改为竖排行式（每个字段一行），"
                 "与 C-常量表_GameConfig 一致，避免横排超长难维护；value 列按 JSON 文本统一解析",
         fields=[
             _ID_FIELD,
             ("key",  "配置键", "string", "配置字段英文编号"),
             ("name", "中文名", "string", "配置字段中文说明"),
             ("type", "类型",   "string", "int/bool/json（值列按 JSON 解析；分数值按万分比整数存储，运行时/10000还原）"),
             ("value","值",     "json",   "配置值，JSON 文本存储（数值/布尔/数组/对象均可）；"
                                          "怪物数组（eliteMons 等）填 Monster.id"),
         ], role="config"),
    dict(name="GM", cn="GM白名单", file_cn="白名单", py="G", group="base", keyed=False,
         comment="允许显示 GM 设置和使用 GM 功能的 TapTap userId 白名单",
         fields=[_ID_FIELD], role="gm_whitelist"),
]

# Config 竖排表中不落在 data.global，而是重定向到其它顶层的 key（与 value 一并解析）
CONFIG_RELOC = {
    "killRewardAttrPoints": ("monsters", "killRewardAttrPoints"), # 兼容旧版均值字段
    "KillingReward":        ("monsters", "killRewardAttrPointsByTier"),
    "spine":                ("monsters", "spine"),
    "bulkAdd":              ("monsters", "bulkAdd"),
}

# Config 中值为「怪物 id 数组」的键：重建时解析为怪物 code 数组
CONFIG_MONSTER_ARRAY_KEYS = {"eliteMons", "strongEliteMons", "bossMons"}

# 引用解析规则（重建 data.lua 时 int id -> 运行时 code / path）
#   QualityRule.fromQualityId/toQualityId、QualityUnlock.maxQualityId、
#   Skill.qualityId                                   -> Quality.code
#   Bot.modeId                                        -> Mode.code
#   Layer.monsterIds、Config.eliteMons/strongEliteMons/bossMons -> Monster.code
#   *.assetId（Attr/Skill/Monster/Bot）                -> Asset.path
#   Config.spine 内的资源键（见 ASSET_SPINE_*_KEYS）  -> Asset.path

# ---------------------------------------------------------------------------
# 策划参考列（Excel 第 3 行 ##group 标 "I"，统一排在业务列最后）：不参与打表
#   - gen_define 不写进 define.xml；gen_data 读表时跳过； Luban 与 data.lua 均不含该列
#   - 判定标准：既不进 data.lua，也不被 gen_data 中间逻辑使用
#   - 反面：Asset.group 虽不进 data.lua，但被 gen_data 用于筛选 ui 资源 -> 不能标 I
# ---------------------------------------------------------------------------
NOTE_COLUMNS = {
    "Wave":   {"name"},   # 波备注名
    "Layer":  {"name"},   # 层备注名（策划看用，不进 define.xml / 不打表）
    "Asset":  {"note"},   # 资源说明
    "Audio":  {"note"},   # 音效说明
    "TypeDefine": {"note"}, # 类型码说明
    "Config": {"name"},   # 配置中文名（策划看键含义用）
    "Drop":   {"beizhu"}, # 掉落条目备注
    "Buff":   {"condition", "effect", "DES"}, # 中文设计模板与备注；执行读数值字段
    "Skill":  {"mainEffect", "qualityMechanic"}, # 中文设计稿，非运行时效果
    "SkillEffect": {"skillName", "qualityName"},
    "SkillFamily": {"statFocus"}, # 策划加点方向
    "SkillBond": {"activation", "limits", "statFocus"}, # 羁绊设计文字
}

# 统一结构：业务字段在前，所有 I 参考字段连续排在最右侧。
for _table in TABLES:
    _notes = NOTE_COLUMNS.get(_table["name"], set())
    _fields = _table["fields"]
    assert _notes <= {field[0] for field in _fields}, (_table["name"], _notes)
    if _table["name"] == "SkillEffect":
        continue  # 名称和品质是冻结区内的策划参考列，紧邻技能ID更易查找。
    _table["fields"] = [field for field in _fields if field[0] not in _notes] + [
        field for field in _fields if field[0] in _notes]

# Config.spine 结构里「值为 Asset.id」的键：标量键 + 数组键
#   enabled(bool) / animPlayer / animMonster 不是资源引用，原样保留
ASSET_SPINE_SCALAR_KEYS = ("player", "boss")
ASSET_SPINE_ARRAY_KEYS  = ("ready", "normal", "elite", "bossPool")

# ---------------------------------------------------------------------------
# 外键清单（单一事实来源）：{表名: {列名: 被引用表}}
#   - 列名为 JSON 数组时，按数组逐元素校验
#   - gen_data.validate_refs() 依据本表逐条校验 id 是否存在，避免填错静默通过
#   - Config 的 value 列是竖排复合值，单独由 CONFIG_FK 描述
# ---------------------------------------------------------------------------
FIELD_REFS = {
    "Attr":          {"assetId": "Asset"},
    "Quality":       {"frameAssetId": "Asset"},
    "Skill":         {"familyId": "SkillFamily", "qualityId": "Quality", "assetId": "Asset",
                       "buff1Id": "Buff", "buff2Id": "Buff", "bondId": "SkillBond"},
    "SkillEffect":   {"skillId": "Skill", **{
        skill_schema.field_name(path): "Buff" for path in skill_schema.PARAMS
        if path.endswith(".buffId") or path == "markedStatusId"}},
    "SkillBond":     {"memberAId": "SkillFamily", "memberBId": "SkillFamily", "minQualityId": "Quality"},
    "Monster":       {"assetId": "Asset"},
    "QualityRule":   {"fromQualityId": "Quality", "toQualityId": "Quality"},
    "Gem":           {"qualityId": "Quality", "assetId": "Asset"},
    "QualityUnlock": {"maxQualityId": "Quality"},
    "Item":          {"quality": "Quality", "HeadResources": "Asset"},
    "Buff":          {"AttrId": "Attr", "Icon": "Asset", "familyId": "SkillFamily", "minQualityId": "Quality",
                      "investAttr1Id": "Attr", "investAttr2Id": "Attr",
                      "eventTypeId": "TypeDefine", "effectTypeId": "TypeDefine",
                      "targetStatusId": "Buff", "triggerControlBuffId": "Buff",
                      "controlTypeId": "Buff"},
    "Bot":           {"modeId": "Mode", "assetId": "Asset"},
    "SpeedRule":     {"assetId": "Asset", "buffId": "Buff", "lockedTextId": "Text",
                       "grantedTextId": "Text", "expiredTextId": "Text"},
    "RankRule":      {"modeId": "Mode"},
    # Wave.dropBoxId 引用 Drop.BoxId（非主键），在 gen_data.validate_refs 中自定义校验
    # Item.parameter 随 type 多态指向 Skill/Drop/Buff，亦在 validate_refs 中自定义校验
}
# 数组列内部的嵌套外键：{表名: {列名: (被引用表, 取元素下标)}}
#   Wave.mons = 怪物id;数量 → 下标 0 是 Monster.id
ARRAY_FIELD_REFS = {
    "Wave":  {"mons": ("Monster", 0), "attrAdd": ("Attr", 0)},
    "Layer": {"attrAdd": ("Attr", 0), "waveSwap": ("Wave", 1)},
}

# Config 竖排 value 列中的外键：{配置键: (被引用表, 是否数组)}
CONFIG_FK = {
    # 精英/首领怪物池已改为 Wave.mons 逐波配置，此处不再有怪物外键
    "spine":           ("Asset",   None),   # 见 ASSET_SPINE_*_KEYS，仅内部资源键
}


def table_file_name(tbl):
    """数据表文件名：首字母-中文名_原表名.xlsx（对齐常量表命名风格）"""
    return tbl.get("file_override") or f"{tbl['py']}-{tbl['file_cn']}_{tbl['name']}.xlsx"


def table_file_path(tbl, datas_dir=DATAS_DIR):
    return os.path.join(datas_dir, tbl["group"], table_file_name(tbl))


def get_table(name):
    for t in TABLES:
        if t["name"] == name:
            return t
    raise KeyError(name)


def field_type_map():
    """name -> {en: type}  供 gen_data 读取 Excel 单元格类型"""
    m = {}
    for t in TABLES:
        m[t["name"]] = {f[0]: f[2] for f in t["fields"]}
    return m
