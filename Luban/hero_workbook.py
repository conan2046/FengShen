"""迁移表共用 Excel 校验、源数据比对与原子导出。"""
import argparse
import json
import os
import shutil
from collections import Counter
from datetime import datetime
from pathlib import Path

import openpyxl
from openpyxl.styles import Font, PatternFill

ROOT = Path(__file__).resolve().parents[1]
# 单机发布只导出当前主线职业。Excel、导入和全量源表校验仍保留所有职业。
MAIN_JOB = 2


def battle_text(text):
    """仅用于战斗属性与效果文案，保留资源键和独立的物品名称。"""
    return (text.replace("蚀梦能量", "秘境灵韵").replace("永恒能量", "永恒灵韵")
            .replace("能量耗能", "灵韵消耗").replace("能量", "灵韵"))


def compact_rows(fields, rows, *, include_id=True):
    """输入为 Lua 字面量（数值、字符串、数组）。字段名及常见值每页只写一次。"""
    require(fields[0] == "id" and rows, "需要非空 ID 表")
    columns = list(zip(*rows, strict=True))
    require(len(columns) == len(fields), "字段数量不符")
    # 把最常变化的参数排在前面，省去每行尾部的默认参数。Lua 中 0 和空串都是真值。
    defaults = {i: Counter(col).most_common(1)[0] for i, col in enumerate(columns) if i}
    order = sorted((i for i, (_, count) in defaults.items() if count != len(rows)),
                   key=lambda i: defaults[i][1])
    params = ["id"] + [f"v{i}" for i in order]
    body = ["id=id"] if include_id else []
    for i, (value, _) in defaults.items():
        body.append(fields[i] + "=" + (f"v{i} or " if i in order else "") + value)
    lines = ["local rows={}", "local function add(" + ",".join(params) + ")",
             "rows[id]={" + ",".join(body) + "}", "end"]
    for row in rows:
        require(not any(v in ("false", "nil") for v in row), "紧凑表不支持布尔或空值")
        args = [row[0]] + [row[i] if row[i] != defaults[i][0] else "nil" for i in order]
        while args[-1] == "nil":
            args.pop()
        lines.append("add(" + ",".join(args) + ")")
    return lines


def require(test, label):
    if not test:
        raise ValueError(label)


def write_book(tables, book, schema, arrays, texts):
    require(not book.exists(), f"保留现有表，禁止覆盖 {book}")
    wb = openpyxl.Workbook()
    wb.remove(wb.active)
    for name, fields in schema.items():
        ws = wb.create_sheet(name)
        ws.append(fields.split())
        for row in tables[name]:
            ws.append([json.dumps(v, ensure_ascii=False, separators=(",", ":"))
                       if isinstance(v, list) else v for v in row])
        ws.freeze_panes = "B2"
        ws.auto_filter.ref = ws.dimensions
        for c in ws[1]:
            c.font = Font(bold=True, color="FFFFFF")
            c.fill = PatternFill("solid", fgColor="245553")
            ws.column_dimensions[c.column_letter].width = (
                68 if c.value in arrays | {"definitionCN", "file", "sha256"} else
                32 if c.value in texts else 16)
    with book.open("xb") as out:
        wb.save(out)


def read_book(book, schema, arrays, texts):
    tables = {}
    wb = openpyxl.load_workbook(book, read_only=True)
    try:
        for name, header in schema.items():
            rows = wb[name].values
            fields = header.split()
            require(list(next(rows)) == fields, name + " 表头变化")
            result, seen = [], set()
            for line, cells in enumerate(rows, 2):
                if all(v is None for v in cells):
                    continue
                data = []
                for k, value in zip(fields, cells, strict=True):
                    location = f"{name}:{line} {k}"
                    if k in arrays:
                        try:
                            value = json.loads(value)
                        except (TypeError, ValueError) as exc:
                            raise ValueError(location) from exc
                        require(isinstance(value, list), location)
                    elif k in texts:
                        if value is None and k in ("name", "nameCN", "definitionCN", "definition", "note"):
                            value = ""
                        require(isinstance(value, str) and not value.startswith("="), location)
                    else:
                        require(type(value) is int and abs(value) < 10**15, location)
                    data.append(value)
                require(data[0] and data[0] not in seen, f"{name}:{line} 主键 {data[0]}")
                seen.add(data[0])
                result.append(data)
            tables[name] = result
    finally:
        wb.close()
    return tables


def generate(book, output, schema, arrays, texts, snapshot, render):
    parser = argparse.ArgumentParser()
    options = parser.add_mutually_exclusive_group(required=True)
    options.add_argument("--import-from", type=Path, help="仅首次建表，参数为 resources 目录")
    options.add_argument("--check", action="store_true")
    options.add_argument("--apply", action="store_true")
    parser.add_argument("--compare", type=Path, help="逐字段核对 resources")
    args = parser.parse_args()
    if args.import_from:
        source = snapshot(args.import_from)
        render(source)
        write_book(source, book, schema, arrays, texts)
    actual = read_book(book, schema, arrays, texts)
    lua = render(actual)
    if args.compare or args.import_from:
        expected = snapshot(args.compare) if args.compare else source
        for sheet in schema:
            by_key = {row[0]: row for row in actual[sheet]}
            require(len(by_key) == len(expected[sheet]), sheet + " 行数")
            for row in expected[sheet]:
                require(by_key.get(row[0]) == row, f"{sheet} {row[0]} 与源配置不同")
    outputs = lua if isinstance(lua, dict) else {output: lua}
    backup = ROOT / ".local/data-table-backups" / datetime.now().strftime("%Y%m%d-%H%M%S-%f")
    for path, content in outputs.items():
        if path.exists() and path.read_text(encoding="utf-8") == content:
            continue
        require(not args.check, f"生成结果已过期 {path}")
        if args.apply:
            if path.exists():
                backup.mkdir(parents=True, exist_ok=True)
                shutil.copy2(path, backup)
            temp = path.with_suffix(".lua.tmp")
            temp.write_text(content, encoding="utf-8", newline="\n")
            os.replace(temp, path)
    print({key: len(value) for key, value in actual.items()})
