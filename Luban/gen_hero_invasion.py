"""天魔入侵独立源表。首领等级与宝石权重为封神试配，累计生命、攻击倍率使用十进制文本。"""
import gzip
import json
from decimal import Decimal
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-天魔入侵_HeroInvasion.xlsx"
OUT = ROOT / "scripts/hero_invasion_config.lua"
SCHEMA = {
    "入口": "entry task free extra seconds",
    "首领": "id level name icon spine template chanceBP grades weights",
    "血条": "id template source hp attack defense drop",
    "首领基础": "id attrs",
    "日榜奖励": "id cap drop",
    "个人奖励": "id bars drop",
    "首领技能": "id normalMs skillMs breakBP regular regularText ultimate ultimateText trait traitText regularFx ultimateFx hits finisher",
    "每层词缀": "id name bp definitionCN",
    "首破箱": "id name step offset",
}
ARRAYS = {"attrs", "grades", "weights", "hits", "finisher"}
TEXTS = {"hp", "attack", "name", "icon", "spine", "regular", "regularText", "ultimate",
         "ultimateText", "trait", "traitText", "regularFx", "ultimateFx", "definitionCN"}
# 单机设计的初始导入值，日常导出只读正式工作簿。
SKILLS = [
    [1001,3000,8000,250,"流火扇", "火焰扇扫 3 段，每段 35%。至少命中 1 段，追加每秒 15% 灼烧，持续 3 秒。", "金霞满天", "火环 150%。未破招再落余火，每秒 25%，持续 3 秒。", "火羽", "本条期间灼烧和余火每跳伤害提高 20%。", "fire_hit", "huobaofa_hit",[3500,3500,3500],[15000]],
    [1002,3000,8000,250,"横江戟", "两段冰伤，各 60%。末段命中使金吒普攻频率降低 15%，持续 4 秒。", "寒龙出渊", "冰伤 175%。未破招时冻结金吒的普攻 1.2 秒，神通与灵宠继续。", "寒潮", "金吒普攻频率降低 10%，与横江戟只取较高值。", "binghan_hit", "frozen_hit",[6000,6000],[17500]],
    [1003,3000,10000,260,"赤刃突进", "突进物伤 110%。命中后每秒 22% 流血，持续 3 秒。", "饮血回刃", "两段物伤，各 90%。未破招时金吒受到的治疗降低 35%，持续 5 秒。", "血刃", "命中正在流血的金吒时，首领直伤提高 15%。", "jingzhun_hit", "qingsuan_hit",[11000],[9000,9000]],
    [1004,3000,8000,270,"缚魂符", "法伤 95%。命中附 1 枚符印，最多 2 枚，保留至下次绝招。", "五雷催命", "雷伤 130%。未破招时每枚符印再落 1 雷，每雷 55%。无论成败都清印。", "咒雷", "每枚符印使首领直伤提高 6%，最多 12%。", "dianbaofa_hit", "thundercloud_hit",[9500],[13000]],
    [1005,3000,8000,280,"狐火分身", "法伤 100%。随后 3 秒产生幻影，金吒普通攻击对本体伤害降低 25%，不生成额外单位。", "九尾摄心", "法伤 165%。未破招时金吒造成的所有伤害降低 20%，持续 5 秒，灵宠不受影响。", "迷心", "金吒暴击造成的总伤害降低 12%，不改暴击率。", "shihuo_hit", "qingsuan_hit",[10000],[16500]],
    [1006,3000,8000,290,"覆海潮", "水浪法伤 120%。随后获水幕，最多 4 秒，首领所受伤害降低 25%。水幕期间累计有效伤害达开幕时上一条累计门槛的 4%（首条按 100） 即消散。", "四海倾覆", "4 段法伤，各 50%。未破招则补一层同规格水幕，破招直接清除水幕。", "潮生", "本条水幕减伤由 25% 改为 35%，不延长。", "hammer_frozen_hit", "bingbaofa_hit",[12000],[5000,5000,5000,5000]],
    [1007,3000,5000,300,"赤焰阵", "火阵持续 5 秒，每秒造成 30% 火伤，只有一个火阵。", "焚心祭", "火伤 160%。未破招附 4 秒焚心，每秒 28% 火伤，期间金吒受疗降低 25%。", "焦土", "本条内金吒受疗降低 20%，与焚心只取较高值。", "baofengxue_huoyunshi_hit1", "huobaofa_hit",[3000],[16000]],
    [1008,1500,10000,310,"贯日枪", "单次物伤 145%，本击忽略金吒 25% 防御。", "白虹贯日", "物伤 215%。未破招时本击忽略 50% 防御，破招后正常计防。", "枪势", "本条的普攻忽略 20% 防御，技能按各自规则。", "sheji_hit", "juji_hit",[14500],[21500]],
    [1009,3000,5000,320,"太阳神针", "5 枚飞针，每枚物伤 25%。至少命中 3 枚，额外触发 1 次 35% 追针。", "金睛照影", "三段物伤，各 60%。未破招时再追加 3 枚 25% 飞针。", "锁目", "首领命中增加 500 点，仅本条有效。", "jingzhun_hit", "zhuizongjian_hit",[2500,2500,2500,2500,2500],[6000,6000,6000]],
    [1010,1500,8000,330,"赤甲合阵", "物伤 120%。进入架盾 3 秒，首领所受直伤降低 30%，期间停止普攻，持续伤害正常生效。", "裂地反攻", "物伤 190%。未破招再打 80% 物伤。破招则取消追击并使下次架盾缩短至 1.5 秒。", "铁壁", "本条首领架盾时减直伤改为 40%，不延长。", "hammer_frozen_hit", "qingsuan_hit",[12000],[19000]],
    [1011,1500,5000,340,"金光两仪", "每轮首次常招施放金芒，4 段雷伤各 35%。第二次施放金轮，物伤 135% 并使金吒受疗降低 20%，持续 4 秒。", "万道金光", "物伤、雷伤、火伤依次各 70%。未破招再落一轮 3 段各 25% 金芒雷伤。", "金光", "本条首领每次直伤命中后，叠 1 层，每层使后续直伤提高 5%，最多 3 层。本条结束清空。", "thunder_hit", "dianbaofa_hit",[3500,3500,3500,3500],[7000,7000,7000]],
]
TRAITS = [
    [1,"锋锐",800,"首领普攻伤害提高 8%。"],
    [2,"铜皮",1000,"首领受到的物理直伤降低 10%。"],
    [3,"辟法",1000,"首领受到的非物理直伤降低 10%。"],
    [4,"追击",2500,"首领每次普攻命中后追加一次 25% 同类伤害，每 2 秒至多一次，不能再次触发。"],
    [5,"专属",0,"使用首领的专属词缀。"],
    [6,"蚀血",1500,"金吒受到的治疗降低 15%，不影响护盾。"],
    [7,"抗暴",1200,"首领受到的暴击总伤害降低 12%，非暴击不变。"],
    [8,"御灵",1200,"首领受到的灵宠伤害降低 12%，金吒的伤害不变。"],
    [9,"蓄威",1200,"本条内首领招式直伤提高 12%，不影响持续伤害。"],
    [10,"镇关",1000,"首领所受全部伤害降低 10%，同时生效本首领专属词缀。"],
]
# step 正数为周期，负数为指定层，0 为末层。按行号优先匹配。
CHESTS = [[1, "终局箱", 0, 11], [2, "破关箱", -43, 2], [3, "玄宝箱", 50, 3],
          [4, "金箱", 10, 1], [5, "银箱", 5, 0]]
