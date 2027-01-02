-- 只挂在正式征战的即时战斗上。出战与单次输入留在本场，已出过手和自动设置从原存档读取。
local auto=require("hero_auto")
local rules=require("hero_resources_config").rules
local M={}

function M.balance(st)
    return tonumber(st.items[tostring(rules.energyItemId)]) or 0
end

function M.format(n)
    if n<=99999 then return string.format("%d",n) end
    return require("gamedata").fmtNum(n)
end

function M.need(st)
    return auto.enabled(st.gear) and auto.energyCost(st.gear) or rules.costPerSkill
end

function M.teaching(st)
    local g=st.gear
    return not auto.enabled(g) and tonumber(g.cleared)==0 and (tonumber(g.room) or 0)==0
        and tonumber(st.sequence.cast)<3
end

function M.bind(rt,st)
    rt.command={idle=M.teaching(st) and tonumber(st.sequence.cast)==0}
end

-- 首次接敌等待一次真实操作。切房、切换模式和战败不继承上一轮的输入。
function M.sync(rt,st)
    local key=rt.command
    local enabled=auto.enabled(st.gear)
    if key.room~=rt.core.heroGear or key.wave~=rt.core.wave or key.auto~=enabled then
        key.room,key.wave,key.auto=rt.core.heroGear,rt.core.wave,enabled
        key.pending,key.ready=false,false
    end
    if enabled then key.idle=false end
    key.short=M.balance(st)<M.need(st)
    return key
end

function M.press(rt,st)
    local key=M.sync(rt,st)
    if key.short then return "short" end
    if key.idle then key.idle=false;return "start" end
    if rt.state=="bossReady" then return "boss" end
    if rt.state~="combat" or rt.core.state=="dead" then return "wait" end
    if key.pending or rt.playerAtkTimer>0 or #rt.swords.windups>0 then return "cooldown" end
    -- 自动期间也可主动提交这一轮，与自动共享同一个出手机会。
    if not key.ready and not key.auto then return "wait" end
    key.pending=true
    return "attack"
end

-- 只在正式战斗已找到射程内的目标且前摇、冷却结束时消费输入。
function M.consume(rt,target)
    local key=rt.command
    if not key then return true end
    -- 与 gameui_battlefield 的怪物淡入同步，教学暂停时必须已看见敌人。
    if not key.auto and (target.rt.entering or target.rt.spawnDt<.45) then return false end
    key.ready=true
    if key.short or not (key.auto or key.pending) then return false end
    key.pending,key.ready=false,false
    return true
end

function M.paused(rt,st,blocked)
    local key=M.sync(rt,st)
    if key.idle then return true end
    if rt.state~="combat" and rt.state~="advance" then return false end
    if not key.auto and blocked then key.pending=false;return true end
    if key.short and #rt.core.heroGear.queue==0 and #rt.swords.windups==0
        and #rt.swords.active==0 and #rt.swords.casts==0 and #rt.skillSwordVolleys==0 then
        return true
    end
    return key.ready and not key.pending and M.teaching(st) and tonumber(st.sequence.cast)==0
end

return M
