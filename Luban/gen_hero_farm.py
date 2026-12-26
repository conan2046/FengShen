"""灵田配置。首次从修仙导入，后续以封神 Excel 为准。"""
import json
from hero_workbook import ROOT, generate, require

BOOK = ROOT / "Luban/Datas/func/R-灵田_HeroFarm.xlsx"
OUT = ROOT / "scripts/hero_farm_config.lua"
SCHEMA = {"规则": "id tick initialFood recruitFood",
          "设施": "id name product food initialWorkers",
          "升级": "id field level capacity workerCount wood"}


def snapshot(folder):
    def load(name):
        return json.loads((folder / f"game_{name}.json").read_text(encoding="utf-8-sig"))
    cfg = {r["Name"]: r for r in load("gameconfig")}
    food, price = cfg["RecruitingWorkers"]["IntListValue"]
    require(food == 105, "招募资源")
    eats = {p["k"]: p["v"] for p in cfg["FoodConsumption"]["ItemListValue"]}
    items = {r["Id"]: r["Name"] for r in load("itemconfig")}
    fields = [[i, name, items[104+i], eats[i], initial] for i, (name, initial) in
              enumerate(zip(("兽场", "林场", "药园", "矿场"), (6, 2, 1, 1)), 1)]
    rows = []
    for row in load("reikifarmland"):
        cost, = row["Cost"]
        require(cost["k"] == 106, "升级资源")
        rows.append([row["Id"], row["type"], row["Level"], row["storage"],
                     row["workerCount"], cost["v"]])
    return {"规则": [[1, 10, 1200, price]], "设施": fields, "升级": rows}


def render(t):
    (rule,) = t["规则"]
    key, tick, start, price = rule
    fields, rows = sorted(t["设施"]), sorted(t["升级"])
    require(key == 1 and 1 <= tick <= 3600 and 0 < price <= start, "招募与初始食物")
    require(len(fields) == 4 and len(rows) == 2000, "设施与等级数量")
    for i, (key, name, item, eat, initial) in enumerate(fields, 1):
        require(key == i and item == ("食物", "木材", "灵草", "玄铁")[i-1]
                and name.isalnum() and len(name) == 2, "设施映射")
        require((eat == 0 if i == 1 else 0 < eat <= 100) and initial > 0, "耗粮与初始人数")

    def column(index):
        return "{" + ",".join(json.dumps(r[index], ensure_ascii=False) for r in fields) + "}"

    out = ["-- 由 R-灵田_HeroFarm.xlsx 导出。",
           f"local C={{tick={tick},initialFood={start},hire={price},",
           f"names={column(1)},goods={column(2)},eat={column(3)},initial={column(4)},",
           "{},{},{},{}}",
           "local function add(i,l,c,n,w) C[i][l]={cap=c,slots=n,cost=w} end"]
    for index, (key, field, lv, cap, slots, cost) in enumerate(rows):
        require((field, lv) == (1+index//500, 1+index%500) and key == field*1000+lv,
                f"设施等级 {key}")
        require(0 < slots <= 9999 and 0 < cap <= 99999999 and 0 < cost <= 99999999,
                f"设施参数 {key}")
        if lv == 1:
            require(slots >= fields[field-1][4], f"初始工位 {key}")
        else:
            require(cap >= rows[index-1][3] and slots >= rows[index-1][4], f"上限倒退 {key}")
        if lv < 500:
            require(cost <= rows[500+lv-1][3], f"同级林场仓容不足 {key}")
        out.append(f"add({field},{lv},{cap},{slots},{cost})")
    require(start <= rows[0][3] and sum(r[3]*r[4] for r in fields) <= rows[0][3], "初始仓容")
    return "\n".join(out + ["return C", ""])


if __name__ == "__main__":
    generate(BOOK, OUT, SCHEMA, set(), {"name", "product"}, snapshot, render)
