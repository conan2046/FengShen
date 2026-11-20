-- 主线排行榜规则独立于可重置的战斗统计。
local system = require("system_config_data")
local M = system.ranks
M.unlockLayer = system.featureUnlock.rank

function M.Unlocked(bestLayer)
    return (tonumber(bestLayer) or 0) >= M.unlockLayer
end

return M
