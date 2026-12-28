-- 动作按整次施法选一次，效果概率则由对应的命中、受击或到期事件独立判定。
local C=require("hero_rune_config")
local A=require("hero_attributes")
local Timing=require("hero_timing")
local groups=require("hero_skill_config").groups
local M={}
local function choose(routes,rng)
    local roll=#routes==1 and 0 or rng()*100
    for _,row in ipairs(routes) do
        roll=roll-row[1]
        if roll<=0 then return C.actions[row[2]] end
    end
    return C.actions[routes[#routes][2]]
end
function M.action(id,q,rng)
    if id==0 then return end
    return choose(C.routes[id*10+q].routes,rng)
end
function M.ally(owner,role,rate,rng)
    local prop=A.role(role)
    local init=A.ownerDefaults(owner)
    for _,id in ipairs({43,94}) do init[#init+1]={id,A.get(prop,id)} end
    local panel=A.calculate(init,{})
    for i,key in ipairs({"atk","def","hpMax"}) do
        local n=owner.base[key]*rate*(1+A.get(owner,84+i)/10000)
        panel.values[3+i]=math.max(1,math.floor(n+.5))
    end
    local spec=C.allies[role]
    if #spec.variants==0 then return panel,spec end
    local pick=math.max(1,math.ceil(rng()*#spec.variants))
    return panel,spec,C.tiers[spec.variants[pick]*10+4]
end
function M.allyAction(unit,t,lower)
    local tier=unit.extra
    local bonus=1+A.get(unit.panel,95)/10000+(t<unit.restore and .2 or 0)
    local route,sid,v,q
    if tier and unit.energy>=tier.fee then
        v,q=tier.rune,4
        sid=C.runes[v].parent
        route=M.action(v,q,unit.random)
        unit.energy=unit.energy-tier.fee
    else
        v,q,sid=0,0,unit.basic.basic*10
        route=choose(unit.basic.baseActions,unit.random)
        unit.energy=math.min(A.get(unit.panel,94),unit.energy+unit.basic.restore*bonus)
        if sid==1020 then
            unit.windCount=math.min(5,(t<unit.wind and unit.windCount or 0)+1)
            unit.wind=t+12
        end
    end
    local speed=1+Timing.haste(unit.panel,lower)/10000+(t<unit.wind and unit.windCount*.04 or 0)+(t<unit.haste and .5 or 0)
    return sid,v,q,route,route.duration/1000/math.max(.01,speed)
end
function M.check(id,s,panel,rng)
    local rule=C.checks[id]
    local rate=rule.chance
    if rule.mode==1 then rate=A.throwChance(panel,rate) end
    if rule.lucky==1 then
        local usage=groups[s.slot].quality
        rate=rate*(1+(A.get(panel,134)+A.get(panel,135,usage)+A.get(panel,136,s.id))/10000)
    end
    return rng()*10000<=rate
end
-- 雷剑增幅与符文 116 同属倍率区，不能叠乘到最终伤害，也不应修改缓存的角色面板。
function M.storm(panel,layers)
    local src=panel.scopes[2]
    local group=setmetatable({[116]=A.get(panel,116,1060)+20000*layers},{__index=src[1060] or {}})
    local scope=setmetatable({[1060]=group},{__index=src})
    return {values=setmetatable({[51]=A.get(panel,51)+2000*layers},{__index=panel.values}),
        scopes=setmetatable({[2]=scope},{__index=panel.scopes})}
end
function M.tag(m,field,t,duration,n,cap)
    local key=field.."To"
    m[field]=math.min(cap,(t<(m[key] or 0) and m[field] or 0)+n)
    m[key]=t+duration
    return m[field]
end
return M
