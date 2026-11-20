--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
-- Pure arena rules. Cloud state, authentication and atomic updates belong to
-- the future authoritative service, not to this module.
local M = {}

local function positiveInteger(value)
    return type(value) == "number" and value == value and value < math.huge
        and value >= 1 and value % 1 == 0
end

function M.displayRanges(myRank, config)
    if not positiveInteger(myRank) then return nil, "排名暂不可用" end
    local top = assert(config.topDisplayCount, "竞技场缺少前排名展示数量")
    local ahead = assert(config.displayAheadCount, "竞技场缺少附近排名展示数量")
    local limit = assert(config.maxChallengeDistance, "竞技场缺少挑战距离")
    if myRank <= limit then return { { first = 1, last = myRank } } end
    local firstNearby = math.max(1, myRank - ahead)
    if firstNearby <= top + 1 then return { { first = 1, last = myRank } } end
    return { { first = 1, last = math.min(top, myRank) }, { first = firstNearby, last = myRank } }
end

-- This only controls whether a button is shown in a snapshot; it never grants
-- permission to fight. A fresh server lookup is mandatory when clicked.
function M.showChallengeButton(myRank, targetRank, config)
    if not positiveInteger(myRank) or not positiveInteger(targetRank) or targetRank >= myRank then return false end
    local limit = assert(config.maxChallengeDistance, "竞技场缺少挑战距离")
    local ahead = assert(config.displayAheadCount, "竞技场缺少附近排名展示数量")
    if myRank > limit then return targetRank >= myRank - ahead end
    return myRank - targetRank <= limit
end

function M.canChallenge(myRank, targetRank, config)
    if not positiveInteger(myRank) or not positiveInteger(targetRank) then return nil, "排名获取失败，请重试。" end
    local distance = myRank - targetRank
    local limit = assert(config.maxChallengeDistance, "竞技场缺少挑战距离")
    if distance < 1 or distance > limit then return false, "排名已变化，请刷新竞技榜单。" end
    return true
end

-- Call only after a successful authorized victory. These are the ranks read at
-- settlement, not ranks captured when the list was opened or battle started.
function M.victorySwap(myRank, targetRank)
    if not positiveInteger(myRank) or not positiveInteger(targetRank) or myRank == targetRank then
        return nil, "结算排名无效"
    end
    return { attackerRank = targetRank, defenderRank = myRank, refreshLeaderboard = true }
end

return M
]====]
-- 模块暂时停用；主入口不再加载。
return {}
