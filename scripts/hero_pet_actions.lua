-- 灵宠动作使用独立随机流。临时状态跟随参战实例，不写回常驻面板。
local A=require("hero_attributes")
local H=require("hero_health")
local Battle=require("hero_pet_battle")
local Timing=require("hero_timing")
local Pet=require("realtime_pet")
local M={}
local function roll(core,rate) return core.activePetRng:float()<rate end
local function heal(p,amount)
    if p.alive then
        p.hp=math.min(p.maxHp,p.hp+H.treatment(p.panel,amount,p.effects and p.effects.healing))
    end
end
local function energy(p,n)
    local e=p.effects
    local bonus=A.get(p.panel,95)/10000+(e.charge or 0)+(e.restoreBonus or 0)
    p.energy=math.min(p.energyCap,p.energy+n*math.max(0,1+bonus))
end
local function ownerEnergy(core,n)
    local art=core.heroGear.art
    if art then art.energy=math.min(A.get(core.heroGear.petOwner,94),art.energy+n) end
end
local function shield(p,amount,untilTime,caster)
    local value=H.shield((caster or p).panel,amount,10000,0,0,0)
    if value<=0 then return end
    p.petShield={amount=value,expiresAt=untilTime}
    return p.petShield
end
local function protect(unit,n,t)
    unit.petProtection={count=n,expiresAt=t+10}
end
function M.absorb(unit,t,dmg)
    local s=unit.petProtection
    if s and t<s.expiresAt and s.count>0 and dmg>unit.maxHp*.05 then
        s.count=s.count-1
        return math.floor(unit.maxHp*.05)
    end
    return dmg
end
local function effects(p)
    if not p.effects then
        p.effects={summons={},blessings={},poison={},stacks=0}
    end
    return p.effects
