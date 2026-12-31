-- 双方各有独立的战斗实例。复用神通结算，不触发主线掉落和写档。
local Gear=require("hero_gear")
local Skill=require("hero_skill")
local Attr=require("hero_attributes")
local Health=require("hero_health")
local Art=require("hero_skill_battle")
local Rune=require("hero_rune")
local Random=require("hero_random")
local Power=require("hero_power")
local rule=require("hero_arena_config").rule
local Hall=require("hero_duobao")
local support=Hall.cfg.pvp[1]
local Ride=require("hero_trinket_battle")
local Pets=require("hero_pet_battle")
local PetSystem=require("realtime_pet_system")
local Roster=require("hero_pet_roster")
local M={}
-- 常驻三维和光环已计入面板。只带上阵实例的出手参数，不公开完整背包和培养账本。
local function formation(team)
    if not team or not next(team.slots) then return end
    local out={slots={},traits=team.traits,enemy=team.enemy,drain=team.drain,banner=team.banner}
    for i,v in pairs(team.slots) do
        out.slots[i]={uid=v.uid,slot=i,species=v.s.id,level=v.level,step=v.step,aura=v.aura}
    end
    return out
end
function M.capture(st,pets)
    local panel=Gear.panel(st,nil,nil,nil,pets,true)
    local bar={}
    for i,id in pairs(st.skills and st.skills.active or {}) do
        local s=Skill.byId[tonumber(id)]
        if s and s.slot and s.slot==tonumber(i) then bar[s.slot]=s.id end
    end
    bar[1]=bar[1] or Skill.cfg.active[1].id
    local _,_,lv=Hall.suit(st)
    local skills={passive={},chosen={},runes={},artifact=Skill.artifact(st)}
    for slot,id in pairs(st.skills and st.skills.passive or {}) do skills.passive[tostring(slot)]=tonumber(id) end
    for _,id in pairs(bar) do
        local rune=Rune.equipped(st,id)
        if rune then
            skills.chosen[tostring(id)]=rune
            skills.runes[tostring(rune)]={q=Rune.info(st,rune)}
        end
    end
    return {bar=bar,skills=skills,level=st.actor.level,trinket=panel.trinket,
        panel={values=panel.values,scopes=panel.scopes,spirits=panel.spirits,base=panel.base,
            formation=formation(panel.formation)},power=Power.calculate(panel),
        aid={hit=lv[1],cut=lv[2],extra=lv[3],early=lv[4],heal=Hall.heal(st)}}
end

-- 面板和技能栏可能有空位。按字典保存，避免 cjson 将稀疏数字键展开成超长数组。
local function mapKeys(values,convert)
    local result={}
    for k,v in pairs(values) do
        result[convert(k) or k]=type(v)=="table" and mapKeys(v,convert) or v
    end
    return result
end
function M.pack(snapshot)
    return {trinket=snapshot.trinket,power=snapshot.power,aid=snapshot.aid,bar=mapKeys(snapshot.bar,tostring),
        skills=snapshot.skills,level=snapshot.level,panel=mapKeys(snapshot.panel,tostring)}
end

-- warConfig.pvpBalanceBuff 与 gSkillBuff 320–325、3001–3999 的等差段。
-- 仅改 mapKeys 拷贝出的对局面板。匹配战力、存档和防守快照均保持开战前的值。
local function balance(panel,tier)
    if tier<0 or tier>=1005 then return end
    local v=panel.values
    if tier<6 then
        panel.arenaDamage=(5-tier)*1000
        v[60]=(v[60] or 0)+panel.arenaDamage
    else
        local old=v[128] or 0
        v[128]=old+(tier-5)*1000
        v[6]=math.floor(v[6]*(10000.0+v[128])/(10000+old)+.5)
    end
    panel.arenaBalance=-4000
    v[161],v[162]=(v[161] or 0)-4000,(v[162] or 0)-4000
end

