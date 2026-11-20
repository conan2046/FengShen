--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
-- Independent Maker server probe; not loaded by the game.
-- Invoke only in an authorized isolated test environment with two test user IDs
-- and a fresh key beginning with arena_probe_. This intentionally leaves the
-- test key in place so results can be inspected; it never touches existing keys.
local M = {}

function M.run(cloud, userA, userB, key, done)
    assert(cloud and cloud.BatchGet and cloud.BatchCommit and cloud.GetRankList)
    assert(type(userA) == "number" and userA > 0 and type(userB) == "number" and userB > 0 and userA ~= userB)
    assert(type(key) == "string" and key:match("^arena_probe_[%w_]+$") and #key <= 48)
    assert(type(done) == "function")
    local ended = false
    local function finish(ok, stage, detail)
        if ended then return end
        ended = true
        done(ok, stage, detail)
    end
    local function errorAt(stage)
        return function(code, message) finish(false, stage, tostring(code) .. ": " .. tostring(message)) end
    end
    local function timeoutAt(stage)
        return function() finish(false, stage, "timeout; commit outcome may be unknown") end
    end
    local function readBoth(cb, stage)
        cloud:BatchGet():Player(userA):Player(userB):Key(key):Fetch({
            ok = function(rows)
                if ended then return end
                local values = {}
                for _, row in ipairs(rows or {}) do
                    values[row.userId] = row.iscore and row.iscore[key]
                end
                cb(values)
            end,
            error = errorAt(stage), timeout = timeoutAt(stage),
        })
    end
    local function verifyRanking()
        cloud:GetRankList(key, 1, 10, {
            ok = function(rows)
                if ended then return end
                local ranks = {}
                for index, row in ipairs(rows or {}) do ranks[row.userId or row.player] = index end
                if ranks[userA] == 1 and ranks[userB] == 2 then
                    finish(true, "complete", "A and B exchanged scores; server ranking reflects the exchange")
                else
                    finish(false, "ranking", "score swap committed; ranking did not show A=1 and B=2 in this read")
                end
            end,
            error = errorAt("ranking"), timeout = timeoutAt("ranking"),
        })
    end
    local function swap()
        cloud:BatchCommit("arena probe swap")
            :ScoreSetInt(userA, key, 200)
            :ScoreSetInt(userB, key, 100)
            :Commit({ ok = function()
                if ended then return end
                readBoth(function(values)
                    if values[userA] ~= 200 or values[userB] ~= 100 then
                        finish(false, "swap-read", "scores did not match after commit")
                        return
                    end
                    verifyRanking()
                end, "swap-read")
            end, error = errorAt("swap"), timeout = timeoutAt("swap") })
    end
    readBoth(function(values)
        if values[userA] ~= nil or values[userB] ~= nil then
            finish(false, "preflight", "probe key already exists; choose a new key")
            return
        end
        cloud:BatchCommit("arena probe seed")
            :ScoreSetInt(userA, key, 100)
            :ScoreSetInt(userB, key, 200)
            :Commit({ ok = function()
                if ended then return end
                readBoth(function(seed)
                    if seed[userA] ~= 100 or seed[userB] ~= 200 then
                        finish(false, "seed-read", "seed scores did not match")
                        return
                    end
                    swap()
                end, "seed-read")
            end, error = errorAt("seed"), timeout = timeoutAt("seed") })
    end, "preflight")
end

return M
]====]
-- 模块暂时停用；主入口不再加载。
return {}
