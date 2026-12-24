# ============================================================================
# lua_table.py  --  极简 Lua table 解析 / 序列化（仅覆盖 data.lua 使用的子集）
# ----------------------------------------------------------------------------
# 用途：
#   parse_lua_table(text) -> Python dict / list   （解析 data.lua 用于等价校验）
#   to_lua(value, indent)  -> Lua 源码字符串       （gen_data 产出 data.lua）
#
# 支持的 Lua 子集：
#   - table：{ ... }，支持  key = value  与  纯数组  两种形态，可任意嵌套
#   - 键：标识符或字符串（含 "x" = ...）；值：字符串 / 数字 / true / false / table
#   - 字符串双引号，转义 \" \\ \n \t \r
#   - 注释：-- 行注释、--[[ 块注释 ]]
# 不支持：函数、表达式、多行字符串 [==[ ]==]、元方法等（本项目 data.lua 不涉及）
# ============================================================================

import re

_ID = re.compile(r"^[A-Za-z_][A-Za-z0-9_]*$")


class _Tok:
    __slots__ = ("kind", "val")

    def __init__(self, kind, val):
        self.kind = kind
        self.val = val


def _tokenize(s: str):
    toks = []
    i, n = 0, len(s)
    while i < n:
        c = s[i]
        # 注释
        if c == "-" and i + 1 < n and s[i + 1] == "-":
            match = re.match(r"--\[(=*)\[", s[i:])
            if match:
                close = "]" + match.group(1) + "]"
                end = s.find(close, i + len(match.group(0)))
                i = n if end == -1 else end + len(close)
            else:
                j = s.find("\n", i)
                i = n if j == -1 else j + 1
            continue
        if c in " \t\r\n":
            i += 1
            continue
        if c in "{}[],=;.":
            toks.append(_Tok(c, c))
            i += 1
            continue
        if c == '"':
            j, buf = i + 1, []
            while j < n:
                if s[j] == "\\":
                    nx = s[j + 1]
                    buf.append({"n": "\n", "t": "\t", "r": "\r", '"': '"', "\\": "\\"}.get(nx, nx))
                    j += 2
                elif s[j] == '"':
                    j += 1
                    break
                else:
                    buf.append(s[j])
                    j += 1
            toks.append(_Tok("str", "".join(buf)))
            i = j
            continue
        m = re.match(r"[-+]?(\d+\.?\d*|\.\d+)([eE][-+]?\d+)?", s[i:])
        if m:
            num = m.group(0)
            toks.append(_Tok("num", float(num) if ("." in num or "e" in num.lower()) else int(num)))
            i += len(num)
            continue
        m = re.match(r"[A-Za-z_][A-Za-z0-9_]*", s[i:])
        if m:
            w = m.group(0)
            toks.append(_Tok("bool", w == "true") if w in ("true", "false") else _Tok("ident", w))
            i += len(w)
            continue
        i += 1  # 跳过未知字符
    return toks


class _Parser:
    def __init__(self, toks):
        self.toks = toks
        self.pos = 0

    def peek(self):
        return self.toks[self.pos] if self.pos < len(self.toks) else None

    def nxt(self):
        t = self.toks[self.pos]
        self.pos += 1
        return t

    def parse_value(self):
        t = self.peek()
        if t is None:
            raise ValueError("unexpected EOF while parsing value")
        if t.kind == "{":
            return self.parse_table()
        if t.kind == "[":
            return self.parse_array()
        if t.kind in ("str", "num", "bool"):
            self.nxt()
            return t.val
        raise ValueError(f"unexpected token {t.kind}:{t.val}")

    def parse_table(self):
        self.nxt()  # consume {
        items = []  # (key_or_None, value)
        while True:
            t = self.peek()
            if t is None:
                raise ValueError("unexpected EOF inside table")
            if t.kind == "}":
                self.nxt()
                break
            key = None
            if t.kind in ("ident", "str") and self.pos + 1 < len(self.toks) and self.toks[self.pos + 1].kind == "=":
                key = t.val
                self.nxt()
                self.nxt()
            elif t.kind == "[":
                self.nxt()
                kt = self.nxt()
                k = kt.val if kt.kind in ("str", "num") else None
                if self.peek() and self.peek().kind == "]":
                    self.nxt()
                if self.peek() and self.peek().kind == "=":
                    self.nxt()
                key = k
            val = self.parse_value()
            items.append((key, val))
            nt = self.peek()
            if nt and nt.kind in (",", ";"):
                self.nxt()
        if any(k is not None for k, _ in items):
            return {k: v for k, v in items}
        return [v for _, v in items]

    def parse_array(self):
        self.nxt()  # consume [
        arr = []
        while True:
            t = self.peek()
            if t is None:
                raise ValueError("unexpected EOF inside array")
            if t.kind == "]":
                self.nxt()
                break
            arr.append(self.parse_value())
            nt = self.peek()
            if nt and nt.kind in (",", ";"):
                self.nxt()
        return arr


