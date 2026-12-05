-- 展示用估算：一次效果按配置倍率折算为等效属性，再按触发频率换算。
-- 事件频率使用当前层第一波配置的单个普通怪作为固定参照，不读取瞬时战况。
local M = {}

local function referenceMonster(battle)
    if battle._powerReferenceLayer==battle.layer then return battle._powerReference end
    local wave=battle:waveDef(1)
    local entry=wave and wave.mons and wave.mons[1]
    local monster=entry and battle:makeMonster(entry.id,1,wave.type,1) or nil
    battle._powerReferenceLayer,battle._powerReference=battle.layer,monster
    return monster
end

function M.Calculate(battle, stats, weights, realtime, rules)
    local total=0
    local data=battle.data
    local baseInterval=realtime and rules.playerAtkBaseSec or 1
    local atkInterval=baseInterval / math.max(0.001,data.atkSpeed(stats.spd or 0))
    local monster=referenceMonster(battle)
    local dodge=monster and data.dodgeRate(stats.evasion or 0,monster.acc or 0) or 0
    local enemyInterval=monster and (realtime and rules.monsterAtkCadence(monster.tier,monster.spd,1) or 1) or math.huge
    local incoming=1/math.max(0.001,enemyInterval)
    local basicDamage=monster and (stats.atk or 0)*(battle.g.normalAtkCoef or 1)
        *(1-data.defReduction(monster.def or 0,battle.layer))
        *data.hitRate(monster.evasion or 0,stats.acc or 0) or 0
    local kills=monster and math.min(1/atkInterval,basicDamage/atkInterval/math.max(1,monster.maxHp or 1)) or 0
    for slot=1,data.skillSlotCount() do
        local id=(battle.run.equip or {})[slot]
        local skill=id and battle:skill(id)
        if skill and not skill.passive and data.isSlotUnlocked(battle.run,slot) then
            local trigger=skill.trigger or {}
            local cooldown=(trigger.cd or 0)/10000
            if realtime and cooldown>0 then cooldown=rules.realtimeCdSec(skill.id,cooldown) end
            local frequency=0
            if trigger.type=='cooldown' or trigger.type=='hp_below' then
                if cooldown>0 and cooldown<900 then frequency=1/cooldown end
            elseif trigger.type=='on_attack_count' then
                frequency=1/(atkInterval*math.max(1,trigger.count or 1))
            elseif trigger.type=='on_basic_crit_extra' or trigger.type=='on_crit' then
                frequency=data.critRate(stats.crit or 0,stats.equipmentRatings and stats.equipmentRatings.crit)
                    /atkInterval/math.max(1,trigger.count or 1)
            elseif trigger.type=='on_hit_taken' then
                frequency=incoming*(1-dodge)/math.max(1,trigger.count or 1)
            elseif trigger.type=='on_dodge' then
                frequency=incoming*dodge/math.max(1,trigger.count or 1)
            elseif trigger.type=='on_kill' then
                frequency=kills/math.max(1,trigger.count or 1)
            elseif trigger.type=='on_shield_break' then
                -- 估算最多每次怪物命中触发；实际还受护盾覆盖率限制。
                frequency=incoming*(1-dodge)/math.max(1,trigger.count or 1)
            end
            if frequency>0 and cooldown>0 and cooldown<900 then frequency=math.min(frequency,1/cooldown) end
            for _,effect in ipairs(skill.effects or {}) do
                local value=0
                for attr,coef in pairs(effect.power or {}) do
                    value=value+(attr=='fixed' and coef or (stats[attr] or 0)*coef)
                end
                local kind=effect.type
                if kind=='direct_damage' or kind=='lifesteal_damage' or kind=='thorns' then
                    total=total+value*(weights.atk or 0)*frequency*baseInterval
                elseif kind=='heal' or kind=='shield' then
                    total=total+value*(weights.hp or 0)*frequency*baseInterval
                elseif kind=='buff_attr' and not effect.permanent then
                    local uptime=math.min(1,frequency*(effect.duration or 0)*(realtime and rules.secondPerRound or 1))
                    total=total+value*(weights[effect.attr] or 0)*uptime
                end
            end
        end
    end
    return math.floor(total+0.5)
end

return M
