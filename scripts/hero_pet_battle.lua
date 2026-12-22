-- 迁移主线仅调度一只主战灵宠，协战只提供天赋与光环。
local A=require("hero_attributes")
local D=require("hero_damage")
local Pet=require("realtime_pet")
local budget=require("equipment_attribute_balance").primary
local cfg=require("realtime_progression_config")
local rules,defs={},{}
for _,r in ipairs(cfg.petRules) do rules[r.key]=r.value end
for _,r in ipairs(cfg.pets) do defs[r.id]=r end
local M={}

function M.create(owner,previous)
    local team=owner.formation
    local v=team and team.main
    if not v then return end
    local s=v.s
    -- 继承率用于分配封神的宠物本体预算，不能直接把主角面板复制三遍。
    local initial={}
    for i,key in ipairs({"atk","def","hp"}) do
        local b=budget[key]
        initial[i]={i+3,math.max(1,math.floor(A.get(owner,i+3)*b.pet/b.cap*s.inherit[i]/10000+.5))}
    end
    initial[4]={7,A.get(owner,7)*s.inherit[4]/10000}
    initial[5]={8,A.get(owner,8)*s.inherit[5]/10000}
    initial[6]={70,A.get(owner,70)}
    local panel=A.calculate(initial,{attendantSkill=team.traits})
    for i,key in ipairs({"atk","def","hp"}) do
        panel.values[i+3]=math.min(budget[key].pet,A.get(panel,i+3))
    end
    -- 未配置独立主动技的物种使用现有守御、攻伐模板。
    local spec=defs[s.id] or defs[s.duty==1 and "turtle" or "fox"]
    local def={id=s.id,name=s.name,attackIntervalSecBp=spec.attackIntervalSecBp,
        skillIntervalSecBp=spec.skillIntervalSecBp,effect=spec.effect,skillValueBp=spec.skillValueBp}
    local ref={hp=A.get(panel,6),atk=A.get(panel,4),def=A.get(panel,5),petBodyBudget=true}
    local pet=Pet.New(def,rules,v.level,ref)
    pet.panel,pet.uid,pet.atk=panel,v.uid,ref.atk
    if previous then
        pet.hp=previous.alive and math.max(1,math.floor(previous.hp*pet.maxHp/previous.maxHp+.5)) or 0
        pet.alive,pet.deaths,pet.reviveLeft=previous.alive,previous.deaths,previous.reviveLeft
        pet.attackLeft,pet.skillLeft=previous.attackLeft,previous.skillLeft
    end
    return pet
end

function M.sync(core,pet)
    local h=core.heroGear
    local owner=require("hero_gear_battle").panel(core)
    if h.petOwner==owner then return pet end
    h.petOwner=owner
    local team=owner.formation
    h.petEnemy=team and team.enemy
    if not team or not team.drain then h.petDrain=nil
    elseif not h.petDrain then h.petDrain=2 end
    local nextPet=M.create(owner,pet)
    if not pet or not nextPet or pet.uid~=nextPet.uid then
        if pet or nextPet or core.petId and core.petId~="" then core:emit("onActivePet","begin",nextPet) end
    end
    return nextPet
end

function M.tick(core,dt)
    local h=core.heroGear
    if h.petDrain then
        h.petDrain=h.petDrain-dt
        while h.petDrain<=0 do
            h.petDrain=h.petDrain+2
            for _,m in ipairs(core.monsters or {}) do
                if m.alive and m.energy then m.energy=math.max(0,m.energy-3) end
            end
        end
    end
end

-- 普攻与技能共用新主线攻防、命中、暴击和减伤公式，单独消耗灵宠随机流。
function M.hit(core,pet,target,incoming,multiplier)
    local enemy=require("hero_skill_battle").enemy(target,core)
    local a,b=pet.panel,enemy
    if incoming then a,b=b,a end
    local function roll(lo,hi)
        local n=core.activePetRng:float()
        if lo then return lo+math.floor(n*(hi-lo+1)) end
        return n
    end
    local c={kind=multiplier and multiplier~=1 and "HurtSkill" or "HurtAttack",
        element="Phy",hitType="dodge",critType="critDef",level=1,attackerPartner=not incoming,
        targetPartner=incoming,scale={math.floor((multiplier or 1)*10000+.5)}}
    if not D.hit(a,b,c,roll) then return {dodged=true,dmg=0} end
    c.critical=D.crit(a,b,c,roll)
    local result=D.direct(a,b,c,roll)
    return {dodged=false,crit=c.critical,dmg=math.max(1,math.floor(result.totalHurt+.5))}
end
return M
