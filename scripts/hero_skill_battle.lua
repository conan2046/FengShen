-- 新主线只在飞剑齐射时选一次招。使用战斗秒表，装配、刷新面板均不重置能量或冷却。
local S=require("hero_skill")
local A=require("hero_attributes")
local D=require("hero_damage")
local H=require("hero_health")
local B=require("hero_bleed")
local R=require("hero_rune")
local F=require("hero_rune_battle")
local Enemy=require("hero_enemy_effects")
local M={}
local function overlay(a,extra)
    local values=setmetatable({},{__index=a.values})
    for k,v in pairs(extra) do values[k]=A.get(a,k)+v end
    return {values=values,scopes=a.scopes}
end
local function energy(x,a,n)
    x.energy=math.max(0,math.min(A.get(a,94),x.energy+n))
end
local function ultimate(x,n)
    local id=tonumber(x.bar["5"])
    if id and x.untilTime[id] then x.untilTime[id]=math.max(0,x.untilTime[id]-n) end
end
local function shield(core,x,a,rate)
    local amount=H.shield(a,core.player.maxHp,rate*10000,0,0,0)
    core:emit("onShield",amount)
    return amount
end
local function vuln(m,t,n)
    m.vulnerable=math.min(200,((m.vulnTo or 0)>t and m.vulnerable or 0)+n)
    m.vulnTo=t+5
end
local function enemy(m,core)
    if m.heroPanel then return m.heroPanel end
    local acc=math.max(0,(m.acc or 0)-(m.accDebuff or 0))
    local ev=m.evasion or 0
    local data=core.data
    if not m.skillTarget or m.skillDef~=m.def or m.skillAcc~=acc or m.skillEv~=ev then
        m.skillDef,m.skillAcc,m.skillEv=m.def,acc,ev
        local base=data and data.cfg.global.dodgeBase or 0
        local pnta=acc>0 and base>0 and 10000*acc/(base+acc) or 0
        local dodge=data and data.dodgeRate and ev>0 and data.dodgeRate(ev,0)*10000 or 0
        m.skillTarget=A.calculate({{4,m.atk or 0},{5,m.def or 0},{6,math.max(1,m.maxHp or m.hp)},
            {7,10000},{8,dodge},{171,pnta}},{})
    end
    return m.skillTarget
end
local function random(core)
    return function(lo,hi)
        local f=core.rng:float()
        if lo then return lo+math.floor(f*(hi-lo+1)) end
        return f
    end
end
local function recover(core,rate)
    local p=core.player
    if p.hp>0 and p.hp<p.maxHp then core:healPlayer(H.treatment(require("hero_gear_battle").panel(),(p.maxHp-p.hp)*rate)) end
end
local function courage(x,t)
    if not x.pass[1002] then return end
    x.stacks=math.min(8,(t<x.brave and x.stacks or 0)+1)
    x.brave=t+x.effects[1002].duration/1000
    x.protect=t+1
end

function M.sync(core)
    local h=core.heroGear
    if not h or not h.main then return end
    local st=h.main.heroResources
    if not st or not st.skills then return end
    local x=h.art
    if not x then
        x={energy=0,untilTime={},duration={},pass={},wind=0,windCount=0,guard=0,
            rally=0,restore=0,rage=0,step=0,leap=0,rush=0,brave=0,protect=0,spent=0,
            nextBrave=(core.time or 0)+10,random=random(core),queue={},runes={},windRate=.04,
            blockTo=0,haste=0,boost=0,ward=0,reduction=0,spin=0,regen=0,storm=0,
            surge=0,stormStacks=0,extraBarrier=0,halo=0,stacks=0}
        h.art=x
    end
    local version=st.sequence.skills
    if x.version~=version then
        if core.syncPlayerMaxHp then core:syncPlayerMaxHp() end
        x.version=version
        x.bar=st.skills.active
        x.runes={}
        for _,sid in pairs(x.bar) do
            local id=tonumber(sid)
            local v=R.equipped(st,id)
            local tier=v and R.tier(v,R.info(st,v))
            x.runes[id]=tier
            if x.untilTime[id]==nil then
                x.untilTime[id]=(tier and tier.start or R.cfg.skills[id].cdStart)/1000
                x.duration[id]=(tier or S.byId[id]).cd/1000
            end
        end
        local old=x.pass
        x.pass,x.effects={},{}
        local panel=require("hero_gear_battle").panel()
        for slot,id in pairs(st.skills.passive) do
            local s=S.byId[tonumber(id)]
            local value,e=S.passiveValue(s,st,tonumber(slot),panel)
            x.pass[s.id],x.effects[s.id]=value/10000,e
        end
        if old[1002]~=x.pass[1002] then
            x.stacks,x.brave,x.protect=0,0,0
            x.nextBrave=core.time+10
        end
        if old[1003]~=x.pass[1003] then x.step=0 end
        if old[1007]~=x.pass[1007] then x.spent=0 end
        if old[1004]~=x.pass[1004] or old[1008]~=x.pass[1008] then x.nextCheck=nil end
    end
    return x
end