def parse_lua_table(text: str):
    """从 Lua 文本中提取第一个顶层 table（即 Data = { ... } 的内容）。"""
    toks = _tokenize(text)
    p = _Parser(toks)
    while p.peek() is not None and p.peek().kind != "{":
        p.nxt()
    if p.peek() is None:
        raise ValueError("no table literal found")
    return p.parse_table()


def parse_data_file(text: str):
    """解析本项目 data.lua 的写法：local Data = {} 后接多组 Data.xxx = { ... } 赋值。

    返回与运行时一致的 dict：{ xxx: <解析后的 table> }。
    """
    toks = _tokenize(text)
    result = {}
    i, n = 0, len(toks)
    while i + 3 < n:
        if (toks[i].kind == "ident" and toks[i].val == "Data"
                and toks[i + 1].kind == "."
                and toks[i + 2].kind == "ident"
                and toks[i + 3].kind == "="):
            key = toks[i + 2].val
            j = i + 4
            while j < n and toks[j].kind != "{":
                j += 1
            if j < n:
                result[key] = _Parser(toks[j:]).parse_table()
            i = j
        else:
            i += 1
    return result


# ----------------------------- 序列化 -----------------------------

def _num(v):
    if isinstance(v, int):
        return str(v)
    s = repr(float(v))
    if "." not in s and "e" not in s.lower():
        s += ".0"
    return s


def _str(v: str) -> str:
    s = (v.replace("\\", "\\\\").replace('"', '\\"')
          .replace("\n", "\\n").replace("\t", "\\t").replace("\r", "\\r"))
    return '"' + s + '"'


def _key(k):
    # 标识符直接裸写 key = value；数值键用 [n]；其余（含特殊字符字符串键）
    # 用 ["expr"] 形式，否则是非法 Lua（标准 Lua 不允许裸字符串键）。
    if isinstance(k, bool):
        return "[" + _str(str(k)) + "]"
    if isinstance(k, int):
        return "[" + str(k) + "]"
    if isinstance(k, str) and _ID.match(k):
        return k
    return "[" + _str(str(k)) + "]"


def to_lua(value, indent: int = 0) -> str:
    pad = "    "
    sp = pad * indent
    sp1 = pad * (indent + 1)
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return _num(value)
    if isinstance(value, str):
        return _str(value)
    if isinstance(value, dict):
        # 值为 None 的键在 Lua 中即「不存在」，直接省略（保持输出干净且语义等价）
        items = [(k, v) for k, v in value.items() if v is not None]
        if not items:
            return "{}"
        lines = [f"{sp1}{_key(k)} = {to_lua(v, indent + 1)}," for k, v in items]
        return "{\n" + "\n".join(lines) + "\n" + sp + "}"
    if isinstance(value, (list, tuple)):
        vals = [v for v in value if v is not None]
        if not vals:
            return "{}"
        lines = [f"{sp1}{to_lua(v, indent + 1)}," for v in vals]
        return "{\n" + "\n".join(lines) + "\n" + sp + "}"
    raise TypeError(f"cannot serialize {type(value)}")


def compact_lua(value, indent: int = 0) -> str:
    """运行时配置保留顶层分行。标量与键沿用原转义和精度，不处理字符串内部空白。"""
    if isinstance(value, dict):
        parts = (f"{_key(k)}={compact_lua(v, indent + 1)}" for k, v in value.items() if v is not None)
    elif isinstance(value, (list, tuple)):
        parts = (compact_lua(v, indent + 1) for v in value if v is not None)
    else:
        return to_lua(value)
    sep = "," if indent else ",\n"
    return "{" + sep.join(parts) + "}"


def build_data_file(data_dict: dict) -> str:
    header = (
        "-- ============================================================================\n"
        "-- data.lua  全量数值配置表（由 Luban 数据表经 gen_data.py 生成，禁止手改）\n"
        "-- 改配置请编辑 Luban/Datas 下的 Excel，再运行 gen_data.py 重新生成。\n"
        "-- 所有游戏规则/数值/文本集中于此，程序逻辑不得出现魔法数字。\n"
        "-- ============================================================================\n"
    )
    return header + "local Data = " + to_lua(data_dict, 1) + "\n\nreturn Data\n"
