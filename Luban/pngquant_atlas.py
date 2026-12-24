"""运行图集的最后一道工序。只改 PNG，禁止用量化结果覆盖散图或原画。"""
import argparse
import hashlib
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

from PIL import Image, ImageChops, ImageStat, PngImagePlugin

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets"
MASTERS = ROOT / ".local/atlas-originals"


def pages():
    image = ASSETS / "image"
    result = set((image / "ui_atlases").glob("*.png"))
    result.update((ASSETS / "sprites").rglob("*.png"))
    for file in image.rglob("*.sprite.json"):
        meta = json.loads(file.read_text(encoding="utf-8-sig"))["meta"]
        result.add(file.parent / meta["image"])
    for file in image.rglob("*.atlas"):
        for line in file.read_text(encoding="utf-8-sig").splitlines():
            if line.strip().lower().endswith(".png"):
                result.add(file.parent / line.strip())
    return sorted(result)


def executable():
    local = ROOT / ".local/bin" / ("pngquant.exe" if os.name == "nt" else "pngquant")
    program = os.environ.get("PNGQUANT") or (str(local) if local.is_file() else shutil.which("pngquant"))
    if not program:
        raise SystemExit("请安装 pngquant，放入 .local/bin 或设置 PNGQUANT 环境变量。")
    return program


def restore_colors(path, source, indexed):
    # 导表从每个品质框中心读色。禁止两个不同底色被合并成同一索引。
    frames = json.loads(path.with_suffix(".json").read_text(encoding="utf-8"))["frames"]
    palette = indexed.getpalette()
    colors = {}
    for name, data in frames.items():
        if not name.startswith("equip_quality_"):
            continue
        r = data["frame"]
        xy = (r["x"] + r["w"] // 2, r["y"] + r["h"] // 2)
        index, rgb = indexed.getpixel(xy), source.getpixel(xy)[:3]
        if colors.setdefault(index, rgb) != rgb:
            return False
        palette[3*index:3*index+3] = rgb
    indexed.putpalette(palette)
    return True


def quality(a, b):
    # 在黑白两种背景合成，避免透明区隐藏 RGB 干扰误差计算。
    if a.size != b.size or a.getbbox() is None or b.getbbox() is None:
        return False
    alpha, other = a.getchannel("A"), b.getchannel("A")
    if ImageStat.Stat(ImageChops.difference(alpha, other)).rms[0] > 4:
        return False
    for level in (0, 255):
        bg = Image.new("RGB", a.size, (level,)*3)
        x = Image.composite(a.convert("RGB"), bg, alpha)
        y = Image.composite(b.convert("RGB"), bg, other)
        if max(ImageStat.Stat(ImageChops.difference(x, y)).rms) > 7:
            return False
    return True


def optimize(path, program):
    path = path.resolve()
    rel = path.relative_to(ASSETS)
    if path.suffix.lower() != ".png":
        raise ValueError(rel)
    data = path.read_bytes()
    src = Image.open(io.BytesIO(data))
    if src.format != "PNG" or src.is_animated:
        raise ValueError(rel)
    if src.mode == "P":
        # 已有调色板不能再次量化。只尝试无损重编码，保留颜色空间。
        if (MASTERS / (hashlib.sha256(data).hexdigest() + ".png")).exists():
            return "indexed", len(data), len(data)
        buf = io.BytesIO()
        info = PngImagePlugin.PngInfo()
        if "srgb" in src.info:
            info.add(b"sRGB", bytes([src.info["srgb"]]))
        if "gamma" in src.info:
            info.add(b"gAMA", round(src.info["gamma"] * 100000).to_bytes(4, "big"))
        src.save(buf, format="PNG", optimize=True, pnginfo=info)
        candidate = buf.getvalue()
        if len(candidate) >= len(data) or Image.open(io.BytesIO(candidate)).convert("RGBA").tobytes() != src.convert("RGBA").tobytes():
            return "indexed", len(data), len(data)
        replace(path, data, candidate)
        return "lossless", len(data), len(candidate)
    rgba = src.convert("RGBA")
    run = subprocess.run([program, "--speed", "1", "--floyd=0.5", "--quality", "0-100", "-"],
                         input=data, stdout=subprocess.PIPE, check=True,
                         env={**os.environ, "OMP_NUM_THREADS": "3"})
    candidate = run.stdout
    indexed = Image.open(io.BytesIO(candidate))
    indexed.load()
    if indexed.mode != "P" or indexed.size != src.size:
        raise ValueError(f"无效的 pngquant 结果 {rel}")
    if path.name == "hero_equipment.png":
        if not restore_colors(path, rgba, indexed):
            return "palette conflict", len(data), len(data)
        buf = io.BytesIO()
        indexed.save(buf, format="PNG", compress_level=9)
        candidate = buf.getvalue()
    if len(candidate) >= len(data):
        return "no saving", len(data), len(data)
    if not quality(rgba, Image.open(io.BytesIO(candidate)).convert("RGBA")):
        return "quality", len(data), len(data)
    replace(path, data, candidate)
    return "compressed", len(data), len(candidate)


def replace(path, data, candidate):
    # 以成品散列关联无损输入。只有成品完全匹配时，重打包脚本才会读取该备份。
    master = MASTERS / (hashlib.sha256(candidate).hexdigest() + ".png")
    master.parent.mkdir(parents=True, exist_ok=True)
    if not master.exists():
        master.write_bytes(data)
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        tmp = Path(out.name)
        out.write(candidate)
    try:
        if path.read_bytes() != data:
            raise RuntimeError(f"处理期间原文件已更改 {path}")
        os.replace(tmp, path)
    finally:
        tmp.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--all", action="store_true", help="UI、序列帧、特效图集和 sprites")
    parser.add_argument("files", nargs="*", type=Path)
    args = parser.parse_args()
    if args.all == bool(args.files):
        parser.error("提供 --all 或指定图集文件")
    tool = executable()
    from home_atlases import split_if_full
    targets = {}
    for file in pages() if args.all else args.files:
        file = file.resolve()
        file.relative_to(ASSETS)
        for page in split_if_full(file) if file.parent == ASSETS / "image/ui_atlases" else [file]:
            targets[page] = None
    for file in targets:
        state, before, after = optimize(file, tool)
        print(f"{file.relative_to(ROOT).as_posix()}\t{state}\t{before}\t{after}", flush=True)
