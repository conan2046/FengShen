-- 封神即时制适配：把独立宠物调度器接到现有怪物、伤害与事件链。
local Pet=require('realtime_pet')
local M={}

function M.Begin(core)
    if core.heroGear and core.heroGear.main and not core.run.riftPanel then
        return require("hero_pet_battle").sync(core,nil)
    end
    if not core.data.ActivePetSpec or not core.petId or core.petId=='' then
        core:emit('onActivePet','begin',nil);return nil
    end
    local def,rules,reference=core.data.ActivePetSpec(core.run,core.petId)
    if not def then core:emit('onActivePet','begin',nil);return nil end
    local state=Pet.New(def,rules,core.petLevel,reference)
    core:emit('onActivePet','begin',state)
    return state
end

function M.Attack(core,pet,target,multiplier)
    if not target or not target.alive then return end
    if pet.panel then
        local hit=require("hero_pet_battle").hit(core,pet,target,false,multiplier)
        if core.invasion then hit.petSource=pet end
        if not hit.dodged then core:applyDamage(target,hit.dmg,pet.def.name,true,nil,hit.crit,(core.arena or core.invasion) and hit or nil) end
        if core.invasion then hit.petSource=nil end
        core:emit("onActivePet","attack",pet,target,hit)
        return
    end
    local effects=core.data.EquipmentEffects and core.data.EquipmentEffects(core.run)
    local bonus=1+(effects and effects.petDamage or 0)/10000
    local stats={atk=pet.atk,acc=pet.reference.acc or 0,crit=0}
    local hit=core:resolveHit(stats,target,core.layer,nil,
        {petAttacker=true,independent=(multiplier or 1)*bonus},core.activePetRng,false)
    if not hit.dodged then core:applyDamage(target,hit.dmg,pet.def.name,true,nil,false) end
    core:emit('onActivePet','attack',pet,target,hit)
end

function M.Skill(core,pet,target)
    local def=pet.def
    if def.effect=='extraPetAttack' then
        M.Attack(core,pet,target,def.skillValueBp/10000)
    elseif def.effect=='doublePetAttack' then
        M.Attack(core,pet,target,def.skillValueBp/10000)
        if target and target.alive then M.Attack(core,pet,target,def.skillValueBp/10000) end
    elseif def.effect=='enemyDefenseDown' then
        local duration=math.max(1,math.ceil(pet.rules.breakDurationSecBp/10000/core.data.EquipmentRoundSeconds(core.run)))
        core:applyMonsterStatus(target,core:statusBuffId('armor_break'),duration,def.skillValueBp/10000)
    elseif def.effect=='enemyAttackDown' then
        local duration=math.max(1,math.ceil(pet.rules.breakDurationSecBp/10000/core.data.EquipmentRoundSeconds(core.run)))
        core:applyMonsterStatus(target,core:statusBuffId('attack_down'),duration,def.skillValueBp/10000)
    elseif def.effect=='playerMaxHpShield' then
        local p=core.player
        local amount=math.floor(p.maxHp*def.skillValueBp/10000)
        p.petShield={amount=amount,expiresAt=(core.time or 0)+pet.rules.shieldDurationSecBp/10000}
    elseif def.effect=='playerMaxHpHeal' then
        local p=core.player
        if p and p.hp>0 then core:healPlayer(math.floor(p.maxHp*def.skillValueBp/10000),nil,'pet_heal') end
    elseif def.effect=='petMaxHpHeal' then
        if pet.alive then pet.hp=math.min(pet.maxHp,pet.hp+math.floor(pet.maxHp*def.skillValueBp/10000)) end
    end
    core:emit('onActivePet','skill',pet,target)
end

function M.Update(core,pet,dt,target)
    local shield=core.player and core.player.petShield
    if shield and (core.time or 0)>=shield.expiresAt then core.player.petShield=nil end
    if not pet then return end
    if pet.spec then return require("hero_pet_actions").update(core,pet,dt,target) end
    Pet.Update(pet,dt,target,{attack=function(p,t,m) M.Attack(core,p,t,m) end,
        skill=function(p,t) M.Skill(core,p,t) end,
        event=function(kind,p) core:emit('onActivePet',kind,p) end})
end

function M.ShouldTarget(core,pet)
    local e=pet and pet.effects
    if e and (e.attach or core.time<(e.leap or 0)) then return false end
    return pet and pet.alive and core.activePetRng:float()<pet.rules.petTargetChanceBp/10000
end

function M.ReceiveAttack(core,pet,monster)
    if pet.panel then
        local hit=require("hero_pet_battle").hit(core,pet,monster,true)
        if not hit.dodged then require("hero_pet_actions").receive(core,pet,monster,hit) end
        core:emit("onActivePet","enemy_attack",pet,monster,hit)
        return hit
    end
    local atk={atk=monster.atk*(1-(monster.attackDown or 0)),crit=monster.crit,
        acc=math.max(0,(monster.acc or 0)-(monster.accDebuff or 0))}
    local hit=core:resolveHit(atk,pet.reference,core.layer,nil,{canCrit=true,petTarget=true},core.activePetRng,false)
    if not hit.dodged then Pet.Damage(pet,hit.dmg,function(kind,p) core:emit('onActivePet',kind,p,monster,hit) end) end
    core:emit('onActivePet','enemy_attack',pet,monster,hit)
    return hit
end
return M
