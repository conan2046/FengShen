-- 即时制宠物调度核心：仅管理时钟与生命，战斗公式、目标和表现由宿主注入。
local M = {}

function M.New(def, rules, level, reference)
    assert(def and rules and reference and reference.hp and reference.atk, '宠物调度缺少配置或参考属性')
    local progress = math.max(0, math.min(1, ((level or 1)-1)/math.max(1,rules.attackGrowthMaxLevel-1)))
    local atkRate = (rules.startAttackBp + (rules.endAttackBp-rules.startAttackBp)*progress)/10000
    local maxHp = math.max(1, math.floor(reference.hp*rules.petHpBp/10000))
    if reference.direct then
        maxHp=math.max(1,reference.hp)
        atkRate=1
    elseif reference.petBodyBudget then
        maxHp=reference.hp
        atkRate=(rules.startAttackBp+(rules.endAttackBp-rules.startAttackBp)*progress)/rules.endAttackBp
    end
    return {id=def.id, def=def, rules=rules, level=level or 1,
        hp=maxHp, maxHp=maxHp, atk=reference.atk*atkRate, reference=reference,
        attackLeft=def.attackIntervalSecBp/10000, skillLeft=def.skillIntervalSecBp/10000,
        reviveLeft=0, alive=true, deaths=0}
end

function M.Damage(pet, amount, emit)
    if not pet or not pet.alive then return false end
    if pet.towerGuard then amount=pet.towerGuard(amount) end
    pet.hp=math.max(0,pet.hp-math.max(0,math.floor(amount or 0)))
    if pet.hp==0 then
        pet.alive=false;pet.deaths=pet.deaths+1
        pet.reviveLeft=pet.rules.reviveDelaySecBp/10000
    end
    if emit then emit(pet.alive and 'hurt' or 'down',pet) end
    return true
end

-- 失去目标时冷却继续，但到零即停，避免重进战场一帧连发。
function M.Update(pet, dt, target, callbacks)
    if not pet or not dt or dt<=0 then return end
    if not pet.alive then
        pet.reviveLeft=math.max(0,pet.reviveLeft-dt)
        if pet.reviveLeft>0 then return end
        pet.alive=true;pet.hp=math.max(1,math.floor(pet.maxHp*pet.rules.reviveHpBp/10000))
        pet.attackLeft=pet.def.attackIntervalSecBp/10000
        pet.skillLeft=pet.def.skillIntervalSecBp/10000
        callbacks.event('revive',pet)
        return
    end
    pet.attackLeft=math.max(0,pet.attackLeft-dt)
    pet.skillLeft=math.max(0,pet.skillLeft-dt)
    if not target or not target.alive then return end
    if pet.attackLeft<=0 then
        pet.attackLeft=pet.def.attackIntervalSecBp/10000
        callbacks.attack(pet,target,1)
    end
    if target.alive and pet.skillLeft<=0 then
        pet.skillLeft=pet.def.skillIntervalSecBp/10000
        callbacks.skill(pet,target)
    end
end
return M
