-- S1 铭印与元素共鸣。复用器灵的层数、冷却、护盾和伤害入口。
local cfg=require("hero_rift_config")
local C,E=cfg.combat,cfg.effects
local A,P,H=require("hero_attributes"),require("hero_spirit_proc"),require("hero_health")
local function pos(core) return core.realtimePosition and core.realtimePosition.distance or 0 end
local function near(core,r,fn)
    local origin=pos(core)
    for _,m in ipairs(core.monsters) do
        if m.alive and m.rt and math.abs(m.rt.wx-origin)<=r then fn(m) end
    end
end
local function action(id) return E[id].actions[1] end
local function hurt(core,x,m,a,id)
    local v=action(id)
    local elem=({[2]="Phy",[3]="Ele",[4]="EleFire",[5]="EleIce"})[v[4]]
    local n=v[3][4]
    if id==19910102 then n=n+A.get(a,49)*v[12][1]+A.get(a,50)*v[12][2] end
    if id==19910202 then n=n+A.get(a,68)*v[12][1] end
    require("hero_spirit_attacks").damage(core,x,m,a,n,elem,"铭印",id==19910202 and 2 or nil)
end
local function debuff(m,t,k)
    m.markDebuffs=m.markDebuffs or {}
    local b=m.markDebuffs[k]
    m.markDebuffs[k]={stop=t+C[k].ms/1000,n=math.min(C[k].stacks,1+(b and b.stop>t and b.n or 0))}
end
local function stacks(m,t,k)
    local b=m.markDebuffs and m.markDebuffs[k]
    return b and b.stop>t and b.n or 0
end
local function zone(core,x,a,key,id,after)
    local z=cfg.zones[key]
    local wait=require("hero_spirit_attacks").wait
    for i=1,z.times do
        wait(core,x,key//100*10,z.period*i/1000,function()
            near(core,z.radius,function(m)
                hurt(core,x,m,a,id)
                if after and m.alive then after(m,core.time) end
            end)
        end)
    end
end
local function reduce(x,id,seconds)
    if id and x.untilTime[id] then x.untilTime[id]=math.max(0,x.untilTime[id]-seconds) end
end
local function count(s,key,n)
    local step=C[key].params[1]
    local v=(s[key] or 0)+n
    s[key]=v%step
    return v//step
end
local function control(s,m,t,duration)
    if (m.immune or 0)>t or m.riftAffix and not m.riftAffix.control(m,t) then return end
    m.heroStun=math.max(m.heroStun or 0,t+duration)
    if s.flags[1993110] then debuff(m,t,1993111) end
end

return function(active,mark,ready,mod,shield)
local M={}
function M.controlled(m,t) debuff(m,t,1993111) end
function M.sync(s,f,t)
    if not f.markSkills then s.marks=nil;return end
    local z=s.marks or {}
    s.marks=z
    for k in pairs(z)do if not f[k] then z[k]=nil end end
    for _,k in ipairs({1993020,1993120,1992120}) do
        if f[k] and not z[k] then z[k]=t end
    end
    if not f[1992020] then s.markSaved=nil end
    if not f[1993120] then s.boons=nil end
end
function M.enemy(m,t,a)
    for key,b in pairs(m.markDebuffs)do
        -- 持续伤害减抗在每跳时读取，不重复写进创伤快照。
        if b.stop>t and key~=1993061 and key~=1991042 then a=mod(a,key,b.n) end
    end
    return a
end
function M.vulnerable(m,t)
    return -stacks(m,t,1993111)*C[1993111].mods[2][2]
end
function M.panel(core,x,s,a,hp)
    local t,f=core.time,s.flags
    if f[1992100] and hp>=C[1992100].params[1] then a=mod(a,1992101,1) end
    if f[1992280] and t<x.guard and x.barrier>0 then a=mod(a,1992281,1) end
    if active(s,1993031,t)>0 then a=P.delta(a,50,A.get(a,49)*C[1993031].params[1]/10000) end
    return a
