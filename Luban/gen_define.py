# ============================================================================
# gen_define.py  --  依据 schema_def.py 生成 Luban define.xml（单一结构来源派生）
# ----------------------------------------------------------------------------
# Luban define.xml 使用 bean + table 两段式：
#   bean 描述行记录结构；table 引用 bean，并指向 Excel 数据文件。
#   json 复杂列在 Excel 中按 string 存储，define 中也声明为 string。
# ============================================================================

import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "define.xml")

sys.path.insert(0, HERE)
import schema_def

# json 复杂列在 Excel 中按 string 存储；数组列用 Luban 原生 sep 容器：
#   list  -> (list#sep=;,int)                 单元格 1;2;3;4;5
#   pairs -> (list#sep=,,list#sep=;,int)      单元格 1;3,2;3
#   pairf -> (list#sep=,,list#sep=;,float)    单元格 1;0.1,2;0.1
CONF_LUA_TYPE = {"json": "string"}
# 数组列：(Luban 容器类型, sep 属性)。多层容器 sep 按层依次取字符
ARRAY_LUBAN = {
    "list":  "(list#sep=;),int",
    "pairs": "(list#sep=,),((list#sep=;),int)",
    "pairf": "(list#sep=,),((list#sep=;),float)",
}


def lua_type(t):
    return CONF_LUA_TYPE.get(t, t)


def main():
    lines = []
    lines.append('<?xml version="1.0" encoding="utf-8"?>')
    lines.append('<root>')
    lines.append(f'  <module name="{schema_def.MODULE}">')

    for tbl in schema_def.TABLES:
        group = tbl["group"]
        name = tbl["name"]
        fields = tbl["fields"]
        # 策划参考列（Excel 第 3 行 ##group 标 I）不打表：不写进 define.xml，
        # 也不作为 Luban 的 bean 字段。gen_data 读表时同样跳过。
        notes = schema_def.NOTE_COLUMNS.get(name, set())
        fields = [f for f in fields if f[0] not in notes]
        bean = name + "_r"  # 记录类型（避免与 table 同名冲突）
        # bean（记录结构）
        lines.append(f'    <bean name="{bean}">')
        for en, cn, t, desc in fields:
            if t in ARRAY_LUBAN:
                lines.append(f'      <var name="{en}" type="{ARRAY_LUBAN[t]}"/>')
            else:
                lines.append(f'      <var name="{en}" type="{lua_type(t)}"/>')
        lines.append('    </bean>')
        # table（引用 bean，input 指向实际 xlsx 文件，相对 dataDir）
        #   Luban 原生 Excel 自动导入格式（##var/##type/##/第4行中文）写在文件内部，
        #   因此 input 必须是真实文件名，而非字面量 "excel"。
        #   模式规则（来自 Luban FAQ）：
        #     - keyed=True  -> map 表，index=首个字段
        #     - keyed=False -> 无主键列表表，必须显式 mode="list" 且 index 空；
        #       若不写 mode 且 index 空，Luban 会默认成 map 表并以首字段为主键。
        idx = fields[0][0]
        input_file = f"{group}/{schema_def.table_file_name(tbl)}"
        if tbl.get("sheet"):
            input_file = f"{tbl['sheet']}@{input_file}"
        if tbl["keyed"]:
            lines.append(
                f'    <table name="{name}" value="{bean}" input="{input_file}" index="{idx}"/>'
            )
        else:
            lines.append(
                f'    <table name="{name}" value="{bean}" input="{input_file}" mode="list"/>'
            )

    lines.append('  </module>')
    lines.append('</root>')

    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print(f"[gen_define] 已生成 {OUT}（{len(schema_def.TABLES)} 张表）")


if __name__ == "__main__":
    main()
