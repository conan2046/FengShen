--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
-- Dedicated test-only server entry. It is not required by main.lua and is not
-- executed by the existing standalone game. A two-player authenticated Maker
-- test session is required. No fallback or guessed user IDs are accepted.
local Probe = require("arena_swap_probe")

function Start()
    if not IsServerMode or not IsServerMode() then
        print("[arena-probe] not running in server mode; no test performed")
        return
    end
    if not serverCloud then
        print("[arena-probe] serverCloud unavailable; no test performed")
        return
    end
    local ids = {}
    for uid in pairs(SERVER_PLAYER_AUTH_INFOS or {}) do
        local id = tonumber(uid)
        if id and id > 0 and id % 1 == 0 then ids[#ids + 1] = id end
    end
    if #ids ~= 2 or ids[1] == ids[2] then
        print("[arena-probe] requires exactly two authenticated test players; no test performed")
        return
    end
    local key = "arena_probe_" .. tostring(os.time()) .. "_" .. tostring(math.random(100000, 999999))
    print("[arena-probe] starting isolated score swap; key=" .. key)
    local ok, err = pcall(Probe.run, serverCloud, ids[1], ids[2], key, function(passed, stage, detail)
        print("[arena-probe] result=" .. (passed and "PASS" or "FAIL")
            .. " stage=" .. tostring(stage) .. " detail=" .. tostring(detail))
    end)
    if not ok then print("[arena-probe] could not start: " .. tostring(err)) end
end

function Stop()
end
]====]
-- 旧测试服务端入口已停用，不再执行云端分数探针。
function Start() end
function Stop() end
