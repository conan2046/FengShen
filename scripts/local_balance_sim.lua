-- 本地战斗模拟入口：复用正式 Battle、技能槽解锁和死亡重试规则。
local GD = require("gamedata")
local BalanceSim = require("balance_sim")

function Start()
    GD.LoadAll()
    GD.LoadSaves()
    print("[本地模拟] 开始：1000、5000、10000 属性点；7套构筑；3种加点档位")
    engine:BeginLongTask()
    local ok, result = pcall(BalanceSim.RunAllCuratedBudgets, { emit = true, trace = false })
    engine:EndLongTask()
    if not ok then error(result) end
    print("[本地模拟] 完成")
    engine:Exit()
end

function Stop() end
