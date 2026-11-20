-- 离线收益规则；保存在独立模块，避免修改由表格生成的 data.lua。
local M = require("system_config_data").offline

function M.PointsForSeconds(seconds)
    seconds = math.max(0, tonumber(seconds) or 0)
    return math.min(M.maxPoints, math.floor(math.max(0, seconds - M.graceSeconds) / M.secondsPerPoint))
end

function M.Pending(existing, seconds)
    local pending = math.max(0, math.floor(tonumber(existing) or 0))
    return math.min(M.maxPoints, pending + M.PointsForSeconds(seconds))
end

return M
