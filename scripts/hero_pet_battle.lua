-- 同时只调度一只灵宠，万灵幡允许助战在当前灵宠倒下时依次候补。
local A=require("hero_attributes")
local D=require("hero_damage")
local Proc=require("hero_spirit_proc")
local Pet=require("realtime_pet")
local Growth=require("hero_pet_growth")
local cfg=require("realtime_progression_config")
local rules={}
for _,r in ipairs(cfg.petRules) do rules[r.key]=r.value end
rules.reviveDelaySecBp=Growth.cfg.rules.reviveMs*10
local M={}
local inherited={"atk","def","hpMax"}

-- 602141、602441 与天赋同组。按本次继承值和总层数取整，不对上一次的结果再乘。
local function applyStacks(pet,count)
    local row=pet.stackAttr
    local key=row.def.atrType
    row.scale=row.permanent+row.step*count
    local n=A.mergeValue(row.initial,row,row.def)
    pet.panel.base[row.def.key],pet.panel.values[key]=n,n
    if key==4 then pet.atk=n
    else
        pet.hp=pet.hp+(n-pet.maxHp)
        pet.maxHp=n
    end
end

function M.addStack(pet)
    local e=pet.effects
    if e.stacks>=pet.stackAttr.limit then return end
    e.stacks=e.stacks+1
    applyStacks(pet,e.stacks)
end

