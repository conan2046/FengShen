"""封神道具美术表，负责物品展示、图集坐标和打包清单。保留源物品编号及经济表。"""
import json
import home_atlases
from hero_workbook import ROOT, require, generate

BOOK = ROOT / 'Luban/Datas/func/R-道具美术_HeroItemArt.xlsx'
OUT = ROOT / 'scripts/hero_item_art_config.lua'
ATLAS = ROOT / 'assets/image/ui_atlases/hero_rewards.json'
SCHEMA = {'物品': 'id nameCN art definitionCN sourceName note', '美术': 'art sourceKey width height batch cell note'}
TEXTS = {'nameCN','definitionCN','note','sourceKey','sourceName'}
ART_DIR = ROOT / 'Outputs/GeneratedImages/道具图标_装备风格_v1'
ARENA_PARTS = {400100: '镇邪杵、八卦袍、束妖带', 400101: '照心璎、护心符、降魔戒', 400102: '镇岳肩、缚魔手、逐日履',
               400103: '璇光冠、踏云胫、定风腕'}


def stone_text(item):
    return f'封神擂台周榜前50名可得。用于铸造和升星护法金身的{ARENA_PARTS[item]}。'


def render(tables):
    arts = tables['美术']
    rows = tables['物品']
    require(len(arts)==463 and len(rows)==891, '道具或美术缺行')
    require({a[0] for a in arts} == set(range(1,464)), '帧编号不连续')
    require(len({(b,c) for _,_,_,_,b,c,_ in arts})==len(arts), '重复使用原画')
    used = {row[2] for row in rows}
    # 旧铜钱帧 12 留在图集，金锭使用已有的元宝帧，其他物品的帧号不变。
    require(used == set(range(1,464)) - {12,16}, '道具图标绑定不完整')
    require(next(row[2] for row in rows if row[0]==105)==445, '金锭图标错误')
    frames, plan = {}, []
    width = 2560
    x = y = line = 0
    for n, _, w, h, batch, cell, _ in sorted(arts,key=lambda a:(-a[3],a[0])):
        require(0 <= batch <= 8 and 1 <= cell <= (16 if batch==0 else 64), '原画格位越界')
        require(0 < w <= 256 and 0 < h <= 256, '道具尺寸异常')
        if x+4+w>width:
            x, y, line = 0, y+line, 0
        dims = {'w':w,'h':h}
        frames[f'item_{n}'] = dict(frame=dict(x=x+2,y=y+2,**dims), rotated=False, trimmed=False,
            spriteSourceSize=dict(x=0,y=0,**dims),sourceSize=dims)
        plan.append((x+2,y+2,w,h,batch,cell))
        x+=4+w
        line=max(line,h+4)
    height=y+line
    require(height <= 4096, '超出单页图集')
    meta = dict(image='hero_rewards.png',size=dict(w=width,h=height),scale='1')
    ART_DIR.mkdir(parents=True, exist_ok=True)
    from hero_single_job import GIFT_TEXT, excluded_items
    excluded = excluded_items()
    keep = {f'item_{row[2]}' for row in rows if row[0] not in excluded} | {'item_12', 'item_16'}
    outputs=home_atlases.outputs(ATLAS,{k:v for k,v in frames.items() if k in keep},meta)
    body = ['-- 由 gen_hero_item_art.py 从 R-道具美术_HeroItemArt.xlsx 生成，禁止手改。','return {']
    for i,name,art,desc,_,_ in sorted(rows):
        require(name and 0 < art <= 463 and art!=16, f'道具绑定错误 {i}')
        if i in excluded:
            continue
        name, desc = GIFT_TEXT.get(i, (name, desc))
        fields=f'nameCN={json.dumps(name,ensure_ascii=False)},icon={art}'
        if desc:
            fields+=',desc='+json.dumps(desc,ensure_ascii=False)
        body.append(f'[{i}]={{{fields}}},')
    outputs[OUT]='\n'.join(body)+'\n}\n'
    outputs[ART_DIR/'packing.tsv']=''.join('\t'.join(map(str,r))+'\n' for r in [(width,height),*plan])
    return outputs


SHOP_DESCRIPTIONS = {
    141: "已下架。角色昵称跟随平台账号，无法使用更名简修改。",
    298: "第20天起可用1把金钥开启，随机获得悟道晶、灵宝残片等奖励。",
    311: "使用1把金钥开启，随机获得悟道晶、灵宝残片等奖励。",
    282: "第20天起可用1把金钥开启，随机获得金锭、云游录、灵宝残片等奖励。",
    294: "使用1把金钥开启，随机获得金锭、云游录、灵宝残片等奖励。",
    1924: "第9天起可用1把金钥开启，随机获得金锭、仙侍精魄、开宝锤等奖励。",
    2007009: "第49天起可用1把金钥开启，随机获得金锭、元气晶、回元葫芦等奖励。",
}


def snapshot(path):
    # 初次导入来自已审核的原创美术清单。重建时不依赖竞品的图片。
    data = json.loads((path/'item-art.json').read_text(encoding='utf-8'))
    for row in data['物品']:
        if row[0] in SHOP_DESCRIPTIONS:
            row[3] = SHOP_DESCRIPTIONS[row[0]]
        if row[0] in ARENA_PARTS:
            row[3] = stone_text(row[0])
        if row[0]==316:
            row[3]="已停用的同心钱。"
        elif row[0]==2029:
            row[1],row[3]="已下架道具","此道具已下架。"
        if row[0]==105:
            row[2]=445
        for i in (1,3):
            if row[i]:
                row[i]=row[i].replace("铜钱","金锭").replace("昆仑灵晶","灵晶").replace("混沌石","封神石")
    return data


if __name__=='__main__':
    generate(BOOK,OUT,SCHEMA,set(),TEXTS,snapshot,render)
