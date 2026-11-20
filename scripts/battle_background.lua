-- 资源路径与轮换规则来自 Luban；层数从 1 开始，每组按顺序循环。
local Data = require('data')
local rule = assert(Data.global.battleBackground, '缺少战斗背景配置')
assert(rule.layersPerImage > 0 and #rule.sequence > 0, '无效战斗背景轮换配置')
for _, key in ipairs(rule.sequence) do assert(Data.assets[key], '缺少战斗背景资源: '..key) end
local M = {}

function M.Get(layer)
    layer = math.max(1, math.floor(tonumber(layer) or 1))
    local index = math.floor((layer - 1) / rule.layersPerImage) % #rule.sequence + 1
    return Data.assets[rule.sequence[index]], index
end

return M
