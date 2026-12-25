"""天命等级行色、品质字色和征战常驻装备特效。"""
import gzip
import json
import re
from hero_workbook import ROOT, generate, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-世界等级展示_HeroWorldView.xlsx"
OUTPUT = ROOT / "scripts/hero_world_view_config.lua"
SCHEMA = {"品质":"id quality worldLevelBg iconFx", "颜色":"key fill tail textColor textSideColor", "充能":"limit reduceMinutes recoverMinutes"}
TEXT = set("key worldLevelBg fill tail textColor textSideColor".split())
# 对照 commonModule 的 world_quality 分组左右色，运行时由封神控件绘制。
TONES = dict(zip([*range(10), *range(10,101,5)], """
949494 cbcbcb 2e79cc 7a34c7 d5bf42 c76604 ae211f dd4ed7-b13ead fff1bf-ffc57f a7ebf1-b5b1e9
c9e4ff-daa1df 72ecf3-7fa2f9 ffbeec-a889ff f0f7c1-e8ca87 fcecad-f29f96 ffa184-f84d4d
ff8294-e7487c ffca79-ffaa36 9debff-b4b1ff 46d5ff-c587ff 45ffc8-2bb3ff fd8aff-ae65ff
fff690-ffc258 ffbc6c-f87957 fd8960-e43d3d ff72dd-f440b2 fde3ac-fbba80 d9aeff-8588ff 8eddef-e3a7ff
""".split(), strict=True))
FX = {"":0, **{"efx_main_zhuyedaoju_"+name:i for i,name in enumerate(("chuji","zhongji","15","25","35"),1)}}


def snapshot(resources):
    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf8") as f:
            return json.load(f)
    base, patch = read("realm-base")["lib"], read("realm-patch")["data"]
    table = base["uIEquipQuality"]
    fields = {c["k"]:c["s"] for c in table["key"]}
    mapping = {}
    colors = {}
    for r in table["data"] + patch.get("uIEquipQuality", []):
        q, key = r[fields["quality"]], r[fields["worldLevelBg"]]
        if q in mapping:
            continue
        mapping[q] = [q+1, q, key, FX[r[fields["iconSpine"]]]]
        tone = TONES[int(key.rsplit("_",1)[1])].split("-")
        row = [key, "#"+tone[0], "#"+tone[-1], r[fields["textColor"]], r[fields["textSideColor"]]]
        require(colors.setdefault(key, row) == row, f"{key} 同组字色冲突")
    settings = {**base["tGlobalConfig"]["data"], **patch.get("tGlobalConfig", {})}
    keys = ("BlessinglevelChargingTimes", "WorldLevelADSpeedUpTime", "WorldLevelADSpeedUpCD")
    return {"品质":list(mapping.values()), "颜色":list(colors.values()),
            "充能":[[int(settings[k]) for k in keys]]}


def render(tables):
    def rgba(code):
        require(re.fullmatch("#[0-9A-Fa-f]{6}",code),code)
        return list(bytes.fromhex(code[1:]))+[255]
    colors = {key:dict(fill=rgba(fill),tail=rgba(tail),text=rgba(text),outline=rgba(edge))
              for key,fill,tail,text,edge in tables["颜色"]}
    mapping, fx = {}, {}
    for i,q,key,effect in tables["品质"]:
        require(i==q+1 and key in colors and effect in FX.values(),q)
        mapping[q]=key
        if effect:
            fx[q]=effect
    (limit, reduce, recover), = tables["充能"]
    require(sorted(mapping)==list(range(105)) and min(limit, reduce, recover)>0,"世界等级展示配置不完整")
    return "-- 由 gen_hero_world_view.py 从 "+BOOK.name+" 导出，禁止手改。\nreturn "+to_lua(
        dict(limit=limit,reduceMinutes=reduce,recoverMinutes=recover,backgrounds=mapping,colors=colors,iconFx=fx))+"\n"


if __name__ == "__main__":
    generate(BOOK,OUTPUT,SCHEMA,set(),TEXT,snapshot,render)