end
function M.gain(x,amount)
    local s=x.spirit.season
    local ids={}
    for i=1,5 do
        local id=tonumber(x.bar[tostring(i)])
        if id and (x.untilTime[id] or 0)>s.last then ids[#ids+1]=id end
    end
    for _=1,count(s.marks,1993140,amount) do
        if #ids>0 then reduce(x,ids[x.random(1,#ids)],action(19931400)[5][4]/1000) end
    end
end
function M.cast(core,x,s,id,u,a,spent)
    local f,t,z=s.flags,core.time,s.marks
    if f[1993030] and count(z,1993030,spent)>0 then mark(s,1993031,t) end
    if f[1992290] and t<x.rally then
        reduce(x,tonumber(x.bar["5"]),count(z,1992290,spent)*action(19922900)[6][4]/1000)
    end
    if id==1120 then z[1992300]=0 end
    if u==3 or u==4 then
        if f[1991010] then mark(s,1991012,t) end
        if u==3 and f[1993080] then near(core,C[1993080].params[1],function(m) debuff(m,t,1993081) end) end
    end
    if u~=2 then return 0 end
    if f[1992300] and t<x.restore and (z[1992300] or 0)<C[1992301].params[1] then
        x.restore=x.restore+action(19923002)[3]/1000
        z[1992300]=(z[1992300] or 0)+1
    end
    if f[1993090] and x.random()*10000<A.get(a,68)*C[1993090].params[1]/10000 then mark(s,1993091,t) end
    if ready(x,1993150,t) then
        local actions=E[19931500].actions
        for _,v in pairs(x.bar) do reduce(x,tonumber(v),actions[1][6][4]/1000) end
        return actions[3][9][4]
    end
    return 0
end
local function trigger(core,x,s,key,a)
    local t=core.time
    local full=key==1991090 and active(s,1991091,t)>=C[1991091].stacks
    if full then
        if (s.cd[key] or 0)>t then return false end
        s.cd[key]=t+C[key].cd/1000
    elseif not ready(x,key,t) then return false end
    local f=s.flags
    if f[1992040] then
        near(core,C[1992040].params[2],function(m)
            hurt(core,x,m,a,19920400)
            if m.tier~="boss" then control(s,m,t,C[1992040].params[1]/1000) end
        end)
    end
    if f[1992050] then
        local v=C[1992051].params
        for i=1,v[2] do
            require("hero_spirit_attacks").wait(core,x,1992050,i*v[1]/1000,function()
                core:healPlayer(H.treatment(a,core.player.maxHp*action(19920510)[8][4]/10000))
            end)
        end
    end
    for _,k in ipairs({1992070,1992090})do if f[k] then mark(s,k+1,t) end end
    return true
end
function M.impact(core,x,s,cast,u,target)
    local a,t,id,f=cast.panel,core.time,cast.s.id,s.flags
    if u==1 and trigger(core,x,s,1991080,a) then
        cast.markFactor=1+C[1991080].params[1]/10000
        shield(core,x,a,1991081,core.player.maxHp)
    elseif u==2 then
        if active(s,1992031,t)>0 then cast.markFactor=1+C[1992031].params[1]/10000 end
        if trigger(core,x,s,1991020,a) then zone(core,x,a,19910201,19910202) end
        if trigger(core,x,s,1991070,a) then zone(core,x,a,19910701,19910702);mark(s,1991071,t) end
        if trigger(core,x,s,1991090,a) then
            if active(s,1991091,t)>=C[1991091].stacks then
                core:healPlayer(H.treatment(a,core.player.maxHp*action(19910902)[8][4]/10000))
            else mark(s,1991091,t) end
        end
        if id==1050 and ready(x,1992160,t) then zone(core,x,a,19921600,19921601) end
        if tonumber(x.bar["1"])==1030 and ready(x,1992150,t) then
            local tier=x.runes[1030]
            local v,q=tier and tier.rune or 0,tier and tier.grade or 0
            require("hero_skill_battle").impact(core,{s=require("hero_skill").byId[1030],owner=x,panel=a,
                wave=core.wave,v=v,q=q,route=require("hero_rune_battle").action(v,q,x.random),echo=true},target)
        end
    elseif u==3 or u==4 then
        if u==3 and trigger(core,x,s,1991050,a) then
            near(core,C[1991050].params[1],function(m)
                hurt(core,x,m,a,19910501)
                if m.alive and m.tier~="boss" and (m.immune or 0)<=t then
                    m.moveSlowTo=t+C[1991053].ms/1000;m.moveSlow=C[1991053].params[1]/10000
                    if not m.riftAffix or m.riftAffix.control(m,t,"push") then
                        m.rt.wx=math.max(m.rt.wx,pos(core)+C[1991050].params[1])
                    end
                end
            end)
        end
        if trigger(core,x,s,1991120,a) then
            mark(s,1991121,t)
            zone(core,x,a,19911201,19911202,function(m,now) control(s,m,now,C[1991122].ms/1000) end)
        end
    end
end
function M.beforeHit(x,m,t,c)
    local s=x.spirit.season
    if not s.marks then return end
    if active(s,1993031,t)>0 then c.forceAdditional=true end
    if c.usage==1 and s.flags[1991100] and stacks(m,t,1991102)>0 then
        c.hurtAdd=c.hurtAdd*(1+C[1991100].params[1]/10000)
    end
end
function M.parry(x,t) mark(x.spirit.season,1992133,t) end
function M.dot(core,x,s,m,a)
    if trigger(core,x,s,1991040,a) then
        local v=C[1991041]
        for i=1,v.ms//v.params[1] do
            require("hero_spirit_attacks").wait(core,x,1991040,i*v.params[1]/1000,function()
                near(core,C[1991041].params[3],function(target)
                    hurt(core,x,target,a,19910411);debuff(target,core.time,1991042)
                end)
            end)
        end
    end
end
function M.tickDamage(core,x,m,dmg)
    local t=core.time
    if x.spirit and x.spirit.flags[1993050] then mark(x.spirit.season,1993051,t) end
    for _,k in ipairs({1993061,1991042})do
        if stacks(m,t,k)>0 then dmg=dmg*(1-C[k].mods[1][2]/10000) end
    end
    return dmg
end
function M.element(core,x,s,a)
    if trigger(core,x,s,1991110,a) then
        zone(core,x,a,19911101,19911102,function(v,now) debuff(v,now,1991111) end)
    end
end
function M.hit(core,x,s,m,a,cast,c)
    local f,t,id=s.flags,core.time,c.skill
    if trigger(core,x,s,1991010,a) then
        for _=1,1+active(s,1991012,t) do hurt(core,x,m,a,19910102) end
        s.buffs[1991012]=nil
    end
    if m.heroWound or (m.corrupt or 0)>t then
        if f[1993060] then debuff(m,t,1993061) end
        if trigger(core,x,s,1991030,a) then
            local v=C[1991031]
            near(core,cfg.zones[19910304].radius,function(target)
                target.corrupt=t+v.ms/1000
                for i=1,v.ms//v.params[1] do
                    require("hero_spirit_attacks").wait(core,x,1991030,i*v.params[1]/1000,function()
                        hurt(core,x,target,a,19910302)
                    end)
                end
            end)
        end
    end
    if c.critical and trigger(core,x,s,1991060,a) then
        zone(core,x,a,19910601,19910602,function(v,now) debuff(v,now,1991061) end)
    end
    if c.usage==1 and stacks(m,t,1991102)==0 and trigger(core,x,s,1991100,a) then
        debuff(m,t,1991102);control(s,m,t,C[1991101].ms/1000)
    end
    if ready(x,1992010,t) then
        zone(core,x,a,19920101,19920112,function(v,now) v.chillTo=now+C[1992010].params[1]/1000 end)
    end
    if ready(x,1992060,t) then
        near(core,C[1992060].params[2],function(v)
            hurt(core,x,v,a,19920604)
            if v.tier~="boss" and (v.immune or 0)<=t and (not v.riftAffix or v.riftAffix.control(v,t,"root")) then
                v.rt.wx=v.rt.wx+C[1992060].params[1];v.markRoot=t+C[1992063].ms/1000
            end
        end)
    end
    if id==1010 and cast.v==1011 and cast.proc and f[1992130] then
        debuff(m,t,1992132);m.slowTo=t+C[1992132].ms/1000;m.slow=C[1992132].mods[1][2]/10000
    elseif id==1020 and f[1992140] and x.windCount>0 then
        require("hero_spirit_attacks").damage(core,x,m,a,C[1992140].params[1]*x.windCount,"Phy","狂锋铭印")
    elseif id==1060 and f[1992170] then
        m.staggerMark=true
    elseif id==1040 and ready(x,1992180,t) then
        control(s,m,t,C[1992181].ms/1000);debuff(m,t,1992182)
    elseif id==1080 and f[1992260] then
        near(core,C[1992260].params[1],function(v)
            if v.tier~="boss" and (v.immune or 0)<=t and (not v.riftAffix or v.riftAffix.control(v,t,"push")) then v.rt.wx=pos(core) end
        end)
    elseif id==1100 and m.tier=="boss" and f[1992270] then
        reduce(x,id,action(19922700)[5][4]/1000)
    end
end
function M.enemyCast(core,x,m)
    if not m.staggerMark or not x.spirit or not x.spirit.flags[1992170] then return false end
    m.staggerMark=nil
    hurt(core,x,m,require("hero_gear_battle").panel(core),19921701)
    if x.random()*10000<C[1992171].params[1] then control(x.spirit.season,m,core.time,C[1992172].ms/1000) end
    return not m.alive or (m.heroStun or 0)>core.time
end
function M.receive(core,x,s,m,a,dmg)
    local t=core.time
    if s.flags[1992030] and dmg*10000>=core.player.maxHp*C[1992030].params[1] and ready(x,1992030,t) then
        mark(s,1992031,t)
    end
    for _,k in ipairs({1992182,1993111}) do
        if stacks(m,t,k)>0 then dmg=dmg*(1+C[k].mods[1][2]/10000) end
    end
    return dmg
end
function M.tick(core,x,s,a)
    local t,f,p,z=core.time,s.flags,core.player,s.marks
    if p.hp<=0 then return end
    if f[1992020] and not s.markSaved and p.hp*10000<=p.maxHp*C[1992020].params[1] then
        s.markSaved=true;shield(core,x,a,1992021,p.maxHp)
    end
    if f[1993020] and t-z[1993020]>=C[1993022].params[1]/1000 and not s.buffs[1993021] then mark(s,1993021,t) end
    if f[1993120] then
        local v=C[1993126].params
        local n=math.min(v[2],math.floor((t-z[1993120])*1000/v[1]))
        while (s.boons or 0)<n do
            mark(s,1993121+math.floor(x.random()*4),t)
            s.boons=(s.boons or 0)+1
        end
    end
    if f[1992120] then
        local v=C[1992120].params
        if t>=z[1992120]+v[1]/1000 then
            z[1992120]=z[1992120]+v[1]/1000
            if p.hp*10000>=p.maxHp*v[3] then
                p.hp=math.max(1,p.hp-math.floor(p.hp*v[4]/10000))
                p.stunExpiresAfterRound=nil
                p.slowTo,p.moveSlowTo=t,t
                mark(s,1992121,t)
            end
        end
    end
end
return M
end
