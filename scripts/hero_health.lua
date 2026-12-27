-- 战斗实例持有，不能写回永久面板。所有时间均为战斗毫秒。
local A=require("hero_attributes")
local X=require("hero_math")
local war=require("hero_stats_config").war
local W,round=X.W,X.round
local M={}

function M.new(panel,hp)
    local max=A.get(panel,6)
    assert(max>0 and (not hp or (hp>=0 and hp<=max)),"生命范围无效")
    return {panel=panel,hp=hp or max,shields={},absorbs={},limits={},delays={},nextRegen=1000}
end

function M.shield(caster,base,scale,feeCount,feeScale,flat)
    local value=round(base*(scale/W+feeCount*feeScale/W)+flat)
    return round(value*(1+A.get(caster,11)/W)*math.max(0,1+A.get(caster,162)/W))
end

-- 灵宠护盾的到期时间沿用动作系统的秒，主角和灵宠共用相同的消耗顺序。
function M.takePetShield(unit,seconds,amount)
    local s=unit.petShield
    if not s then return amount end
    if seconds>=s.expiresAt then unit.petShield=nil;return amount end
    local absorbed=math.min(s.amount,math.max(0,amount))
    s.amount=s.amount-absorbed
    if s.amount<=0 then unit.petShield=nil end
    return amount-absorbed
end

