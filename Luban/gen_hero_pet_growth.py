"""灵宠培养与战斗。初次导入后只从工作簿导出，按技能和阶分开校验。"""
import gzip
import json
from hero_workbook import ROOT, generate, require, read_book
from lua_table import compact_lua as to_lua
import gen_hero_pet as pets

BOOK = ROOT / "Luban/Datas/func/R-灵宠培养_HeroPetGrowth.xlsx"
OUT = ROOT / "scripts/hero_pet_growth_config.lua"
SCHEMA = {
    "培养": "item attrs releaseRatio price resetRatio resetCost",
    "等级": "level costs active passive",
    "星级": "star copies",
    "洗练": "key locks cost",
    "觉醒": "key item stage cost limits attrs slot cap step aura",
    "天赋": "id name quality",
    "技能": "key id step name icon args fee gain cd castMs range element multiplier hits brief",
    "规则": "key starLimit resetLimit washStar talentMax openLevels passiveLevels activeLevels reviveMs awakeChoices"
}
ARRAYS = set("attrs releaseRatio price resetRatio resetCost costs cost limits args openLevels passiveLevels activeLevels".split())
TEXT = {"name","element","brief"}

EFFECT = {
    60101:"自身减伤{1}，持续6秒",60111:"倒下时自爆，造成{1}元素伤害",
    60121:"法珠爆裂，造成{1}元素伤害",60131:"毒羽造成{1}元素伤害",
    60141:"元素伤害{1}，减速{2}持续5秒",60151:"灵韵充满时倒下复生，恢复{1}生命",
    60161:"旋涡爆发，造成{1}元素伤害",60171:"自身减伤{1}，物抗和元素抗性翻倍，持续6秒",
    60181:"撕咬两次，每次{1}物伤，眩晕1秒",60191:"友方急速提升{1}，持续6秒",
    60201:"友方回复{1}生命，主人同时恢复灵韵",60211:"8秒内半血以上急速+{1}，否则击中恢复+{2}",
    60221:"冲锋{1}、震地{2}物伤，自身减伤{3}持续8秒",60231:"毒雾造成{1}元素伤害，40%概率眩晕2秒",
    60241:"流火造成{1}元素伤害，召天将助战",60251:"造成{1}物伤并标记8秒，附伤命中标记回复已损生命的{2}",
    60261:"落雷3次各{1}元素伤害，每种持续伤害使暴击率+30%",60271:"附身期间主人减伤{1}",
    60281:"剑落{1}元素伤害，友方获得{2}护盾6秒",60291:"震地{1}物伤，眩晕2秒，追加{2}元素伤害",
    60301:"龙息造成{1}元素伤害，目标生命低于30%时翻倍",60311:"濒死自救率25%。自身回复{1}生命，主人获得{2}护盾，持盾减伤40%，最多8秒。",
    60331:"轰击5次共{1}元素伤害。破法扣40灵韵，4秒内核心消耗+20%",60341:"友方获2层保护。4.5秒内友方减伤{1}，自身每秒回血{2}",
    60204:"损失生命时出手和灵韵恢复加快",60214:"附伤概率+{1}，触发时攻击+{2}",
    60224:"每次造成伤害回复{1}最大生命，反震也生效",60234:"普攻或技能有{1}概率追加1次，{2}概率追加2次",
    60244:"击回降低70%。召天兵生命上限+15%，限10层。召唤物消失回复已损生命的{1}",60254:"出手后附伤概率提升{1}",
    60264:"命中回{1}灵韵。普攻目标每有一种持续伤害，再回{1}",60274:"命中时有一半概率恢复灵韵{1}点",
    60284:"有护盾时荆棘概率提高{1}",60294:"普攻暴击回复已损生命的{1}，暴伤+{2}，最多20层",
    60304:"命中恢复灵韵{1}，击杀再回{2}",60314:"生命上限+{1}，濒死可清空灵韵发动护契，冷却30秒",
    60334:"伤敌20%概率获庇佑，限3层。血低于四成回复{1}并获等量护盾，冷却30秒",60344:"入场获3层保护。暴击时20%概率再获1层并回{1}点灵韵",
    60152:"物理抗性+{1}",60162:"元素伤害+{1}",60172:"元素抗性+{1}",
    60182:"敌方最终伤害降低{1}",60192:"物理伤害+{1}",60202:"急速和受治疗效果+{1}",
    60212:"最终伤害+{1}，最终减伤+{2}",60222:"荆棘概率+{1}，荆棘伤害+{2}",
    60232:"敌方急速降低{1}，冷却延长{2}",60242:"急速+{1}，灵韵恢复+{2}",
    60252:"最终伤害+{1}，击中恢复+{2}",60262:"灵韵恢复+{1}，持续伤害+{2}",
    60272:"物理抗性+{1}，元素抗性+{2}",60282:"护盾强度+{1}，最终减伤+{2}",
    60292:"暴击率+{1}，暴击伤害+{2}",60302:"附伤概率+{1}，附伤威力+{2}",
    60312:"命中+{1}，闪避+{2}",60332:"每2秒削减敌方{1}点灵韵，核心增伤{2}",
    60342:"招架率+{1}，招架值+{2}"
}
# 固定一份导入名称，复核时不以原版名称覆盖封神文案。
def names(block):
    return {int(a[0]): a[1:] for line in block.splitlines() if (a := line.split())}

