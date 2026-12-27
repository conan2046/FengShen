-- 隔离对局。只处理面板和已实现神通的直接效果，不调用主线场景和主线击杀入口。
local Gear=require("hero_gear")
local Skill=require("hero_skill")
local Attr=require("hero_attributes")
local Health=require("hero_health")
local Damage=require("hero_damage")
local Random=require("hero_random")
local Power=require("hero_power")
local rule=require("hero_arena_config").rule
local Hall=require("hero_duobao")
local support=Hall.cfg.pvp[1]
local Ride=require("hero_trinket_battle")
local M={}
function M.capture(st)
    local panel=Gear.panel(st,nil,nil,nil,nil,true)
    local bar={}
    for i,id in pairs(st.skills and st.skills.active or {}) do
        local s=Skill.byId[tonumber(id)]
        if s and s.slot and s.slot==tonumber(i) then bar[s.slot]=s.id end
    end
    bar[1]=bar[1] or Skill.cfg.active[1].id
    local _,_,lv=Hall.suit(st)
    return {bar=bar,trinket=panel.trinket,panel={values=panel.values,scopes=panel.scopes},power=Power.calculate(panel),
        aid={hit=lv[1],cut=lv[2],extra=lv[3],early=lv[4],heal=Hall.heal(st)}}
end

-- 面板和技能栏可能有空位。按字典保存，避免 cjson 将稀疏数字键展开成超长数组。
local function mapKeys(values,convert)
    local result={}
    for k,v in pairs(values) do
        result[assert(convert(k))]=type(v)=="table" and mapKeys(v,convert) or v
    end
    return result
end
function M.pack(snapshot)
    return {trinket=snapshot.trinket,power=snapshot.power,aid=snapshot.aid,bar=mapKeys(snapshot.bar,tostring),panel={
        values=mapKeys(snapshot.panel.values,tostring),scopes=mapKeys(snapshot.panel.scopes,tostring)}}
end
local function unit(snapshot,camp,rng)
    local trinket=snapshot.trinket
    local aid=snapshot.aid or {}
    if snapshot.bar["1"] then
        snapshot={power=snapshot.power,bar=mapKeys(snapshot.bar,tonumber),panel={
            values=mapKeys(snapshot.panel.values,tonumber),scopes=mapKeys(snapshot.panel.scopes,tonumber)}}
    end
    local u=Health.new(snapshot.panel)
    u.rideAt=math.huge
    if trinket then
        u.panel=setmetatable({trinket=trinket},{__index=u.panel})
        u.base=u.panel
        u.horse=Ride.new(u.panel,0,rng)
        u.rideAt=u.horse.nextAt
    end
    u.aid,u.revive=aid,tonumber(aid.heal) or 0
    u.aidAt=(tonumber(aid.hit) or 0)>0 and support.interval or math.huge
    u.camp,u.fightPower,u.isLive=camp,snapshot.power,true
    u.maxHp,u.energy,u.bar,u.cd=u.hp,0,snapshot.bar,{}
    u.nextAt,u.guard,u.rally=0,0,0
    return u
end

local function cast(u,t)
    for _,slot in ipairs({5,3,4,2,1}) do
        local s=Skill.byId[u.bar[slot]]
        if s and (s.ratios[1] or s.id==1090 or s.id==1110)
            and u.energy>=s.fee and (u.cd[s.id] or 0)<=t then
            u.energy=math.min(Attr.get(u.panel,94),u.energy+s.restore-s.fee)
            u.cd[s.id]=t+s.cd
            local rate=1+(Attr.get(u.panel,42)+Attr.get(u.panel,25,u.bar[1]))/10000
            u.nextAt=t+math.max(1,math.floor(Skill.cfg.actions[s.id].duration/math.max(0.1,rate)))
            return s
        end
    end
    error("擂台基础神通不可用")
end
local function revive(v,ev)
    if v.hp<=0 and v.revive>0 then
        v.hp=math.max(1,math.floor(v.maxHp*v.revive/10000+.5))
        ev.revival,v.revive=v.hp,0
    end