-- 按 Buff、层的添加顺序存入，后加先扣。
local function consume(stack,value)
    local total=0
    while value>0 and #stack>0 do
        local top=stack[#stack]
        local spent=math.min(top,value)
        if spent==top then table.remove(stack) else stack[#stack]=top-spent end
        total=round(total+spent,4)
        value=round(value-spent,4)
    end
    return total
end

local function protect(target,damage,now)
    local rule=target.protection
    if not rule then return damage end
    local cap=(rule.sectionHp or A.get(target.panel,6))*rule.percentage/W
    rule.history=rule.history or {}
    local used=0
    for i=#rule.history,1,-1 do
        local row=rule.history[i]
        if row.time<=now-rule.time then table.remove(rule.history,i)
        else used=used+row.amount end
    end
    local amount=used>=cap and 0 or math.min(damage,round(cap-used))
    table.insert(rule.history,{time=now,amount=amount})
    return amount
end

function M.defer(delays,main,extra)
    local fraction=1-war.injurePercent/W
    local first,second=main*fraction,extra*fraction
    local delayed=main-first+(extra-second)
    table.insert(delays,{main=first-main,additional=second-extra,elapsed=0,pending=0,left=delayed})
    return first,second,delayed
end

function M.apply(target,hit,now)
    local main,extra=math.max(1.0,-hit.main),math.max(0.0,-hit.additional)
    local result={raw=main+extra,absorbed=0.0,lost=0.0,vampBase=0.0,delayed=0.0}
    if target.ignoreHP or target.invincible then result.vampBase=result.raw; return result end
    if target.injure and not hit.tick then
        main,extra,result.delayed=M.defer(target.delays,main,extra)
    end
    if not hit.disableShield then
        local had=#target.shields>0
        local left,other=main,extra
        if target.petShield then
            left=M.takePetShield(target,now/1000,main)
            other=M.takePetShield(target,now/1000,extra)
        end
        result.shieldMain=main-left+consume(target.shields,left)
        result.shieldExtra=extra-other+consume(target.shields,other)
        result.absorbed=result.shieldMain+result.shieldExtra
        result.broken=had and #target.shields==0
    end
    if target.disableDecHp then result.vampBase=result.raw; return result end
    local remaining=main+extra-result.absorbed
    if remaining<=0 then return result end
    local amount=protect(target,remaining,now)
    local max=target.maxHp or A.get(target.panel,6)
    if not hit.real then
        for _,buff in ipairs(target.limits) do
            if buff.layers>0 and buff.rate>0 then
                local cap=round(max*buff.rate/W)
                if amount>cap then
                    amount=cap
                    buff.layers=buff.layers-1
                    break
                end
            end
        end
    end
    local before=target.hp
    result.vampBase=math.min(before,amount)
    target.hp=math.min(max,before-result.vampBase)
    if result.vampBase>0 and target.minHpRate then
        target.hp=math.max(target.hp,round(max*target.minHpRate/W))
    end
    result.lost=math.max(0.0,before-target.hp)
    result.dead=target.hp==0
    return result
end

-- 源 run 每帧每条至多结算一次，延伤可被护盾吸收，不再拆分，也不再触发吸血。
function M.tickDelays(delays,dt,apply)
    local i=1
    while i<=#delays do
        local d=delays[i]
        d.elapsed,d.pending=d.elapsed+dt,d.pending+dt
        if d.pending>=war.injureTime then
            local ratio=war.injureTime/war.injureTotalTime
            local main,extra=round(d.main*ratio),round(d.additional*ratio)
            d.left=d.left-math.abs(main+extra)
            d.pending=d.pending-war.injureTime
            apply(main,extra)
        end
        if d.left<=0 or d.elapsed>=war.injureTotalTime then table.remove(delays,i)
        else i=i+1 end
    end
end
function M.tick(target,dt,now)
    local events={}
    M.tickDelays(target.delays,dt,function(main,extra)
        local event=M.apply(target,{main=main,additional=extra,tick=true},now)
        event.vampBase=0
        events[#events+1]=event
    end)
    return events
end

function M.heal(target,value)
    if value<=0 then return 0 end
    value=math.max(0,value-consume(target.absorbs,value))
    local max=target.maxHp or A.get(target.panel,6)
    local cap=max*(1-(target.injuryRate or 0)/W)
    if value<=0 or target.ignoreHP or target.hp>=cap then return 0 end
    local before=target.hp
    target.hp=math.min(max,round(math.min(cap,before+value)))
    return target.hp-before
end

local function treatment(panel,base,bonus)
    local rate=1+(A.get(panel,54)-A.get(panel,55))/W+(bonus or 0)
    return round(base*math.max(0,rate)*math.max(0,1+A.get(panel,161)/W))
end

M.treatment=treatment
-- 常驻和临时的每秒回复共用角色时钟。由各战场的治疗入口处理吸收与表现。
function M.regenAmount(target,now,panel,bonusRate,bonusHealing)
    local max,rate=target.maxHp or A.get(panel,6),A.get(panel,104)+(bonusRate or 0)
    if target.hp<=0 or target.hp>=max or rate<=0 or now<(target.nextRegen or 1000) then return 0 end
    target.nextRegen=now+1000
    return treatment(panel,max*rate/W,bonusHealing)
end
function M.regen(target,now)
    return M.heal(target,M.regenAmount(target,now,target.panel))
end

-- 仅在允许吸血、双方处于敌对阵营且来源在场时调用。
function M.vamp(owner,enemy,event,rng)
    local rate=A.get(owner.panel,58)-A.get(enemy.panel,59)
    if event.vampBase<=0 or rate<=0 or W*rng()>A.get(owner.panel,56) then return 0 end
    return M.heal(owner,round(rate/W*event.vampBase))
end

-- 每个实际弹道、Buff 或持续技各建一次，关联效果复用原对象。普通 pAction 用空表。
function M.hitSource(kind,rule)
    if kind=="Bullet" then
        assert(rule and (rule.struType=="Times" or rule.struType=="No"),"缺少弹道击回配置")
        return {kind=kind,rule=rule,isLive=true,sum=0}
    end
    assert(kind=="SkillBuff" or kind=="SkillContinue","未知击回来源")
    return {kind=kind,lastVampAt=kind=="SkillBuff" and -1 or 0}
end

local function takeHit(source,now)
    if not source then return false end
    local max=1
    if source.kind=="Bullet" then
        local rule=source.rule
        if not source.isLive or rule.struType~="Times" then return false end
        if rule.count>0 and source.sum>=rule.count then return false end
        max=rule.sameMax
        -- 原函数仅在 sameMax 未开启时递增总计数。sameMax 按 timeWar 分桶。
        if max<=0 then
            if rule.count>0 then source.sum=source.sum+1 end
            return true
        end
    elseif source.kind=="SkillBuff" or source.kind=="SkillContinue" then
        -- JS 的 0 为假。Continue 初值 0，Buff 初值 -1。
        if source.lastVampAt==0 or source.lastVampAt==now then return false end
        source.lastVampAt=now
        return true
    else
        assert(not source.kind,"未知击回来源")
    end
    source.times=source.times or {}
    local used=source.times[now] or 0
    if used>=max then return false end
    source.times[now]=used+1
    return true
end

-- 来源由同一次动作共用，不能为每只怪重建。按先命中的有效快照结算。
function M.actionHeal(owner,enemy,action,now,kind,group,bonusRate,bonusHealing)
    if kind~="HurtSkill" and kind~="HurtCa" then return 0 end
    local a=owner.panel
    local rate=A.get(a,57)+(bonusRate or 0)
    if rate==0 then return 0 end
    if group and group~=0 then rate=rate+A.get(a,114,group) end
    if rate==0 or not takeHit(action,now) then return 0 end
    local value=treatment(a,A.get(a,4)*((rate-A.get(enemy.panel,103))/W),bonusHealing)
    return M.heal(owner,math.max(1,value))
end

return M