SKILLS = names("""6001 岩甲护元 裂石斩
6002 蛮力破阵 断岳噬
6003 追风破势 流风矢
6004 鹰扬九霄 飞翎雨
6005 玄甲护体 碎空震
6006 灵鹿护身 逐影击
6007 炎锋破阵 飞焰矛
6008 赤瞳凝煞 蝎尾针
6009 云罡护体 踏山崩
6010 铁背凝罡 断岩爪 熊罴金身
6011 金鳞护身 霹雳珠 裂甲焚身
6012 聚宝凝锋 玄光珠 爆金诀
6013 霜羽凝锋 瘴云吐息 千翎毒雨
6014 雷灵聚势 鸣雷引 震魂啸
6015 青兕镇岳 开山劈 返元再生 金刚法阵
6016 丹羽催焰 离火珠 归墟焰涡 五行灵阵
6017 驮岳金身 卷牙斩 不动如山 避法罡阵
6018 金睛护体 双刃交锋 摄魂吞噬 伏威狮吼
6019 龙门聚灵 沧浪珠 鱼跃龙门 金戈战阵
6020 逆血行气 墨麟印 甘霖济世 长生灵泽
6021 虎贲连势 穿云双刺 白虎振军 攻守虎阵
6022 饮血归元 裂地爪 奔雷撼岳 逆鳞雷甲
6023 朱羽叠咒 断脉啄 丹霞毒瘴 迟滞火域
6024 群灵归元 流火连珠 天犬召将 风雷聚气
6025 九尾追魂 回月刃 瞬影留印 摄血妖阵
6026 百厄纳气 金翎毒星 三霄落雷 劫雷长引
6027 灵螭回气 飞霜弹 寒螭附灵 玄冰双护
6028 护身反震 毕方剑舞 天剑垂护 离火护阵
6029 玄武血怒 双爪裂天 镇狱炎踏 破军星芒
6030 龙息纳元 苍龙扫光 聚气诛邪 游龙追击
6031 冥府续命 摄魂鞭 谛听护契 洞察幽微
6033 日轮护身 日精飞星 陨日流星 蚀元耀日
6034 玉虚护命 昆仑重剑 玉虚护境 玄门卸力""")
TALENTS = names("""4 拔山神力
5 金刚铁骨
6 玄元真身
68 破军慧眼
70 天罡碎岳
74 逆鳞感应
75 荆甲反震
49 追魂引
50 叠浪劲
47 诛邪真意
64 兵锋淬体
66 五行灵威
48 太清护体
11 护身罡气
42 踏风诀
65 铜皮铁骨
67 五行避法
95 吐纳归元
54 甘霖妙法""")