local function conditions(core,x,a)
    if x.nextCheck and core.time<x.nextCheck then return end
    local p=core.player
    x.lowHp=x.pass[1004] and p.hp*10000<=p.maxHp*x.effects[1004].threshold
    x.lowEnergy=x.pass[1008] and x.energy*10000<=A.get(a,94)*x.effects[1008].threshold
    x.nextCheck=core.time+.5
end

function M.onKill(core)
    local x=M.sync(core)
    if not x then return end
    if x.pass[1000] then recover(core,.2) end
    courage(x,core.time)
end

local function active(x,i)
    return S.byId[tonumber(x.bar[tostring(i)])]
end
function M.cd(core,i)
    local x=M.sync(core)
    local s=x and active(x,i)
    if not s then return 0,0 end
    return math.max(0,(x.untilTime[s.id] or 0)-core.time),x.duration[s.id] or 0
end

-- 急速和移速分别计时，减速抗性只抵消负向比例，不影响已有增益。
function M.slowFactor(core,unit,moving)
    local untilTime=moving and (unit.moveSlowTo or 0) or (unit.slowTo or 0)
    local chill=not moving and core.time<(unit.chillTo or 0)
    if core.time>=untilTime and not chill then return 1 end
    local slow=core.time<untilTime and (moving and (unit.moveSlow or 0) or (unit.slow or 0)) or 0
    if chill then slow=slow+.15 end
    local player=unit==core.player
    local state=player and core.heroGear and core.heroGear.art or unit
    local panel=player and core.heroGear and core.heroGear.art and require("hero_gear_battle").panel()
        or unit.panel or unit.heroPanel
    local resist=(panel and A.get(panel,107)/10000 or 0)+(core.time<(state.slowResist or 0) and .5 or 0)
    return math.max(0,1-slow*math.max(0,1-resist))
end

function M.rate(core)
    local x=M.sync(core)
    if not x then return 1 end
    local a=require("hero_gear_battle").panel()
    local base=active(x,1)
    local t=core.time
    return (1+(A.get(a,42)+(base and A.get(a,25,base.id) or 0))/10000+(t<x.wind and x.windCount*x.windRate or 0)
        +(t<x.haste and .5 or 0)+(t<x.boost and .3 or 0))*M.slowFactor(core,core.player,false)
end

-- 同一齐射的所有碰撞共用施法对象。若该组未装配，则沿用当前普攻。
function M.begin(core)
    local x=M.sync(core)
    if not x then return end
    local t=core.time
    local a=require("hero_gear_battle").panel()
    conditions(core,x,a)
    for _,i in ipairs({5,3,4,2,1}) do
        local s=active(x,i)
        local tier=s and x.runes[s.id]
        local spec=tier or s
        if s and (x.untilTime[s.id] or 0)<=t and spec.fee<=x.energy then
            local v,q=tier and tier.rune or 0,tier and tier.grade or 0
            local cd=spec.cd/1000*(1-math.min(.6,A.get(a,44)/10000))
            if i==5 then cd=cd*(1-(x.pass[1006] or 0)) end
            x.duration[s.id],x.untilTime[s.id]=cd,t+cd
            local bonus=A.get(a,95)/10000+(t<x.restore and .2 or 0)
            if x.lowEnergy then bonus=bonus+x.pass[1008] end
            local restore=spec.restore
            if v==1043 and q>=2 and F.check(104319,s,a,x.random) then restore=restore+30 end
            if v==1071 and q>=2 then
                restore=restore+(q==4 and 40 or 20)
                x.immune=math.max(x.immune or 0,t+(q==4 and 4 or 2))
            end
            local spent=spec.fee*(1-(t<x.restore and x.refund or 0))
            energy(x,a,restore*(1+bonus)-spent)
            if x.pass[1007] and spent>0 then
                x.spent=x.spent+spent
                while x.spent>=10 do x.spent=x.spent-10;recover(core,x.pass[1007]) end
            end
            if (i==3 or i==4) and x.pass[1003] then x.step=t+x.effects[1003].duration/1000 end
            if t<x.rage and x.rageRune==1141 then x.surge=math.min(10,x.surge+1) end
            local motion=S.cfg.actions[s.id]
            if s.id==1130 or s.id==1140 then
                x.immune=math.max(x.immune or 0,t+motion.duration/1000)
            elseif s.id==1070 then
                x.rush=t+motion.travel/1000
                if v==1072 and q>=2 then x.boost=t+(q==4 and 5 or 3) end
            elseif s.id==1080 then x.leap=t+motion.travel/1000 end
            local route=F.action(v,q,x.random)
            local first=route and route.strikes[1]
            local effect=first and first[2]
            local triggered=effect==101110 or effect==101140 or effect==106110 or effect==106140
                or effect==106210 or effect==106240 or effect==106310 or effect==106340
            return {s=s,panel=a,owner=x,wave=core.wave,v=v,q=q,proc=triggered,route=route}
        end
    end
end