end
local function summon(core,p,commander)
    local e=effects(p)
    local count=0
    for _,u in ipairs(e.summons) do if u.commander==commander then count=count+1 end end
    if count>=(commander and 5 or 10) then return end
    e.summons[#e.summons+1]={commander=commander,untilTime=core.time+(commander and 10 or 5),next=core.time}
    if not commander then Battle.addStack(p) end
end
local function slow(m,amount,t)
    m.slow,m.slowTo=amount,t
end
local function vulnerable(m,n,t)
    m.petVulnerable=(t<(m.petVulnerableTo or 0) and m.petVulnerable or 0)+n
    m.petVulnerableTo=t+5
end
-- 按异常种类计数，同类多个来源不能让落雷重复获得暴击率。
local function ailments(e,m)
    local poison=e.poison[m]
    return (poison and poison.left>0 and 1 or 0)+(m.heroWound and 1 or 0)
        +(m.burns and next(m.burns) and 1 or 0)
end

local function strike(core,p,m,scale,skill,element,name,action,kind)
    if not m or not m.alive then return end
    local t,id,e=core.time,p.spec.s.item,effects(p)
    -- 反震可能在多段动作中击倒主宠。保留阵亡技和已独立生效的召唤、持续伤害。
    if not p.alive and not kind and not (id==6011 and skill) then return end
    local dots=id==6026 and ailments(e,m) or 0
    local crit=skill and not kind and dots*3000 or 0
    local hit,defender=Battle.hit(core,p,m,false,scale,skill,element,kind,crit)
    -- 闪避结果没有伤害类型，仍须让表现层识别独立召唤物的攻击。
    if hit.dodged and kind then hit.kind=kind end
    if not hit.dodged then
        if core.riftBalance and core.riftAffixes.block(m,hit,core) then return end
        if p.alive and hit.kind=="HurtSkill" then
            local bonus=t<(e.recoverUntil or 0) and e.recover*10000 or 0
            if t<(p.rallyTo or 0) then bonus=bonus+(p.rallyHeal or 0) end
            H.actionHeal(p,{panel=defender},action or {},math.floor(t*1000+.5),hit.kind,nil,bonus,e.healing)
        end
        if t<(m.petVulnerableTo or 0) then hit.dmg=math.floor(hit.dmg*(1+.01*m.petVulnerable)) end
        if t<(m.petBrand or 0) then hit.dmg=math.floor(hit.dmg*1.2) end
        if e.commanders then hit.dmg=math.floor(hit.dmg*(1+e.commanders*.3)) end
        if core.arena or core.invasion or core.towerFx then hit.petSource=p end
        core:applyDamage(m,hit.dmg,name or p.def.name,true,nil,hit.crit,(core.arena or core.riftBalance or core.invasion or core.towerFx) and hit or nil)
        hit.petSource=nil
        if (core.arena or core.riftBalance) and p.alive and m.alive and (hit.kind=="HurtAttack" or hit.kind=="HurtSkill") then
            local back=Battle.reflected(core,p,m,defender)
            if back then M.receive(core,p,m,{kind="HurtCa",dmg=back}) end
        end
        if hit.kind=="HurtDot" then
            core:emit("onActivePet","attack",p,m,hit)
            return hit
        end
        local rate=p.passive[1]
        if id==6021 and hit.extra then
            Battle.addStack(p)
        elseif id==6022 then heal(p,p.maxHp*rate)
        elseif id==6024 and not m.alive and t<(m.petBrand or 0) then summon(core,p,false)
        elseif id==6025 and hit.extra and (m.petCut or 0)>t then heal(p,(p.maxHp-p.hp)*p.args[2])
        elseif id==6026 then energy(p,p.energyCap*rate*(1+(skill and 0 or dots)))
        elseif id==6027 and roll(core,.5) then energy(p,rate)
        elseif id==6029 and not skill and hit.crit then
            heal(p,(p.maxHp-p.hp)*rate)
            e.charged=true
            if e.stacks<20 then
                e.stacks=e.stacks+1
                p.panel.values[70]=A.get(p.panel,70)+p.passive[2]*10000
            end
        elseif id==6030 then energy(p,p.energyCap*(rate+(not m.alive and p.passive[2] or 0)))
        elseif id==6033 and #e.blessings<3 and roll(core,.2) then e.blessings[#e.blessings+1]=t+30
        elseif id==6034 and hit.crit and roll(core,.2) then
            local old=p.petProtection
            protect(p,1+(old and t<old.expiresAt and old.count or 0),t)
            energy(p,rate)
        end
    end
    core:emit("onActivePet","attack",p,m,hit)
    return not hit.dodged and hit
end
local function around(core,target,range,fn)
    fn(target)
    if not target.rt or not target.rt.wx then return end
    for _,m in ipairs(core.monsters or {}) do
        if m~=target and m.alive and m.rt and m.rt.wx and math.abs(m.rt.wx-target.rt.wx)<=range then fn(m) end
    end
end
local function repeats(core,p)
    if p.spec.s.item~=6023 then return 1 end
    local n=core.activePetRng:float()
    return n<p.passive[2] and 3 or n<p.passive[1]+p.passive[2] and 2 or 1
end
local function attack(core,p,m)
    local a,e,t=p.attack,effects(p),core.time
    local id=a.id
    local charged=e.charged
    e.charged=nil
    local thrust=id==60280 and roll(core,.2)
    local actions
    local function hit(u)
        for i=1,a.hits do
            actions[i]=actions[i] or {}
            local h=strike(core,p,u,thrust and 1.5 or a.multiplier/10000,false,a.element,a.name,actions[i])
            if h then
                if id==60200 and roll(core,.5) then vulnerable(u,1,t)
                elseif id==60230 then slow(u,.15,t+5)
                elseif id==60240 and roll(core,.05) then summon(core,p,false)
                elseif id==60260 then
                    e.poison[u]={next=t+1,left=5}
                    if core.riftBalance then
                        u.petPoison=e.poison
                        core.riftAffixes.dotApplied(u,core)
                    end
                elseif id==60310 and roll(core,.1) then
                    energy(p,30)
                    if u.energy then Battle.drain(u,30) end
                end
            end
        end
    end
    if id==60270 and m.rt then
        for _,u in ipairs(core.monsters or {}) do
            if u.alive and u.rt and (u.rt.wx or 0)>(m.rt.wx or 0) then m=u end
        end
    end
    for _=1,repeats(core,p) do
        if not p.alive or not m.alive then break end
        actions={}
        if id==60010 or id==60050 or id==60090 or id==60100 or id==60130 or id==60150
            or id==60170 or id==60220 or id==60270 or id==60300 or id==60310 then around(core,m,a.range,hit)
        else hit(m) end
        if not p.alive then return end
        energy(p,a.gain*(1+(e.frenzy or 0)))
    end
    if charged then strike(core,p,m,1.2,true,"Ele",a.name) end
    if thrust then shield(p,p.maxHp*.1,t+2) end
    if id==60270 then e.accel=(e.accel or 0)+.15 end
    if id==60250 then
        e.echo=(e.echo or 0)+1
        p.panel.values[49]=A.get(p.panel,49)+p.passive[1]*10000
    end
end
local function cast(core,p,m)
    local t,e,a,args=core.time,effects(p),p.active,p.args
    local id,first,second=a.id,args[1],args[2]
    local player=core.player
    local actions={}
    local function hit(u)
        local n=first
        if id==60301 and u.hp<u.maxHp*.3 then n=n*2 end
        if id==60331 then n=n/a.hits end
        for i=1,a.hits do
            actions[i]=actions[i] or {}
            local h=strike(core,p,u,n,true,a.element,a.name,actions[i])
            if h then
                if id==60141 then slow(u,second,t+5)
                elseif id==60161 and h.crit and second then vulnerable(u,second,t)
                elseif id==60181 then
                    require("hero_skill_battle").stun(core,nil,p.panel,u,1)
                    if second then heal(p,p.maxHp*second*(h.crit and 2 or 1)) end
                elseif id==60231 then
                    if second then u.petEnergyDown,u.petEnergyTo=second,t+5 end
                    if roll(core,.4) then require("hero_skill_battle").stun(core,nil,p.panel,u,2) end
                elseif id==60241 then
                    if u.alive then u.petBrand=t+5 else summon(core,p,false) end
                elseif id==60251 then
                    u.petCut=t+8
                    if args[3] then heal(p,(p.maxHp-p.hp)*args[3]) end
                elseif id==60261 and second then
                    u.petBreakStacks=math.min(5,1+(t<(u.petBreakTo or 0) and u.petBreakStacks or 0))
                    u.petBreak,u.petBreakTo=second*10000*u.petBreakStacks,t+5
                elseif id==60291 then
                    require("hero_skill_battle").stun(core,nil,p.panel,u,2)
                    strike(core,p,u,second,true,"Ele",a.name)
                    if args[3] then e.critTo=t+5 end
                elseif id==60331 and t>=(u.petSpellReady or 0) then
                    -- 五段中首次命中触发破法。同一目标有五秒触发间隔。
                    u.petSpellTo,u.petSpellReady=t+4,t+5
                    if u.energy or u.art then Battle.drain(u,40) end
                    if p.spec.step>=2 then
                        u.chillTo,u.moveSlowTo,u.moveSlow=t+5,t+5,.35
                    end
                end
            end
        end
    end
    if id==60101 or id==60171 then
        e.guard,e.guardTo=first,t+6
    elseif id==60191 or id==60211 then
        local duration=id==60191 and 6 or 8
        local function boost(unit)
            if id==60191 then return first,0 end
            local high,other=unit.hp>=unit.maxHp*.5,args[3] or 0
            return first*(high and 1 or other),second*(high and other or 1)
        end
        e.haste,e.recover=boost(p)
        player.petHaste,player.petRecover=boost(player)
        e.hasteTo,e.recoverUntil,player.petHasteTo=t+duration,t+duration,t+duration
        if id==60191 and second then e.restore,e.restoreNext=t+duration,t+1 end
    elseif id==60201 then
        heal(p,p.maxHp*first)
        core:healPlayer(H.treatment(p.panel,player.maxHp*first),nil,"pet_heal")
        ownerEnergy(core,first*A.get(core.heroGear.petOwner,94))
        if second then
            e.healing,e.charge,e.blessTo=second,args[3],t+6
            player.petHealing,player.petCharge,player.petBlessTo=second,args[3],t+6
        end
    elseif id==60221 then
        strike(core,p,m,first,true,"Phy",a.name)
        around(core,m,a.range,function(u)
            if strike(core,p,u,second,true,"Phy",a.name,actions) and args[4] then heal(p,(p.maxHp-p.hp)*args[4]) end
        end)
        e.guard,e.guardTo=args[3],t+8
    elseif id==60271 then
        e.accel,e.beamCount=0,0
        e.attach=t+8
        player.petGuard,player.petGuardTo=first,e.attach
    elseif id==60311 then
        heal(p,p.maxHp*first)
        local s=shield(player,player.maxHp*second,t+8,p)
        if s then s.guard=.4 end
        e.leap=t+a.castMs/1000
    elseif id==60341 then
        local layers=args[3] or 2
        protect(p,layers,t)
        protect(player,layers,t)
        e.guard,e.guardTo,e.regen=first,t+4.5,second
        player.petGuard,player.petGuardTo=first,t+4.5
    else
        if id==60181 or id==60251 then hit(m) else around(core,m,a.range,hit) end
        if id==60241 then summon(core,p,true) end
        if id==60251 then
            e.echo=(e.echo or 0)+1
            p.panel.values[49]=A.get(p.panel,49)+p.passive[1]*10000
        end
        if id==60281 then
            shield(p,p.maxHp*second,t+6)
            shield(player,player.maxHp*second,t+6,p)
        end
    end
    core:emit("onActivePet","skill",p,m)
end
local function ready(p,id)
    local a=p.active
    if not a or id==6011 or id==6015 or p.skillLeft>0 then return end
    -- 每阶主动表已经包含觉醒减耗。
    if p.energy>=a.fee then return a.fee end
end
-- 后排施法沿用主线远程标准。仅调整取敌距离，群攻仍读各自的原始半径。
local CAST_REACH=400
function M.reach(p,minimum)
    local action=ready(p,p.spec.s.item) and p.active or p.attack
    return math.max(minimum,CAST_REACH,action.range)
end
function M.update(core,p,dt,m)
    local e,id,t=effects(p),p.spec.s.item,core.time
    if e.blessTo and t>=e.blessTo then e.healing,e.charge,e.blessTo=nil,nil,nil end
    e.restoreBonus=t<(p.restoreTo or 0) and .2 or nil
    while e.blessings[1] and e.blessings[1]<=t do table.remove(e.blessings,1) end
    if not e.ready then
        e.ready=true
        if id==6034 then protect(p,3,t) end
    end
    for u,x in pairs(e.poison) do
        if not u.alive or x.left<=0 then e.poison[u]=nil
        elseif t>=x.next then
            strike(core,p,u,.3,true,"Ele","翎毒",nil,"HurtDot")
            x.left,x.next=x.left-1,x.next+1
        end
    end
    local commanders=0
    for i=#e.summons,1,-1 do
        local unit=e.summons[i]
        if t>=unit.untilTime then
            table.remove(e.summons,i)
            heal(p,(p.maxHp-p.hp)*p.passive[1])
        else
            if unit.commander then commanders=commanders+1 end
            if t>=unit.next and m and m.alive then
                strike(core,p,m,1,false,"Phy",unit.commander and "天将" or "天兵",nil,"HurtAttack")
                unit.next=t+1
            end
        end
    end
    e.commanders=commanders
    core.player.petCommand=commanders
    if not p.alive then
        Pet.Update(p,dt,nil,{event=function(kind)
            if kind=="revive" and core.heroGear.petOwner then Battle.enter(core,p) end
            core:emit("onActivePet",kind,p)
        end})
        return
    end
    while e.restoreNext and e.restoreNext<=t and e.restoreNext<=e.restore do
        energy(p,p.args[2])
        ownerEnergy(core,p.args[2])
        e.restoreNext=e.restoreNext+1
    end
    local bonus=e.regen and t<e.guardTo and e.regen*10000 or 0
    local amount=H.regenAmount(p,math.floor(t*1000+.5),p.panel,bonus,e.healing)
    if amount>0 then p.hp=math.min(p.maxHp,p.hp+amount) end
    if id==6015 then energy(p,3*dt) end
    if id==6020 then e.frenzy=(1-p.hp/p.maxHp)*100*p.passive[1] end
    local aura=Battle.opposingAura(core)
    local haste=1+Timing.haste(p.panel,aura and aura[105])/10000+(e.frenzy or 0)+(e.accel or 0)+commanders*.1
    if t<(e.hasteTo or 0) then haste=haste+e.haste end
    if id==6024 and p.args[2] then
        local count=#e.summons+(core.player.hp>0 and 1 or 0)
        local art=core.heroGear.art
        for _,u in ipairs(art and art.allies or {}) do
            if u.hp>0 and t<u.untilTime then count=count+1 end
        end
        haste=haste+math.min(p.args[3],count*p.args[2])
    end
    if id==6028 and p.args[3] and p.petShield and p.petShield.expiresAt>t then haste=haste+p.args[3] end
    p.attackLeft=p.attackLeft-dt*math.max(.1,haste)
    p.skillLeft=math.max(0,p.skillLeft-dt)
    if e.attach then
        p.energy=math.max(0,p.energy-dt*20)
        if t>=e.attach or p.energy<=0 then
            p.energy,e.attach,core.player.petGuardTo=0,nil,0
        elseif m and m.alive and p.attackLeft<=0 then
            e.beamCount=(e.beamCount or 0)+1
            if p.args[3] and e.beamCount%3==0 then
                for i=1,4 do
                    if strike(core,p,m,p.args[2],true,"Ele",p.active.name) then
                        m.petWeak,m.petWeakTo=p.args[3]*10000,t+3
                    end
                end
            else strike(core,p,m,2,true,"Phy",p.active.name) end
            p.attackLeft=p.attack.castMs/1000
        end
        return
    end
    if not m or not m.alive or t<(e.leap or 0) or p.attackLeft>0 then return end
    local a=p.active
    local fee=ready(p,id)
    if fee then
        if id~=6027 then p.energy=p.energy-fee end
        local panel=p.panel
        if aura and aura[44] and a.cd>0 then panel=require("hero_spirit_proc").delta(panel,44,aura[44]) end
        p.skillLeft=Timing.cooldown(panel,a)/1000
        p.attackLeft=math.max(.001,a.castMs/1000)
        for _=1,repeats(core,p) do
            if not p.alive then break end
            cast(core,p,m)
        end
    else
        p.attackLeft=p.def.attackIntervalSecBp/10000
        attack(core,p,m)
    end
end
function M.receive(core,p,m,hit)
    if core.time<(p.bannerGuard or 0) then hit.dmg=0;return end
    local e,id,t=effects(p),p.spec.s.item,core.time
    local dmg=M.absorb(p,t,hit.dmg)
    if t<(e.guardTo or 0) then dmg=dmg*(1-e.guard) end
    while e.blessings[1] and e.blessings[1]<=t do table.remove(e.blessings,1) end
    if #e.blessings>0 and dmg>p.maxHp*.1 then table.remove(e.blessings,1);dmg=dmg*.1 end
    dmg=H.takePetShield(p,t,dmg)
    -- 托塔护法持续至盾破，独立于限时灵宠盾，优先消耗限时盾。
    if p.generalBarrier and dmg>0 then
        local absorbed=math.min(dmg,p.generalBarrier)
        dmg=dmg-absorbed
        p.generalBarrier=p.generalBarrier>absorbed and p.generalBarrier-absorbed or nil
    end
    if dmg>=p.hp and id==6031 and t>=(e.rescue or 0) and roll(core,p.args[3] or .25) then
        e.rescue=t+30
        p.energy=0
        cast(core,p,m)
        dmg=0
    end
    hit.dmg=math.max(0,math.floor(dmg))
    Pet.Damage(p,hit.dmg,function(kind) core:emit("onActivePet",kind,p,m,hit) end)
    if not p.alive then
        p.generalBarrier=nil
        if id==6011 then cast(core,p,m)
        elseif id==6015 and p.energy>=p.active.fee then
            p.energy=p.args[2] or 0
            p.hp,p.alive,p.reviveLeft=math.max(1,math.floor(p.maxHp*p.args[1])),true,0
            core:emit("onActivePet","revive",p)
        end
    elseif id==6033 and p.hp<p.maxHp*.4 and t>=(e.rescue or 0) then
        e.rescue=t+30
        heal(p,p.maxHp*p.passive[1])
        shield(p,p.maxHp*p.passive[1],t+5)
    end
    local extra=id==6017 and t<(e.guardTo or 0) and p.args[2] or 0
    local chance=extra+(id==6028 and p.petShield and t<p.petShield.expiresAt and p.passive[1] or 0)
    if hit.kind~="HurtCa" and m.alive and p.alive
        and Battle.thorns(core,p,m,chance*10000,extra*10000) and id==6022 then
        heal(p,p.maxHp*p.passive[1])
    end
end
return M
