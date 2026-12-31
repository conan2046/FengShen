"""器灵秘境，引用既有物品、掉落和器灵配置，任务保留源 ID。"""
import gzip
import json
import re
from functools import lru_cache
from hero_workbook import ROOT, compact_rows, generate, require, battle_text

BOOK = ROOT / "Luban/Datas/func/R-器灵秘境_HeroRift.xlsx"
OUT = ROOT / "scripts/hero_rift_config.lua"
SCHEMA = {
    "赛季":"id durationDays ticket adAmount adLimit normalTicket normalAdAmount silver gold bossChance bossLimit guarantee cloudKey powerKey costs levels revives autoHours autoPowerLevels autoNextSeconds",
    "首件":"id kind target reward automatic",
    "楼层":"id season level name condition fight powerLevel boss groups day rank preview souls tip route monsterDrops",
    "赐福":"id level group season",
    "宝库":"id week goal group paid title previewItem",
    "猎物":"id monster level group trophy silverPool goldPool floor weight gifts name title story client",
    "绘章任务":"id kind target group",
    "地图组":"id weight maps",
    "地图":"id stars soulsByType waves kind name machine effect seconds waveMs",
    "敌群":"id pool",
    "怪物":"id kind attrs",
    "铭印":"id quality slot levelGroup recycle skill",
    "能量":"id required",
    "秘境器灵":"id slot quality nameCN power materials suitId hidden suit effect limit",
    "结算排序":"id priority",
    "秘境掉落":"id monsterIds specials maxEntry activities machines",
    "秘境容量":"id bag marks unlock",
    "铭印等级":"id levelGroup level attrs cost elements rolls primary secondary",
    "铭印词条":"id values score",
    "元素共鸣":"id element threshold skill",
    "特权卡":"id season perks ticketTiers",
    "活动掉落":"id kind param starts ends limited",
    "卡包掉落":"id param mode low high packs rates vipPacks vipRates",
    "卡包规则":"id kind groups normal vip pity skip",
    "赛季套装":"id nameCN tiers glyph",
    "赛季被动":"id definitionCN buffs attrs",
    "战斗增益":"id ms stacks odds cd mods params",
    "战斗效果":"id actions",
    "损伤":"id percent duration period step",
    "铭印被动":"id buffs attrs applicable",
    "房间战斗":"id mobTime bossTime mobScale bossScale mobAttrs bossAttrs affixPool",
    "战斗范围":"id radius period times",
    "祭坛":"id name buff ms attr amount instant interval restore",
    "单机满词条":"id firstFloor chanceBp",
    "狩猎图鉴":"id cardId themeId teamId huntId star",
    "怪物词缀":"id nameCN sort tone ms duration stacks radius params definitionCN",
    "词缀池":"id groups",
    "魔钥宝箱":"id points maxPoints exchangeFee quality",
    "守关编队":"id enemyGroup",
    "守关角色":"id mass ignore skills",
    "守关技能":"id cd start reach frames",
    "守关效果":"id hitBack damages target radius requires actions",
    "守关状态":"id ms stacks state mods shield bleed triggers",
    "守关区域":"id ms radius triggers",
    "蚀梦难度":"id enemyRank",
    "灵韵压制":"id gap baseAdd baseDef playerAdd playerDef monsterAdd monsterDef monsterHit",
    "秘境战斗":"id extraHp extraDamage protectMs",
}
ARRAYS = set(("groups goal route monsterDrops guarantee maps soulsByType waves waveMs pool costs levels autoPowerLevels materials "
              "machines monsterIds specials maxEntry activities unlock recycle attrs cost elements primary secondary values score "
              "perks starts ends limited packs rates vipPacks vipRates tiers buffs mods params actions mobScale bossScale mobAttrs bossAttrs").split())
ARRAYS.update("skills frames hitBack damages state shield bleed triggers".split())
TEXT = set("name nameCN definitionCN title story client cloudKey powerKey tip".split())
KEYS = ("season tasks floors gifts vault hunts quests groups maps enemies monsters marks energy spirits order "
        "loot capacity markLevels entries resonance cards events cardDrops cardLimits sets passives combat effects injury markSkills rooms zones altars perfect huntCards affixes affixPools keyBoxes").split()


KEYS.extend("guards guardRoles guardSkills guardEffects guardBuffs guardAreas".split())
KEYS.extend("difficulty repress encounter".split())


def difficulty_data(tables,rows,war):
    # 常驻蚀梦只读基础档，不随日期或开服时间变化。准入门槛在楼层表，不能替代战斗等级。
    for r in rows("seasonRift"):
        if r[1]==1:
            require([1,1,0,-1,[100,240]] in r[13],"蚀梦开场保护配置变化")
            tables["蚀梦难度"].append([r[0],r[25][1]])
    for season,gap,common,player,monster,*_ in rows("seasonPowerRepress"):
        if season==1:
            base,p,m=map(dict,(common,player,monster))
            require(not p.get(7),"需同步玩家侧命中加成")
            tables["灵韵压制"].append([gap+1,gap,base[139],base[140],p[139],p[140],m[139],m[140],m.get(7,0)])
    # 240 在 2900ms 主动移除，早于自然到期。补位怪只出现在单机，生命和伤害均按万分比。
    buff=war["gSkillBuff"]
    fields={f["k"]:f["s"] for f in buff["key"]}
    row=next(r for r in buff["data"] if r[0]==240)
    remove=next(a for a in row[fields["trigger"]] if a[2]==[240])
    require(row[fields["state"]]==[1,8],"保护状态变化")
    tables["秘境战斗"]=[[1,2500,2500,min(remove[5],row[fields["time"]][0])]]


