-- 器灵临时效果只存在战斗实体上。账号面板只保留已装配常驻项。
local A=require("hero_attributes")
local H=require("hero_health")
local P=require("hero_spirit_proc")
local Rift=require("hero_rift_battle")
local M={}
local rules
local function proc(x,key)
    local n=rules[key].chance
    return n>=10000 or n>0 and x.random()*10000<n
end

function M.sync(x,a,t)
    local f=a.spirits
    if not f or not next(f) then x.spirit=nil;return end
    rules=rules or require("hero_spirit_config").events
    local s=x.spirit or {untilTime={},layers={},nextTick={}}
    for k in pairs(s.untilTime)do
        if not f[k] then s.untilTime[k],s.layers[k]=nil,nil end
    end
    for k in pairs(s.nextTick)do if not f[k] then s.nextTick[k]=nil end end
    for _,k in ipairs({15070,15210}) do
        if f[k] and not s.nextTick[k] then s.nextTick[k]=t+rules[k].interval/1000 end
    end
    s.flags=f
    x.spirit=s
    P.sync(x,f,t)
    Rift.sync(x,f,t)
end

local function mark(s,t,k)
    local r=rules[k]
    local count=(s.untilTime[k] or 0)>t and s.layers[k] or 0
    s.layers[k]=math.min(r.stacks,count+1)
    s.untilTime[k]=t+r.duration/1000
end

function M.panel(core,x,a)
    local s=x.spirit
    if not s then return a end
    local t=core.time
    local values
    local function add(k,n)
        if not values then values=setmetatable({},{__index=a.values}) end
        for _,v in ipairs(rules[k].modifiers)do
            values[v[1]]=(values[v[1]] or 0)+v[2]*n
        end
    end
    for k,stop in pairs(s.untilTime)do if stop>t then add(k,s.layers[k]) end end
    if s.flags[16080] and t<x.rage then add(16080,1) end
    if s.flags[15160] and core.player.hp*10000>core.player.maxHp*rules[15160].value then add(15160,1) end
    return Rift.panel(core,x,P.panel(core,x,values and {values=values,base=a.base,scopes=a.scopes,spirits=a.spirits} or a))
end

function M.castPanel(x,id,a)
    if id~=1050 or not x.spirit or not x.spirit.flags[16060] then return a end
    local bonus=rules[16060].modifiers[1]
    local values=setmetatable({[bonus[1]]=A.get(a,bonus[1])+bonus[2]},{__index=a.values})
    return {values=values,base=a.base,scopes=a.scopes,spirits=a.spirits}
end

function M.cast(core,x,skill,usage)
    local s=x.spirit
    if not s then return 0 end
    local f,t=s.flags,core.time
    if f[15100] and proc(x,15100) then mark(s,t,15100) end
    if usage==3 then
        if f[15110] then mark(s,t,15110) end
        if f[16150] and proc(x,16150) then
            local id=tonumber(x.bar["5"])
            if id then x.untilTime[id]=t end
        end
    end
    if skill==1040 and f[16460] then mark(s,t,16460) end
    if skill==1140 and f[15040] and proc(x,15040) then return rules[15040].value end
    if usage==1 and f[15150] then return rules[15150].value end
    return 0
end

function M.finish(x,skill,usage,t)
    local s=x.spirit
    if not s then return end
    if usage==2 and s.flags[18670] then mark(s,t,18670) end
    if (skill==1070 or skill==1080) and s.flags[16390] then mark(s,t,16390) end
end

function M.hit(x,skill,t)
    local s=x.spirit
    if not s then return end
    local k=skill==1030 and 16490 or skill==1020 and 16510 or skill==1150 and 16020
    if k and s.flags[k] then mark(s,t,k) end
end

function M.critical(x,usage,hp)
    return x.spirit and x.spirit.flags[16260] and usage==2 and hp*10000<=rules[16260].value
end

local function heal(core,a,k)
    local p=core.player
    if p.hp>0 and p.hp<p.maxHp then core:healPlayer(H.treatment(a,p.maxHp*rules[k].value/10000)) end
end

function M.dodge(core,x,a)
    local s=x.spirit
    if not s then return end
    if s.flags[15120] and proc(x,15120) then heal(core,a,15120) end
    if s.flags[16220] then mark(s,core.time,16220) end
end

function M.guard(core,x,damage)
    local s=x.spirit
    if not s or not s.flags[16100] or damage<core.player.hp then return damage end
    local t=core.time
    if t>=(x.spiritGuardAt or 0) then
        mark(s,t,16100)
        x.spiritGuardAt=t+rules[16100].cooldown/1000
    end
    if t<(s.untilTime[16100] or 0) then return math.max(0,core.player.hp-1) end
    return damage
end

function M.tick(core,x,energy)
    local s=x.spirit
    if not s then return end
    local t=core.time
    local a
    for k,at in pairs(s.nextTick)do
        if t>=at then
            local stop=k==16080 and x.rage or t
            local step=rules[k].interval/1000
            a=a or M.panel(core,x,require("hero_gear_battle").panel(core))
            while at<=math.min(t,stop) do
                if k==15210 then heal(core,a,k) else energy(x,a,rules[k].value) end
                at=at+step
            end
            if k~=16080 or at<=stop then s.nextTick[k]=at else s.nextTick[k]=nil end
        end
    end
end

function M.rage(x,t)
    if x.spirit and x.spirit.flags[16080] then
        x.spirit.nextTick[16080]=t+rules[16080].interval/1000
    end
end
return M