end
local function assist(u,v,t,rng,events)
    local a=u.aid
    u.aidAt=t+support.interval
    local guaranteed=t==(tonumber(a.early)>0 and support.early or support.first)
    if not guaranteed and rng(1,10000)>support.odds+200*a.early then return end
    local amount=v.maxHp*(support.damage+support.bound*a.hit)/10000
    if tonumber(a.extra)>0 then amount=amount+Attr.get(u.panel,4)*(support.attack/10000+tonumber(a.extra)) end
    local result=Health.apply(v,{main=-math.floor(amount+.5),additional=0},t)
    local ev={time=t,side=u.camp,skill=199501,damage=result.lost,assist=true}
    if tonumber(a.cut)>0 then
        local cut=math.floor(v.maxHp*(support.damage+support.bound*a.cut)/10000+.5)
        v.maxHp=math.max(1,v.maxHp-cut)
        -- 在对局自己的面板上扣上限，防守快照和主线面板保持原值。
        local base=v.base or v.panel
        local new={values=setmetatable({[6]=math.max(1,Attr.get(base,6)-cut)},{__index=base.values}),scopes=base.scopes}
        if v.horse then
            v.maxHp=new.values[6]
            v.base=new
            v.panel=Ride.syncHealth(v.horse,v,new,Ride.panel(v.horse,new,t))
        else v.panel=new end
        v.hp=math.min(v.hp,v.maxHp)
        ev.maxHp=v.maxHp
    end
    revive(v,ev)
    ev.remaining=v.hp
    events[#events+1]=ev
end
local function mountStrike(u,v,t,events)
    local horse=u.horse
    Ride.advance(horse,t)
    local n,critical=Ride.amount(horse,u.panel,v,v.panel,t)
    u.rideAt=horse.nextAt
    local r=Health.apply(v,{main=-n,additional=0,disableShield=not horse.entry},t)
    local event={time=t,side=u.camp,skill=horse.entry and 161000 or 161010,
        damage=r.lost,assist=true,mount=true,hits={{lost=r.lost,hp=v.hp,critical=critical}}}
    revive(v,event)
    event.remaining=v.hp
    events[#events+1]=event
    u.panel=Ride.syncHealth(horse,u,u.base,Ride.panel(horse,u.base,t))
end
local function strike(u,v,t,rng,events)
    local s=cast(u,t)
    local ev={time=t,side=u.camp,skill=s.id,damage=0,hits={}}
    events[#events+1]=ev
    if s.id==1090 then
        u.shields={Health.shield(u.panel,u.maxHp,3000,0,0,0)}
        ev.shield=u.shields[1]
        u.guard=t+6000
        return
    elseif s.id==1110 then
        u.rally=t+8000
        return
    end
    local hits=s.id==1050 and 6 or 1
    local c={skill=s.id,group=s.id,usage=Skill.cfg.groups[s.slot].quality,level=1,
        attacker=u,target=v,pvpMode=true,attackerPvp=true,targetPvp=true,
        hitType="dodge",critType="critSkillDef",kind="HurtSkill",element="Phy",
        scale={s.ratios[1]/hits},hurtAdd=t<u.rally and 1.2 or 1}
    if u.horse then c.hurtAdd=c.hurtAdd*Ride.factor(u.horse,true,t) end
    if v.horse then c.hurtReduce=Ride.factor(v.horse,false,t) end
    for i=1,hits do
        if Damage.hit(u.panel,v.panel,c,rng) then
            c.critical=Damage.crit(u.panel,v.panel,c,rng)
            local hit=Damage.direct(u.panel,v.panel,c,rng)
            local result=Health.apply(v,hit,t)
            local heal=Health.vamp(u,v,result,rng)
            ev.hits[i]={lost=result.lost,critical=c.critical,heal=heal,hp=v.hp}
            if u.horse then Ride.record(u.horse,v,t,result.lost) end
            ev.damage=ev.damage+result.lost
            revive(v,ev)
            if v.hp<=0 then break end
        else
            ev.hits[i]={miss=true}
        end
    end
    ev.remaining=v.hp
end

-- 按阵营独立累计，使用实际扣血，保留释放过的零伤害技能。
function M.statistics(events)
    local sides={{total=0,rows={}},{total=0,rows={}}}
    local skills={{},{}}
    for _,e in ipairs(events) do
        local side,map=sides[e.side],skills[e.side]
        local row=map[e.skill]
        if not row then
            row={id=e.skill,damage=0}
            map[e.skill]=row
            side.rows[#side.rows+1]=row
        end
        row.damage=row.damage+e.damage
        side.total=side.total+e.damage
    end
    for _,side in ipairs(sides) do
        table.sort(side.rows,function(a,b)
            return a.damage>b.damage or a.damage==b.damage and a.id<b.id
        end)
    end
    return sides
end

-- 对局内的随机数只取自输入种子。先手随机，同帧其后交替，超时看生命占比。
function M.run(left,right,seed,step)
    local stream=Random(seed)
    local function rng(lo,hi)
        if lo then return lo+stream:nextInt(hi-lo+1) end
        return stream:nextInt(0xffffffff)/0xffffffff
    end
    local a,b=unit(left,1,rng),unit(right,2,rng)
    local events,first,limit,t={},stream:nextInt(2)==0,rule.seconds*1000,0
    if step then step(0,a,b,events) end
    while a.hp>0 and b.hp>0 do
        t=math.min(a.nextAt,b.nextAt,a.aidAt,b.aidAt,a.rideAt,b.rideAt,limit)
        if t>=limit then break end
        for _,u in ipairs({a,b}) do
            if u.guard>0 and t>=u.guard then u.shields={};u.guard=0 end
            if u.horse then u.panel=Ride.syncHealth(u.horse,u,u.base,Ride.panel(u.horse,u.base,t)) end
            Health.regen(u,t)
        end
        local x,y=a,b
        if a.nextAt==t and b.nextAt==t then
            if not first then x,y=b,a end
            first=not first
        elseif a.nextAt>b.nextAt then x,y=b,a end
        if x.rideAt==t then mountStrike(x,y,t,events) end
        if y.hp>0 and y.rideAt==t then mountStrike(y,x,t,events) end
        if x.hp>0 and y.hp>0 and x.aidAt==t then assist(x,y,t,rng,events) end
        if x.hp>0 and y.hp>0 and y.aidAt==t then assist(y,x,t,rng,events) end
        if x.hp>0 and y.hp>0 and x.nextAt==t then strike(x,y,t,rng,events) end
        if x.hp>0 and y.hp>0 and y.nextAt==t then strike(y,x,t,rng,events) end
        if step then step(t,a,b,events) end
    end
    return {won=a.hp>0 and (b.hp<=0 or a.hp/a.maxHp>b.hp/b.maxHp),
        elapsed=t,attackerHp=a.hp,defenderHp=b.hp,events=events}
end
-- 只推进征战的场景与飞剑。擂台自己裁定命中，不能再执行一次主线伤害。
function M.field(st,seed,rival,play)
    local Swords=require("realtime_swords")
    local core,rt=require("hero_rift_rooms").newField(st,nil,seed)
    local art=require("hero_skill_battle").sync(core) or core.heroGear.art
    if not art then
        art={energy=0,untilTime={},leap=0,rage=0,bar={}}
        core.heroGear.art=art
    end
    local p,m=core.player,nil
    local layout=require("gameui_layout")
    local span=layout.W-2*layout.HERO_X-layout.HERO_W
    local view={core=core,rt=rt,index=1,effects={},stop=rule.seconds,report={status=""}}
    local delay=rt.rules.swordAttack.windup+rt.rules.swordAttack.duration
    local pending,seen={},0
    local function hit(e)
        local left=e.side==1
        local attacker,target=left and p or m,left and m or p
        if e.shield and left then core:emit("onShield",e.shield) end
        local skill=Skill.byId[e.skill]
        for _,v in ipairs(e.hits or {{lost=e.damage,hp=e.remaining}}) do
            if v.miss then core:emit("onUnitDodge",target)
            elseif v.lost>0 then
                target.hp=v.hp
                local name=skill and skill.name or e.skill==161000 and "坐骑入场" or e.mount and "坐骑助战" or "降魔一击"
                if left then
                    if e.skill==1150 then core:emit("onRuneImpact",12,m) end
                    core:emit("onMonsterHurt",m,v.lost,name,v.critical)
                    if v.heal and v.heal>0 then core:emit("onPlayerHeal",v.heal) end
                else
                    core:emit("onPlayerHurt",v.lost,name,v.critical)
                end
                core:emit("onAttackImpact",attacker,target,v.critical)
            end
        end
        if e.revival and not left then core:emit("onPlayerHeal",e.revival) end
    end
    local function advance(to)
        while core.time+1e-8<to do
            core.time=core.time+1/30
            m.rt.laneRel=span-rt.rules.heroHoverOffsetX(core.time)
            m.rt.laneWorldX=m.rt.laneRel
            m.rt.laneTargetY=-58+rt.rules.heroHoverOffset(core.time)
            Swords.Update(rt.swords,1/30,function() end)
            while pending[1] and pending[1].at<=core.time+1e-8 do
                local v=table.remove(pending,1)
                for i=v.first,v.last do hit(v.events[i]) end
                p.hp,m.hp,m.maxHp=v.hp,v.enemy,v.max
                if m.hp<=0 and m.alive then m.alive=false;core:emit("onKill",m,0) end
            end
            play("frame",view)
        end
    end
    return function(ms,a,b,events)
        local t=ms/1000
        if not a then advance(t+delay+.8);return end
        if not m then
            p.hp,p.maxHp=a.hp,a.maxHp
            m={__isMonster=true,__arenaPlayer=true,slot=1,tier="boss",name=rival.name,
                heroPanel=b.panel,hp=b.hp,maxHp=b.maxHp,alive=true,hitFlash=0,spd=Attr.get(b.panel,43)}
            core.monsters,core.wave,core.waveType={m},1,"boss"
            rt.state="combat"
            rt:spawnCurrentWave()
            m.rt.wx,m.rt.engaged,m.rt.spawnDt=span-rt.rules.visualCenterOffset,true,1
            rt:updateSwordTargetLanes(0)
            view.report.status="战力 "..math.floor(b.fightPower)
            view.stop=rule.seconds+delay
            for i=1,6 do play("frame",view) end
            return
        end
        advance(t)
        art.energy=a.energy
        for id,untilMs in pairs(a.cd) do art.untilTime[id]=untilMs/1000 end
        for i=seen+1,#events do
            local e=events[i]
            if not e.assist then
                core:emit("onUnitAttackStart",e.side==1 and p or m)
                if #e.hits>0 then
                    local volley=Swords.Begin(rt.swords)
                    if e.side==2 then volley.mirrorX=span end
                end
            end
        end
        pending[#pending+1]={at=t+delay,first=seen+1,last=#events,events=events,hp=a.hp,enemy=b.hp,max=b.maxHp}
        seen=#events
    end
end
return M
