"""神通与悟道。首次导入在此绑定封神名称，运行时只读正式 Excel 导出。"""
import gzip
import json
from hero_workbook import ROOT, MAIN_JOB, generate, require, battle_text

BOOK = ROOT / "Luban/Datas/func/R-神通与悟道_HeroSkill.xlsx"
OUT = ROOT / "scripts/hero_skill_config.lua"
SCHEMA = {"开放": "job level runeTask peakLevel initial perLevel passiveLevels",
          "分组": "slot nameCN quality",
          "主动": "id slot icon nameCN level cdMs fee restore ratios variants definitionCN",
          "被动": "id icon nameCN level params definitionCN",
          "悟道": "id nameCN attr amount limit percent",
          "说明": "id page nameCN definitionCN",
          "被动结算": "id original params threshold durationMs",
          "神器": "level item count unlock enhance attrs",
          "神器开放": "feature task days slotLevel",
          "神器兑换": "shop cost price item",
          "动作": "id durationMs distance travelMs radius reach"}
ARRAYS={"passiveLevels","ratios","variants","params","attrs"}
HELP = [
    [1,1,"一、装配神通","主角达到{level}级后开启神通。五行依次为基础、核心、掌控一、掌控二和终极，每行可装配一门。两行掌控互不占位。"],
    [2,1,"","点选神通可查看招式、冷却和灵韵消耗。灰色图标标明解锁等级，金框与勾选表示已装配。装配同一行的新招式会替换原来的招式。"],
    [3,1,"二、战斗与灵韵","先选一门基础神通积攒灵韵，再配一门核心神通消耗灵韵。掌控和终极神通按冷却时间施放。换下再装回不会刷新冷却。"],
    [4,1,"","例如，金光斩每次恢复10点灵韵，回天剑舞消耗30点灵韵，旋身出剑六次。"],
    [5,1,"三、被动神通","20、30、45级依次开启前三个被动位。45级且开天印20级开启第四位。消耗悟道晶修炼开天印，10、30、40、50级依次强化四个槽位。"],
    [6,1,"四、神通符文","完成{task}个固定任务后达到符文开放条件。每门神通有不同的符文分支，可强化招式或增加额外效果。"],
    [7,1,"","符文从蓝色品质起步，消耗同分支的高品质符文可突破，最高为橙色。部分分支突破至橙色时还会改变招式外观。"],
    [8,1,"五、符文召唤","每日先用免费次数，之后消耗唤法符卷。召唤所得若不高于同名已激活符文的品质，则自动转成升级碎片。传奇符文保留用于飞升。"],
    [9,2,"一、获得悟道点","角色达到{peak}级时获得{initial}点，此后每升一级获得{step}点。悟道等级与角色等级相同。"],
    [10,2,"二、分配与确认","向上滑动可查看全部十项属性。点击加减号预览累计加成，确认加点后生效。攻击、防御和生命仅受可用点数限制，其余各项最多分配50点。"],
    [11,2,"三、重置","点选重置并确认，返还已分配的全部悟道点，同时清除本次未确认的改动。"]
]
ACTIVE = {
    1010: ("金光斩", "挥剑斩出一道金光，对前方小范围内的敌人造成1次攻击力110%的物理伤害。"),
    1020: ("狂锋诀", "催动剑气，对前方小范围内的敌人造成1次攻击力80%的物理伤害，自身获得1层狂锋。"),
    1030: ("断脉斩", "剑气透体，对前方小范围内的敌人造成1次攻击力50%的物理伤害，并施加攻击力120%的创伤。"),
    1050: ("回天剑舞", "御剑环绕主目标，对主目标及其周围小范围内的敌人造成6次物理伤害，合计为攻击力的240%。"),
    1060: ("截脉式", "横剑截脉，对前方中等范围内的敌人造成1次攻击力80%的物理伤害，并施加攻击力240%的创伤。"),
    1040: ("番天印", "祭起番天印，对前方中等范围内的敌人造成1次攻击力300%的物理伤害。"),
    1070: ("破阵突", "挺剑向前突进，推开沿途敌人，最多造成3次物理伤害，每次为攻击力的80%。突进期间伤害减免提高80%。"),
    1080: ("踏云击", "踏云跃至远处目标的另一侧，落地时对周围小范围内的敌人造成1次攻击力300%的物理伤害。腾跃期间闪避提高100%。"),
    1100: ("震地诀", "踏地催动罡气，对周围敌人造成1次攻击力200%的物理伤害，并使其眩晕1秒。"),
    1090: ("玄罡罩", "凝聚护体罡气，获得可吸收最大生命值30%伤害的护盾，最多持续6秒。护盾存在时，格挡率提高5%，格挡值提高20%。"),
    1110: ("振军令", "敕令全场友军奋战，伤害强化提高20%，移动速度提高10%，持续8秒。"),
    1120: ("聚元令", "引天地元气汇入全场友军体内，使其灵韵恢复提高20%，持续8秒。"),
    1150: ("三才剑阵", "布下三才剑阵，对前方大范围内的所有敌人造成3次物理伤害，每次为攻击力的150%，并施加3次创伤，每次为攻击力的300%。"),
    1130: ("请神将", "请神将下凡助战15秒。神将继承自身70%的战斗属性，召请时自身免疫控制。"),
    1140: ("法天象地", "显化法身12秒，身形增大10%，暴击率提高15%，暴击伤害提高50%，伤害减免提高15%。显化瞬间免疫控制。"),
}
PASSIVE = ["伏魔诀", "莲心诀", "战意诀", "凌波步", "破军诀", "化痛诀", "聚气诀", "护心诀", "通玄诀"]


