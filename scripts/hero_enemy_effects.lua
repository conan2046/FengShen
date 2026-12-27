-- 对手状态只属于当前战斗实体。只对有灵韵模板的角色执行恢复灵韵与扣费。
local cfg=require("hero_rune_config")
local A=require("hero_attributes")
local round=require("hero_math").round
local F=require("hero_rune_battle")
local M={}

-- 封神本地怪物编号与 role 编号不通用。模板仅显式引用恢复灵韵规则，不替换攻防面板。
function M.bind(m,template)
    local id=template and template.heroRoleId
    m.energyPanel=cfg.energyRoles[id] and A.role(id) or nil
end
local function energySpec(m)
    local p=m.energyPanel or m.heroPanel
    return p and cfg.energyRoles[p.roleId],p
end
function M.energyPenalty(m,t)
    local penalty=0
    if t<(m.energyDownTo or 0) then penalty=penalty+m.energyDown end
    if t<(m.petEnergyTo or 0) then penalty=penalty+m.petEnergyDown*10000 end
    if t<(m.shoutTo or 0) then penalty=penalty-require("hero_spirit_proc_config")[18612].mods[1][2] end
    return penalty
end
function M.restore(m,t)
    local skill,p=energySpec(m)
    if not skill then return end
    local cap=A.get(p,94)
    if cap<=0 then return end
    local rate=A.get(p,95)+A.get(p,19,skill.skill)-M.energyPenalty(m,t)
    local flat=A.get(p,97)+A.get(p,21,skill.skill)
    if skill.groupId>0 then
        rate=rate+A.get(p,28,skill.groupId)
        flat=flat+A.get(p,30,skill.groupId)
    end
    if m.basicUsage and m.basicUsage>0 then
        rate=rate+A.get(p,37,m.basicUsage)
        flat=flat+A.get(p,39,m.basicUsage)
    end
    local before=m.energy or 0
    m.energy=math.min(cap,before+math.max(0,round(skill.restore*(1+rate/10000)+flat)))
    return m.energy-before
end
function M.pay(m)
    local skill,p=energySpec(m)
    if not skill or skill.fee==0 or A.get(p,94)<=0 then return true end
    if (m.energy or 0)<skill.fee then return false end
    m.energy=m.energy-skill.fee
    return true
end

local function interpolate(start,finish,dt,duration)
    if dt>=duration then return finish end
    return round(start+(finish-start)*math.max(dt,0)/duration,4)
end
function M.scale(m,t)
    local effect=m.seal
    if not effect or m.disableBodyScale then return 1 end
    local elapsed=math.min(t,m.sealTo)-m.sealAt
    local target=1+effect.bodyScale/10000
    local duration=effect.transition/1000
    local current=interpolate(m.sealFrom,target,elapsed,duration)
    if t<m.sealTo then return current end
    return interpolate(current,1,t-m.sealTo,duration)
end
function M.damageRate(m,t)
    return t<(m.sealTo or 0) and 1+m.seal.hurtAdd/10000 or 1
end
function M.apply(m,t,eid)
    local effect=cfg.debuffs[eid]
    local duration=effect.duration/1000
    if effect.energyRe<0 then
        F.tag(m,"energyDown",t,duration,-effect.energyRe,-effect.energyRe*effect.layers)
    else
        if not m.seal or t>=m.sealTo or m.seal.bodyScale~=effect.bodyScale then
            m.sealFrom,m.sealAt=M.scale(m,t),t
        end
        m.seal,m.sealTo=effect,t+duration
    end
end
function M.update(m,t)
    if m.energyDownTo and t>=m.energyDownTo then m.energyDown,m.energyDownTo=nil,nil end
    if not m.seal and not m.petWeakTo then return end
    local base=M.scale(m,t)
    local factor=base
    if m.petWeakTo then
        if t>=m.petWeakTo then m.petWeak,m.petWeakTo=nil,nil
        elseif not m.disableBodyScale then factor=factor*.6 end
    end
    m.rt.bodyScale=factor
    m.rt.laneTargetY=(m.rt.laneGroundOffset or 0)-40*factor
    if m.seal and t>=m.sealTo and base==1 then
        m.seal,m.sealAt,m.sealTo,m.sealFrom=nil,nil,nil,nil
    end
end
return M
