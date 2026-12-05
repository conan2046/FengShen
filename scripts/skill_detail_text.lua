-- 即时制技能详情复用实际冷却配置；周期型效果仍由战斗内核按固定时间边界结算。
local rules=require('battle_realtime_rules')
local M={}
function M.Trigger(data,skill,realtime)
    local text=data.skillTriggerText(skill)
    if not realtime then return text end
    local rounds=skill and skill.trigger and (skill.trigger.cd or 0)/10000 or 0
    if rounds>0 then
        local seconds=rules.realtimeCdSec(skill.id,rounds)
        text=text:gsub('释放后冷却[%d%.]+回合','释放后冷却'..string.format('%g',seconds)..'秒')
    end
    return text
end
function M.Description(data,skill,context,realtime)
    local text=data.skillDescription(skill,context)
    if not realtime then
        if skill and skill.familyId==5 and (skill.treeSwordPierce or 0)>0 then
            text=text..'技能树增加的飞剑穿透仅在即时制生效；回合制仍攻击全体敌人。'
        end
        return text
    end
    local sword=rules.skillSwordConfig(skill)
    if sword then
        text=text:gsub('攻击所有敌人，对每个敌人','攻击飞剑命中的敌人，对每个敌人')
        text=text:gsub('攻击当前敌人，','攻击飞剑命中的敌人，')
        text=text..string.format('释放%d把飞剑；每把最多穿透%d个敌人，同次释放对同一敌人只结算一次；命中时击退普通敌人，首领不位移。',sword.count,sword.pierce)
    elseif skill and skill.familyId==4 then
        text=text..'护盾存在时，冰剑环绕自身；环绕冰剑不造成伤害。'
    end
    if not text:find('回合',1,true) then return text end
    -- 计时周期与 CD 是两个不同通道；周期数不直接换成精确持续秒数。
    text=text:gsub('本回合及之后(%d+)回合内','当前及之后%1个计时周期内')
    text=text:gsub('本回合','当前计时周期')
    text=text:gsub('每回合','每个计时周期')
    text=text:gsub('每(%d+)回合','每%1个计时周期')
    text=text:gsub('([%d%.]+)回合','%1个计时周期')
    text=text:gsub('回合','计时周期')
    return text..'；即时制每个计时周期为'..string.format('%g',rules.secondPerRound)..'秒，效果按周期边界结算。'
end
return M
