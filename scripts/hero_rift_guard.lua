-- 守关编队沿用主线敌方的出手、命中、击退和伤害通道，状态只保留到本场结束。
local cfg=require("hero_rift_config")
local combat=require("hero_campaign_combat")
local A=require("hero_attributes")
local timing=require("hero_timing")
local bleed=require("hero_bleed")
local proc=require("hero_spirit_proc")
local M={}

function M.bind(core,m,kind)
    local role=assert(cfg.guardRoles[m.tid])
    if kind==4 then
        assert(not core.riftGuard.boss)
        core.riftGuard.boss=m
    elseif kind==2 or kind==3 then
        m.tier,m.name="elite","秘境精锐"
    end
    local spine=require("gamedata").cfg.monsters.spine
    local pool=kind==4 and spine.bossPool or kind==1 and spine.normal or spine.elite
    if pool and #pool>0 then m.activitySpine=pool[(m.tid-1)%#pool+1] end
    m.campaign={role=role,skills=cfg.guardSkills,guard=M}
    m.ranged=cfg.guardSkills[role.skills[1]].reach>=400
    m.ready,m.nextHits={},{}
    for i,id in ipairs(role.skills) do m.ready[i]=core.time+cfg.guardSkills[id].start/1000 end
end

function M.absorb(m,n,t)
    if (m.guardImmune or 0)>t then return 0 end
    if (m.guardShieldTo or 0)>t then
        local take=math.min(m.guardShield,n)
        m.guardShield=m.guardShield-take
        return n-take
    end
    return n
end

-- 负面属性在取面板时叠加，切房、复演和祭坛到期不会改写角色快照。
function M.panel(core,panel)
    for _,b in pairs(core.riftGuard.buffs) do
        if core.time<b.untilTime then
            for _,v in ipairs(b.row.mods) do
                local n=(v[2][4]+A.get(panel,v[1])*v[3][4]/10000)*b.count
                panel=proc.delta(panel,v[1],n)
            end
        end
    end
    return panel
end

local function playerPanel(core)
    return require("hero_gear_battle").panel(core)
end

local function control(core,m,seconds,fly)
    local p,t,x=core.player,core.time,core.heroGear.art
    if t+1e-7<(core.riftProtectTo or 0) then return end
    if x and proc.immune(x,t) then return end
    if not fly then
        if not timing.stunAllowed(m.heroPanel,playerPanel(core),function() return core.rng:float() end) then return end
        seconds=timing.stunSeconds(p,t,seconds,m.heroPanel)
    end
    if seconds<=0 then return end
    core.riftStun=math.max(core.riftStun or 0,t+seconds)
    proc.control(core,x)
    core:emit("onCombatEffect","stun",p)
end

local function buff(core,m,sid,fx,id,count)
    local row,t=cfg.guardBuffs[id],core.time
    local duration=row.ms/1000
    if row.state[1]==3 then return control(core,m,duration) end
    if row.state[1]==8 then m.guardImmune=t+duration;return end
    if row.shield[1]~=0 then
        for _,ally in ipairs(core.monsters) do
            if ally.alive and (ally==m or fx.target==11 and math.abs(ally.rt.wx-m.rt.wx)<=fx.radius) then
                ally.guardShield=math.floor(ally.maxHp*(row.shield[6][4]/10000)+.5)
                ally.guardShieldTo=t+duration
                core:emit("onCombatEffect","shield",ally)
            end
        end
        return
    end
    if id==225100 then
        -- 动作目标为施法者，攻击加成与激怒、鲁莽的动态面板并存。
        m.guardBoostTo=t+duration
        return
    end
    local g=core.riftGuard
    if row.bleed[1]~=0 then
        local b=g.wound or {context={kind="HurtDot",skill=sid,level=1,element="Phy",trueHit=true}}
        b.start=t
        bleed.add(b,m,m.heroPanel,playerPanel(core),id,b.context)
        g.wound=b
        return
    end
    local b=g.buffs[id]
    if not b or t>=b.untilTime then
        b={row=row,count=0,nextTick={}}
        for i,v in ipairs(row.triggers) do b.nextTick[i]=t+v[1]/1000 end
        g.buffs[id]=b
    end
    b.count=math.min(row.stacks,b.count+count)
    b.m,b.sid,b.untilTime=m,sid,row.ms==0 and math.huge or t+duration
end

