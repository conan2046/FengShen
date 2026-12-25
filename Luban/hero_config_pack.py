"""用有序行输出 DWP 纯数据包，字段定义与行数保留在启动脚本中。"""
import json
from hero_workbook import ROOT, require


def package(output, name, header, tables):
    def check(v):
        if isinstance(v, (tuple, list)):
            for value in v:
                check(value)
        else:
            require(isinstance(v, str) or type(v) is int and abs(v) < 2**53, f"{name} 不支持的值 {v}")

    specs, data = [], []
    for key, fields, rows in tables:
        fields = fields.split()
        require(rows and len({r[0] for r in rows}) == len(rows), f"{key} 编号缺失或重复")
        require(all(len(r) == len(fields) for r in rows), f"{key} 字段不匹配")
        check(rows)
        specs.append(f'    {key}={{{len(rows)},"{" ".join(fields)}"}},')
        # JSON 文本序列，分帧解码。分隔符在 JSON 字符串内会被转义。
        for start in range(0, len(rows), 24):
            data.append(json.dumps([name, key, rows[start:start + 24]], ensure_ascii=False, separators=(",", ":")))
    body = "\x1e".join(data)
    payload = ROOT / "assets" / ("hero_" + name + ".dat")
    source = (header + '\nreturn require("hero_config_pack").bind("' + name + '",config,{\n'
              + "\n".join(specs) + "\n}," + str(len(body.encode("utf-8"))) + ")\n")
    return {output: source, payload: body}
