"""职业二神通符文。按原表逐行校验共用成长曲线，掉落保留职业池顺序。"""
import gzip
import json
import re
from hero_workbook import ROOT, generate, require

BOOK=ROOT/"Luban/Datas/func/R-神通符文_HeroRune.xlsx"
OUT=ROOT/"scripts/hero_rune_config.lua"
SCHEMA={"召唤":"id normal minorAt minor majorAt major free adTime limit single ten hundred coin odds",
        "权重":"id cards","神通":"id cdStart radius","符文":"id parent nameCN icon unlock",
        "品质":"id rune grade card count itemQuality fragment limit base attrs fee restore cd start args definitionCN",
        "升级":"id cost base","飞升":"id cost base","飞升效果":"id levels",
        "战斗分支":"id routes","战斗动作":"id duration strikes center",
        "战斗伤害":"id kind scale element hit crit","战斗判定":"id chance mode lucky",
        "持续效果":"id period times radius effect","神将":"id basic restore baseActions variants",
        "敌方减益":"id buff duration layers energyRe hurtAdd bodyScale transition",
        "敌方回能":"id skill groupId restore fee"}
ARRAYS=set("single ten hundred coin odds cards attrs args levels routes strikes baseActions variants".split())
# 每行按精良、稀有、史诗、传奇排列。显示文本与源效果独立维护，导入时核对数值。
RUNES={
    1011:("力劈华山",1,
          "金光斩伤害提高10%。","出剑时有20%概率腾空斩落，造成重击。",
          "施展金光斩额外回复2点灵韵。","重剑斩落时额外回复10点灵韵，使敌人急速降低30%。"),
    1012:("金莲护体",17,
          "金光斩暴击率提高10%。","金光斩暴击时，金莲化盾，可吸收最大生命值5%的伤害，持续6秒。",
          "自身暴击率提高5%。","金莲护盾的吸收量提高至最大生命值的10%。"),
    1021:("分光化影",2,
          "狂锋诀伤害提高30%。","催动狂锋诀时，有30%概率分出剑影，追加一击。",
          "自身附伤概率提高15%。","剑影追击的概率提高至60%。"),
    1022:("御风行剑",12,
          "狂锋诀的神通急速提高10%。","御风运剑，狂锋最多可叠加7层。",
          "施展狂锋诀额外回复1点灵韵。","狂锋上限提高至8层，每层急速加成提高至5%。"),
    1031:("透骨剑气",3,
          "自身物理伤害提高5%。","断脉斩的剑气穿透筋骨，命中时施加2层易伤，持续5秒。",
          "自身持续伤害提高10%。","断脉斩的创伤伤害提高至攻击力的200%。"),
    1032:("玉露回春",27,
          "断脉斩的神通急速提高10%。","每次施展断脉斩并命中时，有20%概率引玉露疗伤，回复已损失生命值的20%。",
          "自身受到的治疗效果提高25%。","玉露降下的概率提高至30%，回复量提高至已损失生命值的40%。"),
    1041:("三昧真火",22,
          "番天印伤害提高10%。","番天印落处燃起真火，对印心的敌人额外造成攻击力300%的火系伤害。",
          "番天印暴击率提高10%。","印心真火改为冲天火柱，造成一次攻击力600%的火系伤害，并附加攻击力30%的点燃。"),
    1042:("玄冥寒印",8,
          "番天印消耗的灵韵减少8点。","寒气凝于印底，番天印伤害提高至攻击力的350%，命中附加1层冻伤，持续5秒。",
          "自身附伤概率提高10%。","落印时立即引发一次满层冻伤，随后再施加1层冻伤与寒冷。"),
    1043:("五雷正法",28,
          "自身附伤概率提高10%。","祭出番天印后，有40%概率引雷入体，回复30点灵韵。",
          "番天印暴击率提高10%。","落印时有30%概率引天雷劈向随机敌人，造成3次攻击力120%的范围雷系伤害。番天印暴击时再引一道天雷。"),
    1051:("玉清神雷",28,
          "回天剑舞暴击率提高10%。","飞剑每次命中有30%概率引神雷落在附近随机敌人身上，造成攻击力30%的范围雷系伤害。",
          "自身附加伤害提高45%。","每道神雷造成攻击力65%的雷伤，附加1层易伤，持续5秒。命中时另判定一次30%概率落雷。"),
    1052:("离火旋风",24,
          "回天剑舞消耗的灵韵减少6点。","万剑归一，回天剑舞改为只斩一剑，造成攻击力360%的物理伤害。",
          "回天剑舞暴击率提高20%。","回天剑舞暴击时有50%概率卷起离火旋风，追敌2秒。自身受击时也有3%概率卷起旋风。"),
    1053:("地涌金锥",13,
          "自身荆棘概率提高15%。","回天剑舞多耗15点灵韵，时长与出剑次数翻倍。舞剑时每次受击回复3点灵韵，荆棘概率提高20%，荆棘伤害提高30%。",
          "自身荆棘伤害提高45%。","每次旋身有15%概率在随机敌人脚下唤出金锥，击飞周围敌人，造成100%的荆棘伤害。"),
    1061:("赤焰焚脉",22,
          "截脉式暴击率提高10%。","出剑时有30%概率化出火剑，造成火系伤害。敌人若有创伤，另附攻击力50%的点燃。",
          "自身持续伤害提高20%。","截脉式暴击时再施加一次等量创伤。火剑化为赤焰剑，触发概率提高至60%，点燃时一并施加剧痛。"),
    1062:("九霄雷剑",28,
          "截脉式直接伤害提高200%。","出剑时有30%概率化出雷剑，造成雷系伤害。此击暴击率提高40%，暴击伤害提高100%。",
          "截脉式暴击伤害提高100%。","雷剑引动九霄雷霆，触发概率提高至60%。每次触发使自身持续伤害提高20%，截脉式直接伤害提高200%，持续30秒，最多5层。"),
    1063:("玄阴蚀骨",3,
          "自身持续伤害提高20%。","有30%概率凝出玄阴剑，命中后自身急速提高50%，持续6秒。",
          "自身附伤概率提高10%。","玄阴剑添蚀骨之力，触发概率提高至60%。击中已有创伤的敌人时，另施加腐溃，持续6秒。"),
    1071:("夔牛战鼓",11,
          "破阵突基础冷却缩短2秒。","破阵时夔鼓震响，回复20点灵韵，免疫控制2秒。",
          "自身灵韵恢复提高10%。","夔鼓回复的灵韵提高至40点，免控延长至4秒。"),
    1072:("纵地金光",7,
          "破阵突伤害提高50%。","化金光突阵，自身急速提高30%，伤害强化提高30%，持续3秒。",
          "自身最终伤害提高5%。","金光加持延长至5秒。"),
    1081:("踏罡护身",23,
          "自身最终减伤提高5%。","踏云落地时罡气护身，格挡率提高15%，格挡值提高50%，并免疫控制，持续3秒。",
          "自身格挡值提高20%。","护身罡气的格挡率加成提高至30%，格挡值加成提高至200%。"),
    1082:("昆仑压顶",9,
          "踏云击基础冷却缩短2秒。","踏云落地时有50%概率改为山岳重击，使敌人急速降低30%，伤害弱化25%，持续5秒。",
          "自身最终伤害提高5%。","借山势重击并降低敌人急速的概率提高至100%。"),
    1091:("两仪归元",34,
          "自身护盾强度提高5%。","玄罡罩消散时，两仪流转，有50%概率重新凝成等量护盾。",
          "自身最终减伤提高5%。","玄罡罩吸收量提高至最大生命值的45%，重新凝盾的概率提高至100%。"),
    1092:("霞光护体",23,
          "玄罡罩基础冷却缩短4秒。","玄罡罩散去后留下一缕霞光，自身伤害减免提高20%，持续6秒。",
          "自身护盾强度提高10%。","霞光的伤害减免加成提高至35%。"),
    1101:("震岳摄魂",21,
          "自身闪避率提高5%。","地脉震荡，震地诀的眩晕延长0.5秒。",
          "自身最终减伤提高5%。","震地诀的眩晕再延长0.5秒，震荡范围扩大25%。"),
    1102:("地脉通玄",6,
          "震地诀基础冷却缩短2秒。","每震中1名敌人，终极神通冷却缩短0.5秒，最多缩短3秒。命中的敌人获得10层易伤，持续5秒。",
          "自身最终伤害提高5%。","每命中一人改为缩短1秒冷却，最多缩短6秒。易伤提高至20层。"),
    1111:("杏黄破阵",37,
          "振军令基础冷却缩短3秒。","祭起杏黄旗，振军令生效时击中恢复提高20%。起旗时对周围敌人施加10层易伤，持续5秒。",
          "自身击中恢复提高50%。","杏黄旗的击中恢复加成提高至40%，易伤提高至20层。"),
    1112:("风火扬威",24,
          "自身暴击率提高5%。","振军令生效期间，风火随身，眩晕抗性提高100%，减速抗性提高50%。",
          "自身最终伤害提高5%。","振军令延长至10秒。发令时脚踏风火，移速提高100%，加成在4秒内逐渐消退。"),
    1121:("三花聚顶",17,
          "自身灵韵恢复提高5%。","聚元令生效期间，三花聚顶，每次施展神通返还所耗灵韵的20%。",
          "自身最终伤害提高5%。","三花聚顶返还的灵韵提高至消耗量的40%。"),
    1122:("缚灵法印",37,
          "聚元令基础冷却缩短3秒。","发出聚元令时结印缚灵，使周围敌人虚弱4秒。",
          "自身最终减伤提高5%。","缚灵法印的虚弱延长至8秒。"),
    1131:("巨灵开道",14,
          "自身最终伤害提高5%。","神将继承主角战斗属性的比例提高至100%。",
          "自身最终减伤提高5%。","召请巨灵神横扫开道，另有1名神将随行助战。"),
    1132:("雷部天将",28,
          "自身暴击率提高5%。","神将暴击时，有50%概率为主角回复3点灵韵，并使其终极神通剩余冷却缩短0.5秒。",
          "自身暴击伤害提高20%。","召请雷震子振翼引雷。雷震子暴击时，有50%概率为主角回复5点灵韵，并使其终极神通剩余冷却缩短1秒。"),
    1133:("托塔护法",10,
          "自身护盾强度提高5%。","请神将时，为全体在场友军施加护盾，盾量为各自最大生命值的15%，持续至盾破。",
          "请神将基础冷却缩短10秒。","召请托塔天王，以玲珑塔为全体在场友军施加护盾，盾量为各自最大生命值的30%，持续至盾破。"),
    1141:("不动金身",14,
          "自身格挡率提高15%。","法身显化期间，每次施展神通，闪避率提高1.2%，格挡率提高2.5%，最多叠加10层。",
          "自身格挡值提高50%。","金身每层加成提高至闪避率2.5%、格挡率5%。"),
    1142:("擎天法相",8,
          "自身灵韵恢复提高5%。","法身每次造成伤害，身形增大2%，最终伤害提高2.5%，最多叠加10层。暴击时额外叠一层。",
          "自身最终伤害提高5%。","每层法相使身形增大4%，最终伤害提高5%。"),
    1143:("紫气冲霄",24,
          "自身暴击率提高5%。","显化冲霄法身，身形增大10%，暴击率提高25%，暴击伤害提高80%，伤害减免提高25%。",
          "自身暴击伤害提高20%。","冲霄法身延长至18秒。"),
    1151:("地火剑罡",22,
          "三才剑阵伤害提高50%。","剑阵命中后留下地火印，持续5秒。受印者每次受击有20%概率引爆剑罡，对周围造成攻击力200%的物理伤害。",
          "自身暴击率提高5%。","地火印引爆概率提高至30%，受暴击时再提高20%，伤害提高至攻击力的500%。"),
    1152:("剑气封脉",3,
          "三才剑阵基础冷却缩短2秒。","三才剑阵以剑气封脉，命中时额外施加50%重伤，持续5秒。",
          "自身持续伤害提高10%。","封脉造成的重伤提高至100%。"),
    1153:("青莲续命",17,
          "自身击中恢复提高25%。","三才剑阵以青莲疗伤替代创伤。命中时，自身每秒恢复提高5%，持续5秒。",
          "自身最终减伤提高5%。","青莲的每秒恢复加成提高至10%。")
}
def battle_tables(w,war,out):
    def index(k):return {a[0]:a for a in w[k]["data"]}
    act,eff,buff,area=map(index,["gSkillAction","gSkillEffect","gSkillBuff","gSkillContinue"])
    ids=set()
    for v in RUNES:
        for q in range(1,5):
            routes=[[a[0],a[2]] for a in war[v,q][22]]
            require(sum(x for x,_ in routes)==100,"符文动作权重")
            out["战斗分支"].append([v*10+q,routes])
            ids.update(a for _,a in routes)
    damage={411,104141,106111,106142,106143,108211,108241,115112,115142}
    for aid in sorted(ids):
        a=act[aid]
        strikes,center=[],0
        for ms,point,target,pairs,filters,weight in a[14]:
            for eid in pairs[1::2]:
                e=eff[eid]
                if not any(x[0]==3 for x in e[14]):continue
                ref=a[12][target]
                radius=ref[5][-1]
                damage.add(eid)
                if eid in (104110,104140):center=radius
                else:strikes.append([ms,eid,radius])
        out["战斗动作"].append([aid,a[3],strikes,center])
    for key in (104341,105110,105111,105240,105340,106300):
        c=area[key]
        trig=c[17][0]
        eid=trig[6][0]
        damage.add(eid)
        out["持续效果"].append([key,trig[1],trig[2],c[11][-1],eid])
    for eid in sorted(damage):
        e=eff[eid]
        h=next(x for x in e[14] if x[0] in (3,4,5,6))
        require(h[2][:3]==[0,0,0] and e[12][0] in (1,4) and e[13][0] in (0,6),str(eid))
        out["战斗伤害"].append([eid,h[0],h[2][3],h[3],e[12][0],e[13][0]])
    for eid in (103210,103240,104319,104340,105110,105140,105240,105340,109111,109141):
        f=eff[eid][10][0]
        out["战斗判定"].append([eid,*f[1:4]])
    for bid in (10521,11320,11321,11510,11511):
        for i,f in enumerate(x for x in buff[bid][14] if x[0]==1):
            out["战斗判定"].append([bid if i==0 else -bid,*f[1:4]])
    require([x[1] for x in eff[108210][14]]==[50,50] and [x[1] for x in eff[108240][14]]==[0,100],"落地权重")
    require(buff[11330][18][5][-1]==1500 and buff[11331][18][5][-1]==3000,"神将盾量")
    for eid in (105241,112210,112240):
        bid,= [a[2] for a in eff[eid][14] if a[0]==45]
        row=buff[bid]
        attrs={a[0]:a[1][3] for a in row[21]}
        require(set(attrs)==({95} if eid==105241 else {132,46}),"敌方减益属性")
        out["敌方减益"].append([eid,bid,row[9][0],row[17][1],attrs.get(95,0),
                             attrs.get(132,0),attrs.get(46,0),w["warConfig"]["data"]["bodyScalePlayTime"]])

