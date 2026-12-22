-- 仅保存当前战斗的临时状态。所有时间戳使用 core.time（秒）。
local A=require("hero_attributes")
local H=require("hero_health")
local C=require("hero_spirit_proc_config")
local P={}
local function pick(x,list)
    return list[math.min(#list,1+math.floor(x.random()*#list))]
end
local function ready(x,k,t,channel,panel)
    local s=x.spirit
    if not s or not s.flags[k] then return false end
    local r=C[k]
    local key=channel or k
    local odds=r.odds
    -- 仅条件模式 1 的投射物吃引发率与倍率。
    if panel and (k==16130 or k==16180 or k==16230 or k==16270) then
        odds=(odds+A.get(panel,88))*(1+A.get(panel,123)/10000)
    end
    if (s.cool[key] or 0)>t or (odds<10000 and x.random()*10000>=odds) then return false end
    if r.cd>0 then s.cool[key]=t+r.cd/1000 end
    return true
end
P.ready=ready
local function mark(s,k,t,count)
    local r=C[k]
    local old=s.buffs[k]
    s.buffs[k]={stop=r.duration>0 and t+r.duration/1000 or math.huge,
        n=math.min(r.stacks,(old and old.stop>t and old.n or 0)+(count or 1))}
end
local function active(s,k,t)
    local b=s and s.buffs[k]
    return b and b.stop>t and b.n or 0
end
local function hasAlly(x,t)
    for _,u in ipairs(x.allies or {})do if u.alive and t<u.untilTime then return true end end
end
local function shielded(core,x)
    local t=core.time
    if (x.barrier or 0)>0 and t<x.guard or (x.extraBarrier or 0)>0 or (x.critShield or 0)>0 and t<x.ward
        or (core.player.shield or 0)>0 or core.player.iceShield and core.player.iceShield.amount>0 then return true end
    for _,v in ipairs(x.spirit.shields)do if v.stop>t and v.hp>0 then return true end end
end
P.shielded=shielded
local function heal(core,a,amount)
    local p=core.player
    if p.hp>0 and p.hp<p.maxHp then core:healPlayer(H.treatment(a,amount)) end
end
local function shield(core,x,a,id,rate)
    local list=x.spirit.shields
    local amount=H.shield(a,core.player.maxHp,rate,0,0,0)
    local n=0
    for i=#list,1,-1 do
        if list[i].id==id then
            n=n+1
            if n>=C[id].stacks then table.remove(list,i) end
        end
    end
    list[#list+1]={id=id,hp=amount,stop=core.time+C[id].duration/1000}
    core:emit("onShield",amount)
end
function P.sync(x,f,t)
    local s=x.spirit
    s.buffs=s.buffs or {}
    s.cool=s.cool or {}
    s.shields=s.shields or {}
    for k in pairs(s.buffs)do if not f[k-k%10] then s.buffs[k]=nil end end
    for i=#s.shields,1,-1 do
        local id=s.shields[i].id
        if not f[id-id%10] then table.remove(s.shields,i) end
    end
    for _,k in ipairs({16170,16210,16250})do
        if f[k] then s.nextProc=s.nextProc or {};s.nextProc[k]=s.nextProc[k] or t+C[k].interval/1000
        elseif s.nextProc then s.nextProc[k]=nil end
    end
    if not f[16310] then s.free=nil end
    if not f[16020] and not f[16470] then s.regen=nil end
end
-- 不修改原面板或其嵌套作用域。
local function delta(a,k,n,arg)
    local key=arg and arg>0 and A.definition(k).skillAtrType or 0
    local v={values=a.values,scopes=a.scopes,spirits=a.spirits,base=a.base}
    if key==0 then v.values=setmetatable({[k]=A.get(a,k)+n},{__index=a.values})
    else
        local base=a.scopes[key]
        local group=setmetatable({[k]=A.get(a,k,arg)+n},{__index=base[arg] or {}})
        v.scopes=setmetatable({[key]=setmetatable({[arg]=group},{__index=base})},{__index=a.scopes})
    end
    return v
end
P.delta=delta
local function mods(a,k,n)
    for _,v in ipairs(C[k].mods or {})do a=delta(a,v[1],v[2]*n,v[3]) end
    return a
end
local function aura(a)
    local b=C[16050].params
    return delta(delta(a,47,b[1]),48,b[2])
end
function P.ally(x,a,t)
    if x.spirit and x.spirit.flags[1992080] then
        for _,v in ipairs(require("hero_rift_config").combat[1992081].mods)do a=P.delta(a,v[1],v[2]) end
    end
    if x.spirit and x.spirit.flags[16050] and hasAlly(x,t) then return aura(a) end
    return a
end
function P.panel(core,x,a)
    local s,t=x.spirit,core.time
    local f=s.flags
    for k,b in pairs(s.buffs)do
        if b.stop>t and C[k].mods then a=mods(a,k,b.n) end
    end
    if f[16120] then a=delta(a,47,math.floor(x.energy*C[16120].params[1]/10000)) end
    if f[16300] then
        local n=math.floor((core.player.maxHp-core.player.hp)*100/math.max(1,core.player.maxHp))
        local rates=C[16300].params
        a=delta(delta(a,42,n*rates[1]/10000),57,n*rates[2]/10000)
    end
    if f[16540] and shielded(core,x) then a=mods(a,16541,1) end
    return P.ally(x,a,t)
end
function P.body(x,t)
    local s=x.spirit
    if s and s.season then
        local size=s.flags[1992110] and require("hero_rift_config").combat[1992110].mods[1][2] or 0
        for k,b in pairs(s.season.buffs) do
            if b.stop>t then
                for _,v in ipairs(require("hero_rift_config").combat[k].mods) do
                    if v[1]==46 then size=size+v[2]*b.n end
                end
            end
        end
        if size~=0 then return 1+size/10000 end
    end
    for _,k in ipairs({16521,16522})do
        if active(s,k,t)>0 then return 1+C[k].mods[1][2]/10000 end
    end
    return 1
end
function P.immune(x,t)
    return active(x.spirit,16241,t)>0 or active(x.spirit,18604,t)>0
end
function P.control(core,x)
    if x and x.spirit and x.spirit.flags[16660] then mark(x.spirit,16662,core.time,C[16660].params[1]) end
end
function P.cast(core,x,id,u,a,restore)
    local t,s,p=core.time,x.spirit,core.player
    local f=s.flags
    if f[16090] and u<=2 then mark(s,16090+u,t) end
    if id==1040 and f[16030] then mark(s,16031,t) end
    if id==1050 and f[16470] then mark(s,16471,t);s.regen=s.regen or t+1 end
    if u==2 then
        if ready(x,16430,t) then
            local b=C[16430].params
            p.hp=math.max(1,p.hp+math.ceil(p.hp*b[1]/10000))
            shield(core,x,a,16431,b[2])
        end
        s.free=nil
    end
    if ready(x,16520,t) then
        s.buffs[16521],s.buffs[16522]=nil,nil
        mark(s,pick(x,{16521,16522}),t)
    end
    if f[16560] and id==1100 then
        local v=C[16560].params
        if x.random()<.5 then heal(core,a,p.maxHp*v[1]/10000) else restore=restore+v[2] end
    end
    if u<=2 and active(s,18604,t)>0 then
        s.buffs[18604]=nil;mark(s,18603,t)
    end
    return restore
end
function P.snapshot(x,a,u,spent)
    local s=x.spirit
    if u==2 then
        if s.flags[16160] then a=delta(a,32,spent*C[16160].params[1],2) end
        s.buffs[16501]=nil
    end
    return a
end
function P.finish(core,x,id,u,a)
    local s=x.spirit
    if not s then return end
    if id==1050 then s.buffs[16471]=nil end
    if u==4 and s.flags[16440] then
        mark(s,16441,core.time)
        x.energy=math.min(A.get(a,94)+C[16441].mods[1][2],x.energy+C[16440].params[1])
    end
end
function P.extra(x,id,t)
    if id==1150 and ready(x,16020,t) then return pick(x,C[16020].params) end
    if (id==1110 or id==1120) and ready(x,16400,t) then
        return C[16400].params[(id==1110 and 1 or 3)+(x.random()<.5 and 0 or 1)]
    end
end
function P.repeatCast(x,t)
    mark(x.spirit,16031,t)
    return active(x.spirit,16031,t)
end
function P.copies(x,t)
    if not ready(x,16030,t) then return 0 end
    local w=C[16030].params
    local n=x.random()*(w[1]+w[2]+w[3])
    return n<w[1] and 1 or n<w[1]+w[2] and 2 or 3
end
local function slowed(m,t)
    return t<(m.moveSlowTo or 0) or t<(m.slowTo or 0) or t<(m.spiritSlow or 0) or t<(m.chillTo or 0)
end
P.slowed=slowed
function P.target(x,m,t,a)
    local f=x.spirit.flags
    if f[16200] and slowed(m,t) then a=delta(a,47,C[16200].params[1]) end
    if f[16650] and (m.shield or 0)>0 then a=delta(a,47,C[16650].params[1]) end
    return a
end
function P.hit(x,t,id,u,critical)
    local s=x.spirit
    if u==2 and critical and not s.free and ready(x,16310,t) then s.free=true end
    if id==1010 and s.flags[16500] then mark(s,16501,t) end
    if id==1150 and s.flags[16020] then s.regen=s.regen or t+1 end
    if id~=1150 and (x.untilTime[1150] or 0)>t and ready(x,16380,t) then
        x.untilTime[1150]=t+(x.untilTime[1150]-t)*(1-C[16380].params[1]/10000)
    end
    local season=s.flags[1010920] and require("hero_rift_config").combat[1010920]
    if t<x.rage and (ready(x,16370,t) or season and x.random()*10000<season.odds) then
        local slots=C[16370].params
        local keys={}
        for _,v in pairs(x.bar)do
            local k=tonumber(v)
            local usage=require("hero_skill_config").groups[require("hero_skill").byId[k].slot].quality
            if (x.untilTime[k] or 0)>t and (usage==slots[2] or usage==slots[3] or usage==slots[4]) then keys[#keys+1]=k end
        end
        if #keys>0 then
            table.sort(keys)
            local k=pick(x,keys)
            x.untilTime[k]=math.max(t,x.untilTime[k]-slots[1]/1000)
        end
    end
end
function P.tick(core,x,base,broken)
    local t,s=core.time,x.spirit
    if (x.critShield or 0)>0 and t>=x.ward then x.critShield=0;broken(core,x) end
    for k,at in pairs(s.nextProc or {})do
        while at<=t do
            if k==16170 then
                s.buffs[16171],s.buffs[16172]=nil,nil
                mark(s,pick(x,{16171,16172}),at)
            elseif k==16210 then
                s.buffs[16211]=nil
                local origin=core.realtimePosition and core.realtimePosition.distance or 0
                for _,m in ipairs(core.monsters)do
                    if m.alive and m.rt and math.abs(m.rt.wx-origin)<=C[16210].params[1] then mark(s,16211,at) end
                end
            else mark(s,16251,at,C[16250].params[1]) end
            at=at+C[k].interval/1000
        end
        s.nextProc[k]=at
    end
    if s.regen and t>=s.regen then
        local a=require("hero_spirit_battle").panel(core,x,base)
        local rate=A.get(a,104)
        if rate>0 then heal(core,a,core.player.maxHp*rate/10000) end
        s.regen=(active(s,16471,t)>0 or (s.untilTime[16020] or 0)>t) and s.regen+1 or nil
    end
    if s.flags[16440] and active(s,16441,t)==0 then x.energy=math.min(A.get(base,94),x.energy) end
    for i=#s.shields,1,-1 do
        if s.shields[i].stop<=t then table.remove(s.shields,i);broken(core,x) end
    end
end
function P.block(core,x,a)
    if ready(x,16190,core.time) then shield(core,x,a,16191,C[16191].params[1]) end
    if x.spirit.flags[16530] then
        local pos=core.realtimePosition and core.realtimePosition.distance or 0
        for _,m in ipairs(core.monsters)do
            if m.alive and m.rt and math.abs(pos-m.rt.wx)<=C[16530].params[1] then
                m.spiritSlow=core.time+C[16531].duration/1000
            end
        end
    end
end
function P.absorb(core,x,dmg,broken)
    local t,s=core.time,x.spirit
    if dmg<=0 then return 0 end
    for _,k in ipairs({16251,16662})do
        if active(s,k,t)>0 then s.buffs[k].n=s.buffs[k].n-1;return 0 end
    end
    for i=#s.shields,1,-1 do
        local b=s.shields[i]
        local n=b.stop>t and math.min(dmg,b.hp) or 0
        b.hp,dmg=b.hp-n,dmg-n
        if b.hp<=0 or b.stop<=t then table.remove(s.shields,i);broken(core,x) end
    end
    return dmg
end
function P.received(core,x,m,ctx,a)
    local s,t=x.spirit,core.time
    if ready(x,16240,t) then mark(s,16241,t) end
    if ctx and ctx.crit and ready(x,16640,t,16641) then mark(s,16641,t) end
    if ctx and (ctx.additionalBase or 0)>0 and ready(x,16640,t,16642) then mark(s,16642,t) end
    if ctx and ctx.kind=="HurtDot" and not ctx.continuation and s.flags[18630] then
        mark(s,18631,t)
        heal(core,a,core.player.maxHp*C[18630].params[1]/10000)
    end
    if s.flags[18600] and m.rt and active(s,18603,t)==0 and active(s,18604,t)==0 then
        local r=C[18600].params
        local d=math.abs(m.rt.wx-(core.realtimePosition and core.realtimePosition.distance or 0))
        if d>=r[1] and d<=r[2] then
            core.player.stunExpiresAfterRound=nil
            mark(s,18602,t);mark(s,18604,t)
        end
    end
end
function P.loss(core,x,dmg,a,zone)
    if dmg<=0 then return end
    local t,s,p=core.time,x.spirit,core.player
    if s.flags[18610] and dmg*10000>=p.maxHp*C[18610].params[1] and active(s,18611,t)==0 then
        mark(s,18611,t);zone(core,x,a,186100)
    end
    if s.flags[18620] then
        mark(s,18621,t)
        if active(s,18621,t)>=C[18621].stacks then
            s.buffs[18621]=nil
            heal(core,a,(p.maxHp-p.hp)*C[18620].params[1]/10000)
            zone(core,x,a,186200)
        end
    end
end
function P.boost(x,t,u)
    local s=x.spirit
    if u<=2 and active(s,18602,t)>0 then s.buffs[18602]=nil;return true end
end
return P
