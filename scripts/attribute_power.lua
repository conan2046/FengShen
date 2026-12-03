-- 通用属性战力换算；权重由配置表提供，属性键与战斗面板一致。
local M = {}

---@param attributes table<string, number>
---@param weights table<string, number>
---@return integer
function M.Calculate(attributes, weights)
    assert(type(attributes)=='table', '战力计算缺少属性')
    assert(type(weights)=='table', '战力计算缺少属性权重配置')
    local total=0
    for key,weight in pairs(weights) do
        local value=attributes[key]
        if value ~= nil then
            assert(type(value)=='number' and type(weight)=='number', '战力属性和权重必须为数值')
            total=total+value*weight
        end
    end
    return math.floor(total+0.5)
end

return M