def snapshot(resources):
    def load(n):
        with gzip.open(resources/f"OfflineConfig/{n}.bin") as f:return json.load(f)
    b,p,w=load("realm-base")["lib"],load("realm-patch")["data"],load("war-config")["lib"]
    def rows(k):return b[k]["data"]+p.get(k,[])
    def keyed(k):return {a[0]:a for a in rows(k)}
    out={k:[] for k in SCHEMA}
    pool=keyed("skillCardPool")[1]
    require(pool[10]==10 and pool[12]==100,"连抽")
    out["召唤"]=[pool[:10]+[pool[11],pool[13],pool[14],pool[15]]]
    d=load("drop-base")["lib"]["warFalling"]
    # 快捷购卷和坊市共用单价，校验商店、开放条件与实发物品。
    shop,gates=keyed("tGShop")[8],keyed("OpenFeat")
    require(shop[5:7]==pool[14] and shop[8:10]==[0,0],"坊市符卷单价或限购")
    require(gates[32][4][0][0]==23 and gates[32][4][0][1]<=gates[5][4][0][1],"坊市开放晚于符文")
    fixed=next(v["s"] for v in d["key"] if v["k"]=="commonFixedFalling")
    falling={a[0]:a for a in d["data"]+load("drop-patch")["data"].get("warFalling",[])}
    require(falling[shop[3]][fixed]==[[0,*pool[9],0,0]],"坊市每份应发一张唤法符卷")
    f=next(v["s"] for v in d["key"] if v["k"]=="randomFalling")
    drops={i:a[f] for i,a in falling.items()}
    for i in (pool[1],pool[3],pool[5]):
        require(all(a[0]==0 and a[1]>0 and a[3:]==[1,0,0] for a in drops[i]),"召唤组")
        out["权重"].append([i,[[a[2],a[1]] for a in drops[i]]])
    war={(a[0],a[1]):a for a in w["gSkill"]["data"]}
    battle_tables(w,war,out)
    props=keyed("gRoleProp")
    for unit in keyed("role").values():
        prop=props.get(unit[12])
        if not prop or not any(at[0]==94 and at[1]>0 for at in prop[1]):continue
        skills=[war[key[0],key[1]] for key in unit[14] if (key[0],key[1]) in war]
        restores=[a for a in skills if a[13]>0]
        if not restores:continue
        basic,=restores
        out["敌方回能"].append([unit[0],basic[0],basic[2],basic[13],max(a[12] for a in skills)])
    effects={e[0]:e for e in w["gSkillEffect"]["data"]}
    for model,add in [(10,0),(11,113141),(12,113241),(13,113341)]:
        unit=keyed("role")[model]
        basic=unit[14][0][0]
        spec=war[basic,1]
        require(unit[12]==10 and len(unit[14])==1 and basic in (101,102,103),"神将角色")
        choices=[v[3] for v in effects[add][14] if v[0]==16 and v[1]==100 and v[4]==4] if add else []
        require(len(choices)==(3 if add else 0),"神将技能组")
        out["神将"].append([model,basic,spec[13],[[x[0],x[2]] for x in spec[22]],choices])
    names={a[0]:a[1] for a in rows("languageText")}
    items,frags=keyed("tItem"),keyed("itemFragment")
    models=[a for a in rows("sKillModel") if a[:2]==[2,0]]
    for m in models:
        for sid,lv,_,vs,gates in m[4]:
            s=war[sid,1]
            out["神通"].append([sid,s[15],s[24][1]])
            for v,g in zip(vs,gates,strict=True):
                out["符文"].append([v,sid,*RUNES[v][:2],max(lv,g,m[3])])
    def base(attrs):
        n=attrs[0][2]
        require(attrs==[[i,0,n,0,0] for i in (4,5,6)],"符文三维")
        return n
    for v,q,_,_,_,_,(card,cost),limit,_,a,extra in rows("skillVariantQualityUp"):
        if v not in RUNES:continue
        s=war[v,q]
        require(items[card][4]==v and items[card][2]==6,"符文物品")
        frag=0
        if q<4:
            item,frag=frags[card][1]
            require(item==v,"碎片")
        text=re.sub(r"<[^>]*>|#","",names[s[5]]).replace("\n","")
        # 原说明把冲霄法身的实际增益写在二级提示内。
        if v==1143 and q==2:text=names["狂暴效果·冲天#"]
        for i,arg in enumerate(s[6]):
            require(arg[:3]==[0,0,0],"符文参数")
            text=text.replace("{"+str(i)+"}",f"{arg[3]/100:g}%" if arg[4] else f"{arg[3]/10000:g}")
        require("{" not in text,"描述参数缺失")
        effect=RUNES[v][q+1]
        def amounts(s):return re.findall(r"\d+(?:\.\d+)?%?",s)
        # 原说明有误的三条百分比以 atr2 实际生效值核验，保留原表的属性目标。
        if q==1 and v in (1022,1032,1141,1051):
            require(extra[0][0]=={1022:25,1032:25,1141:72,1051:26}[v]
                    and amounts(effect)==[f"{extra[0][1]/100:g}%"],"品质首条与结算不符")
        elif (v,q)==(1133,2):
            require(amounts(effect)==["15%"],"护盾按实际 Buff 11330")
        else:
            require(amounts(text)==amounts(effect),f"符文 {v}/{q} {amounts(text)} 与 {amounts(effect)} 不符")
        text=effect
        out["品质"].append([v*10+q,v,q,card,cost,items[card][7],frag,limit,base(a),extra,*s[12:16],[i[3] for i in s[6]],text])
    for k,name in [("sKillVariants","升级"),("skillVariantAscendLevel","飞升")]:
        curve,bonus={},{}
        for a in rows(k):
            v=a[0]
            if v not in RUNES:continue
            lv=a[1] if name=="升级" else a[2]
            require(a[3][0]==(v if name=="升级" else v*10+4),name)
            value=[lv,a[3][1],base(a[4])]
            require(curve.setdefault(lv,value)==value,name+"曲线差异")
            if name=="飞升":bonus.setdefault(v,{})[lv]=a[5]
        out[name]=[curve[i] for i in sorted(curve)]
        for v,data in bonus.items():out["飞升效果"].append([v,[data[i] for i in range(1,101)]])
    return out

def render(t):
    def lua(x):
        if isinstance(x,list):return "{"+",".join(map(lua,x))+"}"
        return json.dumps(x,ensure_ascii=False)
    lines=["-- 由 R-神通符文_HeroRune.xlsx 生成。","return {"]
    for k,field,n in zip(SCHEMA,["pool","drops","skills","runes","tiers","level","ascend","bonus",
                                "routes","actions","damage","checks","zones","allies","debuffs","energyRoles"],
                         [1,3,15,36,144,300,100,36,144,103,72,16,6,4,3,50],strict=True):
        require(len(t[k])==n,k)
        lines.append(field+"={")
        for row in t[k]:
            values=",".join(a+"="+lua(v) for a,v in zip(SCHEMA[k].split(),row,strict=True))
            lines.append((values if k=="召唤" else f"[{row[0]}]={{"+values+"}")+",")
        lines.append("},")
    require(t["召唤"][0][7]>=0,"视频次数")
    tiers={a[3]:a for a in t["品质"]}
    for i,group in t["权重"]:
        require(len(group)==len(set(v[0] for v in group)) and all(card in tiers and weight>0 for card,weight in group),"掉落")
    return "\n".join(lines+["}",""])

if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"nameCN","definitionCN"},snapshot,render)
