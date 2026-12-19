-- 源战斗包按双精度计算。主动转换，避免 Lua 整数乘法在大倍率时回绕。
local M = { W = 10000 }

function M.number(value, label)
    if not (type(value) == "number" and value > -math.huge and value < math.huge) then
        error("数值无效 " .. (label or ""))
    end
    return value + 0.0
end

function M.round(x, digits)
    local factor = 10.0 ^ (digits or 0)
    return math.floor(x * factor + 0.5000000001) / factor
end

function M.pow(coeffs, level, force)
    local a, b, c, d = coeffs[1] or 0, coeffs[2] or 0, coeffs[3] or 0, coeffs[4] or 0
    local l = M.number(level, "level")
    if not force and l < 2 then return M.round(0.0 + a + b + c + d, 4) end
    return M.round(a*l*l*l + b*l*l + c*l + d, 4)
end

return M
