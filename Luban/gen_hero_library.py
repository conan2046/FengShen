"""藏经楼。仅首次建表从合并配置提取数值，日常从正式工作簿导出。"""
import gzip
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-藏经楼_HeroLibrary.xlsx"
OUT = ROOT / "scripts/hero_library_config.lua"
SCHEMA = {
    "规则": "id openNow tasks mirror cap seconds adLimit adAmount days scrollDay scrollTasks tokenSage tokenCount",
    "书格": "id kind weight cost awards",
    "神像": "id weight width height steps awards",
    "仙师": "id name quality unlock gifts attrs passive special maxLevel",
    "好感": "id cost passiveLevel awards",
    "生平": "id name story",
    "赐福": "id name group"
}
ARRAYS = set("awards steps unlock gifts attrs passive special".split())
NAMES = """姜子牙 太乙真人 云中子 黄飞虎 雷震子 龙吉公主 道行天尊 南极仙翁 赤精子
玉鼎真人 广成子 文殊广法天尊 普贤真人 慈航道人 清虚道德真君 黄龙真人 灵宝大法师 惧留孙
哪吒 杨戬 金吒 木吒 李靖 韦护 土行孙 邓婵玉 杨任
黄天化 黄天禄 黄天爵 黄天祥 武吉 龙须虎 韩毒龙 薛恶虎 杨森
赵公明 云霄 琼霄 碧霄 金灵圣母 无当圣母 龟灵圣母 多宝道人 孔宣
闻仲 余元 余化 张奎 高兰英 魔礼青 魔礼红 魔礼海 魔礼寿
赵江 秦完 董全 袁角 白礼 金光圣母 姚宾 王变 孙江 张绍
陆压道人 燃灯道人 玄都大法师 太上老君""".split()