function M.create(owner,previous,member)
    local team=owner.formation
    local v=member or team and team.main
    if not v then return end
    local banner=team.banner
    local s=v.s
    local initial={}
    local stackKey=s.item==6021 and 4 or s.item==6024 and 6
    local stackBase
    for _,r in ipairs(Growth.cfg.species[s.item].attrs) do initial[#initial+1]=r end
    -- 主战灵宠只按物种继承五项。神通召唤的 useOwner 会覆盖物种的击回、附伤及暴伤。
    initial[#initial+1]={129,A.get(owner,129)}
    for i,rate in ipairs(s.inherit) do
        if banner and i<=3 then rate=rate+banner.inherit end
        -- callRole 取最终倍率前的三维。旧快照可能不含 base，命中、闪避仍读当前值。
        local value=owner.base and owner.base[inherited[i]] or A.get(owner,i+3)
        local n=math.floor(value*rate/10000+.5)
        initial[#initial+1]={i+3,n}
        if i+3==stackKey then stackBase=n end
    end
    local traits={}
    if banner then for _,a in ipairs(banner.attrs) do traits[#traits+1]=a end end
    for _,t in ipairs(team.traits) do traits[#traits+1]=t end
    -- 旧防守快照只有阵位。命中已由主角完整继承，闪避继承为零，仍需单独加光环。
    local halo=team.halo or require("hero_pet_roster").auras(team.slots)
    for _,a in ipairs(halo) do
        if a.type~=7 or s.inherit[4]~=10000 then traits[#traits+1]=a end
    end
    -- 侍从专属增减伤只在主战灵宠的面板结算一次。
    if A.get(owner,89)~=0 then traits[#traits+1]={type=47,up=A.get(owner,89)} end
    if A.get(owner,90)~=0 then traits[#traits+1]={type=48,up=A.get(owner,90)} end
    local _,_,passive=Growth.skill(v,1)
    if s.item<=6019 then
        local guard=s.item==6001 or s.item==6005 or s.item==6006 or s.item>=6009 and s.item<=6011
            or s.item==6015 or s.item==6017 or s.item==6018
        traits[#traits+1]={type=guard and 48 or 47,up=math.floor(passive[1]*10000+.5)}
    end
    if s.item==6021 then traits[#traits+1]={type=49,up=math.floor(passive[1]*10000+.5)} end
    -- 602440 群灵归元降低自身击中恢复，召唤出的天兵不会替主宠结算击回。
    if s.item==6024 then traits[#traits+1]={type=57,scale=-7000} end
    if s.item==6031 then traits[#traits+1]={type=6,scale=math.floor(passive[1]*10000+.5)} end
    local panel=A.calculate(initial,{attendantSkill=traits})
    if owner.arenaBalance then
        -- 竞技平衡按双方各自的存活实例生效，轮换入场时也要拿到当前档。
        panel.values[60]=A.get(panel,60)+(owner.arenaDamage or 0)
        panel.values[161],panel.values[162]=owner.arenaBalance,owner.arenaBalance
    end
    local attack=Growth.skill(v,2)
    local active,_,args=Growth.skill(v,3)
    local def={id=s.id,name=s.name,attackIntervalSecBp=math.max(attack.cd,attack.castMs)*10,
        skillIntervalSecBp=active and active.cd*10 or 0}
    local ref={hp=A.get(panel,6),atk=A.get(panel,4),def=A.get(panel,5),direct=true}
    local pet=Pet.New(def,rules,v.level,ref)
    if banner and banner.relief>0 then
        pet.rules=setmetatable({reviveDelaySecBp=math.max(0,rules.reviveDelaySecBp-banner.relief*10)},{__index=rules})
    end
    pet.spec,pet.attack,pet.active,pet.args,pet.passive=v,attack,active,args,passive
    pet.energy,pet.energyCap=0,math.max(100,A.get(panel,94))
    pet.panel,pet.uid,pet.atk=panel,v.uid,ref.atk
    pet.absorbs={}
    if stackKey then
        local row={initial=stackBase,def=A.definition(stackKey),up=0,permanent=0,res=0,
            step=stackKey==4 and math.floor(passive[2]*10000+.5) or 1500,limit=stackKey==4 and 999 or 10}
        for _,a in ipairs(traits) do
            if a.type==stackKey then
                row.up=row.up+(a.up or 0)
                row.permanent=row.permanent+(a.scale or 0)
                row.res=row.res+(a.res or 0)
            end
        end
        pet.stackAttr=row
    end
    if previous and previous.uid==v.uid then
        local e=previous.effects
        pet.petShield,pet.petProtection=previous.petShield,previous.petProtection
        pet.generalBarrier=previous.alive and previous.generalBarrier or nil
        pet.rallyTo,pet.rallyHeal,pet.restoreTo=previous.rallyTo,previous.rallyHeal,previous.restoreTo
        if e then
            if stackKey and e.stacks>0 then applyStacks(pet,e.stacks) end
            if s.item==6029 then panel.values[70]=A.get(panel,70)+passive[2]*10000*e.stacks end
            if s.item==6025 then panel.values[49]=A.get(panel,49)+(e.echo or 0)*passive[1]*10000 end
        end
        pet.hp=previous.alive and math.max(1,math.floor(previous.hp*pet.maxHp/previous.maxHp+.5)) or 0
        pet.alive,pet.deaths,pet.reviveLeft=previous.alive,previous.deaths,previous.reviveLeft
        pet.attackLeft,pet.skillLeft=previous.attackLeft,previous.skillLeft
        pet.energy,pet.energyCap,pet.effects=previous.energy,previous.energyCap,previous.effects
        pet.bannerGuard,pet.nextRegen=previous.bannerGuard,previous.nextRegen
    end
    return pet
end

function M.enter(core,pet)
    local team=core.heroGear.petOwner.formation
    if core.heroGear.resting then core.heroGear.resting[pet.uid]=nil end
    if team.banner and team.banner[69998] then
        pet.energy=math.min(pet.energyCap,pet.energy+100)
        pet.bannerGuard=(core.time or 0)+3
    end
end
-- 主战替换和万灵幡轮换共用退场处理。同一实例刷新面板时保留剩余时长。
local function leave(player)
    if not player then return end
    player.petHasteTo,player.petGuardTo,player.petBlessTo=0,0,0
    player.petHaste,player.petGuard,player.petRecover=nil,nil,nil
    player.petProtection,player.petShield,player.petCommand=nil,nil,nil
    player.petCharge,player.petHealing=nil,nil
end
-- 万灵幡仅接续从主战起连续非空的阵位。助战换位跟随正在出手的实例。
local function choose(team,oldTeam,pet,resting,now)
    if not team or not team.main then return end
    local first=team.main
    if not team.banner or team.banner.rotate==0 then return first end
    local n=1
    while n<=team.banner.rotate and team.slots[n+1] do n=n+1 end
    if pet and oldTeam and oldTeam.main and first.uid==oldTeam.main.uid then
        for i=1,n do
            if team.slots[i].uid==pet.uid then first=team.slots[i];break end
        end
    end
    if not resting or (resting[first.uid] or 0)<=now then return first end
    for step=1,n-1 do
        local v=team.slots[((first.slot or 1)-1+step)%n+1]
        if (resting[v.uid] or 0)<=now then return v end
    end
    return first
end

function M.sync(core,pet)
    local h=core.heroGear
    local owner=require("hero_gear_battle").basePanel(core)
    local team=owner.formation
    local same=h.petOwner==owner
    if same and (not pet or pet.alive or not team or not team.banner or team.banner.rotate==0) then return pet end
    local now=core.time or 0
    if pet and not pet.alive then
        h.resting=h.resting or {}
        h.resting[pet.uid]=now+pet.reviveLeft
    end
    local member=choose(team,h.petOwner and h.petOwner.formation,pet,h.resting,now)
    if same and member==pet.spec then return pet end
    h.petOwner=owner
    h.petEnemy=team and team.enemy
    h.drainAmount=team and team.drain
    if not team or not team.drain then h.petDrain=nil
    elseif not h.petDrain then h.petDrain=2 end
    local nextPet=M.create(owner,pet,member)
    h.petUnit=nextPet
    if not pet or not nextPet or pet.uid~=nextPet.uid then
        if pet then leave(core.player) end
        if nextPet then
            local ready=h.resting and h.resting[nextPet.uid]
            if ready and ready>now then
                nextPet.hp,nextPet.alive,nextPet.reviveLeft=0,false,ready-now
            else
                if ready then
                    nextPet.hp=math.max(1,math.floor(nextPet.maxHp*nextPet.rules.reviveHpBp/10000))
                end
                M.enter(core,nextPet)
            end
        end
        if pet or nextPet or core.petId and core.petId~="" then core:emit("onActivePet","begin",nextPet) end
    end
    return nextPet
end

function M.drain(target,n)
    local resource=target.art or target
    resource.energy=math.max(0,(resource.energy or 0)-n)
    target.energy=resource.energy
end

function M.tick(core,dt)
    local h=core.heroGear
    if h.petDrain then
        h.petDrain=h.petDrain-dt
        while h.petDrain<=0 do
            h.petDrain=h.petDrain+2
            for _,m in ipairs(core.monsters or {}) do
                if m.alive then
                    if m.energy then M.drain(m,h.drainAmount) end
                    -- 擂台只把对手主角放入 monsters，主宠和神将各有独立能量。
                    local pet=m.core and m.core.heroGear and m.core.heroGear.petUnit
                    if pet and pet.alive then M.drain(pet,h.drainAmount) end
                    if m.art and m.art.allies then
                        for _,ally in ipairs(m.art.allies) do
                            if ally.alive and core.time<ally.untilTime then M.drain(ally,h.drainAmount) end
                        end
                    end
                end
            end
        end
    end
end

-- 只读对手光环。主宠不继承主角的最终伤害和急速，需在自己的结算入口应用一次。
function M.opposingAura(core)
    local h=core.opponent and core.opponent.heroGear
    return h and h.petEnemy
end

local function attackPanel(core,pet)
    local aura=M.opposingAura(core)
    return aura and aura[47] and Proc.delta(pet.panel,47,aura[47]) or pet.panel
end

-- 普攻与技能共用新主线攻防、命中、暴击和减伤公式，单独消耗灵宠随机流。
local function petRandom(core)
    return function(lo,hi)
        local n=core.activePetRng:float()
        if lo then return lo+math.floor(n*(hi-lo+1)) end
        return n
    end
end

-- 反震指向实际出手的灵宠，使用原攻击方的灵宠随机流。
function M.reflected(core,pet,target,defender)
    if A.get(defender,74)<=0 then return end
    local c={targetPartner=true,season=target.riftDamage}
    if core.arena then D.arena(c,target,core.player) end
    local back=D.thorns(defender,pet.panel,c,petRandom(core))
    if back and back.main<0 then return -back.main end
end

-- 受击反震单独判定，不触发主动技、暴击、击中恢复或再次反震。
function M.thorns(core,pet,target,chance,damage)
    local a=attackPanel(core,pet)
    if A.get(a,74)+chance<=0 then return end
    local b=require("hero_skill_battle").enemy(target,core)
    local v=setmetatable({[74]=A.get(a,74)+chance,[75]=A.get(a,75)+damage},{__index=a.values})
    local c={attackerPartner=true,hurtAdd=core.time<(pet.rallyTo or 0) and 1.2 or 1}
    b=Proc.vulnerable(b,target,core.time,c)
    if core.arena then D.arena(c,core.player,target) end
    local result=D.thorns({values=v,scopes=a.scopes},b,c,petRandom(core))
    if result and result.main<0 then
        core:applyDamage(target,-result.main,"荆棘",true,nil,false,core.invasion and {petSource=pet,kind="HurtCa"} or core.arena and {petSource=pet}
            or core.riftBalance and {kind="HurtCa"} or nil)
        return true
    end
end

function M.hit(core,pet,target,incoming,multiplier,skill,element,kind,critBonus)
    local enemy=require("hero_skill_battle").enemy(target,core)
    local a,b=attackPanel(core,pet),enemy
    local effects,id=pet.effects,pet.spec.s.item
    if effects and id==6017 and core.time<(effects.guardTo or 0) and incoming then
        local v=setmetatable({[65]=A.get(a,65)*2,[67]=A.get(a,67)*2},{__index=a.values})
        a={values=v,scopes=a.scopes}
    elseif effects and id==6029 and core.time<(effects.critTo or 0) and not incoming and pet.args[3] then
        local bonus=math.max(0,A.get(a,70)-10000)*pet.args[3]*100
        a={values=setmetatable({[68]=A.get(a,68)+bonus},{__index=a.values}),scopes=a.scopes}
    end
    if incoming then a,b=b,a end
    local roll=petRandom(core)
    -- 主宠普攻和主动在 gSkillEffect 中都是 HurtSkill。来袭普攻仍沿用怪物动作。
    if critBonus and critBonus>0 then
        local v=setmetatable({[68]=A.get(a,68)+critBonus},{__index=a.values})
        a={values=v,scopes=a.scopes}
    end
    local c={kind=kind or (incoming and "HurtAttack" or "HurtSkill"),
        skill=not incoming and (skill and pet.active or pet.attack).id or nil,
        element=element or "Phy",hitType="dodge",critType="critDef",level=1,attackerPartner=not incoming,
        targetPartner=incoming,scale={math.floor((multiplier or 1)*10000+.5)}}
    if core.arena then
        if incoming then D.arena(c,target,core.player) else D.arena(c,core.player,target) end
    elseif core.riftBalance then
        c.season=incoming and target.riftDamage or core.riftBalance.outgoing
    end
    if not incoming then
        if core.time<(pet.rallyTo or 0) then c.hurtAdd=1.2 end
        b=Proc.vulnerable(b,target,core.time,c)
    end
    if c.kind~="HurtDot" and not D.hit(a,b,c,roll) then
        if core.arena and not incoming then core:emit("onUnitDodge",target) end
        return {dodged=true,dmg=0}
    end
    c.critical=c.kind~="HurtDot" and D.crit(a,b,c,roll)
    local result=(c.kind=="HurtDot" and D.dot or D.direct)(a,b,c,roll)
    local damage=result.totalHurt*(incoming and target.riftExtraDamage or 1)
    return {dodged=false,crit=c.critical,kind=c.kind,element=c.element,blocked=result.blocked,season=c.season,
        extra=result.additional~=0,dmg=math.max(c.season and 0 or 1,math.floor(damage+.5))},b
end
return M