def guard_data(tables,rows,war,enemies,groups):
    def index(k):
        return {r[0]:{f["k"]:r[f["s"]] for f in war[k]["key"]} for r in war[k]["data"]}
    skill,action,bullet,effect,buff,area=map(index,("gSkill","gSkillAction","gBullet","gSkillEffect","gSkillBuff","gSkillContinue"))
    roles={r[0]:r for r in rows("role")}
    language={r[0]:r[1] for r in rows("languageText")}
    phys=war["warConfig"]["data"]
    mass=roles[100][17]
    pending=set()
    for s,key in enumerate(("tRift","seasonRift")):
        gid,={r[14] for r in rows(key) if r[1]==s}
        tables["守关编队"].append([s+1,gid])
        pending.add(gid)
    # 从楼层敌群追到召唤物、子弹、持续区域和状态的后续伤害。
    seen=set()
    def add_effect(eid):
        if eid in seen:
            return
        seen.add(eid)
        fx=effect[eid]
        damage,actions=[],[]
        for e in fx["effect"]:
            tag=e[0]
            if tag in (3,5):
                require(fx["hit"] in ([1],[4]) and fx["crit"] in ([0],[6]),f"守关命中或暴击模式变化 {eid}")
                damage.append([tag,e[2],e[3],fx["hit"][0],fx["crit"][0]])
            elif tag==30:
                pending.add(e[2][3])
                actions.append([tag,e[2][3]])
            elif tag==11:
                require(e[3]==6,"守关回复属性已变")
                actions.append([tag,e[7][3]])
            elif tag==44:
                # g.ai.role.collision 的击飞时长。当前技能均低于高度上限，单位转为毫秒。
                speed=phys["flyBaseSpeed"]*(phys["flyMass"]+3)/(phys["flyMass"]+mass)*e[3]/10000
                require(speed**2<=2*phys["flyAccVector"]*phys["flyYMax"],"击飞达到高度上限")
                actions.append([tag,round(2000*speed/phys["flyAccVector"])])
            elif tag in (45,47):
                bid=e[2]
                actions.append([tag,bid,e[3]])
                if tag==45 and not any(v[0]==bid for v in tables["守关状态"]):
                    b=buff[bid]
                    if bid==231100 and b["shield"]==[0]:
                        # 原表该增益只有特效，单机按原说明补 20% 自身血量护盾。
                        require("吸收20%最大生命值" in language[b["describe"]],"守关护盾描述变化")
                        b["shield"]=[3,6,0,0,0,[0,0,0,2000]]
                    ticks=[[t[5],sub] for t in b["trigger"] for sub in t[2]]
                    tables["守关状态"].append([bid,b["time"][0],b["overlap"][1],b["state"],b["atr"],b["shield"],b["bleed"],ticks])
                    for _,sub in ticks:
                        add_effect(sub)
            elif tag==57:
                z=area[e[2]]
                ticks=[[t[1],t[7],t[2],sub] for t in z["trigger"] for sub in t[6]]
                tables["守关区域"].append([e[2],z["time"],z["range"][2],ticks])
                actions.append([tag,e[2]])
                for *_,sub in ticks:
                    add_effect(sub)
            else:
                raise ValueError(f"未接入守关效果 {eid} {tag}")
        ref=fx["targetRef"][0]
        condition=fx["filter"]
        require(not condition or condition==[[11,507000,"=",1,0]],"守关条件变化")
        tables["守关效果"].append([eid,fx["hitBack"],damage,ref[0],ref[5][3] if ref[0]==11 else 0,
                                  condition[0][1] if condition else 0,actions])
    done,mids,sids=set(),set(),set()
    while pending-done:
        gid=min(pending-done)
        done.add(gid)
        groups.add(gid)
        for mid in sorted({mid for _,spawns in enemies[gid] for spawn in spawns for mid in spawn[1][::3]}-mids):
            mids.add(mid)
            r=roles[mid]
            ids=[v[0] for v in r[14]]
            require(ids and not r[15] and all(v[1:]==[1,1] for v in r[14]),f"守关角色技能变化 {mid}")
            tables["守关角色"].append([mid,r[17],r[18],ids])
            for sid in sorted(set(ids)-sids):
                sids.add(sid)
                sk=skill[sid]
                frames=[]
                for weight,_,aid,*_ in sk["actionList"]:
                    a=action[aid]
                    hits=[]
                    for ms,_,_,node,*_ in a["time"]:
                        kind,ref=node[:2]
                        require(kind in (0,1),f"守关动作变化 {aid}")
                        for eid in (bullet[ref]["effectHit"] if kind else [ref]):
                            add_effect(eid)
                            hits.append([ms,eid])
                    frames.append([weight,a["timeSkill"],hits,a["move"]])
                tables["守关技能"].append([sid,sk["cd"],sk["cdStart"],sk["range"][1],frames])
    for k in tables:
        if k.startswith("守关"):
            tables[k].sort()


