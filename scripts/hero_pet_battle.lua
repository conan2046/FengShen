-- 同时只调度一只灵宠，万灵幡允许助战在当前灵宠倒下时依次候补。
local A=require("hero_attributes")
local D=require("hero_damage")
local Pet=require("realtime_pet")
local Growth=require("hero_pet_growth")
local cfg=require("realtime_progression_config")
local rules={}
for _,r in ipairs(cfg.petRules) do rules[r.key]=r.value end
rules.reviveDelaySecBp=Growth.cfg.rules.reviveMs*10
local M={}

function M.create(owner,previous,member)
    local team=owner.formation
    local v=member or team and team.main
    if not v then return end
    local banner=team.banner
    local s=v.s
    local initial={}
    for _,r in ipairs(Growth.cfg.species[s.item].attrs) do initial[#initial+1]=r end
    for _,r in ipairs(A.ownerDefaults(owner)) do
        -- 主角面板已经结算过三维最终倍率，灵宠继承后不可再乘一次。
        local key=A.definition(r[1]).key
        if key~="finalScale_atk" and key~="finalScale_hp" and key~="finalScale_def" and key~="totalHpAdd" then
            initial[#initial+1]=r
        end
    end
    for i,rate in ipairs(s.inherit) do
        if banner and i<=3 then rate=rate+banner.inherit end
        initial[#initial+1]={i+3,math.floor(A.get(owner,i+3)*rate/10000+.5)}
    end
    local traits={}
    if banner then for _,a in ipairs(banner.attrs) do traits[#traits+1]=a end end
    for _,t in ipairs(team.traits) do traits[#traits+1]=t end
    -- 侍从专属增减伤不随 useOwner 继承，只在主战灵宠的面板结算一次。
    if A.get(owner,89)~=0 then traits[#traits+1]={type=47,up=A.get(owner,89)} end
    if A.get(owner,90)~=0 then traits[#traits+1]={type=48,up=A.get(owner,90)} end
    local _,_,passive=Growth.skill(v,1)
    if s.item<=6019 then
        local guard=s.item==6001 or s.item==6005 or s.item==6006 or s.item>=6009 and s.item<=6011
            or s.item==6015 or s.item==6017 or s.item==6018
        traits[#traits+1]={type=guard and 48 or 47,up=math.floor(passive[1]*10000+.5)}
    end
    if s.item==6021 then traits[#traits+1]={type=49,up=math.floor(passive[1]*10000+.5)} end
    if s.item==6031 then traits[#traits+1]={type=6,scale=math.floor(passive[1]*10000+.5)} end
    local panel=A.calculate(initial,{attendantSkill=traits})
    if owner.arenaBalance then
        -- 生命、竞技增伤已随主角继承。治疗和护盾需要单独应用，轮换时取当前档。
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
    if previous and previous.uid==v.uid then
        local e=previous.effects
        pet.petShield,pet.petProtection=previous.petShield,previous.petProtection
        if e then
            if s.item==6024 then pet.maxHp=pet.maxHp+math.floor(ref.hp*.15)*e.stacks end
            if s.item==6029 then panel.values[70]=A.get(panel,70)+passive[2]*10000*e.stacks end
            if s.item==6025 then panel.values[49]=A.get(panel,49)+(e.echo or 0)*passive[1]*10000 end
            if s.item==6021 then panel.values[4]=A.get(panel,4)+math.floor(pet.atk*passive[2])*e.stacks end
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
    if team.banner and team.banner[69998] then
        pet.energy=math.min(pet.energyCap,pet.energy+100)
        pet.bannerGuard=(core.time or 0)+3
    end
end
local function rotate(core,pet,owner)
    local team=owner.formation
    if not pet or pet.alive or not team.banner or team.banner.rotate==0 then return pet end
    local h=core.heroGear
    local resting=h.resting or {}
    h.resting=resting
    local now=core.time or 0
    for step=1,team.banner.rotate do
        local slot=((pet.spec.slot or 1)-1+step)%(team.banner.rotate+1)+1
        local nextMember=team.slots[slot]
        if nextMember and (resting[nextMember.uid] or 0)<=now then
            resting[pet.uid]=now+pet.reviveLeft
            local replacement=M.create(owner,nil,nextMember)
            if resting[nextMember.uid] then
                replacement.hp=math.max(1,math.floor(replacement.maxHp*replacement.rules.reviveHpBp/10000))
            end
            M.enter(core,replacement)
            h.petUnit=replacement
            core:emit("onActivePet","begin",replacement)
            return replacement
        end
    end
    return pet
end
function M.sync(core,pet)
    local h=core.heroGear
    local owner=require("hero_gear_battle").basePanel(core)
    if h.petOwner==owner then return rotate(core,pet,owner) end
    h.petOwner=owner
    local team=owner.formation
    h.petEnemy=team and team.enemy
    h.drainAmount=team and team.drain
    if not team or not team.drain then h.petDrain=nil
    elseif not h.petDrain then h.petDrain=2 end
    local member=pet and team and team.banner and team.slots[pet.spec.slot or 1]
    if member and (member.uid~=pet.uid or member.slot>team.banner.rotate+1) then member=nil end
    local nextPet=M.create(owner,pet,member)
    h.petUnit=nextPet
    if not pet or not nextPet or pet.uid~=nextPet.uid then
        if nextPet then M.enter(core,nextPet) end
        if pet and core.player then
            local p=core.player
            p.petHasteTo,p.petGuardTo,p.petProtection,p.petShield,p.petCommand=0,0,nil,nil,nil
            p.petBlessTo,p.petCharge,p.petHealing,p.petRecover=0,nil,nil,nil
        end
        if pet or nextPet or core.petId and core.petId~="" then core:emit("onActivePet","begin",nextPet) end
    end
    return nextPet
end

function M.drain(target,n)
    local resource=target.art or target
    resource.energy=math.max(0,resource.energy-n)
    target.energy=resource.energy
end

function M.tick(core,dt)
    local h=core.heroGear
    if h.petDrain then
        h.petDrain=h.petDrain-dt
        while h.petDrain<=0 do
            h.petDrain=h.petDrain+2
            for _,m in ipairs(core.monsters or {}) do
                if m.alive and m.energy then M.drain(m,h.drainAmount) end
            end
        end
    end
end

-- 普攻与技能共用新主线攻防、命中、暴击和减伤公式，单独消耗灵宠随机流。
function M.hit(core,pet,target,incoming,multiplier,skill,element)
    local enemy=require("hero_skill_battle").enemy(target,core)
    local a,b=pet.panel,enemy
    local effects,id=pet.effects,pet.spec.s.item
    if effects and id==6017 and core.time<(effects.guardTo or 0) and incoming then
        local v=setmetatable({[65]=A.get(a,65)*2,[67]=A.get(a,67)*2},{__index=a.values})
        a={values=v,scopes=a.scopes}
    elseif effects and id==6029 and core.time<(effects.critTo or 0) and not incoming and pet.args[3] then
        local bonus=math.max(0,A.get(a,70)-10000)*pet.args[3]*100
        a={values=setmetatable({[68]=A.get(a,68)+bonus},{__index=a.values}),scopes=a.scopes}
    end
    if incoming then a,b=b,a end
    local function roll(lo,hi)
        local n=core.activePetRng:float()
        if lo then return lo+math.floor(n*(hi-lo+1)) end
        return n
    end
    local c={kind=skill and "HurtSkill" or "HurtAttack",
        skill=not incoming and (skill and pet.active or pet.attack).id or nil,
        element=element or "Phy",hitType="dodge",critType="critDef",level=1,attackerPartner=not incoming,
        targetPartner=incoming,scale={math.floor((multiplier or 1)*10000+.5)}}
    if core.arena then
        if incoming then D.arena(c,target,core.player) else D.arena(c,core.player,target) end
    end
    if not D.hit(a,b,c,roll) then
        if core.arena and not incoming then core:emit("onUnitDodge",target) end
        return {dodged=true,dmg=0}
    end
    c.critical=D.crit(a,b,c,roll)
    local result=D.direct(a,b,c,roll)
    return {dodged=false,crit=c.critical,kind=c.kind,blocked=result.blocked,extra=result.additional~=0,dmg=math.max(1,math.floor(result.totalHurt+.5))}
end
return M
