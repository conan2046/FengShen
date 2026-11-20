-- 主线和试炼使用同一组表格权重；权重相同时沿用原来的随机调用。
local M = {}
local config = require("system_config_data").wheel
function M.Choose(rng)
    local weights = config.weights
    assert(type(weights) == "table" and #weights == 32, "转盘权重必须有32项")
    local total, equal = 0, true
    for i, weight in ipairs(weights) do
        assert(type(weight)=="number" and weight>=0 and weight<math.huge, "转盘权重无效")
        total = total + weight
        if weight ~= weights[1] then equal = false end
    end
    assert(total > 0, "转盘权重合计必须大于0")
    if equal then
        if rng and rng.float then return math.min(#weights, math.floor(rng:float() * #weights) + 1) end
        if rng and rng.range then return rng:range(1, #weights) end
        return math.random(1, #weights)
    end
    local x
    if rng and rng.float then x = rng:float()
    elseif rng and rng.range then x = (rng:range(1, 1000000)-1)/1000000
    else x = math.random() end
    local point = math.min(x, 1-1e-12) * total
    for i, weight in ipairs(weights) do
        if point < weight then return i end
        point = point - weight
    end
    error("转盘权重抽取失败")
end
return M
