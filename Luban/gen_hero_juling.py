"""五行聚灵阵。首次导入修仙 DataConfig 下导出的 JSON，日常只读取封神 Excel。"""
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-五行聚灵阵_HeroJuling.xlsx"
OUT = ROOT / "scripts/hero_juling_config.lua"
SCHEMA = {"规则": "id tick initialQi stockLimit",
          "五行": "id element name attr perLevel",
          "阵法": "level capacity spiritual wood herb iron ticks",
          "灵根": "id level name qi"}


def snapshot(folder):
    def load(name):
        return json.loads((folder / f"game_{name}.json").read_text(encoding="utf-8-sig"))
    roots, levels = load("linggen"), load("julingzhen")
    require(len(roots) == 2505 and len(levels) == 501, "源表行数")
    root, array = [], []
    for i in range(501):
        row = roots[i]
        for k in range(5):
            r = roots[501*k+i]
            require((r["type"], r["Level"], r["name"], r["Cost"]) ==
                    (k+1, i, row["name"], row["Cost"]), "五系消耗或称号不同")
        require([x["k"] for x in row["Cost"]] == ([103] if i < 500 else []), "灵气编号")
        root.append([i+1, i, row["name"], row["Cost"][0]["v"] if i < 500 else 0])
        if not i:
            continue
        a = levels[i]
        require(a["Level"] == i and [x["k"] for x in a["Cost"]] ==
                ([106, 107, 108] if i < 500 else []), "升阵材料")
        array.append([i, max(a["storage"], root[i-1][3]), a["Spiritual"],
                      *([x["v"] for x in a["Cost"]] or [0, 0, 0]), 12+4*(i-1)])
    return {"规则": [[1, 5, 60, 2]], "五行": [
        [1, "金", "最终增伤", 47, 1], [2, "木", "击中恢复", 57, 1],
        [3, "水", "灵韵恢复", 95, 2], [4, "火", "暴击伤害", 70, 3],
        [5, "土", "最终减伤", 48, 1]], "阵法": array, "灵根": root}


def render(t):
    def q(s):
        require(0 < len(s) <= 5 and s.isalnum(), "中文显示名称")
        return json.dumps(s, ensure_ascii=False)
    levels, roots = sorted(t["阵法"]), sorted(t["灵根"])
    require(len(levels) == 500 and len(roots) == 501 and len(t["五行"]) == 5, "等级数")
    (rule,) = t["规则"]
    _, tick, start, limit = rule
    require(0 < tick <= 3600 and 0 <= start <= levels[0][1] and 1 <= limit <= 10, "规则")
    out = ["-- 由 R-五行聚灵阵_HeroJuling.xlsx 导出。",
           f"local C={{tick={tick},initialQi={start},limit={limit},roots={{"]
    for i, (key, elem, name, attr, step) in enumerate(sorted(t["五行"]), 1):
        require(key == i and elem == "金木水火土"[i-1] and attr == [47, 57, 95, 70, 48][i-1]
                and 1 <= step <= 10, "五行映射")
        out.append(f"{{element={q(elem)},name={q(name)},attr={attr},step={step}}},")
    out += ["},levels={},ranks={}}",
            "local function add(i,cap,rate,wood,herb,iron,ticks)",
            "C.levels[i]={cap=cap,rate=rate,cost={wood,herb,iron},ticks=ticks} end"]
    for i, values in enumerate(levels, 1):
        key, cap, rate, *cost, ticks = values
        require(key == i and cap >= roots[i-1][3] and 0 < rate <= cap <= 10**9
                and 1 <= ticks <= 10**6, f"容量或周期异常 {i}")
        require(all(0 < x <= 10**9 if i < 500 else x == 0 for x in cost), f"消耗异常 {i}")
        if i > 1:
            require(cap >= levels[i-2][1] and (i == 500 or all(
                a >= b for a, b in zip(cost, levels[i-2][3:6]))), f"容量或材料倒退 {i}")
        out.append("add(" + ",".join(map(str, values)) + ")")
    for i, (key, lv, title, cost) in enumerate(roots):
        require(lv == i == key-1 and (cost > 0 if i < 500 else cost == 0), "灵根升级")
        out.append(f"C.ranks[{i}]={{title={q(title)},cost={cost}}}")
    return "\n".join(out+["return C", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), {"element", "name"}, snapshot, render)
