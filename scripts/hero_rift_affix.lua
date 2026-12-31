-- 只安装到器灵秘境的独立战场。抽取流与路线、掉落和命中流隔离。
local cfg=require("hero_rift_config")
local A=require("hero_attributes")
local M={}
local rules=cfg.encounter[1]

-- 只在开战时读取实装快照。优势侧获得命中和增伤，劣势侧只扣对方提供的减伤。
function M.balance(f,rank)
    local row=cfg.difficulty[f.id]
    if not row then return {outgoing=1,incoming=1,hit=0} end
    local gap=rank-row.enemyRank
    local v=cfg.repress[math.abs(gap)+1]
    local ahead=gap>0
    local strong=1+(v.baseAdd+(ahead and v.playerAdd or v.monsterAdd))/10000
    local weak=math.max(0,1-(v.baseDef+(ahead and v.playerDef or v.monsterDef))/10000)
    return {rank=rank,enemyRank=row.enemyRank,hit=gap<0 and math.max(0,v.monsterHit) or 0,
        outgoing=ahead and strong or weak,incoming=ahead and weak or strong}
end

function M.protect(core)
    if not core.riftBalance.enemyRank then return end
    core.riftProtectTo=core.time+rules.protectMs/1000
    core.riftStun,core.player.campaignPush=nil,nil
end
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
        if id==70003 and not s.expired then add(74,p[1]);add(75,p[2])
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
    -- 守关动作已通过 castStep 和 cooldown 结算急速。
    m.riftSpeed=s.guard and 1 or 1+(v[42]-s.base[42])/10000
    s.immune=s.has[70017] or s.has[70075] and (s.modern or not s.exposed)
end

