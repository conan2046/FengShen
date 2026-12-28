-- 只安装到器灵秘境的独立战场。抽取流与路线、掉落和命中流隔离。
local cfg=require("hero_rift_config")
local A=require("hero_attributes")
local M={}
local function groups(f)
    return cfg.affixPools[cfg.rooms[f.id].affixPool].groups
end

function M.candidates(f)
    local seen,out={},{}
    for _,g in ipairs(groups(f)) do
        for i=2,#g[3],2 do
            local id=g[3][i]
            if not seen[id] then
                out[#out+1]=assert(cfg.affixes[id])
                seen[id]=true
            end
        end
    end
    table.sort(out,function(a,b)
        if a.sort==b.sort then return a.id<b.id end
        return a.sort>b.sort
    end)
    return out
end

function M.description(d)
    return (d.definitionCN:gsub("{(%w+)}",function(k)
        if k=="stacks" then return tostring(d.stacks) end
        if tonumber(k) then return string.format("%g%%",d.params[tonumber(k)]/100) end
        return string.format("%g",d[k]/1000)
    end))
end

function M.roll(f,kind,rng)
    local out,seen={},{}
    for _,g in ipairs(groups(f)) do
        if g[1]==kind then
            local pairs=g[3]
            for _=1,g[2] do
                local total=0
                for j=1,#pairs,2 do
                    if not seen[pairs[j+1]] then total=total+pairs[j] end
                end
                local n=rng:nextInt(assert(total>0 and total,"秘境词缀池不足"))
                for j=1,#pairs,2 do
                    local id=pairs[j+1]
                    if not seen[id] then
                        n=n-pairs[j]
                        if n<0 then
                            out[#out+1]=id
                            seen[id]=true
                            break
                        end
                    end
                end
            end
        end
    end
    return out
end

local function heal(m,n,core)
    if m.alive and m.hp>0 then
        local before=m.hp
        m.hp=math.min(m.maxHp,m.hp+math.floor(n+.5))
        if core and m.hp>before then core:emit("onCombatEffect","regen",m) end
    end
end

-- 动态加成从出生时的面板重算，避免光环刷新、失效和重新激活时累乘。
local function refresh(m)
    local s=m.riftAffix
    local v=m.heroPanel.values
    for k,n in pairs(s.base) do v[k]=n end
    local function add(k,n) v[k]=(v[k] or 0)+n end
    for _,id in ipairs(s.ids) do
        local p=cfg.affixes[id].params
        if id==70003 then add(74,p[1]);add(75,p[2])
        elseif id==70013 then add(47,p[1])
        elseif id==70014 then v[6]=math.floor(v[6]*(1+p[1]/10000)+.5)
        elseif id==70015 then add(8,p[1]);add(72,p[2])
        elseif id==70016 then add(42,p[1]);add(44,p[2])
        elseif id==70020 then add(65,p[1])
        elseif id==70021 then add(67,p[1])
        elseif id==70052 then
            v[4]=math.floor(v[4]*(1+s.rage*p[1]/10000)+.5)
            add(42,s.rage*p[2])
        elseif id==70053 then add(158,p[1]);add(159,p[2])
        elseif id==70074 then
            add(42,p[1]*s.layers);add(47,p[2]*s.layers)
            add(48,p[3]*s.layers);add(44,p[4]*s.layers)
        elseif id==70075 then
            if s.exposed then add(48,-p[6])
            else add(42,p[1]);add(44,p[2]);add(47,p[3]);add(57,p[4]) end
        end
    end
    if s.command then add(47,cfg.affixes[70030].params[1]) end
    m.atk,m.maxHp,m.evasion=v[4],v[6],v[8]
    m.riftSpeed=1+(v[42]-s.base[42])/10000
    s.immune=s.has[70017] or s.has[70075] and not s.exposed
end

function M.spawn(core,m,kind,ids)
    ids=ids or M.roll(core.riftFloor,kind,core.riftRandom)
    local s={ids=ids,has={},base={},next={},rage=0,layers=0,shields=0,regens=0}
    s.control=M.control
    m.riftAffix=s
    local names={}
    for _,id in ipairs(ids) do
        local d=cfg.affixes[id]
        names[#names+1]=d.nameCN
        s.has[id]=d
        s.next[id]=core.time+d.ms/1000
        if id==70074 then s.layers=d.stacks end
    end
    if #names>0 then
        s.label=(kind==4 and "首领" or kind==3 and "精英" or "妖兽").." · "..table.concat(names,"  ")
    end
    for _,k in ipairs({4,6,8,42,44,47,48,57,65,67,72,74,75,158,159}) do
        s.base[k]=A.get(m.heroPanel,k)
    end
    refresh(m)
    m.hp=m.maxHp
end

function M.control(m,t)
    local s=m.riftAffix
    if not s then return true end
    if s.immune then return false end
    if s.layers>0 then
        s.layers=s.layers-1
        if s.layers==0 then s.refill=t+s.has[70074].ms/1000 end
        refresh(m)
    end
    return true
end

function M.dotApplied(m,core)
    local s=m.riftAffix
    local d=s and s.has[70067]
    if d and s.regens<d.stacks then
        s.regens=s.regens+1
        heal(m,(m.maxHp-m.hp)*d.params[1]/10000,core)
    end
end

function M.block(m,c,core)
    local s=m.riftAffix
    if s and s.shields>0 and c.kind~="HurtDot" and c.kind~="HurtCa" then
        s.shields=s.shields-1
        if core and s.shields==0 then core:emit("onCombatEffect","shatter",m) end
        return true
    end
end

local function hurt(core,m,n,c)
    local t,s=core.time,m.riftAffix
    local direct=c and c.kind~="HurtDot" and c.kind~="HurtCa"
    local h=s.has
    if direct and h[70072] and c.usage==2 and t>=(s.reflect or 0) and core.player.hp>0 then
        s.reflect=t+h[70072].ms/1000
        core:emit("onCombatEffect","reflect",m)
        core:applyDamage(core.player,math.floor(n*h[70072].params[1]/10000+.5),h[70072].nameCN,false,m)
    end
    if not m.alive then return end
    if direct and h[70052] and s.rage<h[70052].stacks then
        if s.rage==0 then core:emit("onCombatEffect","phase",m) end
        s.rage=s.rage+1
        refresh(m)
    end
    if h[70075] and n>m.maxHp*h[70075].params[5]/10000 then
        s.exposed=t+h[70075].duration/1000
        refresh(m)
    end
    if h[70050] and not s.recovered and m.hp<m.maxHp*h[70050].params[1]/10000 then
        s.recovered=true
        s.recoverUntil=t+h[70050].duration/1000
        s.next[70050]=t+h[70050].ms/1000
    end
end

function M.install(core,f,seed)
    core.riftAffixes,core.riftFloor=M,f
    core.riftRandom=require("hero_random")(((seed or 1)+f.id*65537)%4294967295+1)
    local damage,restore=core.applyDamage,core.healPlayer
    function core:applyDamage(target,n,source,player,attacker,critical,ctx)
        local before=target.hp
        local result=damage(self,target,n,source,player,attacker,critical,ctx)
        if target.riftAffix and target.hp<before then
            hurt(self,target,before-target.hp,ctx)
        elseif target==self.player and attacker and attacker.riftAffix and target.hp<before then
            local s=attacker.riftAffix
            local d=s.has[70075]
            if d and not s.exposed and source==attacker.name then
                heal(attacker,(before-target.hp)*d.params[4]/10000,self)
            end
        end
        return result
    end
    function core:healPlayer(amount,...)
        if self.riftWither then amount=math.floor(amount*(1-self.riftWither)) end
        return restore(self,amount,...)
    end
end

local function cleanse(m)
    m.heroWound,m.burns,m.markDebuffs=nil,{},{}
    for _,k in ipairs({"vulnTo","markRoot","heroStun","slowTo","moveSlowTo","chillTo","weaken",
        "spiritSlow","spiritWoundTo","corrupt","shoutTo"}) do m[k]=0 end
end

M.cleanse=cleanse

local function pulse(core,m,s,d,t)
    local id,p=d.id,d.params
    if id==70065 then s.shields=d.stacks
    elseif id==70051 then cleanse(m);core:emit("onCombatEffect","restore",m)
    elseif id==70050 then
        if s.recoverUntil and t<=s.recoverUntil+1e-7 then heal(m,m.maxHp*p[2]/10000,core) end
    elseif id==70030 then
        core:emit("onCombatEffect","rally",m)
        for _,v in ipairs(core.monsters) do
            if v.alive and math.abs(v.rt.wx-m.rt.wx)<=d.radius then
                v.riftAffix.command=t+d.duration/1000
                refresh(v)
            end
        end
    elseif math.abs(m.rt.wx-core.realtimePosition.distance)<=d.radius then
        if id==70001 or id==70002 then
            core:emit("onCombatEffect",id==70001 and "plague" or "shock",core.player)
            local panel=core.run.riftPanel
            local raw=require("hero_damage").elementalBase(m.heroPanel,panel,p[2])*p[1]/10000
            local n=require("hero_skill_battle").receive(core,m,raw,{kind="HurtDot",trueHit=true})
            if n>0 then core:applyDamage(core.player,math.floor(n+.5),d.nameCN,false,m) end
        elseif id==70040 then
            core.riftSlowTo=t+d.duration/1000
            core:emit("onCombatEffect","gravity",core.player)
        elseif id==70041 then
            core.riftDrainTo=t+d.duration/1000
            core:emit("onCombatEffect","gravity",core.player)
        elseif id==70042 then
            core.riftWitherTo=t+d.duration/1000
            core:emit("onCombatEffect","plague",core.player)
        end
    end
end

function M.tick(core)
    local t=core.time
    for _,m in ipairs(core.monsters) do
        if m.alive and core.player.hp>0 then
            local s=m.riftAffix
            if s.exposed and t>=s.exposed then s.exposed=nil;refresh(m) end
            if s.refill and t>=s.refill then s.refill=nil;s.layers=s.has[70074].stacks;refresh(m) end
            if s.command and t>=s.command then s.command=nil;refresh(m) end
            for _,id in ipairs(s.ids) do
                local d=s.has[id]
                if (id<=70002 or id==70030 or id>=70040 and id<=70042 or id==70051
                    or id==70065 or id==70050 and s.recoverUntil) and t+1e-7>=s.next[id] then
                    s.next[id]=s.next[id]+d.ms/1000
                    pulse(core,m,s,d,t)
                end
            end
        end
    end
    core.riftSlow=t<(core.riftSlowTo or 0) and cfg.affixes[70040].params[1]/10000 or nil
    core.riftDrain=t<(core.riftDrainTo or 0) and cfg.affixes[70041].params[1]/10000 or nil
    core.riftWither=t<(core.riftWitherTo or 0) and cfg.affixes[70042].params[1]/10000 or nil
end
return M