def snapshot(resources):
    def load(name):
        with gzip.open(resources / f"OfflineConfig/{name}.bin") as f:
            return json.load(f)
    base, patch, war = load("realm-base")["lib"], load("realm-patch")["data"], load("war-config")["lib"]
    def rows(key):
        return base[key]["data"] + patch.get(key, [])
    def keyed(key):
        return {r[0]: r for r in rows(key)}
    gates = keyed("OpenFeat")
    require(gates[2][4][0][0] == 2 and gates[5][4][0][0] == 23 and gates[11][4][0][0] == 2, "功能条件")
    glob = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    models = [r for r in rows("sKillModel") if r[0] == 2]
    act, pas = ([r for r in models if r[1] == k] for k in (0, 1))
    result = {"开放": [[2, gates[2][4][0][1], gates[5][4][0][1], gates[11][4][0][1],
                       glob["PeakLevelPoints"], glob["PeakLevelUpgradePoints"], [r[3] for r in pas[:3]]]],
              "分组": [], "主动": [], "被动": [], "悟道": [], "说明": HELP}
    require(keyed("tFeatDescribe")[2][2]=="FunctionDesc_content_TalentSkill", "神通说明来源")
    for slot, group in enumerate(act, 1):
        kind = group[2]
        result["分组"].append([slot, ["基础","核心","掌控","终极"][kind], kind+1])
        for sid, level, _, variants, *_ in group[4]:
            r = next(s for s in war["gSkill"]["data"] if s[0] == sid)
            name, desc = ACTIVE[sid]
            require(all(v[:3] == [0,0,0] and v[4] == 1 and f"{v[3]/100:g}%" in desc for v in r[6]), name)
            result["主动"].append([sid, slot, len(result["主动"])+1, name, max(group[3],level),
                                 r[14], r[12], r[13], [v[3] for v in r[6]], variants, desc])
    language = {k: v for k, v, *_ in rows("languageText")}
    import re
    for i, (sid, level, *_) in enumerate(pas[0][4]):
        r = next(s for s in war["gPassSkill"]["data"] if s[0] == sid)
        desc = re.sub(r"<[^>]*>|#", "", language[r[3]]).replace("技能", "神通")
        result["被动"].append([sid, i+16, PASSIVE[i], level, r[4][0], battle_text(desc)])
    notes = {k["k"]: k["s"] for k in base["warConfigNote"]["key"]}
    notes_by_id = {r[notes["atrType"]]: r for r in rows("warConfigNote")}
    for key, _, (attr, amount, *rest), limit in keyed("peakLevel").values():
        require(not any(rest), "悟道属性结构")
        row = notes_by_id[attr]
        result["悟道"].append([key, battle_text(language[row[notes["name"]]]), attr, amount, limit, row[notes["viewType"]]])
    buffs={r[0]:r for r in war["gSkillBuff"]["data"]}
    effects={r[0]:r for r in war["gSkillEffect"]["data"]}
    actions={r[0]:r for r in war["gSkillAction"]["data"]}
    feat=dict(gates[104][4])
    require(feat[23] == 36, "神器主线条件变化")
    result["神器开放"]=[[104,feat[23],8,pas[3][3]]]  # 单机使用首次开放活动后的第 8 天
    # tGShop 140002 的固定掉落 80600355 为悟道晶一枚。
    result["神器兑换"]=[[140002,368,1,296]]
    result["神器"]=[[lv,*cost,unlock,enhance,attrs] for lv,cost,attrs,unlock,enhance,*_ in rows("sQPassiveSkill")]
    result["被动结算"]=[]
    for sid,_,_,vs,*_ in pas[0][4]:
        for pid in [sid,vs[0]]:
            bid=next(s[6][0] for s in war["gPassSkill"]["data"] if s[0]==pid)
            buff=buffs[bid]
            follow=buffs[bid+1] if sid in (1002,1003,1004,1008) else buff
            if sid in (1000,1001):
                coeff=buff[15][0][2]
            elif sid==1007:
                coeff=effects[bid][14][0][7]
            else:
                coeff=follow[21][0][1]
            gate=buff[14][0][-1] if sid in (1000,1001,1004,1008) else 0
            result["被动结算"].append([pid,sid,coeff,gate,follow[9][0]])
    result["动作"]=[]
    for sid,*_ in result["主动"]:
        a=actions[sid*10+1]
        move=a[6][0] if sid in (1070,1080) else None
        refs=actions[{1110:11111,1120:11221}.get(sid,sid*10+1)][12]
        ranges=[v[5][3] for v in refs if v[0]==7]
        result["动作"].append([sid,a[3],move[3][0] if sid==1070 else 0,
                             move[2] if move else 0,ranges[0] if ranges else 0,
                             ranges[1] if len(ranges)>1 else 0])
    return result