local wound={[1030]=10300,[1060]=10600,[1150]=11501}
local function woundPool(m,t)
    local pool=m.heroWound or {}
    -- 队列可能在本帧跳伤之前刷新创伤。用实际命中时刻续接余量，避免每次续期少走一帧。
    if pool.period then pool.elapsed=math.floor((t-m.woundAt)*1000000+.5)/1000 end
    m.heroWound,m.woundAt=pool,t
    return pool
end
local function hit(core,x,s,a,m,scale,action,cast,element,kind,ally,eid)
    if x.parent then ally=x end
    local b=enemy(m,core)
    local t=core.time
    local c={level=1,skill=s.id,group=s.id,usage=S.cfg.groups[s.slot].quality,
        scale={scale},kind=kind or "HurtSkill",element=element or "Phy",critType="critSkillDef"}
    local v,q=cast and cast.v or 0,cast and cast.q or 0
    local spec=eid and R.cfg.damage[eid]
    if spec then
        if spec.element==4 then c.element="EleFire" elseif spec.element==5 then c.element="EleIce"
        elseif spec.element==6 then c.element="EleThunder" end
        if spec.crit==0 then c.critType="no" end
    end
    if t<(m.chillTo or 0) then b=overlay(b,{[8]=-1500}) end
    if c.kind~="HurtDot" and not (spec and spec.hit==1)
        and not D.hit(a,b,{hitType="dodge",group=c.group,usage=c.usage},x.random) then
        core:emit("onUnitDodge",m)
        return nil
    end
    if t<(m.vulnTo or 0) then b=overlay(b,{[53]=m.vulnerable*100});c.vulnerable=true end
    local hp=m.hp/math.max(m.maxHp or m.hp,1)
    local rally=t<(ally or x).rally
    local add=(rally and 1.2 or 1)*(not ally and t<x.boost and 1.3 or 1)
    if rally and (ally or x).hitHeal then a=overlay(a,{[57]=(ally or x).hitHeal}) end
    if t<x.storm then
        a=F.storm(a,x.stormStacks)
    end
    if v==1062 and cast.proc then a=overlay(a,{[68]=4000,[70]=10000}) end
    if not ally then
        if x.pass[1000] and hp*10000<=x.effects[1000].threshold then add=add+x.pass[1000] end
        if x.pass[1001] and hp*10000>=x.effects[1001].threshold then add=add+x.pass[1001]*(m.tier=="boss" and 2 or 1) end
        if t<x.brave then add=add+x.stacks*(x.pass[1002] or 0) end
    end
    c.hurtAdd=add
    if not ally and t<x.rage then
        local sky=x.rageRune==1143
        a=overlay(a,{[68]=sky and 2500 or 1500,[70]=sky and 8000 or 5000,
            [47]=x.rageRune==1142 and x.surge*(x.rageMax and 500 or 250) or 0})
    end
    c.critical=c.kind~="HurtDot" and D.crit(a,b,c,x.random)
    if c.kind=="HurtCa" then
        c.hurtAddScale,c.matchedLayers={0},0
        if t<x.spin then a=overlay(a,{[75]=3000}) end
    end
    local result=(c.kind=="HurtDot" and D.dot or D.direct)(a,b,c,x.random)
    if not ally and t<x.rage and x.rageRune==1142 and c.kind=="HurtSkill" then
        x.surge=math.min(10,x.surge+(c.critical and 2 or 1))
    end
    local p=ally or core.player
    local amount=H.actionHeal({panel=a,hp=p.hp,absorbs={}},{panel=b},action,math.floor(t*1000),c.kind,s.id)
    if amount>0 then
        if ally then ally.hp=math.min(ally.maxHp,ally.hp+amount) else core:healPlayer(amount) end
    end
    -- 只在对应伤害真正结算时给出表现通知。群攻与密集多段共用特效，不合并伤害。
    local family=c.element=="EleThunder" and 14 or c.element=="EleFire" and 2
        or s.id==1150 and cast and 12 or s.id==1060 and cast and cast.proc and 12
    if family and c.kind~="HurtDot" then
        x.nextFx=x.nextFx or {}
        if t>=(x.nextFx[family] or 0) then
            x.nextFx[family]=t+.24
            core:emit("onRuneImpact",family,m)
        end
    end
    core:applyDamage(m,result.totalHurt,v~=0 and R.name(v) or s.name,true,nil,c.critical)
    -- 反伤已由 thorns 结算含荆棘减免在内的乘区，不再走普通攻击或触发二次反弹。
    if c.kind=="HurtSkill" and m.heroPanel and A.get(b,74)>0 and result.totalHurt>0 then
        local back=D.thorns(b,a,{},x.random)
        if back and back.main<0 then
            if ally then
                local n=math.min(ally.barrier,-back.main)
                ally.barrier=ally.barrier-n
                ally.hp=math.max(0,ally.hp+back.main+n)
                ally.alive=ally.hp>0
            else
                core:applyDamage(p,-back.main,"荆棘",false,m)
            end
        end
    end
    if not ally then core:emit("onAttackImpact",p,m,c.critical) end
    if ally and ally.v==1132 and c.critical and F.check(ally.max and 11321 or 11320,ally.s,a,x.random) then
        energy(ally.parent,require("hero_gear_battle").panel(),(ally.max and 5 or 3)*(t<ally.restore and 1.2 or 1))
        ultimate(ally.parent,ally.max and 1 or .5)
    end
    -- 青莲续命从稀有起换成 115310 / 115340，仅有直击和回复，不挂 11501。
    if m.alive and cast and wound[s.id] and not (v==1153 and q>=2) then
        woundPool(m,t)
        if t<(m.woundedTo or 0) then b=overlay(b,{[78]=m.heavy}) end
        B.add(m.heroWound,p,a,b,v==1031 and q==4 and 10311 or wound[s.id],c)
        if v==1061 and q==4 and c.critical then B.add(m.heroWound,p,a,b,10600,c) end
        if v==1152 and q>=2 then m.woundedTo=t+5;m.heavy=q==4 and 10000 or 5000 end
    end
    return c.critical