function M.hit(core,m,sid,eid,layers)
    local g,fx=core.riftGuard,assert(cfg.guardEffects[eid])
    if fx.requires~=0 and not g.buffs[fx.requires] then return end
    if #fx.damages>0 and not combat.impact(core,m,sid,eid,fx,layers) then return end
    if core.player.hp<=0 or not m.alive then return end
    for _,op in ipairs(fx.actions) do
        local tag,v=op[1],op[2]
        if tag==11 then
            m.hp=math.min(m.maxHp,m.hp+math.floor(m.maxHp*(v/10000)+.5))
            core:emit("onCombatEffect","regen",m)
        elseif tag==30 then
            g.summon(v)
        elseif tag==44 then
            control(core,m,v/1000,true)
        elseif tag==45 then
            buff(core,m,sid,fx,v,op[3])
        elseif tag==47 then
            g.buffs[v]=nil
        elseif tag==57 then
            local zone=cfg.guardAreas[v]
            local x=core.realtimePosition.distance
            for _,a in ipairs(zone.triggers) do
                for i=0,a[3]-1 do
                    local ms=a[1]+i*a[2]
                    if ms<=zone.ms then
                        g.zones[#g.zones+1]={at=core.time+ms/1000,owner=m,sid=sid,id=a[4],x=x,radius=zone.radius}
                    end
                end
            end
        end
    end
end

function M.inRange(core,m,skill)
    return m.rt.wx-core.realtimePosition.distance<=skill.reach+1
end

-- 即时制只有一条前后轴。冲刺按动作时段插值，跳斩落到目标位置。
function M.motion(core,m,moves,rate)
    m.guardMoves={}
    for _,a in ipairs(moves) do
        local d
        if a[1]==2 then
            local lo,hi=table.unpack(a[4])
            d=lo==hi and lo or lo+core.riftRandom:nextInt(hi-lo+1)
        end
        local start=core.time+a[2]/(1000*rate)
        m.guardMoves[#m.guardMoves+1]={at=start,stop=math.max(start,core.time+a[3]/(1000*rate)),d=d}
    end
end

local function move(m,t,rt)
    m.guardMoving=nil
    local a=m.guardMoves and m.guardMoves[1]
    if not a or t<a.at then return end
    local x=m.rt.wx
    a.from=a.from or x
    local progress=t>=a.stop and 1 or (t-a.at)/(a.stop-a.at)
    local dist=a.d or (a.from-rt.distance)
    m.rt.wx=math.max(rt.distance,a.from-dist*progress)
    m.guardMoving=true
    if progress==1 then table.remove(m.guardMoves,1) end
end

function M.tick(core,rt,dt)
    local t,g=core.time,core.riftGuard
    if not g.boss.alive or core.player.hp<=0 then return end
    combat.move(rt,core.player,dt)
    for _,m in ipairs(core.monsters) do
        if m.alive then
            local ids=m.campaign.role.skills
            local reach=cfg.guardSkills[ids[1]].reach
            for i,sid in ipairs(ids) do
                if t>=m.ready[i] then reach=math.max(reach,cfg.guardSkills[sid].reach) end
            end
            m.rt.reach=reach
            move(m,t,rt)
        end
    end
    if g.wound then
        local b=g.wound
        local function random(l,h)
            local v=core.rng:float()
            if l then return l+math.floor(v*(h-l+1)) end
            return v
        end
        bleed.run(b,(t-b.start)*1000,playerPanel(core),b.context,random,function(hit)
            local m=hit.owner
            local n=require("hero_skill_battle").receive(core,m,-hit.main-hit.additional,b.context)
            if n>0 then core:applyDamage(core.player,n,m.name,false,m,hit.critical,b.context) end
            return core.player.hp>0
        end)
        if b.times>=b.total then g.wound=nil end
    end
    for id,b in pairs(g.buffs) do
        for i,a in ipairs(b.row.triggers) do
            if t+1e-8>=b.nextTick[i] and b.nextTick[i]<=b.untilTime and core.player.hp>0 then
                b.nextTick[i]=b.nextTick[i]+a[1]/1000
                M.hit(core,b.m,b.sid,a[2],b.count)
            end
        end
        if t>=b.untilTime then g.buffs[id]=nil end
    end
    for i=#g.zones,1,-1 do
        local z=g.zones[i]
        if t+1e-8>=z.at then
            table.remove(g.zones,i)
            if z.owner.alive and math.abs(rt.distance-z.x)<=z.radius and core.player.hp>0 then
                M.hit(core,z.owner,z.sid,z.id)
            end
        end
    end
end

function M.finish(core,rt)
    core.riftGuard,core.riftStun,core.player.campaignPush=nil,nil,nil
    if rt.state=="combat" and core.player.hp>0 then rt:finishWave() end
end

return M