BOSSES = [
    (1001, 100, "火灵圣母", "038", 1001, [80, 20]),
    (1002, 150, "寒戟龙将", "034", 1002, [70, 25, 5]),
    (1003, 200, "赤刃妖王", "044", 1003, [65, 24, 9, 2]),
    (1004, 250, "申公豹", "023", 1004, [60, 25, 10, 4, 1]),
    (1005, 300, "妲己", "033", 1005, [60, 25, 10, 4, 1]),
    (1006, 350, "敖光", "031", 1006, [60, 25, 10, 4, 1]),
    (1007, 400, "赤袍法师", "029", 1006, [60, 25, 10, 4, 1]),
    (1008, 450, "白发枪将", "039", 1006, [60, 25, 10, 4, 1]),
    (1009, 500, "高兰英", "040", 1006, [60, 25, 10, 4, 1]),
    (1010, 550, "赤甲战将", "042", 1006, [60, 25, 10, 4, 1]),
    (1011, 600, "金光仙", "045", 1006, [60, 25, 10, 4, 1]),
]


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin")) as src:
            return json.load(src, parse_float=Decimal)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]

    def rows(k):
        return base[k]["data"] + patch.get(k, [])

    def table(k):
        return {r[0]: r for r in rows(k)}

    entry = table("tAdventure")[2001]
    require(entry[9] == 8 and table("OpenFeat")[8][4] == [[23, 86]], "开放条件变化")
    bosses, tiers, roles = [], [], []
    for i, (bid, level, name, icon, template, weights) in enumerate(BOSSES, 2):
        spine, = (ROOT / "assets/sprites" / f"{icon}_{int(icon)}").glob("hero_????.json")
        bosses.append([bid, level, name, icon, spine.relative_to(ROOT / "assets").as_posix(),
                       template, 2000, list(range(i-len(weights)+1, i+1)), weights])
    groups, role, prop = map(table, ("warMonsterGroup", "role", "gRoleProp"))
    for tid in sorted({b[4] for b in BOSSES}):
        source = table("tLeaderCrusade").get(tid, table("tLeaderCrusade")[1003])
        group = source[10][0][2][0]
        rid = groups[group][3][0][3][0]
        roles.append([tid, prop[role[rid][12]][1]])
        for r in sorted(row for row in rows("tLeaderCrusadeReward") if row[0] == tid):
            require(r[7] == 90 and r[9] == [3001] and all(int(x) == x for x in r[2:4]), "血条配置变化")
            if tiers and tiers[-1][1] == tid and tiers[-1][3] == str(int(r[2])):
                require(tid > 1001 and r[1] == 181, "未知的重复血条")
                continue
            tiers.append([tid*1000+r[1], tid, r[1], str(int(r[2])), str(int(r[3])), r[6], r[9][0]])
    ranks = [[i, cap, drops[0]] for i, cap, season, drops in rows("tLeaderCrusadeRank") if season == 0]
    return {"入口": [[2001, 1086, entry[4][1], entry[7][1], 90]], "首领": bosses,
            "血条": tiers, "首领基础": roles, "日榜奖励": ranks,
            "首领技能": SKILLS, "每层词缀": TRAITS, "首破箱": CHESTS,
            "个人奖励": [[i, bars, 5309-i] for i, bars in enumerate((1, 10, 20, 30, 50), 1)]}


