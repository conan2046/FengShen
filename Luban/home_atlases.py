"""整页排版方案仍供原画工具使用。运行时按首屏、扩展两页导出，共用同一份坐标。"""
import json
import io
from pathlib import Path

# 单机主线 job=2 的初始装备、第一世界全部掉落、空槽图标。所有品质底框留在首页供批绘。
EARLY = {
    "weapon": (2, 6, 7, 8, 9),
    "chest": (3, 5, 6, 7), "helmet": (5, 6, 7, 10),
    "legs": (3, 4, 5, 9), "boots": (3, 4, 5, 23),
    "belt": (3, 4, 5, 10), "bracer": (3, 4, 5, 11),
    "gloves": (3, 4, 5, 15), "shoulder": (3, 4, 5, 16),
    "amulet": (1, 2), "charm": (1, 2), "ring": (1, 2),
}
STARTER = {"wing"} | {f"{slot}_{i:02}" for slot, ids in EARLY.items() for i in ids}
# 顶栏货币、主线任务、常用消耗品。宝石走独立图集。
REWARDS = {f"item_{i}" for i in (*range(1, 29), 445)}
FIRST_WIDTH = {"hero_equipment": 1792, "hero_rewards": 672}
WORK = Path(__file__).resolve().parents[1] / ".local/home-atlases"


def layout(path, frames, meta):
    first = REWARDS if path.stem == "hero_rewards" else STARTER | {k for k in frames if k.startswith("equip_")}
    if not first <= frames.keys():
        raise ValueError(f"缺少首页帧 {first - frames.keys()}")
    for home in (True, False):
        dst = path if home else path.with_stem(path.stem + "_extra")
        width = FIRST_WIDTH[path.stem] if home else meta["size"]["w"]
        x = y = line = 0
        page = {}
        for key, data in frames.items():
            if (key in first) != home:
                continue
            rect = data["frame"]
            w, h = rect["w"] + 4, rect["h"] + 4
            if x + w > width:
                x, y, line = 0, y + line, 0
            if w > width or y + h > 4096:
                raise ValueError(f"图集越界 {key}")
            page[key] = dict(data, frame=dict(rect, x=x+2, y=y+2))
            x += w
            line = max(line, h)
        yield dst, dict(frames=page, meta=dict(meta, image=dst.stem+".png", size=dict(w=width, h=y+line)))


def outputs(path, frames, meta):
    WORK.mkdir(parents=True, exist_ok=True)
    pages = dict(layout(path, frames, meta))
    pages[WORK / path.name] = dict(frames=frames, meta=meta)
    return {dst: json.dumps(data, ensure_ascii=False, separators=(",", ":")) + "\n" for dst, data in pages.items()}


def split_if_full(path):
    """原画工具按整页 TSV 重建后，压缩前先分页。已分页的图片直接交给原压缩流程。"""
    from PIL import Image, PngImagePlugin
    if path.stem not in FIRST_WIDTH:
        return [path]
    src = Image.open(io.BytesIO(path.read_bytes()))
    if src.width == FIRST_WIDTH[path.stem]:
        return [path]
    desc = path.with_suffix(".json")
    full = json.loads((WORK / desc.name).read_text("utf-8"))
    if full["meta"]["size"] != dict(w=src.width, h=src.height):
        raise ValueError("整页与导表尺寸不一致，请重新导表并按 TSV 打包")
    info = PngImagePlugin.PngInfo()
    if "srgb" in src.info:
        info.add(b"sRGB", bytes([src.info["srgb"]]))
    if "gamma" in src.info:
        info.add(b"gAMA", round(src.info["gamma"] * 100000).to_bytes(4, "big"))
    if src.mode != "P":
        src = src.convert("RGBA")
    packed = {}
    for dst, page in layout(desc, **full):
        if json.loads(dst.read_text("utf-8")) != page:
            raise ValueError(f"图集描述过期，请先导表 {dst}")
        size = page["meta"]["size"]
        out = Image.new(src.mode, (size["w"], size["h"]))
        if src.mode == "P":
            out.putpalette(src.getpalette())
            alpha = src.info["transparency"]
            index = alpha if isinstance(alpha, int) else alpha.index(0)
            out.info["transparency"] = alpha
            out.paste(index, (0, 0, out.width, out.height))
        for key, data in page["frames"].items():
            r, d = full["frames"][key]["frame"], data["frame"]
            x, y = r["x"]-2, r["y"]-2
            out.paste(src.crop((x, y, x+r["w"]+4, y+r["h"]+4)), (d["x"]-2, d["y"]-2))
        buf = io.BytesIO()
        out.save(buf, format="PNG", pnginfo=info, compress_level=9)
        packed[dst.with_suffix(".png")] = buf.getvalue()
    # 保留整页输入，先装扩展页，最后替换原页。
    (WORK / path.name).write_bytes(path.read_bytes())
    for target in reversed(packed):
        tmp = target.with_suffix(".png.tmp")
        tmp.write_bytes(packed[target])
        tmp.replace(target)
    return list(packed)