function M.spawn(core,m,kind,ids)
    ids=ids or M.roll(core.riftFloor,kind,core.riftRandom)
    local s={ids=ids,has={},base={},next={},rage=0,layers=0,shields=0,regens=0}
    local balance=core.riftBalance
    if balance then
        s.modern,s.guard=true,core.riftGuard~=nil
        local v=m.heroPanel.values
        m.acc=A.get(m.heroPanel,7)+balance.hit
        v[7]=m.acc
        m.riftDamage=balance.incoming
        if m._crowdExtra then
            v[6]=math.max(1,math.floor(v[6]*(rules.extraHp/10000)+.5))
            m.riftExtraDamage=rules.extraDamage/10000
        end
    end
    s.control=M.control
    m.riftAffix=s
    local names={}
    for _,id in ipairs(ids) do
        local d=cfg.affixes[id]
        names[#names+1]=d.nameCN
        s.has[id]=d
        s.next[id]=core.time+d.ms/1000
        -- TimePer 的 mode=0 从首帧开始，只有净化等 mode=1 等满首个周期。
        if balance then
            if id==70065 then s.shields=d.stacks
            elseif id==70001 or id==70002 or id==70030 or id>=70040 and id<=70042 then
                s.next[id]=core.time
            end
        end
        if id==70074 then
            if balance then s.refill=core.time+d.duration/1000 else s.layers=d.stacks end
        elseif id==70003 and balance then s.expire=core.time+d.duration/1000 end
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

function M.control(m,t,kind)
    local s=m.riftAffix
    if not s then return true end
    if s.immune then return false end
    if s.layers>0 and (not s.modern or kind~="push") then
        s.layers=s.layers-1
        if s.layers==0 then s.refill=t+s.has[70074].ms/1000 end
        refresh(m)
    end
    return true
end

function M.dotApplied(m,core)
    local s=m.riftAffix
    local d=s and s.has[70067]
    if d and s.regens<d.stacks and (not s.regenAt or core.time+1e-7>=s.regenAt) then
        if s.modern then s.regenAt=core.time+d.ms/1000 end
        s.regens=s.regens+1
        heal(m,(m.maxHp-m.hp)*d.params[1]/10000,core)
    end
end

local function direct(c)
    return not c or c.kind~="HurtDot" and c.kind~="HurtCa" and c.kind~="Mount"
end

function M.block(m,c,core)
    local s=m.riftAffix
    if s and s.shields>0 and (direct(c) or not s.modern and c.kind=="Mount") then
        s.shields=s.shields-1
        if core and s.shields==0 then core:emit("onCombatEffect","shatter",m) end
        return true
    end
end

local function recover(core,m,d,immediate)
    local s=m.riftAffix
    s.recovered=true
    s.next[70050]=core.time+d.ms/1000
    s.recoverUntil=core.time+(d.duration-(immediate and d.ms or 0))/1000
    if immediate then heal(m,m.maxHp*(d.params[2]/10000),core) end
end

-- 主动技能在 hero_damage 里已按技能和结尾两个位置计算。这里仅供没有走那条通道的伤害使用。
function M.scale(n,rate,c)
    if rate==1 or c and c.season then return n end
    return n*rate*(direct(c) and rate or 1)
end

local function hurt(core,m,n,c)
    local t,s=core.time,m.riftAffix
    local isHit=s.modern and direct(c) or not s.modern and c and c.kind~="HurtDot" and c.kind~="HurtCa"
    local h=s.has
    if s.modern and (h[70072] or h[70075]) then
        s.frameHurt=(s.hurtAt==t and s.frameHurt or 0)+n
        s.hurtAt=t
    end
    if isHit and h[70072] and c and c.usage==2 and t+1e-7>=(s.reflect or 0) and core.player.hp>0 then
        s.reflect=t+h[70072].ms/1000
        core:emit("onCombatEffect","reflect",m)
        local p=h[70072].params
        local back=(s.frameHurt or n)*(p[1]/10000)
        if s.modern then back=math.min(back,core.player.maxHp*(p[2]/10000)) end
        core:applyDamage(core.player,math.floor(back+.5),h[70072].nameCN,false,m)
    end
    if not m.alive then return end
    if isHit and h[70052] and s.rage<h[70052].stacks then
        if s.rage==0 then core:emit("onCombatEffect","phase",m) end
        s.rage=s.rage+1
        refresh(m)
    end
    local breakAt=h[70075] and m.maxHp*(h[70075].params[5]/10000)
    if breakAt and (s.modern and isHit and s.frameHurt>=breakAt or not s.modern and n>breakAt) then
        s.exposed=t+h[70075].duration/1000
        refresh(m)
    end
    if not s.modern and h[70050] and not s.recovered and m.hp<m.maxHp*h[70050].params[1]/10000 then
        recover(core,m,h[70050],false)
    end
end

function M.install(core,f,seed,rank)
    core.riftAffixes,core.riftFloor=M,f
    if rank then
        core.riftBalance=M.balance(f,rank)
        M.protect(core)
    end
    core.riftRandom=require("hero_random")(((seed or 1)+f.id*65537)%4294967295+1)
    local damage,restore=core.applyDamage,core.healPlayer
    function core:applyDamage(target,n,source,player,attacker,critical,ctx)
        if self.riftBalance then
            if target==self.player and self.time+1e-7<(self.riftProtectTo or 0) then return end
            if target.riftAffix and player and n>0 and target.alive and not (target.rt and target.rt.entering) then
                -- 神通和器灵已在命中时扣盾并提前返回，补上飞剑、灵宠等直接扣血入口。
                if target.riftAffix.shields>0 and M.block(target,ctx or {},self) then return end
                n=math.floor(M.scale(n,self.riftBalance.outgoing,ctx)+.5)
                if n==0 then return end
                -- BeHit 先检查扣血前的生命，Time 的 mode=0 当即回复第一跳。
                local d=target.riftAffix.has[70050]
                if d and not target.riftAffix.recovered and direct(ctx) and target.hp<=target.maxHp*(d.params[1]/10000) then
                    recover(self,target,d,true)
                end
            end
        end
        local before=target.hp
        local result=damage(self,target,n,source,player,attacker,critical,ctx)
        if target.riftAffix and target.hp<before then
            hurt(self,target,before-target.hp,ctx)
        elseif target==self.player and attacker and attacker.riftAffix and target.hp<before then
            local s=attacker.riftAffix
            local d=s.has[70075]
            if d and not s.exposed and source==attacker.name then
                if not s.modern then
                    heal(attacker,(before-target.hp)*d.params[4]/10000,self)
                elseif direct(ctx) then
                    local a=require("hero_skill_battle").enemy(attacker,self)
                    local b=require("hero_gear_battle").panel(self)
                    local owner={panel=a,maxHp=attacker.maxHp,hp=attacker.hp,absorbs={}}
                    local action=s.hitTime==self.time and s.action or {}
                    s.hitTime,s.action=self.time,action
                    local amount=require("hero_health").actionHeal(owner,{panel=b},action,math.floor(self.time*1000),"HurtSkill")
                    heal(attacker,amount,self)
                end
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
    if m.riftAffix and m.riftAffix.modern then
        for _,k in ipairs({"woundedTo","pain","masteryChillTo","petBrand","petCut","petEnergyTo","petBreakTo",
            "petVulnerableTo","petWeakTo","petSpellTo"}) do m[k]=0 end
        if m.petPoison then m.petPoison[m]=nil;m.petPoison=nil end
    end
end

M.cleanse=cleanse

local function pulse(core,m,s,d,t)
    local id,p=d.id,d.params
    if id==70065 then s.shields=d.stacks
    elseif id==70051 then cleanse(m);core:emit("onCombatEffect","restore",m)
    elseif id==70050 then
        if s.recoverUntil and t<=s.recoverUntil+1e-7 then heal(m,m.maxHp*(p[2]/10000),core)
        else s.recoverUntil=nil end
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
            if s.modern then
                -- 与守关的确定命中、不可暴击的元素持续伤害共用一套结算。
                local effect={damages={{5,{p[1]},p[2],1,0}},hitBack={0}}
                require("hero_campaign_combat").impact(core,m,id,id*10,effect)
                return
            end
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
            local now=s.modern and t+1e-7 or t
            if s.expire and now>=s.expire then s.expire=nil;s.expired=true;refresh(m) end
            if s.exposed and now>=s.exposed then s.exposed=nil;refresh(m) end
            if s.refill and now>=s.refill then s.refill=nil;s.layers=s.has[70074].stacks;refresh(m) end
            if s.command and now>=s.command then s.command=nil;refresh(m) end
            for _,id in ipairs(s.ids) do
                local d=s.has[id]
                if (id<=70002 or id==70030 or id>=70040 and id<=70042 or id==70051
                    or id==70065 or id==70050 and s.recoverUntil) and t+1e-7>=s.next[id] then
                    local interval=d.ms/1000
                    s.next[id]=s.next[id]+interval
                    if s.modern and s.next[id]<=t+1e-7 then s.next[id]=t+interval end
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