# 封神人物本地文本，按仙师 ID 排列，分行处对应弹窗两行。
STORIES = """子牙在渭水垂钓，等来访贤的周文王。|他随后辅佐武王东征，执掌封神榜。
乾元山金光洞中，太乙真人收哪吒为徒。|他取莲花与荷叶，为弟子重塑肉身。
云中子从终南山望见朝歌妖气。|他削松为剑，入宫劝纣王悬剑除妖。
黄飞虎曾为商朝镇国武成王。|他骑五色神牛，携一家老小闯过五关。
雷震子幼时由文王从燕山拾得。|学艺归来，他张开风雷双翼救父出关。
龙吉公主在凤凰山青鸾斗阙修行。|她持四海瓶下山，助周军收伏洪锦。
道行天尊居金庭山玉屋洞。|韦护、韩毒龙和薛恶虎皆出其门。
南极仙翁常伴元始天尊左右。|姜子牙初下昆仑时，曾得他殷切叮嘱。
赤精子把阴阳镜交给弟子殷洪。|师徒日后阵前相见，镜光却照向师门。
玉鼎真人在玉泉山金霞洞传道。|弟子杨戬学成下山，屡以变化破敌。
广成子执番天印，曾收殷郊为徒。|他三入碧游宫，引出两教一场风波。
文殊广法天尊在五龙山传授金吒道术。|临行前，他把遁龙桩交给弟子。
普贤真人居九宫山白鹤洞。|木吒随他修行，带吴钩双剑下山助周。
慈航道人在普陀山落伽洞修道。|破十绝阵时，他以清净琉璃瓶收敌。
清虚道德真君在青峰山修道。|他救下杨任，也教黄天化骑玉麒麟。
黄龙真人常驾鹤往来于麻姑洞。|每逢西岐有难，他便赶来与同门会合。
灵宝大法师在崆峒山元阳洞修行。|他奉师命下山，与同门共赴万仙阵。
惧留孙在夹龙山传授地行术。|他用捆仙绳收徒土行孙，也曾亲自擒徒。
哪吒生于陈塘关，拜太乙真人为师。|重获莲花身后，他踏风火轮驰援西岐。
杨戬师从玉鼎真人，精通八九玄功。|他携哮天犬闯入敌营，探得不少军情。
金吒是李靖长子，在五龙山学艺。|他奉师命携遁龙桩下山，与两位弟弟会师。
木吒是陈塘关李家的次子。|他手持一对吴钩剑，随兄弟共助周军。
李靖原镇守陈塘关，后归周营。|他得燃灯道人授塔，人称托塔天王。
韦护从金庭山下山时带了一柄降魔杵。|此杵在他手中轻巧，落向敌人却重如山。
土行孙善走地底，曾为邓九公效力。|归周之后，他常借地行术潜入险地。
邓婵玉随父领兵，擅使五光石。|她几番阵前出手，连周营大将也难躲避。
杨任因直谏失去双眼，被清虚道德真君救起。|他眼中生手，掌中生目，能看破地底行踪。
黄天化三岁离家，到青峰山学艺。|父亲闯关遇险时，他骑玉麒麟前来相救。
黄天禄随父黄飞虎出五关，投奔西岐。|从此他与兄弟同在周营征战。
黄天爵是黄飞虎之子，少年便随家西行。|兵荒马乱之际，他一路护送家眷过关。
黄天祥是黄家幼子，年少便能披甲上阵。|西岐两军交锋，他曾持枪连战强敌。
武吉在磻溪砍柴时遇见垂钓的子牙。|这位樵夫后来拜入其门，随军东征。
龙须虎生于北海，能徒手发出飞石。|他拜姜子牙为师，做了周军的奇兵。
韩毒龙在金庭山随道行天尊修行。|西岐缺粮时，他和薛恶虎奉命送粮。
薛恶虎与韩毒龙同出玉屋洞。|十绝阵前，他奉命先入寒冰阵探路。
杨森是九龙岛四圣之一，坐骑为狻猊。|他应闻仲之请出岛，携开天珠迎战周军。
赵公明从峨眉山罗浮洞骑虎下山。|他祭出定海珠，一度令阐教众仙束手无策。
云霄是三仙岛长姐，掌混元金斗。|为兄长赵公明下山，布下九曲黄河阵。
琼霄与两位姐妹同修于三仙岛。|九曲黄河阵中，三人联手困住阐教众仙。
碧霄性情刚烈，听闻兄长遇难便要下山。|她与两位姐姐一同来到西岐阵前。
金灵圣母师从通天教主，闻仲出其门下。|万仙阵中，她乘七香车与众仙交锋。
无当圣母是通天教主门下弟子。|她赴万仙阵助战，在阵破之时脱身而去。
龟灵圣母修行多年，在碧游宫听道。|她曾祭起日月珠，追击前来交锋的对手。
多宝道人奉通天教主之命摆下诛仙阵。|他持剑迎战老子，被风火蒲团卷去。
孔宣镇守金鸡岭，背后有五色神光。|周军兵将与法宝接连被他收入光中。
闻仲是商朝太师，骑墨麒麟，使雌雄双鞭。|他从北海回朝，又领兵西征，战至绝龙岭。
余元在蓬莱岛修道，号一气仙。|听闻弟子余化失利，他骑金睛五云驼出战。
余化曾在汜水关拦截黄家一行。|后来他带着师父所炼的化血神刀再上战场。
张奎镇守渑池县，骑独角乌烟兽。|他也通地行术，曾在地下与土行孙较量。
高兰英与张奎一同守卫渑池。|她祭起太阳神针，专取对手双目。
魔礼青是镇守佳梦关的魔家长兄。|他挥动青云剑，阵前便卷起黑风烈火。
魔礼红是魔家次兄，执混元珍珠伞。|宝伞撑起遮天蔽日，还能收走敌方法宝。
魔礼海背负碧玉琵琶，随兄弟领兵。|四弦拨动，阵中地水火风齐发。
魔礼寿随三位兄长出佳梦关。|他解开囊袋，放出花狐貂冲入敌营。
赵江在金鳌岛修道，掌地烈阵。|阵中上下皆有机关，雷火一动便难脱身。
秦完是金鳌岛十天君之一，掌天绝阵。|他在阵中竖起三幡，挥幡引雷。
董全掌风吼阵，借风火伤人。|破阵之前，周营特意借来定风珠。
袁角在十绝阵中掌寒冰阵。|他摇动旗幡，冰山与冰柱便从上下合拢。
白礼掌烈焰阵，曾应闻仲之邀下山。|阵中三面红旗一动，三道奇火随之升起。
金光圣母在阵中悬起二十一面宝镜。|遮镜之物揭去，金光便从四面射来。
姚宾在落魂阵内设坛，扎草人为引。|姜子牙一度失魂，赤精子为此两度入阵。
王变掌红水阵，阵中藏有三只葫芦。|他将葫芦掷下，红水顷刻漫过阵地。
孙江掌化血阵，阵内暗藏黑砂。|他扬起黑砂，逼得入阵者祭宝护身。
张绍布下红砂阵，守在十绝阵末。|武王、哪吒与雷震子都曾被困在阵中。
陆压道人从西昆仑而来，行踪难测。|他把一卷钉头七箭书交给了姜子牙。
燃灯道人执掌灵鹫山元觉洞。|他主持破十绝阵，又在武夷山得了定海珠。
玄都大法师随老子修道，常侍左右。|两教会战之时，他奉命迎送诸仙。
太上老君骑青牛出关，手执扁拐。|面对诛仙阵，他施展一气化三清之术。""".splitlines()