end

local function near(m,pos,r)
    return m.alive and m.rt and math.abs(m.rt.wx-pos)<=r
end
local function later(x,cast,at,cb)
    x.queue[#x.queue+1]={cast=cast,at=at,cb=cb}
end

local function secondary(core,x,cast,m,eid)
    local e=R.cfg.damage[eid]
    local kind=e.kind==5 and "HurtDot" or e.kind==4 and "HurtCa" or "HurtSkill"
    return hit(core,x,cast.s,cast.panel,m,e.scale,cast.action or {},nil,nil,kind,nil,eid)
end
local function area(core,x,cast,pos,r,eid)
    for _,m in ipairs(core.monsters) do
        if near(m,pos,r) then
            local crit=secondary(core,x,cast,m,eid)
            if crit~=nil and m.alive then
                if eid==105142 then vuln(m,core.time,1)
                elseif eid==105341 and m.tier~="boss" then m.rt.wx=m.rt.wx+70
                elseif eid==105241 then Enemy.apply(m,core.time,eid)
                elseif eid==106342 then
                    local c={level=1,skill=1060,group=1060,usage=2,element="Phy",kind="HurtSkill"}
                    if m.heroWound then m.corrupt=core.time+6 end
                    local a=cast.panel
                    if core.time<x.storm then a=F.storm(a,x.stormStacks) end
                    woundPool(m,core.time)
                    B.add(m.heroWound,x.parent and x or core.player,a,enemy(m,core),10632,c)
                end
            end
        end
    end
end
local function ignite(core,x,cast,m,eid)
    -- 不同灼烧独立续期，同一个 Buff 重上时取消旧跳数。
    m.burns=m.burns or {}
    local token={}
    m.burns[eid]=token
    if eid==106143 then m.pain=core.time+3 end
    for i=1,6 do
        later(x,cast,core.time+i*.5,function()
            if m.alive and m.burns[eid]==token then secondary(core,x,cast,m,eid) end
        end)
    end
end
local function randomPos(core,x,default,radius)
    local n,pos=0,nil
    for _,m in ipairs(core.monsters) do
        if near(m,default,radius) then
            n=n+1
            if n==1 or x.random(1,n)==1 then pos=m.rt.wx end
        end
    end
    return pos
end
local function zone(core,x,cast,key,pos,delay)
    if not pos then return end
    local z=R.cfg.zones[key]
    for i=1,z.times do
        later(x,cast,core.time+(delay or 0)+z.period*i/1000,function()
            area(core,x,cast,pos,z.radius,z.effect)
        end)
    end
end
local function tornado(core,x,cast,m)
    local z=R.cfg.zones[105240]
    for i=1,2000//z.period do
        later(x,cast,core.time+z.period*i/1000,function()
            if not m.alive then
                for _,other in ipairs(core.monsters) do if other.alive then m=other;break end end
            end
            if m.alive then area(core,x,cast,m.rt.wx,z.radius,z.effect) end
        end)
    end
end
local function frost(core,x,cast,m)
    m.frost,m.frostTo=0,0
    secondary(core,x,cast,m,411)
    if m.alive and (m.immune or 0)<=core.time and x.random()<=.2 then m.heroStun=core.time+1.5 end
end
local function strike(core,x,cast,m,scale,eid)
    local v,q,s,t=cast.v,cast.q,cast.s,core.time
    local pos=m.rt and m.rt.wx or 0
    local max=q==4
    local bleeding=m.heroWound~=nil
    local heavy=eid==108210 and x.random()>.5 or eid==108240
    -- 108210 的两个正权重互斥。108240 的主段权重为零，与追加段一同结算。
    local crit
    if heavy and not max then
        if not D.hit(cast.panel,enemy(m,core),{hitType="dodge",group=s.id,usage=3},x.random) then
            core:emit("onUnitDodge",m)
            return false
        end
        crit=secondary(core,x,cast,m,108211)
    else
        crit=hit(core,x,s,cast.panel,m,scale,cast.action,cast,nil,nil,nil,eid)
    end
    if crit==nil then return false end
    local function check(key) return F.check(key,s,cast.panel,x.random) end
    if m.alive and (m.burstTo or 0)>t then
        local source=m.burstCast
        local key=source.q==4 and (crit and 11511 or -11511) or 11510
        if F.check(key,source.s,source.panel,x.random) then
            area(core,x,source,pos,100,source.q==4 and 115142 or 115112)
        end
    end
    if m.alive and t<(m.frostTo or 0) then
        m.frost=m.frost+1
        if m.frost>=6 then frost(core,x,m.frostCast,m) end
    end
    if v==0 or q<2 then return true end
    if v==1011 and cast.proc then
        if m.tier~="boss" then m.heroStun=math.max(m.heroStun or 0,t+.25) end
        if max then
            energy(x,cast.panel,10)
            m.slowTo=t+5;m.slow=.30
        end
    elseif v==1012 and crit and (t>=x.ward or x.critShield<=0) then
        x.ward=t+6;x.critShield=shield(core,x,cast.panel,max and .10 or .05)
    elseif v==1031 then vuln(m,t,2)
    elseif v==1032 and not cast.healed then
        cast.healed=true
        if check(max and 103240 or 103210) then recover(core,max and .4 or .2) end
    elseif v==1042 and m.alive then
        if max then
            frost(core,x,cast,m)
            m.chillTo=t+5
            m.moveSlowTo,m.moveSlow=t+5,.35
        end
        F.tag(m,"frost",t,5,1,6)
        m.frostCast=cast
    elseif v==1043 and max then
        if check(104340) then zone(core,x,cast,104341,randomPos(core,x,cast.center,400)) end
        if crit and not cast.critBolt then
            cast.critBolt=true
            zone(core,x,cast,104341,randomPos(core,x,cast.center,400),.2)
        end
    elseif v==1051 then
        for _=1,(max and 2 or 1) do
            if check(max and 105140 or 105110) then
                zone(core,x,cast,max and 105111 or 105110,randomPos(core,x,cast.center,400))
            end
        end
    elseif v==1052 and max and crit and not cast.firstCrit then
        cast.firstCrit=true
        if check(105240) then tornado(core,x,cast,m) end
    elseif v==1061 and cast.proc and bleeding and not max then
        ignite(core,x,cast,m,106111)
    elseif v==1062 and max and cast.proc and not cast.storm then
        cast.storm=true
        x.stormStacks=math.min(5,(x.storm>t and x.stormStacks or 0)+1)
        x.storm=t+30
    elseif v==1063 and cast.proc then
        x.haste=t+6
        if max and bleeding then m.corrupt=t+6 end
    elseif v==1082 and heavy then
        if max and m.alive then secondary(core,x,cast,m,108241) end
        if m.tier~="boss" then m.heroStun=math.max(m.heroStun or 0,t+.2) end
        m.slowTo,m.slow,m.weaken=t+5,.3,t+5
    elseif v==1102 then
        vuln(m,t,max and 20 or 10)
        cast.reduced=(cast.reduced or 0)+1
        if cast.reduced<=6 then ultimate(x,max and 1 or .5) end
    elseif v==1151 then
        m.burstTo,m.burstCast=t+5,cast
    elseif v==1153 then
        if t>=x.regen then x.regenTick=t+1 end
        x.regen,x.regenRate=t+5,max and .1 or .05
    end
    return true
end

local function position(core)
    return core.realtimePosition and core.realtimePosition.distance or 0
end

local function summon(core,x,s,a,v,max)
    local rate=v==1131 and 1 or s.ratios[1]/10000
    local barrier=v==1133 and (max and .30 or .15) or 0
    if barrier>0 then x.extraBarrier=shield(core,x,a,barrier) end
    for _,old in ipairs(x.allies or {}) do old.alive=false end
    x.allies={}
    for i=1,(v==1131 and max and 2 or 1) do
        local role=max and ((v==1131 and i==2 and 11) or (v==1132 and 12) or (v==1133 and 13)) or 10
        local panel,basic,extra=F.ally(a,role,rate,x.random)
        local hp=A.get(panel,6)
        x.allies[i]={untilTime=core.time+15,next=core.time,s=s,panel=panel,v=v,max=max,role=role,
            parent=x,basic=basic,extra=extra,queue=x.queue,random=x.random,storm=0,stormStacks=0,
            wind=0,windCount=0,haste=0,spin=0,
            hp=hp,maxHp=hp,def=A.get(panel,5),atk=A.get(panel,4),alive=true,wx=position(core)+i*42,
            rally=0,restore=0,energy=0,barrier=H.shield(a,hp,barrier*10000,0,0,0)}
    end
end

local function updateAllies(core,x,t)
    for i,ally in ipairs(x.allies) do
        if t>=ally.untilTime or ally.hp<=0 then ally.alive=false end
        if ally.alive then
            local best,distance=nil,math.huge
            for _,m in ipairs(core.monsters) do
                if m.alive and m.rt then
                    local d=math.abs(m.rt.wx-ally.wx)
                    if d<distance then best,distance=m,d end
                end
            end
            ally.target=best
            if best then
                local dest=best.rt.wx-42*i
                local speed=A.get(ally.panel,43)*(t<ally.rally and 1.1 or 1)*M.slowFactor(core,ally,true)
                local step=math.max(0,t-(ally.last or t))*speed
                ally.wx=math.max(position(core),ally.wx+math.max(-step,math.min(step,dest-ally.wx)))
                if t+1e-8>=ally.next and math.abs(best.rt.wx-ally.wx)<=S.cfg.actions[1010].radius then
                    local sid,v,q,route,interval=F.allyAction(ally,t)
                    ally.next=t+interval/math.max(.01,M.slowFactor(core,ally,false))
                    local effect=route.strikes[1][2]
                    local cast={s=S.byId[sid],panel=ally.panel,owner=ally,wave=core.wave,v=v,q=q,route=route,
                        proc=effect==106140 or effect==106240 or effect==106340}
                    ally.lastSkill=v~=0 and v or ally.basic.basic
                    if v==1043 and F.check(104319,cast.s,ally.panel,ally.random) then energy(ally,ally.panel,30) end
                    M.impact(core,cast,best)
                end
            end
            ally.last=t
        end
    end
end

-- 前排神将独立承伤，首领指定主角的猛击不转移。
function M.intercept(core,m)
    local x=core.heroGear and core.heroGear.art
    if not (x and x.allies and m.rt) then return end
    local nearest,gap=nil,math.abs(m.rt.wx-position(core))
    for _,ally in ipairs(x.allies) do
        local d=math.abs(ally.wx-m.rt.wx)
        if ally.alive and core.time<ally.untilTime and d<gap then nearest,gap=ally,d end
    end
    if not nearest then return end
    local res=core:resolveHit({atk=m.atk*(1-(m.attackDown or 0)),crit=m.crit,acc=m.acc},nearest,core.layer,nil,
        {canCrit=true,trueHit=true,petTarget=true},core.rng,false)
    local source=enemy(m,core)
    if not D.hit(source,nearest.panel,{hitType="dodge"},x.random) then return {dodged=true} end
    local dmg=math.floor(D.incoming(source,nearest.panel,res.dmg,res)
        *(core.time<(m.weaken or 0) and .75 or 1)*Enemy.damageRate(m,core.time))
    local block=math.min(dmg,nearest.barrier)
    nearest.barrier=nearest.barrier-block
    res.dmg=dmg-block
    nearest.hp=math.max(0,nearest.hp-res.dmg)
    nearest.alive=nearest.hp>0
    core:emit("onUnitAttackStart",m)
    return res
end

local function move(core,x,t)
    local motion=x.motion
    if not motion then return end
    local rt=core.realtimePosition
    if not rt or motion.wave~=core.wave then x.motion=nil;return end
    local f=math.min(1,(t-motion.start)/motion.duration)
    rt.distance=motion.origin+motion.delta*f
    rt.actorOrigin=math.max(rt.actorOrigin or 0,rt.distance-rt.rules.heroScreenMax)
    if f>=1 then x.motion=nil end
end

function M.impact(core,cast,target)
    if cast.done or cast.wave~=core.wave or not core.heroGear or (cast.owner.parent or cast.owner)~=core.heroGear.art then return end
    cast.done=true
    local s,x,t,a=cast.s,cast.owner,core.time,cast.panel
    local id,v,q=s.id,cast.v,cast.q
    local special,max=q>=2,q==4
    cast.action={}
    cast.center=target.rt and target.rt.wx or 0
    local motion=S.cfg.actions[id]
    local origin=x.parent and x.wx or position(core)
    if (id==1070 or id==1080) and core.realtimePosition then
        local delta=motion.distance
        if id==1080 then
            for _,m in ipairs(core.monsters) do
                if m.alive and m.rt and m.rt.wx<=origin+motion.reach then delta=math.max(delta,m.rt.wx-origin) end
            end
            delta=math.min(motion.reach,math.max(0,delta)+motion.radius/2)
            x.leap=t+motion.travel/1000
        else x.rush=t+motion.travel/1000 end
        x.motion={start=t,origin=origin,delta=delta,wave=core.wave,duration=motion.travel/1000}
    end
    if id==1090 then
        x.guard=t+6
        x.guardRate=v==1091 and max and .45 or .30
        x.barrier=shield(core,x,a,x.guardRate)
        x.renew=v==1091 and special and (max and 1 or .5) or 0
        x.afterGuard=v==1092 and special and (max and .35 or .2) or 0
    elseif id==1110 then
        x.rally=t+(v==1112 and max and 10 or 8)
        x.hitHeal=v==1111 and special and (max and 4000 or 2000) or nil
        if x.hitHeal then
            for _,m in ipairs(core.monsters) do if near(m,origin,motion.radius) then vuln(m,t,max and 20 or 10) end end
        elseif v==1112 and special then
            x.stunResist=x.rally
            x.slowResist=x.rally
            if max then x.moveUntil=t+4 end
        end
        for _,unit in ipairs(x.allies or {}) do
            if unit.alive and math.abs(unit.wx-origin)<=R.cfg.skills[id].radius then
                unit.rally,unit.hitHeal=x.rally,x.hitHeal
                unit.slowResist=x.slowResist
            end
        end
    elseif id==1120 then
        x.restore=t+8
        x.refund=v==1121 and special and (max and .4 or .2) or 0
        if v==1122 and special then
            for _,m in ipairs(core.monsters) do
                if near(m,origin,motion.radius) then Enemy.apply(m,t,max and 112240 or 112210) end
            end
        end
        for _,unit in ipairs(x.allies or {}) do
            if unit.alive and math.abs(unit.wx-origin)<=R.cfg.skills[id].radius then unit.restore=x.restore end
        end
    elseif id==1140 then
        x.rage=t+(v==1143 and max and 18 or 12)
        x.rageRune,x.rageMax,x.surge=special and v or 0,max,0
    elseif id==1130 then
        summon(core,x,s,a,special and v or 0,max)
    else
        if id==1020 and not x.parent then
            local strong=v==1022 and special
            x.windCount=math.min(strong and (max and 8 or 7) or 5,(t<x.wind and x.windCount or 0)+1)
            x.windRate=strong and max and .05 or .04
            x.wind=t+12
        elseif v==1081 and special then
            later(x,cast,t+.98,function()
                x.blockTo=core.time+3;x.blockRate=max and .30 or .15;x.blockPower=max and 2 or .5
                x.immune=math.max(x.immune or 0,x.blockTo)
            end)
        elseif v==1053 and special then x.spin=t+2.4 end
        -- 飞剑首次接触作为首段时刻，保留动作内各段间隔和位移起落时间。
        local route=cast.route
        local nodes=route and route.strikes
        local count=nodes and #nodes or (id==1050 and 6 or (id==1070 or id==1150) and 3 or 1)
        local function pulse(index)
            local row=nodes and nodes[index]
            local eid=row and row[2]
            local scale=eid and R.cfg.damage[eid].scale or s.ratios[1]/(id==1050 and 6 or 1)
            local radius=row and row[3] or motion.radius
            local center=cast.center
            local travel=(id==1070 or id==1080) and core.realtimePosition
            if travel then
                center=id==1070 and origin+motion.distance*index*.2/(motion.travel/1000) or position(core)
            elseif id==1100 then center=origin end
            for _,m in ipairs(core.monsters) do
                if near(m,center,radius) and strike(core,x,cast,m,scale,eid) then
                    if id==1100 then m.heroStun=core.time+1+(v==1101 and special and (max and 1 or .5) or 0) end
                    if id==1070 and m.rt and m.tier~="boss" then m.rt.wx=math.max(m.rt.wx+115,center+radius) end
                end
            end
            if v==1041 and special then
                for _,m in ipairs(core.monsters) do
                    if near(m,center,route.center) then
                        local landed=secondary(core,x,cast,m,max and 104140 or 104110)
                        if max and landed~=nil and m.alive then ignite(core,x,cast,m,104141) end
                    end
                end
            elseif v==1053 and max and F.check(105340,s,a,x.random) then
                zone(core,x,cast,105340,randomPos(core,x,cast.center,360))
            elseif v==1061 and max and cast.proc then
                -- 106141 另发一枚穿行火弹，每个目标仅命中一次。
                local seen={}
                for j=1,12 do
                    later(x,cast,t+.001+j*.035,function()
                        for _,m in ipairs(core.monsters) do
                            if not seen[m] and near(m,origin+420*j/12,115) then
                                seen[m]=true
                                if secondary(core,x,cast,m,106142)~=nil and m.alive then ignite(core,x,cast,m,106143) end
                            end
                        end
                    end)
                end
            elseif v==1063 and max and cast.proc then
                local z=R.cfg.zones[106300]
                for j=1,z.times do
                    local dt=j*z.period/1000
                    later(x,cast,t+.02+dt,function()
                        area(core,x,cast,origin+math.min(600,525*dt),z.radius,z.effect)
                    end)
                end
            end
        end
        for i=1,count do
            local delay
            if nodes then
                delay=(nodes[i][1]-((id==1070 or id==1080) and 0 or nodes[1][1]))/1000
            elseif id==1070 then delay=i*.2
            elseif id==1080 then delay=motion.travel/1000
            else delay=(i-1)*(id==1150 and .1 or .2) end
            if delay==0 then pulse(i) else later(x,cast,t+delay,function()pulse(i)end) end
        end
    end
end
local function endShield(core,x,t)
    if x.guard==0 or t<x.guard and x.barrier>0 then return end
    x.guard,x.barrier=0,0
    if x.renew>0 and F.check(x.renew==1 and 109141 or 109111,S.byId[1090],require("hero_gear_battle").panel(),x.random) then
        x.guard=t+6;x.renew=0
        x.barrier=shield(core,x,require("hero_gear_battle").panel(),x.guardRate)
    elseif x.afterGuard>0 then x.reduction=t+6 end
end

function M.tick(core)
    local x=M.sync(core)
    if not x or not core.player or core.player.hp<=0 then return end
    if x.pass[1004] or x.pass[1008] then conditions(core,x,require("hero_gear_battle").panel()) end
    local t=core.time
    move(core,x,t)
    endShield(core,x,t)
    if #x.queue>0 then
        local i=1
        while i<=#x.queue do
            local row=x.queue[i]
            local unit=row.cast.owner
            if row.cast.wave~=core.wave or (unit and unit.parent and (not unit.alive or t>=unit.untilTime)) then table.remove(x.queue,i)
            elseif row.at<=t+1e-8 then table.remove(x.queue,i);row.cb()
            else i=i+1 end
        end
    end
    if x.regenTick and x.regenTick<=x.regen and t>=x.regenTick and t<x.regen+1 then
        x.regenTick=x.regenTick+1
        core:healPlayer(H.treatment(require("hero_gear_battle").panel(),core.player.maxHp*x.regenRate))
    end
    if t>=x.nextBrave then x.nextBrave=t+10;courage(x,t) end
    for _,m in ipairs(core.monsters or {}) do
        if m.alive and m.heroWound then
            local pool=m.heroWound
            local filters={}
            if t<(m.pain or 0) then filters.critFilters={{crit={10000},critRes={0},hurt={10000}}} end
            if t<(m.corrupt or 0) then filters.dHitFilters={{dHit={10000},dHitRes={0},hurt={10000}}} end
            B.run(pool,math.floor((t-m.woundAt)*1000000+.5)/1000,enemy(m,core),filters,x.random,function(v)
                local dmg=math.max(0,-v.main-v.additional)
                if dmg>0 then core:applyDamage(m,dmg,"创伤",true,nil,v.critical) end
                return m.alive
            end)
            if pool.times>=pool.total then m.heroWound=nil end
        end
    end
    if x.allies then updateAllies(core,x,t) end
end

function M.receive(core,m,dmg,ctx)
    local x=M.sync(core)
    if not x or not m or dmg<=0 then return dmg end
    local t,p=core.time,core.player
    if t<x.leap then return 0 end
    if t<x.rush then dmg=dmg*.2 end
    if t<x.rage then dmg=dmg*(x.rageRune==1143 and .75 or .85) end
    if t<(m.weaken or 0) then dmg=dmg*.75 end
    dmg=dmg*Enemy.damageRate(m,t)
    if t<x.reduction then dmg=dmg*(1-x.afterGuard) end
    if t<x.protect then dmg=dmg*.5 end
    local a=require("hero_gear_battle").panel()
    conditions(core,x,a)
    if x.lowHp then dmg=dmg*(1-x.pass[1004]) end
    local dodge=t<x.step and x.pass[1003] or 0
    local rate,boost=A.get(a,72)/10000,A.get(a,73)/10000
    if t<x.rage and x.rageRune==1141 then
        dodge=dodge+x.surge*(x.rageMax and .025 or .012)
        rate=rate+x.surge*(x.rageMax and .05 or .025)
    end
    local source=enemy(m,core)
    local defender=dodge>0 and overlay(a,{[8]=dodge*10000}) or a
    if not (ctx and ctx.trueHit) and not D.hit(source,defender,{hitType="dodge"},x.random) then
        if ctx then ctx.dodged=true end
        return 0
    end
    if ctx and ctx.kind=="HurtSkill" and m.heroPanel and A.get(source,50)>0
        and x.random()*10000<=A.get(source,49)-A.get(a,130) then
        ctx.additionalBase=dmg
    end
    dmg=D.incoming(source,a,dmg,ctx)
    if t<x.blockTo then rate=rate+x.blockRate;boost=boost+x.blockPower end
    if t<x.guard then rate=rate+.05;boost=boost+.20 end
    if rate>0 and x.random()<rate then dmg=math.max(0,dmg-A.get(a,5)*2*boost) end
    if t<x.spin then a=overlay(a,{[74]=2000,[75]=3000});energy(x,a,3) end
    local flame=x.runes[1050]
    if flame and flame.rune==1052 and flame.grade==4 and F.check(10521,S.byId[1050],a,x.random) then
        local fire={s=S.byId[1050],panel=a,wave=core.wave}
        tornado(core,x,fire,m)
    end
    if t<x.ward and x.critShield>0 then
        local n=math.min(x.critShield,dmg)
        x.critShield,dmg=x.critShield-n,dmg-n
    end
    if x.extraBarrier>0 then
        local n=math.min(x.extraBarrier,dmg)
        x.extraBarrier,dmg=x.extraBarrier-n,dmg-n
    end
    if t<x.guard and x.barrier>0 then
        local absorbed=math.min(dmg,x.barrier)
        dmg,x.barrier=dmg-absorbed,x.barrier-absorbed
        endShield(core,x,t)
    end
    if x.pass[1005] and x.random()<x.pass[1005] then x.energy=math.min(A.get(a,94),x.energy+5) end
    if m.alive and A.get(a,74)>0 then
        local hit=D.thorns(a,source,{},x.random)
        if hit and hit.main<0 then core:applyDamage(m,-hit.main,"荆棘",true) end
    end
    return math.floor(dmg)
end
return M