# gSkill 的等级多项式之外，languageText 分阶说明还有固定加成。
# 追加到原参数尾部，保留原来的索引。百分数用万分比，整数沿用数值参数的万倍单位。
AWAKEN_BRIEF = {
    60151: "灵韵充满时倒下复生，恢复{1}生命，立即回复{2}点灵韵。",
    60161: "旋涡造成{1}元素伤害，暴击时施加{2}层易伤，持续5秒。",
    60171: "6秒内减伤{1}，双抗翻倍，荆棘概率与荆棘伤害各提高{2}。",
    60181: "撕咬两次，每次{1}物伤，眩晕1秒。命中回复{2}生命，暴击回复翻倍。",
    60191: "友方急速提高{1}，每秒回复{2}点灵韵，持续6秒。",
    60201: "友方回复{1}生命，主人同时恢复灵韵。6秒内受治疗提高{2}、灵韵恢复提高{3}。",
    60211: "8秒内半血以上提高{1}急速，否则提高{2}击中恢复，另一效果生效{3}。",
    60221: "冲锋{1}、震地{2}物伤，减伤{3}持续8秒。重击命中回复已损生命的{4}。",
    60231: "毒雾造成{1}元素伤害，降低{2}灵韵恢复，有40%概率眩晕2秒。",
    60241: "流火造成{1}元素伤害并施加印记，召唤天将。每名友军使自身急速提高{2}，上限{3}。",
    60251: "造成{1}物伤并标记8秒，命中回复已损生命的{3}，对标记造成附伤再回复{2}。",
    60261: "三道雷霆各造成{1}元素伤害，双抗降低{2}，持续5秒，最多5层。",
    60271: "附身期间主人减伤{1}。每第三击造成4次{2}元素伤害，敌人最终伤害降低{3}，持续3秒。",
    60281: "剑落造成{1}元素伤害，友方获得{2}护盾6秒。自身有护盾时急速提高{3}。",
    60291: "震地{1}物伤，眩晕2秒，炎浪{2}元素伤害。5秒内每1%暴伤加成提高{3}暴击率。",
    60301: "龙息造成{1}元素伤害，目标生命低于30%时翻倍。主人施法时自身回复{2}最大灵韵。",
    60311: "濒死时{3}概率触发。回复{1}生命，主人获得{2}护盾，护盾期间减伤40%，最多8秒。",
    60331: "五次轰击共造成{1}元素伤害并破法，消耗降低{2}点灵韵。",
    60341: "为友方施加{3}层保护。4.5秒内友方减伤{1}，自身每秒回复{2}生命。",
}
# 每列为主动二至四阶，依次对应觉醒三、七、十阶。
AWAKEN_CONSTANTS = {
    60151: [(10,20,30)], 60161: [(5,10,15)], 60191: [(10,15,20)],
    60211: [(60,80,100)], 60231: [(20,40,60)], 60241: [(5,10,15),(50,100,150)],
    60251: [(5,10,15)], 60261: [(5,10,15)], 60281: [(30,70,100)],
    60291: [(.1,.15,.2)], 60311: [(50,75,100)], 60331: [(10,20,30)], 60341: [(3,4,5)],
}


def awakened_skill(key, step, args, brief):
    if key == 60242:
        brief = "自身和队友的急速提高{1}，灵韵恢复提高{2}。"
    if step < 2 or key not in AWAKEN_BRIEF:
        return args, brief
    percent = key not in (60151, 60161, 60191, 60331, 60341)
    fixed = [[0, 0, 0, round(values[step-2]*(100 if percent else 10000)), int(percent)]
             for values in AWAKEN_CONSTANTS.get(key, [])]
    return args + fixed, AWAKEN_BRIEF[key]