def lua(x):
    if isinstance(x, list):
        return "{" + ",".join(map(lua, x)) + "}"
    return json.dumps(x, ensure_ascii=False)


def render(t):
    def fields(sheet, row):
        return ",".join(k+"="+lua(v) for k, v in zip(SCHEMA[sheet].split(), row, strict=True))
    rule, = t["入口"]
    require(rule[:2] == [2001, 1086] and min(rule[2], rule[4]) > 0 and rule[3] >= 0, "入口参数")
    out = ["-- 由 gen_hero_invasion.py 从 " + BOOK.name + " 导出。", "return {"+fields("入口", rule)+",", "bosses={"]
    bosses = sorted(t["首领"])
    require([r[1] for r in bosses] == list(range(100, 601, 50)), "解锁级别")
    for row in bosses:
        bid, level, name, icon, spine, template, chance, grades, weights = row
        require(name and icon.isdecimal() and (ROOT/"assets"/spine).is_file(), "首领资源")
        require(0 < chance < 10000 and grades == sorted(set(grades)) and 1 <= min(grades) <= max(grades) <= 12
                and len(grades) == len(weights) and sum(weights) == 100 and min(weights) > 0
                and all(type(v) is int for v in grades+weights), "概率")
        require(level != 600 or grades == [8, 9, 10, 11, 12], "600级范围")
        out.append("{"+fields("首领", row)+"},")
    out.append("},attrs={")
    templates = {b[5] for b in bosses}
    require(templates == {r[0] for r in t["首领基础"]} == {r[1] for r in t["血条"]}, "模板引用")
    for tid, attrs in sorted(t["首领基础"]):
        out.append(f"[{tid}]="+lua(attrs)+",")
    out.append("},tiers={")
    for tid in sorted(templates):
        out.append(f"[{tid}]={{")
        prev = 0
        for _, _, source, hp, attack, defense, drop in sorted(r for r in t["血条"] if r[1] == tid):
            require(hp.isdecimal() and prev < int(hp) < 2**63 and attack.isdecimal()
                    and int(attack) > 0 and defense >= 0 and drop > 0, "血条参数")
            prev = int(hp)
            out.append(f'{{hp={hp},attack="{attack}",defense={defense},drop={drop}}},')
        out.append("},")
    out.append("},rank={")
    prev = 0
    for row in sorted(t["日榜奖励"]):
        require(row[1] > prev and row[2] > 0, "榜单名次")
        prev = row[1]
        out.append("{"+fields("日榜奖励", row)+"},")
    require(prev == 9999, "榜单尾档")
    out.append("},personal={")
    rewards = sorted(t["个人奖励"])
    require(len(rewards) == 5 and rewards[0][1] == 1, "个人奖励需五档，首档为一条")
    limit = min(sum(r[1] == tid for r in t["血条"]) for tid in templates)
    prev = 0
    for i, row in enumerate(rewards, 1):
        require(row[0] == i and prev < row[1] <= limit and row[2] in range(5304, 5309), "个人奖励档位或掉落组无效")
        out.append("{"+fields("个人奖励", row)+"},")
        prev = row[1]
    for sheet, key, ids in (("首领技能", "skills", [b[0] for b in bosses]),
                            ("每层词缀", "traits", list(range(1, 11))),
                            ("首破箱", "chests", list(range(1, 6)))):
        rows = sorted(t[sheet])
        require([r[0] for r in rows] == ids, sheet+" 主键")
        out.append("},"+key+"={")
        for row in rows:
            if key == "skills":
                require(row[1] > 0 and row[2] >= 4000 and 0 < row[3] <= 10000, "首领时序")
                for fx in row[10:12]:
                    for suffix in (".atlas", ".png", ".skel"):
                        require((ROOT/"assets/sprites/skill_motion"/("efx_skill_"+fx+suffix)).is_file(), fx)
                for scales in row[12:]:
                    require(scales and all(type(v) is int and v > 0 for v in scales), "伤害分段")
            elif key == "traits":
                require(0 <= row[2] < 10000, "词缀倍率")
            else:
                require(0 <= row[3] <= 11 and row[2] == CHESTS[row[0]-1][2], "首破层数")
            out.append(f"[{row[0]}]={{"+fields(sheet, row)+"},")
    return "\n".join(out+["}}", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, TEXTS, snapshot, render)