def render(t):
    def lua(v):
        if isinstance(v, list):
            return "{" + ",".join(map(lua, v)) + "}"
        return json.dumps(v, ensure_ascii=False)
    (job, level, task, peak, initial, step, gates), = t["开放"]
    require(job == MAIN_JOB and 0 < level < peak and min(initial,step,task) > 0 and len(gates)==3, "开放规则")
    lines = ["-- 由 R-神通与悟道_HeroSkill.xlsx 生成。", "return {",
             f"job={job},level={level},runeTask={task},peak={peak},initial={initial},step={step},gates={lua(gates)},"]
    for key, name, fields, size in [
        ("分组","groups","slot name quality",5),
        ("主动","active","id slot icon name level cd fee restore ratios variants desc",15),
        ("被动","passive","id icon name level params desc",9),
        ("悟道","points","id name attr amount limit percent",10),
        ("说明","help","id page title text",len(HELP))]:
        require(len(t[key]) == size, key)
        lines.append(name + "={")
        for row in sorted(t[key], key=lambda r:r[2] if name=="active" else r[1] if name=="passive" else r[0]):
            if name == "points":
                require(row[3]>0 and row[4]>=0 and row[5] in (0,1), "悟道")
            if name == "active":
                require(row[1]==(row[2]-1)//3+1 and min(row[4:8])>=0, "主动")
            lines.append("{" + ",".join(k+"="+lua(v) for k,v in zip(fields.split(),row,strict=True))+"},")
        lines.append("},")
    (_,task,days,slot),=t["神器开放"]
    require(len(t["神器"])==50 and len(t["被动结算"])==18 and len(t["动作"])==15,"战斗参数缺行")
    lines.append(f"artifactTask={task},artifactDays={days},fourthLevel={slot},")
    (shop,cost,price,item),=t["神器兑换"]
    require(shop==140002 and cost==368 and price>0 and item==296 and all(r[1]==item for r in t["神器"]), "神器兑换")
    lines.append(f"artifactExchange={{shop={shop},cost={cost},price={price},item={item}}},")
    for sheet,key,fields in [("被动结算","effects","original params threshold duration"),
                             ("神器","artifact","item count unlock enhance attrs"),
                             ("动作","actions","duration distance travel radius reach")]:
        lines.append(key+"={")
        for i,*vals in sorted(t[sheet]):
            if sheet=="神器":
                require(vals[0]>0 and vals[1]>0 and vals[2] in (0,1) and 0<=vals[3]<=4,"神器升级")
            lines.append(f"[{i}]={{"+",".join(k+"="+lua(v) for k,v in zip(fields.split(),vals,strict=True))+"},")
        lines.append("},")
    return "\n".join(lines+["}", ""])


if __name__ == "__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"nameCN","definitionCN"},snapshot,render)