def affix_data(rows,war):
    # 触发间隔和持续时间以毫秒计，比例参数以万分比计。说明中的参数由客户端代入。
    definitions=[
        [1,"瘟疫",2,1000,0,0,360,[8000,3],"每{ms}秒对身边目标造成{1}攻击的疫毒伤害。"],
        [2,"电球",4,1000,0,0,360,[8000,6],"每{ms}秒对身边目标造成{1}攻击的雷电伤害。"],
        [3,"荆棘",5,0,100000,0,0,[2500,12000],"荆棘触发率提高{1}，反伤提高{2}，持续{duration}秒。"],
        [13,"强击",5,0,0,0,0,[5000],"最终伤害提高{1}。"],
        [14,"强壮",5,0,0,0,0,[3000],"气血上限提高{1}。"],
        [15,"灵巧",5,0,0,0,0,[3000,3000],"闪避率提高{1}，格挡率提高{2}。"],
        [16,"速攻",5,0,0,0,0,[4000,4000],"急速提高{1}，冷却缩减提高{2}。"],
        [17,"免控",3,0,0,0,0,[],"免疫击退、禁锢等控制，仍会受到减速影响。"],
        [20,"硬甲",5,0,0,0,0,[5000],"物理抗性提高{1}。"],
        [21,"抗性",3,0,0,0,0,[5000],"元素抗性提高{1}。"],
        [30,"统御",3,1000,1000,0,360,[2500],"附近妖兽最终伤害提高{1}，同类效果不叠加。"],
        [40,"减速",4,1000,1000,0,360,[3000],"身边目标急速降低{1}。"],
        [41,"枯竭",4,1000,1000,0,360,[5000],"身边目标的灵力恢复降低{1}。"],
        [42,"枯萎",6,1000,1000,0,360,[5000],"身边目标的气血恢复降低{1}。"],
        [50,"复苏",2,1000,10000,1,0,[3000,300],"气血不高于{1}时受击，立即开始每{ms}秒恢复{2}气血上限，持续{duration}秒，仅触发一次。"],
        [51,"净化",3,20000,0,0,0,[],"每{ms}秒清除自身负面状态。"],
        [52,"激怒",1,0,0,100,0,[50,50],"每次受直接伤害，攻击提高{1}，急速提高{2}，最多{stacks}层。"],
        [53,"坚韧",5,0,0,0,0,[6000,6000],"招架率提高{1}，招架减伤提高{2}。"],
        [65,"格挡",5,2000,0,2,0,[],"每{ms}秒补满{stacks}层护盾，每层抵挡一次直接伤害。"],
        [67,"再生",3,100,0,20,0,[500],"受到持续伤害效果时恢复{1}已损气血，间隔{ms}秒，最多{stacks}次。"],
        [72,"反射",1,6000,0,0,0,[20000,9500],"受核心神通攻击时反弹本帧伤害的{1}，上限为攻击者气血上限的{2}，冷却{ms}秒。"],
        [74,"强化",4,10000,500,5,0,[1000,1000,1000,700],"入场{duration}秒后获得{stacks}层，每层急速、增伤、减伤各加{1}，冷却缩减加{4}。受控减一层，耗尽{ms}秒后恢复。"],
        [75,"鲁莽",1,0,4000,0,0,[5000,3500,5000,5000,500,10000],"免控，急速、增伤、击中恢复提高{1}，冷却缩减提高{2}。受击时本帧损失达到气血上限{5}，暂失数值加成并易伤{6}，持续{duration}秒。"],
    ]
    order={r[0]:r[8] for r in war["gPassSkill"]["data"]}
    pools=[]
    for s,key in enumerate(("tRift","seasonRift")):
        groups=[[g for g in r[13] if g[0]==2] for r in rows(key) if r[1]==s]
        require(all(g==groups[0] for g in groups),"该赛季出现不同的词缀池")
        pools.append([s+1,[[kind,count,pairs] for _,count,kind,_,pairs in groups[0]]])
    return [[70000+i,name,order[70000+i],*args] for i,name,*args in definitions],pools