def extend_levels(levels):
    """封神续表。保留原来的 200 级和已定义的被动上限。"""
    require(len(levels)==200 and levels[-1]==[200,70500,9,[[103,10]]],"好感原表尾行变化")
    step=levels[-1][1]-levels[-2][1]
    require(step==1000 and all(r[1:]==[70500+(r[0]-200)*step,9,[[103,10]]] for r in levels[-40:]),"末段好感变化")
    return levels+[[i,70500+(i-200)*step,9,[[103,10]]] for i in range(201,401)]

def snapshot(folder):
    def read(name):
        return json.loads(gzip.decompress((folder/"OfflineConfig"/f"realm-{name}.bin").read_bytes()))
    base, patch = read("base")["lib"], read("patch")["data"]
    def rows(key):
        return {r[0]:r for r in base[key]["data"]+patch.get(key,[])}.values()
    def unlock(row):
        if row[0] == 6:
            require(row[8] == [40,6], "龙吉公主原始矿工条件变化")
            return [40,16]  # 封神改用灵田总仆役数，初始 10 人，再招募 6 人。
        return row[8]
    g={**base["tGlobalConfig"]["data"],**patch.get("tGlobalConfig",{})}
    require(g["LibraryArea"]=={"row":6,"list":5},"棋盘尺寸")
    rule=[1,0,40,g["LibrarySpiritPointItemId"],g["LibrarySpiritPointMax"],g["LibrarySpiritPointRecoverTime"],
          g["LibraryAdRecoverTimes"],g["LibraryAdRecoverItemNum"]["count"],2,15,279,54,1]
    sizes={1:[1,1],4:[2,2],6:[2,3]}
    return {"规则":[rule],"书格":[[*r[:3],*r[4:6]] for r in rows("tSearchLibrary")],
        "神像":[[*r[:2],*sizes[r[4]],*r[5:7]] for r in rows("tStatueGrid")],
        "仙师":[[r[0],NAMES[r[0]-1],r[3],unlock(r),*r[11:15],r[16]] for r in rows("tNpcList") if not r[10]],
        "好感":extend_levels(sorted(r for r in rows("tNpcLevel") if r[0])),
        "生平":[[i,name,story] for i,(name,story) in enumerate(zip(NAMES,STORIES,strict=True),1)],
        "赐福":[[i,name,group] for i,(name,group) in enumerate(zip(
            ["特等奖","一等奖","二等奖","三等奖"],g["LibrarySlotsAward"],strict=True),1)]}

def lua(v):
    if isinstance(v,list):
        return "{"+",".join(map(lua,v))+"}"
    require(type(v) in (int,str),"非法字段")
    return json.dumps(v,ensure_ascii=False)

def render(data):
    for k,i in [("神像",1),("书格",2)]:
        require(sum(r[i] for r in data[k])==10000,"权重合计")
    for _,_,w,h,steps,awards in data["神像"]:
        require(0<w<5 and 0<h<6 and len(steps)==5,"神像格数和档数")
        for i,(lv,chance) in enumerate(steps):
            require(lv==steps[0][0]+i and lv<=6 and 0<=chance<=10000 and any(a[0]==lv for a in awards),"升阶配置")
    require(all(r[0]==i and r[1]>0 for i,r in enumerate(sorted(data["好感"]),1)),"好感配置")
    require(len(data["好感"])==max(r[-1] for r in data["仙师"])==400,"好感等级未覆盖")
    sage,count=data["规则"][0][-2:]
    require(count>0 and [(r[0],r[3],r[7]) for r in data["仙师"] if r[7][0]==36]==
            [(sage,[21,741,50],[36,1908,1])],"每日红包特权或信物变化")
    out=["-- 由 Luban/gen_hero_library.py 导出，请修改藏经楼源表。","return {"]
    require([(r[0],r[1]) for r in sorted(data["生平"])]==[(r[0],r[1]) for r in sorted(data["仙师"])],"生平与仙师不匹配")
    require(all(len(t.split("|"))==2 and all(0<len(line)<=24 for line in t.split("|")) for _,_,t in data["生平"]),"生平长度")
    require([r[0] for r in sorted(data["赐福"])]==[1,2,3,4],"赐福档位")
    for (sheet,fields),key in zip(SCHEMA.items(),["rules","cards","statues","sages","levels","stories","lottery"],strict=True):
        out.append(key+"={")
        for row in sorted(data[sheet]):
            out.append(f"[{row[0]}]={{"+",".join(k+"="+lua(v) for k,v in zip(fields.split(),row,strict=True))+"},")
        out.append("},")
    return "\n".join(out+["}",""])

if __name__=="__main__":
    generate(BOOK,OUT,SCHEMA,ARRAYS,{"name","story"},snapshot,render)
