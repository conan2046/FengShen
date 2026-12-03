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
    if not realtime or not text:find('回合',1,true) then return text end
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