-- 301 每 3 秒刷新叠层，302 在第 25 秒加入，之后每 5 秒触发下一级。
-- 同一个增益的层数相加，不同增益的伤害系数相乘。
local function advanceBalance(u,t)
    if not u.base.arenaBalance or t<u.balanceAt then return end
    local stacks=t//3000
    local stages=math.max(0,t//5000-4)
    u.balanceAt=math.min((stacks+1)*3000,(stages+5)*5000)
    local up=(stacks-u.balanceStacks)*500
    local healing=0
    if stages>0 then
        local n=stages-1
        u.arenaBoost=1.2*(1+.3*n)*(1+.4*math.max(0,n-1))*(1+.5*math.max(0,n-2))
        healing=-4000-1000*(1+n*(n+1)//2)-u.base.arenaBalance
    end
    u.balanceStacks=stacks
    u.base.arenaBalance=u.base.arenaBalance+healing
    u.base.arenaDamage=(u.base.arenaDamage or 0)+up
    local function grant(panel)
        local v=panel.values
        v[60]=(v[60] or 0)+up
        v[161],v[162]=(v[161] or 0)+healing,(v[162] or 0)+healing
    end
    grant(u.base)
    local pet=u.core.heroGear.petUnit
    if pet then grant(pet.panel) end
end

local function unit(snapshot,camp,rng,tier)
    local panel=mapKeys(snapshot.panel,tonumber)
    -- 旧快照在应用本局平衡倍率之前补齐继承基数。
    panel.base=panel.base or {atk=Attr.get(panel,4),def=Attr.get(panel,5),hpMax=Attr.get(panel,6)}
    balance(panel,tier)
    local team=panel.formation
    if team then
        for _,v in pairs(team.slots) do v.s=assert(Roster.byId[v.species]) end
        team.main=team.slots[1]
    end
    panel.trinket=snapshot.trinket
    local u=Health.new(panel)
    u.base,u.maxHp,u.alive,u.rt=panel,u.hp,true,{wx=84}
    u.balanceAt,u.balanceStacks,u.isLive=3000,0,true
    u.horse=Ride.new(panel,0,rng)
    u.rideAt=u.horse and u.horse.nextAt or math.huge
    local aid=snapshot.aid or {}
    u.aid,u.revive=aid,tonumber(aid.heal) or 0
    u.aidAt=(tonumber(aid.hit) or 0)>0 and support.interval or math.huge
    u.camp,u.fightPower,u.energy,u.cd=camp,snapshot.power,0,{}
    u.nextAt,u.heroPanel=0,panel
    local skills={active=mapKeys(snapshot.bar,tostring),passive={}}
    for k,v in pairs(snapshot.skills or {}) do skills[k]=v end
    local st={skills=skills,actor={level=snapshot.level or 1},sequence={skills=1},gear={}}
    u.core={player=u,heroGear={main={heroResources=st},queue={}},time=0,wave=1,arena=true,
        run={riftPanel=panel},rng={float=function() return rng() end}}
    return u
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
        local new=setmetatable({values=setmetatable({[6]=math.max(1,Attr.get(base,6)-cut)},{__index=base.values})},{__index=base})
        if v.horse then
            v.maxHp=new.values[6]
            v.base=new
            v.panel=Ride.syncHealth(v.horse,v,new,Ride.panel(v.horse,new,t))
        else v.base,v.panel=new,new end
        v.core.run.riftPanel,v.heroPanel=v.base,v.panel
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
-- 战报只记实际扣血。持续伤害、召唤物和延时多段各自记时，不再触发一次主动施法。
local function event(core,id,extra)
    local e={time=core.ms,side=core.player.camp,skill=id,damage=0,hits={},assist=extra}
    core.events[#core.events+1]=e
    return e
end
local function bind(u,v,events,rng)
    local core=u.core
    core.monsters,core.events,core.ms,core.opponent={v},events,0,v.core
    function core:emit(kind,value,...)
        if kind=="onActivePet" and self.onActivePet then self.onActivePet(value,...) end
        if kind=="onShield" and self.cast then self.cast.shield=value end
        if kind=="onUnitDodge" then
            if self.cast then
                local hits=self.cast.hits
                hits[#hits+1]={miss=true}
            end
            if value==v then Art.onDodge(v.core) end
        end
    end
    function core:healPlayer(amount)
        if u.hp<=0 then return 0 end
        if self.time<(u.petBlessTo or 0) then amount=amount*(1+u.petHealing) end
        local n=Health.heal(u,amount)
        if self.cast then self.cast.heal=(self.cast.heal or 0)+n end
        return n
    end
    -- 先确定承伤者再算攻防。不能拿主角的防御或闪避代替前排单位。
    function core:frontTarget()
        local pet=v.core.heroGear.petUnit
        if PetSystem.ShouldTarget(v.core,pet) then return pet end
        for _,ally in ipairs(v.art.allies or {}) do
            if ally.alive and self.time<ally.untilTime then return ally end
        end
    end
    function core:applyDamage(target,n,name,outgoing,source,crit,ctx)
        if target.hp<=0 or n<=0 then return 0 end
        local attacker=target==u and v or u
        local id=self.petAttack and 6000 or ctx and ctx.skill or self.lastId or 1010
        if ctx and ctx.ally then id=1130 end
        local ev=target==v and self.cast or nil
        if not ev or ev.skill~=id then ev=event(attacker.core,id,true) end
        local now=self.ms
        if outgoing and name~="荆棘" then
            -- 直接伤害已经算过命中、暴击、格挡与防御。此处只吸收动态减伤和护盾。
            local front=ctx and ctx.front
            if front and front.spec then
                target.core.petAttack=true
                require("hero_pet_actions").receive(target.core,front,u,{dmg=n,crit=crit})
                target.core.petAttack=nil
                ev.petTarget=true
                return 0
            elseif front then
                local block=math.min(n,front.barrier)
                front.barrier=front.barrier-block
                front.hp=math.max(0,front.hp-n+block)
                front.alive=front.hp>0
                ev.intercept=true
                return 0
            end
            if u.horse then n=n*Ride.factor(u.horse,true,now) end
            if target.horse then n=n*Ride.factor(target.horse,false,now) end
            n=Art.receive(target.core,u,n,{resolved=true,trueHit=true,kind=ctx and ctx.kind,crit=crit,
                blocked=ctx and ctx.blocked})
        end
        if n<=0 then return 0 end
        local result=Health.apply(target,{main=-n,additional=0},now)
        local sourceUnit=ctx and ctx.petSource or attacker
        local heal=outgoing and sourceUnit.hp>0 and Health.vamp(sourceUnit,target,result,rng) or 0
        ev.damage=ev.damage+result.lost
        ev.hits[#ev.hits+1]={lost=result.lost,hp=target.hp,critical=crit,heal=sourceUnit==attacker and heal or 0}
        if attacker.horse then Ride.record(attacker.horse,target,now,result.lost) end
        revive(target,ev)
        target.alive=target.hp>0
        target.isLive=target.alive
        if not target.alive then Art.onKill(attacker.core) end
        return result.lost
    end
    u.art=Art.sync(core)
    if u.base.formation then Pets.sync(core,nil) end
end

local function strike(u,v,t)
    local core,x=u.core,u.art
    if (u.heroStun or 0)>core.time and (x.immune or 0)<=core.time then
        u.nextAt=math.ceil(u.heroStun*1000)
        return
    end
    local cast=Art.begin(core)
    if not cast then u.nextAt=t+50;return end
    local id=cast.s.id
    core.cast,core.lastId=event(core,id,false),id
    local speed=math.max(.1,Art.rate(core,id))
    u.nextAt=t+math.max(1,math.floor(Skill.cfg.actions[id].duration/speed))
    Art.impact(core,cast,v)
    u.heroPanel=Art.defensePanel(core,u.panel)
    core.cast=nil
    u.energy=x.energy
    for key,untilTime in pairs(x.untilTime) do u.cd[key]=untilTime*1000 end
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
    local function score(snapshot)
        local v=snapshot.panel.values
        return tonumber(v[142] or v["142"]) or 0
    end
    local tier=math.floor((score(left)+score(right))/20)
    local a,b=unit(left,1,rng,tier),unit(right,2,rng,tier)
    for _,u in ipairs({a,b}) do
        local petSeed=(seed ~ (0x78A49C5D+u.camp)) & 0xffffffff
        local stream=Random(petSeed==0 and 1 or petSeed)
        u.core.activePetRng={float=function() return stream:nextInt(1000000)/1000000 end}
    end
    local events,first,limit,t={},stream:nextInt(2)==0,rule.seconds*1000,0
    bind(a,b,events,rng)
    bind(b,a,events,rng)
    local pair={a,b}
    local tick=50
    if step then step(0,a,b,events) end
    while a.hp>0 and b.hp>0 do
        t=math.min(a.nextAt,b.nextAt,a.aidAt,b.aidAt,a.rideAt,b.rideAt,tick,limit)
        if t>=limit then break end
        local count=#events
        for _,u in ipairs(pair) do
            u.core.time,u.core.ms=t/1000,t
            advanceBalance(u,t)
            if u.horse then
                u.panel=Ride.syncHealth(u.horse,u,u.base,Ride.panel(u.horse,u.base,t))
                u.core.heroGear.horse=u.horse
            end
            u.heroPanel=Art.defensePanel(u.core,u.panel)
        end
        if tick==t then
            tick=tick+50
            for _,u in ipairs(pair) do
                if a.hp<=0 or b.hp<=0 then break end
                Art.tick(u.core)
                if u.base.formation and a.hp>0 and b.hp>0 then
                    local core=u.core
                    local pet=Pets.sync(core,core.heroGear.petUnit)
                    Pets.tick(core,.05)
                    core.petAttack=true
                    PetSystem.Update(core,pet,.05,core.monsters[1])
                    core.petAttack=nil
                end
                u.energy=u.art.energy
            end
        end
        local x,y=a,b
        if a.nextAt==t and b.nextAt==t then
            if not first then x,y=b,a end
            first=not first
        elseif a.nextAt>b.nextAt then x,y=b,a end
        if x.hp>0 and y.hp>0 and x.rideAt==t then mountStrike(x,y,t,events) end
        if x.hp>0 and y.hp>0 and y.rideAt==t then mountStrike(y,x,t,events) end
        if x.hp>0 and y.hp>0 and x.aidAt==t then assist(x,y,t,rng,events) end
        if x.hp>0 and y.hp>0 and y.aidAt==t then assist(y,x,t,rng,events) end
        if x.hp>0 and y.hp>0 and x.nextAt==t then strike(x,y,t) end
        if x.hp>0 and y.hp>0 and y.nextAt==t then strike(y,x,t) end
        if step and (#events>count or t%100==0) then step(t,a,b,events) end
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
        local shown=false
        if skill and (e.skill==1090 or e.skill==1110 or e.skill==1120 or e.skill==1130 or e.skill==1140) then
            core:emit("onCombatEffect",e.skill,attacker)
            shown=true
        end
        for _,v in ipairs(e.hits or {{lost=e.damage,hp=e.remaining}}) do
            if v.miss then core:emit("onUnitDodge",target)
            elseif v.lost>0 then
                target.hp=v.hp
                local name=skill and skill.name or e.skill==6000 and "灵宠" or e.skill==161000 and "坐骑入场" or e.mount and "坐骑助战" or "降魔一击"
                if skill and not shown then
                    core:emit("onCombatEffect",e.skill,target)
                    shown=true
                end
                if left then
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
                p.hp,p.maxHp,m.hp,m.maxHp=v.hp,v.playerMax,v.enemy,v.max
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
            -- 首帧直接挂当局主宠，后续把换宠和施法等事件转给征战表现。目标使用场景中的对手。
            rt.activePet=a.core.heroGear.petUnit
            a.core.onActivePet=function(kind,pet,other,hit)
                if kind=="begin" then rt.activePet=pet end
                core:emit("onActivePet",kind,pet,other and m,hit)
            end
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
                if #e.hits>0 or e.skill==1050 or e.skill==1070 then
                    local volley=Swords.Begin(rt.swords)
                    volley.visualSkill=Skill.byId[e.skill] and e.skill
                    if e.side==2 then volley.mirrorX=span end
                end
            end
        end
        pending[#pending+1]={at=t+delay,first=seen+1,last=#events,events=events,hp=a.hp,playerMax=a.maxHp,enemy=b.hp,max=b.maxHp}
        seen=#events
    end
end
return M