def snapshot(resources):
    def load(key):
        return json.loads(gzip.decompress((resources / "OfflineConfig" / (key + ".bin")).read_bytes()).decode("utf-8-sig"))
    base, patch = load("realm-base")["lib"], load("realm-patch")["data"]
    war = load("war-config")["lib"]
    def rows(key):
        return base[key]["data"] + patch.get(key, [])
    def index(key):
        return {a[0]:a for a in rows(key)}
    prop = index("gRoleProp")
    durations = {a[0]: a[3] for a in war["gSkillAction"]["data"]}
    data = {name: [] for name in SCHEMA}
    for i,r in sorted(index("tAttendant").items()):
        data["培养"].append([i,prop[i][1],*r[26:30]])
        require(len(SKILLS[i]) == sum(bool(k) for k in r[19:23]), str(i))
        for slot,k in enumerate(r[19:23]):
            if not k:
                continue
            passive = slot in (0,3)
            table = "gPassSkill" if passive else "gSkill"
            for a in war[table]["data"]:
                if a[0] != k:
                    continue
                step = 1 if passive else a[1]
                icon = {60050:9,60244:15,60240:22,60241:24}.get(k,
                        [23 if r[7]==1 else 19,25,3,17][slot])
                ms = 0 if passive else max((durations[t[2]] for t in a[22]), default=0)
                elemental = {6011,6012,6013,6014,6016,6019,6020,6024,6027,6030,6031,6033}
                if slot == 2:
                    elemental = {6011,6012,6013,6014,6016,6023,6024,6026,6028,6030,6033}
                data["技能"].append([k*10+step,k,step,SKILLS[i][slot],icon,
                                    a[4 if passive else 6],*([0,0,0] if passive else a[12:15]),
                                    ms,0 if passive else a[24][1],"Ele" if i in elemental else "Phy",
                                    1000 if k==60240 else 10000,
                                    {60210:2,60290:2,60181:2,60261:3,60331:5}.get(k,1),
                                    EFFECT.get(k, ("最终减伤+{1}" if 60024 in a[6] else "最终伤害+{1}")
                                               if slot==0 else "普攻")])
                skill = data["技能"][-1]
                skill[5], skill[-1] = awakened_skill(k, step, skill[5], skill[-1])
    for r in index("tAttendantUpgrade").values():
        data["等级"].append([r[0],r[1:6],*r[6:8]])
    data["星级"] = list(index("tAttendantStar").values())
    data["洗练"] = [[n+1,n,cost] for n,cost in index("tAttendantBaptize").values()]
    for r in rows("tAttendantAwaken"):
        data["觉醒"].append([r[0]*100+r[1],*r[:6],*r[7:10]])
    for i,r in sorted(index("tAttendantSkillData").items()):
        data["天赋"].append([i,TALENTS[r[6][0][0]][0],r[3]])
    g = base["tGlobalConfig"]["data"]
    data["规则"] = [[1,*[g[k] for k in ("attendantInitialMaxStar","attendantAwakenResetTimes",
        "attendantSkillRefreshUnlock","PartnerBuffMaxLevel","PartnerBuffUnlockStarlevel",
        "BaseSkillUnlockLevel","PartnerSkillUnlockLevel","attendantReviveTime")],3]]
    return data


def render(data):
    source = read_book(pets.BOOK,pets.SCHEMA,pets.ARRAYS,pets.TEXT)
    tables = {}
    for name,key,n in zip(SCHEMA,("species","levels","stars","wash","awake","traits","skills","rules"),
                          (33,200,80,8,190,76,166,1),strict=True):
        fields = SCHEMA[name].split()
        table = {r[0]:dict(zip(fields[1:],r[1:],strict=True)) for r in data[name]}
        require(len(table)==n,name)
        tables[key] = table if key!="rules" else table[1]
    require(1<=tables["rules"]["awakeChoices"]<=3,"觉醒天赋候选数")
    for p in source["灵宠"]:
        require(p[0] in tables["species"],p[2])
        for k in filter(bool,p[8]):
            require(tables["skills"][k*10+1]["id"]==k,p[2])
    require(set(tables["traits"])=={t[0] for t in source["天赋"]},"天赋")
    for key,row in tables["skills"].items():
        require(key==row["id"]*10+row["step"] and row["name"],str(key))
    for key,row in tables["awake"].items():
        require(key==row["item"]*100+row["stage"],str(key))
    for n,row in tables["levels"].items():
        require(1<=n<=len(tables["levels"]) and len(row['costs'])==5 and
                all(i>0 and amount>0 for i,amount in row["costs"]),str(n))
    return "-- 由 R-灵宠培养_HeroPetGrowth.xlsx 生成。\nreturn "+to_lua(tables)+"\n"


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, TEXT, snapshot, render)
