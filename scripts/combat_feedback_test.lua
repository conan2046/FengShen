-- GM 战斗反馈验收配装：只生成独立测试 run，不读写主线进度。
local M = {}

function M.Build(GD)
    local Sim = require("balance_sim")
    local source
    for i = 1, Sim.TestScenarioCount() do
        local candidate = Sim.GetTestScenario(i)
        if candidate.buildName == "crit_burst" and candidate.profile == "late" and candidate.pointBudget == 10000 then
            source = candidate
            break
        end
    end
    assert(source, "缺少暴击爆发后期10000点测试预设")
    -- 沿用现有暴击流六个家族，第七槽补回春咒；全部选当前最高品质。
    local families = {9, 8, 19, 17, 12, 14, 7}
    local quality = GD.qList[#GD.qList].id
    local equip = {}
    for slot, family in ipairs(families) do
        for _, skill in pairs(GD.skillsById) do
            if skill.familyId == family and skill.quality == quality then equip[slot] = skill.id; break end
        end
        assert(equip[slot], "缺少最高品质技能家族: " .. family)
    end
    assert(#equip == GD.skillSlotCount(), "反馈测试技能数与槽位数不一致")
    -- 同样10000点，预留生存投入，避免100层首波很快战败而看不到连续施法。
    source.alloc.atk = source.alloc.atk - 1000
    source.alloc.hp = source.alloc.hp + 1000
    source.alloc.crit = source.alloc.crit - 500
    source.alloc.def = source.alloc.def + 500
    source.layer, source.bestLayer, source.bestWave, source.startWave = 100, 100, 0, 1
    source.equip, source.simSeed = equip, 1105100
    return source
end

return M
