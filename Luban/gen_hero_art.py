"""只读来源的索引、部位和尺寸。原项目贴图不参加构建。"""
import gzip
import home_atlases
import json
import plistlib
import re
import openpyxl
from collections import defaultdict
from functools import lru_cache

from hero_workbook import ROOT, MAIN_JOB, generate, read_book, require
from lua_table import compact_lua as to_lua

BOOK = ROOT / "Luban/Datas/func/R-装备美术_HeroArt.xlsx"
OUTPUT = ROOT / "scripts/hero_art_config.lua"
ATLAS = ROOT / "assets/image/ui_atlases/hero_equipment.json"
SCHEMA = {
    "装备": "id slot art",
    "美术": "art slot file width height batch cell",
    "底框": "art quality kind width height cell",
    "品质": "id prefix",
}
SLOTS = "none weapon helmet shoulder chest gloves legs boots bracer belt amulet charm ring".split()


def main_art_id(key):
    # HeroArt 中没有职业列。按 equipConfig.professions 核对的两批旧装和正式武将编号。
    return 90000 <= key <= 90007 or 91001 <= key <= 91007 or 100000 <= key <= 199120


def equipment_colors():
    """返回每档的亮字、深描边和装备格内底。颜色只在导表时读取。"""
    from PIL import Image
    quality = openpyxl.load_workbook(ROOT / "Luban/Datas/base/P-品质_Quality.xlsx", read_only=True)
    try:
        colors = {row[2]: row[4] for row in quality["Quality"].iter_rows(min_row=5, values_only=True)}
    finally:
        quality.close()
    require(all(f"q{q}" in colors for q in range(1, 9)), "缺少封神基础品质色")
    art = read_book(BOOK, SCHEMA, set(), {"art", "slot", "file", "kind", "prefix"})
    frames = json.loads(ATLAS.read_text(encoding="utf-8"))["frames"]
    bases = {}
    with Image.open(ATLAS.with_suffix(".png")) as page:
        atlas = page.convert("RGBA")  # pngquant 输出的 P 模式直接取像素会得到调色板索引。
        for key, _, kind, *_ in art["底框"]:
            rect = frames[key]["frame"]
            rgb = atlas.getpixel((rect["x"] + rect["w"] // 2, rect["y"] + rect["h"] // 2))[:3]
            prefix = key.removesuffix(kind)
            require(bases.setdefault(prefix, rgb) == rgb, f"{key} 与同品质底框颜色不同")

    def code(rgb):
        return "#" + bytes(rgb).hex().upper()

    result = {}
    for i, prefix in art["品质"]:
        q, base = i - 1, bases[prefix]
        rgb = bytes.fromhex(colors[f"q{q}"][1:]) if f"q{q}" in colors else base
        # 保持色相，提亮小字并降低暗色底框对文字可读性的影响。
        fill = code(round(32 + 223 * c / max(rgb)) for c in rgb)
        outline = code(round(c * 0.26) for c in rgb)
        result[q] = fill, outline, code(base)
    return result


def snapshot(resources):
    root = resources / "RecoveredEquipment"
    catalog = json.loads((root / "EquipmentDisplay.json").read_text(encoding="utf-8"))

    @lru_cache(None)
    def frames(sheet):
        return plistlib.loads((root / "textures" / (sheet + ".plist")).read_bytes())["frames"]

    def size(path):
        _, sheet, key = path.rsplit("/", 2)
        return list(map(int, re.findall(r"\d+", frames(sheet)[key + ".png"]["spriteSourceSize"])))

    def read(name):
        with gzip.open(resources / "OfflineConfig" / (name + ".bin"), "rt", encoding="utf-8") as f:
            return json.load(f)

    base = read("realm-base")["lib"]["equipConfig"]
    keys = [f["k"] for f in base["key"]]
    equip = {str(v[0]): dict(zip(keys, v, strict=True)) for v in base["data"] + read("realm-patch")["data"]["equipConfig"]}
    groups = defaultdict(list)
    for k, path in catalog["items"].items():
        require(main_art_id(int(k)) == (MAIN_JOB in equip[k]["professions"]), f"请复核职业外观 {k}")
        groups[path].append(equip[k])
    refs, icons, plates = [], [], []
    seen = defaultdict(int)
    # 武将用兵刃，术士用剑和法器，弓手用弓弩和投刃。各取所需，保留部分原稿备选。
    weapons = {"bar": list(range(1, 21)), "sor": list(range(25, 45)),
               "dh": [21, 22, 23] + list(range(49, 65))}
    jewels = [1, 2, 3, 4, 5, 6, 7, 9, 11]
    for path, members in sorted(groups.items(), key=lambda p: min(v["id"] for v in p[1])):
        slot = members[0]["type"]
        require(all(v["type"] == slot for v in members), path)
        role = members[0]["icon"].split("/")[1]
        art = f"{SLOTS[slot]}_{seen[slot]+1:02}"
        cell = seen[slot] + 1
        if slot == 1:
            cell = weapons[role][seen[role]]
            seen[role] += 1
        elif slot >= 10:
            cell = jewels[seen[slot]] + 12*(slot-10)
        seen[slot] += 1
        icons.append([art, SLOTS[slot], path, *size(path), min(10, slot), cell])
        refs.extend([v["id"], SLOTS[slot], art] for v in members)
    for key, path in sorted(catalog["frames"].items()):
        _, _, quality, kind = key.split("_")
        q = int(quality)
        plates.append([key, q, kind, *size(path), q+1 if q < 10 else 9+q//5])
    return {"装备": sorted(refs), "美术": icons, "底框": plates,
            "品质": [[int(k)+1, v] for k, v in catalog["prefixes"].items()]}


def render(tables):
    icons, plates, refs = tables["美术"], tables["底框"], tables["装备"]
    require((len(icons), len(plates), len(refs)) == (450, 150, 4109), "图集覆盖数")
    require(len({(r[-2], r[-1]) for r in icons}) == len(icons), "重用原稿")
    art_slots = {r[0]: r[1] for r in icons}
    require(all(art_slots[key] == slot for _, slot, key in refs), "部位不符")
    refs = [row for row in refs if main_art_id(row[0])]
    require(len(refs) == 1372, "单机装备外观覆盖数变化")
    # 原画 TSV 和整页母版保持完整，运行图集单独保留旧装、共用帧和空槽。
    keep = {key for _, _, key in refs} | home_atlases.STARTER | {row[0] for row in plates}
    plan = [(k, w, h, b, c) for k, _, _, w, h, b, c in icons]
    plan.extend((k, w, h, 11, c) for k, _, _, w, h, c in plates)
    plan.append(("wing", 120, 120, 11, 31))
    x = y = shelf = 0
    atlas, operations = {}, []
    for k, w, h, b, c in sorted(plan, key=lambda r: -r[2]):
        if x + w + 4 > 3072:
            x, y, shelf = 0, y + shelf, 0
        dims = dict(w=w, h=h)
        atlas[k] = dict(frame=dict(x=x+2, y=y+2, **dims), rotated=False, trimmed=False,
                        spriteSourceSize=dict(x=0, y=0, **dims), sourceSize=dims)
        operations.append("\t".join(map(str, (x+2, y+2, w, h, b, c))))
        x += w + 4
        shelf = max(shelf, h+4)
    height = y + shelf
    meta = dict(image=ATLAS.with_suffix(".png").name, size=dict(w=3072, h=height), scale="1")
    work = ROOT / ".local/hero-phase1/equipment"
    work.mkdir(parents=True, exist_ok=True)
    header = "-- 由 Luban/gen_hero_art.py 从 " + BOOK.name + " 生成，禁止手改。\nreturn "
    outputs = home_atlases.outputs(ATLAS, {k: v for k, v in atlas.items() if k in keep}, meta)
    pages = []
    for start in range(0, len(refs), 640):
        rows = refs[start:start+640]
        module = f"hero_art_ids_{len(pages)+1:02}"
        pages.append(dict(first=rows[0][0], last=rows[-1][0], module=module))
        outputs[OUTPUT.with_name(module+".lua")] = header + to_lua({k: v for k, _, v in rows}) + "\n"
    outputs[OUTPUT] = header + to_lua(dict(pages=pages, prefixes={i-1: p for i,p in tables["品质"]})) + "\n"
    outputs[work / "plan.tsv"] = "\n".join(operations) + "\n"
    outputs[work / "height.txt"] = str(height)
    return outputs


if __name__ == "__main__":
    generate(BOOK, OUTPUT, SCHEMA, set(), {"art","slot","file","kind","prefix"}, snapshot, render)