def snapshot(resources):
    def read(key):
        with gzip.open(resources / "OfflineConfig" / (key+".bin")) as fh:
            return json.load(fh)
    base,patch=read("realm-base")["lib"],read("realm-patch")["data"]
    def rows(k):
        return base[k]["data"] + patch.get(k,[])
    lang={r[0]:r[1] for r in rows("languageText")}
    tasks={r[0]:r for r in rows("tGTask")}
    season,=rows("seasonMain")
    glob=base["tGlobalConfig"]["data"].copy()
    glob.update(patch.get("tGlobalConfig",{}))
    packs={r[0]:r[2] for r in rows("giftPack")}
    tables={k:[] for k in SCHEMA}
    tables["赛季"]=[[season[0],9999,season[5][0],season[5][2],glob["RiftAdTicketCount"],glob["RiftTicketId"],glob["RiftAdTicket"][0]["count"],
        279,280,glob["RiftHuntBossProbability"],glob["RiftHuntBossCountLimit"],glob["RiftHuntBossGuarantee"],
        "tower_ra_rift_s1","tower_rank_power_rift_s1",glob["RiftTicketShifter"],glob["RiftTicketNeedLevel"],glob["RiftAdResurrectionTimes"],24,
        [v["level"] for v in sorted(glob["TheNunberOflayersDarkDropsQualities"],key=lambda v:v["DarkDropsQualities"])],
        [v["level"] for v in sorted(glob["TheNunberOflayersEngrvaingDropsQualities"],key=lambda v:v["EngrvaingDropsQualities"])]]]
    for key in (1206,1207):
        r=tasks[key]
        tables["首件"].append([key,*r[4][0],r[7][0],r[14]])
    enemies={}
    for r in rows("warMonsterGroup"):
        if r[2] and r[3]:
            # 固定数量沿用原结构，变动数量在角色权重表后追加上限，旧局继续读下限。
            enemies.setdefault(r[0],[]).append([r[2],[[s[2][0],s[3],*([s[2][1]] if s[2][1]!=s[2][0] else [])]
                                                    for s in r[3] if s[2] and s[3]]])
    roles={r[0]:r[5] for r in rows("role")}
    from hero_spirit_names import SUIT_NAMES, spirit_name, spirit_tip
    for s,prefix in enumerate(["tRift","seasonRift"]):
        for r in rows(prefix):
            if r[1]!=s:
                continue
            boss=next(mid for _,spawns in enemies[r[14]] for spawn in spawns for mid in spawn[1][::3] if roles[mid]==4)
            tip=re.sub(r"</?color[^>]*>","",lang[r[33]]).replace("暗能","器灵").replace("刻印","铭印")
            tables["楼层"].append([r[0],s,r[2],lang[r[3]],r[6],r[24],r[30+s],boss,
                [gid for _,ids in r[25+s] for gid in ids],r[35] if s else 0,r[36] if s else 0,r[31+s],r[8],
                spirit_tip(tip),[[k+(0 if s else 100000) for k in pair[1]] for pair in r[7]],r[28] if s else r[26]])
            tables["秘境掉落"].append([r[0],r[29 if s else 27],r[27] if s else [],r[40 if s else 35],r[37 if s else 29],r[30 if s else 28]])
            tables["房间战斗"].append([r[0],r[9],r[10],r[15:18],r[18:21],r[21],r[23],s+1])
            hint=re.search(r"满属性词条的概率提升至(\d+)%",tip)
            if s and hint:
                weight=r[40][0][2]
                if not tables["单机满词条"] or weight!=tables["单机满词条"][-1][0]:
                    tables["单机满词条"].append([weight,r[2],int(hint[1])*100])
        tables["赐福"].extend([*r,s] for r in rows(prefix+"NewGifts"))
    for r in rows("greatBounty"):
        task=tasks[r[3]]
        tables["宝库"].append([r[0],r[2],task[4][0],r[4][0][1],r[5],
            spirit_tip(task[3].replace("暗能","器灵").replace("蚀梦秘境","秘境").replace("蚀梦钥石","蚀梦钥").replace("蚀刻","铭印").replace("刻印","铭印")),r[1][0][1]])
    teams={r[0]:r[1] for r in rows("cardbagCardTeam")}
    cards={r[0]:r for r in rows("cardbagCard")}
    for r in rows("riftHunt"):
        for key in teams[r[5]]:
            card=cards[key]
            require(card[6:8]==[r[5],r[4]],"狩猎绘章组不匹配")
            tables["狩猎图鉴"].append([card[9],key,r[4],r[5],r[0],card[8]])
        tables["猎物"].append([r[0],r[1],r[2],r[3],r[6],packs[r[7][0]],packs[r[8][0]],*r[9:12],
            *(lang[k].replace("冒险者们","诸位道友") for k in r[13:17])])
    for _,ids in rows("riftHuntTask"):
        for key in ids:
            t=tasks[key]
            tables["绘章任务"].append([key,*t[4][0][:2],t[7][0]])
    group_ids={k for f in tables["楼层"] for section in f[-2] for k in section}
    for prefix,offset in (("tRift",100000),("seasonRift",0)):
        for key,weight,choices,*_ in rows(prefix+"MapGroup"):
            if key+offset not in group_ids:
                continue
            merged={}
            for mid,w in choices:
                merged[mid+offset]=merged.get(mid+offset,0)+w
            tables["地图组"].append([key+offset,weight,[[k,w] for k,w in merged.items()]])
        maps={k for _,_,choices in tables["地图组"] for k,_ in choices}
        for r in rows(prefix+"Map"):
            if r[0]+offset not in maps:
                continue
            waves=[group for template in r[4] for group in (template[2 if template[0]==10 else 4] or [])]
            t,=r[4]
            tables["地图"].append([r[0]+offset,r[9],r[5],waves,t[0],lang[r[1]].replace("怪物","妖兽"),
                t[2] if t[0]!=10 else 0,t[3] if t[0]==11 else 0,t[3] if t[0]==12 else 0,t[3 if t[0]==10 else 5]])
    groups={gid for row in tables["地图"] for gid in row[3]}
    groups.update(row[1] for row in tables["猎物"])
    war=read("war-config")["lib"]
    guard_data(tables,rows,war,enemies,groups)
    tables["敌群"]=[[gid,enemies[gid]] for gid in sorted(groups) if gid in enemies]
    monsters={mid for _,entries in tables["敌群"] for _,spawns in entries for spawn in spawns for mid in spawn[1][::3]}
    monsters.update(r[7] for r in tables["楼层"])
    props={r[0]:r[1] for r in rows("gRoleProp")}
    templates={r[0]:r[12] for r in rows("role")}
    tables["怪物"]=[[mid,roles[mid],props[templates[mid]]] for mid in sorted(monsters) if mid in roles]
    tables["秘境容量"]=[[1,glob["EquipPowerStore"][0]["storeExpansion"],glob["ErodeMarkCapacityCost"][0]["capacity"],season[11]]]
    tables["铭印"]=[[r[0],r[3],r[4],r[6],r[7],r[8]] for r in rows("seasonErodeMark")]
    tables["铭印等级"]=[r[:9] for r in rows("seasonErodeMarkLvUp")]
    tables["铭印词条"]=[r[:3] for r in rows("seasonErodeMarkEntry")]
    tables["元素共鸣"]=[r[:4] for r in rows("seasonErodeMarkElementEffect")]
    # 自动挑战和乾坤宝阁周任务由广告解锁，保留独立的赛季卡多选权益。
    tables["特权卡"]=[[r[0],r[12],[p[0] for p in r[8] if p[0] not in (22,27)],sum(p[1] for p in r[8] if p[0]==7)] for r in rows("privilegeCard") if r[12] in (0,1)]
    treasures={r[0]:r[4] for r in rows("timeDropAct")}
    tables["活动掉落"]=[[r[0],r[2],r[10],r[7],r[8],treasures[r[10]] if r[2]==24 else []]
                    for r in rows("activityTable") if r[1] and r[2] in (24,38)]
    tables["卡包掉落"]=[r[:9] for r in rows("cardPackDropRealm")]
    tables["卡包规则"]=[r[:7] for r in rows("cardPackDropType")]
    tables["能量"]=[[r[4],r[6]] for r in rows("seasonPower") if r[2]==1]
    suits={r[0]:r for r in rows("tGEquipPowerSuit")}
    effects=set()
    glyphs={1015110:13,1015210:14,1015310:15,1016110:16,1016210:17,1016310:18}
    for r in rows("tGEquipPower"):
        if r[2]!=2 or r[17]!=1:
            continue
        tiers=suits[r[9]][2] if r[9] in suits else []
        effects.update(p for _,p in tiers)
        tables["秘境器灵"].append([r[0],r[3],r[4],spirit_name(r,lang[r[1]]),sum(x[1][3] for x in r[18] if x[0]==129),
                       [] if r[34] else r[10],r[9],r[32],r[9] if r[8] else 0,
                       tiers[0][1] if tiers and not r[8] else 0,0 if r[35] else r[40]])
    tables["赛季套装"]=[[k,SUIT_NAMES[k],suits[k][2],v] for k,v in glyphs.items()]
    buffs={r[0]:r for r in war["gSkillBuff"]["data"]}
    altar_fx={r[0]:r for r in war["gSkillEffect"]["data"]}
    names={r[0]:r[1] for r in rows("warMachine")}
    for machine,effect in sorted({(r[6],r[7]) for r in tables["地图"] if r[7]}):
        fx=altar_fx[effect][14]
        b=buffs[fx[-1][2]]
        if effect in (203,204,205):
            attr,mod=b[21][0][:2]
            values=[attr,mod[3],0,0,0]
        else:
            tick=b[16][0]
            values=[fx[0][3],0,fx[0][7][3],tick[5],altar_fx[tick[2][0]][14][0][7][3]]
        tables["祭坛"].append([effect,names[machine],b[0],b[9][0],*values])
    from gen_hero_spirit import ACTIVE
    labels={lang[r[3]]:ACTIVE[r[0]][0] for r in war["gSkill"]["data"] if r[0] in ACTIVE and lang.get(r[3])}
    labels.update({"技能":"神通","暗能":"器灵","威能":"器灵","蛮灵":"仙灵"})
    for r in war["gPassSkill"]["data"]:
        if r[0] not in effects: continue
        desc=re.sub(r"<[^>]*>|#","",lang[r[3]])
        for old in sorted(labels,key=len,reverse=True): desc=desc.replace(old,labels[old])
        attrs=[]
        for k in r[6]:
            b=buffs[k]
            if b[10]==[[0]] and not b[20]:
                for t,u,s,res,arg in b[21]:
                    require(not any(u[:3]+s[:3]) and not res,k)
                    attrs.append([t,u[3],s[3],arg])
        tables["赛季被动"].append([r[0],battle_text(desc),r[6],attrs])
    # 仅带入 S1 职业 2 的增益与数值动作。对联动属性保留其基准和单位。
    actions={r[0]:r for r in war["gSkillEffect"]["data"]}
    bullets={r[0]:r for r in war["gBullet"]["data"]}
    for r in war["gSkillContinue"]["data"]:
        if r[0] in (10101200,10103400,10113200,10113400,10114300) or 19910100<=r[0]<=19922600 and r[17]:
            tables["战斗范围"].append([r[0],r[11][2],r[17][0][1],r[17][0][2]])
    skills={r[8] for r in rows("seasonErodeMark") if r[8] and 199101<=r[8]<=199248}
    skills.update(row[3] for row in tables["元素共鸣"])
    for r in war["gPassSkill"]["data"]:
        if r[0] not in skills: continue
        attrs=[]
        for i in r[6]:
            b=buffs[i]
            if b[10]==[[0]] and not b[20]:
                for t,u,s,res,arg in b[21]:
                    require(not any(u[:3]+s[:3]) and not res,i)
                    attrs.append([t,u[3] if u else 0,s[3] if s else 0,arg])
        applicable=int(not (199219<=r[0]<=199224 or 199231<=r[0]<=199248))
        tables["铭印被动"].append([r[0],r[6],attrs,applicable])
    rules=war["warConfig"]["data"]
    tables["损伤"]=[[1,rules["injurePercent"],rules["injureTotalTime"],rules["injureTime"],actions[10153300][10][0][2]]]
    for k,b in sorted(buffs.items()):
        if not (1010110<=k<=1016310 or 1991010<=k<1992190 or 1992250<=k<1992310 or 1993010<=k<1993160): continue
        mods=[[t,u[3],arg] for t,u,s,res,arg in b[21] if not any(s) and not res]
        odds=next((v[1] for v in b[14] if v[0]==1),10000)
        cd=next((v[3] for v in b[16] if len(v)>3 and isinstance(v[3],int)),0)
        params=[]
        if k==1016310: mods=[[v[2],v[7][3]//10000,0] for v in b[22]]
        if k==1011451: mods=[[v[0],v[2][3],v[4]] for v in b[21]]
        if k in (1010110,1010440,1010510,1011020,1011210,1011250): params=[b[14][0][-1]]
        if k in (1010320,1010321): params=[b[22][0][6]]
        if k in (1010540,1011450): mods=[[v[4],v[9][3]//10000,0] for v in b[22]]
        if k in (1010331,1011241,1015321): params=[b[18][5][3]]
        if k in (1010420,1010822): params=[b[16][0][5]]
        if k==1010410: params=[b[15][0][2][3]]
        if k==1010930: params=[b[16][0][-1]]
        if k==1015220: params=[b[15][0][2][3]]
        if k==1011440: params=[b[15][0][3][3]]
        if k==1010122: params=[b[15][0][2][3]]
        if k==1011432: params=[v[2][3] for v in b[15]]
        if k==1010510: params.extend([actions[10105100][14][0][3],buffs[101][9][0]])
        if k==1010341: params=[b[16][0][8]]
        if k==1011021: params=[actions[10110201][14][0][2]]
        if k==1011311: params=[b[16][0][1],actions[10113110][14][0][2]]
        if k==1011330: params=[b[14][0][-1]]
        if k in (1010810,1011350,1011360): params=[b[15][0][2][3]]
        if k==1011360: params.append(b[14][2][-1])
        if k in (1991081,1992021): params=[b[18][5][3]]
        if k in (1991080,1991100,1992031): params=[b[15][0][2][3]]
        if k==1991053: params=[-b[21][0][2][3]]
        if k==1992171: params=[actions[19921701][10][0][1]]
        if k==1992040: params=[buffs[430][9][0]]
        if k in (1992020,1992030,1992100): params=[b[14][0][-1]]
        if k in (1991031,1991041,1992051,1992120,1993022,1993126):
            params=[b[16][0][5],b[16][0][1]]
        if k==1992120: params.extend([b[14][0][-1],500])  # 扣血取技能说明的 5%
        if k in (1992290,1993030,1993140): params=[b[16][0][-1]]
        if k==1992301: params=[b[16][0][1]]
        if k==1993031: params=[b[22][0][6]]
        if k==1993090: params=[b[14][1][9][0]]
        if k==1992140: params=[actions[19921400][14][0][11][3]]
        if k==1992060: params=[actions[19920601][14][1][3]]
        if k==1992010: params=[buffs[400][9][0]]
        if k==1991010: cd=buffs[1991013][9][0]
        if k==1991040: cd=b[16][0][7]
        if k==1991120: cd=buffs[1991123][9][0]
        if k==1993150: cd=buffs[1993151][9][0]
        if k in (1991041,1991050,1992040,1992060,1992260,1993080):
            eid={1991041:19910411,1991050:19910501,1992060:19920604,1992260:19922601}.get(k,k*10)
            params.append(actions[eid][7][1])
        if k in (1011321,1011351): params=[b[15][-1][2][3]]
        if k==1011221: params=[buffs[10422][9][0]]
        if k in (1010430,1011420): params=[b[22][0][9][3]//10000]
        if k in (1010310,1010520): params=[bullets[k*10][10][3]]
        tables["战斗增益"].append([k,b[9][0],b[17][1],odds,cd,mods,params])
    for k,r in sorted(actions.items()):
        if not (10101100<=k<=10163100 or 19910100<=k<19921900 or 19922500<=k<19923100 or 19930100<=k<19931600): continue
        values=[v for v in r[14] if v[0] in (0,3,8,9,11,12,21,22,23,55,61,62)]
        if k>=19910100: values=[v for v in r[14] if v[0] in (3,5,9,11,12,21,22,23,52)]
        if values: tables["战斗效果"].append([k,values])
    # 只导出本职业在首领、赐福、狩猎掉落池中可达的物品。
    ids={gid for row in tables["楼层"] for gid in row[8]}
    ids.update(gid for row in tables["楼层"] for _,groups in row[-1] for gid in groups)
    for _,monster,extra,_,activities,machines in tables["秘境掉落"]:
        ids.update(g for r in monster+extra+activities+machines for group in r[1:] for g in group)
    ids.update(g for r in tables["卡包规则"] for g in r[2])
    ids.update(row[2] for row in tables["赐福"])
    ids.update(row[3] for row in tables["猎物"])
    groups=read("drop-base")["lib"]["warFalling"]["data"]+read("drop-patch")["data"].get("warFalling",[])
    contents={r[0]:r for r in rows("tWarFallingContent")}
    items={row[0] for row in tables["秘境器灵"]}
    for g in groups:
        if g[0] not in ids:
            continue
        src,cols=(contents[g[12]],(1,2,5,6)) if g[12] else (g,(3,4,8,9))
        for i,col in enumerate(cols):
            items.update(v[1+i//2] for v in src[col])
    order=next(k["s"] for k in base["tItem"]["key"] if k["k"]=="riftOrdination")
    tables["结算排序"]=[[r[0],r[order]] for r in rows("tItem") if r[0] in items]
    tables["怪物词缀"],tables["词缀池"]=affix_data(rows,war)
    difficulty_data(tables,rows,war)
    box=glob["KeystoneBox"]
    tables["魔钥宝箱"]=[[1,box["points"],box["maxPoints"],box["exchangeFee"],10]]
    from hero_hunt_names import apply_hunt_text
    from hero_rift_previews import apply_previews
    apply_hunt_text(tables)
    apply_previews(tables)
    return tables


def natural_perfect(tables):
    """按原组权重和逐条排重计算一件至少有一条天然满值的概率。只在导出时枚举。"""
    from hero_workbook import read_book
    import gen_hero_special as special
    data=read_book(special.BOOK,special.SCHEMA,{"base","groups","entries","effect","fragment"},{"file","sha256"})
    groups=dict(data["词条组"])
    entries=dict(data["词条"])
    # 铸造才开启的组不参与初次掉落的满值校准。
    import gen_hero_forge as forge
    forging=read_book(forge.BOOK,forge.SCHEMA,forge.ARRAYS,{"nameCN"})
    sealed={row[0]:row[3] for row in forging["器灵"]}
    rules={k:(level,rate) for k,level,rate in tables["单机满词条"]}
    require(rules and all(0<rate<=10000 for _,rate in rules.values()),"满词条概率超出范围")
    eligible=set()
    start=min(v[0] for v in rules.values())
    for fid,_,_,rows,_,_ in tables["秘境掉落"]:
        if fid<1000+start: continue
        for q,base,key,weights,times in rows:
            require(key in rules and rules[key][0]<=fid-1000 and not base and not any(times),f"未支持的幸运配置 {fid}")
            require(sum(weights)>0 and all(w>=0 for w in weights),f"无效满词条权重 {fid}")
            eligible.add(q)

    @lru_cache(None)
    def miss(keys,seen):
        if not keys: return 1.
        total=remain=0
        for eid,w in groups[keys[0]]:
            kind,up,scale,_,_,perfect=entries[eid][:6]
            if kind in seen: continue
            choices=1
            for bounds in (up,scale):
                if bounds: choices*=bounds[1]-bounds[0]+1
            total+=w
            remain+=w*(1-perfect/10000)*(1-1/choices)*miss(keys[1:],seen|{kind})
        require(total>0,"满词条组没有候选")
        return remain/total
    result={}
    for key,job,_,quality,_,keys,season,_ in data["威能"]:
        if job==2 and season==1 and quality in eligible:
            initial=keys[:len(keys)-sealed.get(key,0)]
            n=1-miss(tuple(initial),frozenset())
            require(n<=min(v[1] for v in rules.values())/10000,f"器灵 {key} 自然满值概率高于目标")
            result[key]=n
    return result


def render(tables):
    n=len(tables["能量"])
    require([r[:2] for r in tables["灵韵压制"]]==[[i+1,i] for i in range(n)],"灵韵压制缺档")
    require([r[0] for r in tables["蚀梦难度"]]==[r[0] for r in tables["楼层"] if r[1]==1]
            and all(1<=rank<=n for _,rank in tables["蚀梦难度"]),"蚀梦难度档位异常")
    (key,hp,damage,protect),=tables["秘境战斗"]
    require(key==1 and 0<hp<=10000 and 0<damage<=10000 and protect>0,"单机秘境参数异常")
    enemies=dict(tables["敌群"])
    roles={r[0]:r[3] for r in tables["守关角色"]}
    kinds={r[0]:r[1] for r in tables["怪物"]}
    skills={r[0] for r in tables["守关技能"]}
    effects={r[0] for r in tables["守关效果"]}
    require(dict(tables["守关编队"])=={1:50000,2:50004},"守关编队缺失")
    for _,gid in tables["守关编队"]:
        for _,spawns in enemies[gid]:
            bosses=0
            for count,pool,*hi in spawns:
                require(set(pool[::3])<=roles.keys(),f"缺少守关角色 {gid}")
                flags={kinds[mid]==4 for mid in pool[::3]}
                require(len(flags)==1 and (False in flags or not hi),"首领数量变化")
                if True in flags:
                    bosses+=count
            require(bosses==1,"守关必须有一位首领")
    require(all(ids and set(ids)<=skills for ids in roles.values()),"缺少守关技能")
    for sid,cd,start,reach,frames in tables["守关技能"]:
        require(cd>=0 and start>=0 and reach>0 and frames and all(w>0 and ms>0 and
                all(e in effects for _,e in hits) for w,ms,hits,_ in frames),f"守关技能错误 {sid}")
    buffs={r[0] for r in tables["守关状态"]}
    areas={r[0] for r in tables["守关区域"]}
    for eid,_,damage,_,_,condition,actions in tables["守关效果"]:
        require(not condition or condition in buffs,f"守关效果前置状态缺失 {eid}")
        require(all(hit in (1,4) and crit in (0,6) for _,_,_,hit,crit in damage),f"无效伤害模式 {eid}")
        for tag,key,*_ in actions:
            require(tag in (11,44) or tag in (45,47) and key in buffs or tag==57 and key in areas
                    or tag==30 and key in enemies and all(mid in roles for _,sp in enemies[key]
                    for v in sp for mid in v[1][::3]),f"守关动作缺失 {eid}/{tag}")
    for tab in ("守关状态","守关区域"):
        require(all(tick[-1] in effects for row in tables[tab] for tick in row[-1]),tab+"后续效果缺失")
    for row in tables["地图"]:
        require(row[3] and all(g in enemies for g in row[3]) and row[9] and row[9][0]==0
                and all(type(ms) is int and ms>=0 for ms in row[9]),f"秘境地图 {row[0]} 刷怪配置无效")
    for gid,entries in enemies.items():
        for weight,spawns in entries:
            require(weight>0 and spawns,f"秘境敌群 {gid} 权重无效")
            for spawn in spawns:
                lo,pool,*hi=spawn
                require(lo>0 and (not hi or len(hi)==1 and hi[0]>=lo) and pool and len(pool)%3==0
                        and min(pool[2::3])>0,f"秘境敌群 {gid} 数量或角色权重无效")
    require(len(tables["楼层"])==1040 and len(tables["宝库"])==264 and len(tables["猎物"])==18,"秘境数据不全")
    require(tables["赛季"][0][1]>0,"赛季持续天数无效")
    hours,levels,delay=tables["赛季"][0][-3:]
    require(isinstance(delay,int) and delay>0,"自动挑战倒计时秒数无效")
    require(hours>0,"自动挑战有效小时数无效")
    require(len(levels)==9 and levels==sorted(levels) and levels[0]>=0,"器灵自动分解层数配置无效")
    require(len({r[0] for r in tables["狩猎图鉴"]})==len(tables["狩猎图鉴"])==162,"狩猎绘章映射有误")
    require(all(not {22,27}.intersection(r[2]) for r in tables["特权卡"]),"广告权益不可由特权卡开启")
    require(all(sum(int(r[4]!=0) for r in tables["宝库"][i:i+8])==2 for i in range(0,264,8)),"每周须有两项广告任务")
    (key,points,cap,fee,quality),=tables["魔钥宝箱"]
    require(key==1 and 0<points<=fee<=cap and cap%fee==0,"魔钥宝箱规则错误")
    require(any(r[2]==quality and not r[7] and r[8] for r in tables["秘境器灵"]),"魔钥宝箱可选器灵为空")
    ids={r[0] for r in tables["怪物词缀"]}
    pools={r[0] for r in tables["词缀池"]}
    require(all(r[-1] in pools for r in tables["房间战斗"]),"房间词缀池缺失")
    for _,groups in tables["词缀池"]:
        for kind,n,pairs in groups:
            require(kind in (2,3,4) and 0<n<=len(set(pairs[1::2])) and len(pairs)%2==0
                    and set(pairs[1::2])<=ids and min(pairs[::2])>0,"词缀组或权重错误")
    def val(v):
        if isinstance(v,list):
            return "{"+",".join(map(val,v))+"}"
        return json.dumps(v,ensure_ascii=False)
    lines=["-- 由 gen_hero_rift.py 从 "+BOOK.name+" 导出，禁止手改。","local config={}"]
    for key,(tab,fields) in zip(KEYS,SCHEMA.items(),strict=True):
        rows=[]
        for row in tables[tab]:
            require(len(row)==len(fields.split()) and row[0]>0,tab+str(row[0]))
            rows.append([val(v) for v in row])
        if len(rows)>=8:
            lines.append("do")
            lines.extend(compact_rows(fields.split(),rows))
            lines.extend(["config."+key+"=rows","end"])
        else:
            lines.append("config."+key+"={")
            for row in rows:
                lines.append("["+row[0]+"]={"+",".join(k+"="+v for k,v in zip(fields.split(),row))+"},")
            lines.append("}")
    lines.append("config.naturalPerfect={")
    for k,n in sorted(natural_perfect(tables).items()):
        lines.append(f"[{k}]={n:.14g},")
    return "\n".join(lines+["}","return config",""])


if __name__=="__main__":
    generate(BOOK, OUT, SCHEMA, ARRAYS, TEXT, snapshot, render)
