-- 新主线只在飞剑齐射时选一次招。使用战斗秒表，装配、刷新面板均不重置灵韵或冷却。
local S=require("hero_skill")
local A=require("hero_attributes")
local D=require("hero_damage")
local H=require("hero_health")
local B=require("hero_bleed")
local R=require("hero_rune")
local F=require("hero_rune_battle")
local Enemy=require("hero_enemy_effects")
local Spirit=require("hero_spirit_battle")
local Proc=require("hero_spirit_proc")
local Attack=require("hero_spirit_attacks")
local Rift=require("hero_rift_battle")
local Mastery=require("hero_spirit_mastery")
local Timing=require("hero_timing")
local Rules=require("hero_spirit_proc_config")
local M={}
local summon,canReach
local function overlay(a,extra)
    local values=setmetatable({},{__index=a.values})
    for k,v in pairs(extra) do values[k]=A.get(a,k)+v end
    return setmetatable({values=values},{__index=a})
end
local function energy(x,a,n,spent)
    local before=x.energy
    if x.towerFx and x.towerFx.sealed and n>0 then n=n*.5 end
    if spent then n=n-spent end
    x.energy=math.max(0,math.min(A.get(a,94),x.energy+n))
    if x.energy>before and x.spirit and x.spirit.flags[1993140] then Rift.marks.gain(x,x.energy-before) end
end
function M.restoreRiftEnergy(core,bp)
    local x=M.sync(core)
    local panel=core.run.riftPanel
    if x and panel then energy(x,panel,A.get(panel,94)*bp/10000) end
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
local function enemyBase(m,core)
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
-- 取造成异常的一方的在场光环，临时叠加在受影响单位上，不回写双方快照。
function M.affected(m,core,base)
    if m.guardBoostTo and core.time<m.guardBoostTo then
        local scale=require("hero_rift_config").guardBuffs[225100].mods[1][3][4]
        base=Proc.delta(base,4,math.floor(A.get(base,4)*scale/10000+.5))
    end
    if (m.spiritWoundTo or 0)>core.time then
        base=Proc.delta(base,54,Rules[16001].mods[1][2]*m.spiritWound)
    end
    base=Rift.enemy(m,core.time,base)
    if core.time<(m.petBreakTo or 0) then base=overlay(base,{[65]=-m.petBreak,[67]=-m.petBreak}) end
    if core.time<(m.petWeakTo or 0) then base=overlay(base,{[47]=-m.petWeak}) end
    if core.time<(m.chillTo or 0) then base=overlay(base,{[8]=-1500}) end
    if core.time<(m.petSpellTo or 0) then base=Proc.delta(base,38,2000,2) end
    local effects=core.heroGear and core.heroGear.petEnemy
    local h=core.heroGear
    local team=h and h.petOwner and h.petOwner.formation
    local flag=team and team.banner
    if flag and flag[69999] and h.petUnit and h.petUnit.alive then
        local a=flag[69996] and 1500 or 1000
        local b=flag[69995] and 1500 or flag[69997] and 1000 or 0
        local atk=(flag[69996] and a or 0)+(flag[69995] and b or 0)
        base=overlay(base,{[4]=-math.floor(A.get(base,4)*atk/10000),[5]=-math.floor(A.get(base,5)*(a+b)/10000),
            [65]=-a,[67]=-a,[64]=-b,[66]=-b})
    end
    return effects and next(effects) and overlay(base,effects) or base
end
local function enemy(m,core)
    return M.affected(m,core,enemyBase(m,core))
end
M.enemy=enemy
local function random(core)
    return function(lo,hi)
        local f=core.rng:float()
        if lo then return lo+math.floor(f*(hi-lo+1)) end
        return f
    end
end
local function recover(core,rate)
    local p=core.player
    if p.hp>0 and p.hp<p.maxHp then
        local before=p.hp
        core:healPlayer(H.treatment(require("hero_gear_battle").panel(core),(p.maxHp-p.hp)*rate))
        if p.hp>before then core:emit("onCombatEffect","regen",p) end
    end
end
local function courage(x,t)
    if not x.pass[1002] then return end
    x.stacks=math.min(8,(t<x.brave and x.stacks or 0)+1)
    x.brave=t+x.effects[1002].duration/1000
    x.protect=t+1
end

-- 每次装入产生独立的来源。换走又装回同一枚符文，也不能接收上次飞剑的回调。
local function immunity(x,source,stop)
    source.immune=math.max(source.immune or 0,stop)
    x.immune=math.max(x.immune or 0,stop)
end

local function clearEffect(x,id,pet)
    if id==1010 then
        x.ward,x.critShield=0,0
    elseif id==1020 then
        x.wind,x.windCount,x.windRate=0,0,.04
    elseif id==1050 then
        x.spin=0
        if x.spirit then x.spirit.buffs[16471]=nil end
    elseif id==1060 then
        x.storm,x.stormStacks,x.haste=0,0,0
    elseif id==1070 then
        x.rush,x.boost,x.motion=0,0,nil
    elseif id==1080 then
        x.leap,x.blockTo,x.motion=0,0,nil
    elseif id==1090 then
        x.guard,x.barrier,x.renew,x.afterGuard,x.reduction=0,0,0,0,0
    elseif id==1110 then
        x.rally,x.hitHeal,x.stunResist,x.slowResist,x.moveUntil=0,nil,nil,nil,nil
        if pet then pet.rallyTo,pet.rallyHeal=0,nil end
        for _,u in ipairs(x.allies or {}) do u.rally,u.hitHeal,u.slowResist=0,nil,nil end
    elseif id==1120 then
        x.restore,x.refund=0,0
        if pet then pet.restoreTo=0 end
        for _,u in ipairs(x.allies or {}) do u.restore=0 end
    elseif id==1130 then
        x.extraBarrier=0
        if pet then pet.generalBarrier=nil end
        for i=#(x.allies or {}),1,-1 do
            local u=x.allies[i]
            u.barrier=0
            if not u.bonus then
                u.alive,u.hp=false,0
                table.remove(x.allies,i)
            end
        end
    elseif id==1140 then
        x.rage,x.rageRune,x.rageMax,x.surge=0,0,false,0
    elseif id==1150 then
        x.regen,x.regenTick=0,nil
    end
end

local function sourceFor(x,id)
    local source=x.sources[id]
    if not source then
        local tier=x.runes[id]
        source={rune=tier and tier.rune}
        x.sources[id]=source
    end
    return source
end

local function syncSources(core,x,st)
    local old=x.sources
    x.sources={}
    for _,sid in pairs(x.bar) do
        local id=tonumber(sid)
        local rune=R.equipped(st,id)
        local source=old[id]
        if source and source.rune==rune then x.sources[id]=source end
        local tier=rune and R.tier(rune,R.info(st,rune))
        x.runes[id]=tier
        if x.untilTime[id]==nil then
            x.untilTime[id]=(tier and tier.start or R.cfg.skills[id].cdStart)/1000
            x.duration[id]=(tier or S.byId[id]).cd/1000
        end
    end
    for id,source in pairs(old) do
        if x.sources[id]~=source then
            source.removed=true
            if x.lastSkill==id then x.lastSkill=nil end
            if source.immune then
                x.immune=x.riftImmune or 0
                for _,other in pairs(x.sources) do x.immune=math.max(x.immune,other.immune or 0) end
            end
            -- 器灵可额外施放另一种号令或绝技，以实际施法来源为准。
            for skill,binding in pairs(x.applied) do
                if binding==source then
                    clearEffect(x,skill,core.heroGear.petUnit)
                    x.applied[skill]=nil
                end
            end
        end
    end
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
            nextBrave=(core.time or 0)+10,random=random(core),queue={},runes={},sources={},applied={},windRate=.04,
            blockTo=0,haste=0,boost=0,ward=0,reduction=0,spin=0,regen=0,storm=0,
            surge=0,stormStacks=0,extraBarrier=0,halo=0,stacks=0}
        h.art=x
    end
    local version=st.sequence.skills
    local slots=h.main.pets and h.main.pets.formation
    local duobao=st.gear and st.gear.duobao and st.gear.duobao.revision
    if x.version~=version or x.duobao~=duobao or x.companions~=st.sequence.companions or slots~=x.petSlots then
        x.duobao=duobao
        x.companions,x.petSlots=st.sequence.companions,slots
        if core.syncPlayerMaxHp then core:syncPlayerMaxHp() end
        x.version=version
        x.bar=st.skills.active
        x.runes={}
        syncSources(core,x,st)
        local old=x.pass
        x.pass,x.effects={},{}
        local panel=require("hero_gear_battle").panel(core)
        Spirit.sync(x,panel,core.time)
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
    local lowHp,lowEnergy=x.lowHp,x.lowEnergy
    x.lowHp=x.pass[1004] and p.hp*10000<=p.maxHp*x.effects[1004].threshold
    x.lowEnergy=x.pass[1008] and x.energy*10000<=A.get(a,94)*x.effects[1008].threshold
    if x.lowHp and not lowHp then core:emit("onCombatEffect","guard",p) end
    if x.lowEnergy and not lowEnergy then core:emit("onCombatEffect","restore",p) end
    x.nextCheck=core.time+.5
end

function M.onKill(core)
    local x=M.sync(core)
    if not x then return end
    if x.pass[1000] then recover(core,.2) end
    if x.spirit and x.spirit.flags.mastery then
        local a=require("hero_gear_battle").panel(core)
        if Mastery.roll(x,a,1196) then energy(x,a,A.get(a,94)*.5) end
    end
    courage(x,core.time)
    if Proc.ready(x,15230,core.time) then
        summon(core,x,S.byId[1130],Spirit.panel(core,x,require("hero_gear_battle").panel(core)),0,false,true)
    end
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

-- 缺封神石时战斗时钟停走。只提前神通的就绪时刻，显示和恢复施法共用同一份冷却。
function M.tickPausedCooldowns(core,dt)
    if dt<=0 then return end
    local x=M.sync(core)
    if not x then return end
    local now=core.time
    for id,deadline in pairs(x.untilTime) do
        if deadline>now then x.untilTime[id]=math.max(now,deadline-dt) end
    end
end

-- 急速和移速分别计时，减速抗性只抵消负向比例，不影响已有增益。
function M.slowFactor(core,unit,moving)
    if moving and core.time<(unit.markRoot or 0) then return 0 end
    local untilTime=moving and (unit.moveSlowTo or 0) or (unit.slowTo or 0)
    local chill=not moving and core.time<(unit.chillTo or 0)
    local hinder=not moving and core.time<(unit.spiritSlow or 0)
    local aura=not moving and unit==core.player and core.riftSlow
    local stacks=not moving and core.time<(unit.masteryChillTo or 0) and unit.masteryChill or 0
    if core.time>=untilTime and not chill and not hinder and not aura and stacks==0 then return 1 end
    if unit==core.player and core.heroGear and core.heroGear.art and Proc.immune(core.heroGear.art,core.time) then return 1 end
    local slow=core.time<untilTime and (moving and (unit.moveSlow or 0) or (unit.slow or 0)) or 0
    if aura then slow=slow+aura end
    slow=slow+stacks*.05
    if chill then slow=slow+.15 end
    if hinder then slow=slow+Rules[16531].mods[1][2]/10000 end
    local player=unit==core.player
    local state=player and core.heroGear and core.heroGear.art or unit
    local panel=player and core.heroGear and core.heroGear.art and require("hero_gear_battle").panel(core)
        or unit.panel or unit.heroPanel
    local resist=(panel and A.get(panel,107)/10000 or 0)+(core.time<(state.slowResist or 0) and .5 or 0)
    return math.max(0,1-slow*math.max(0,1-resist))
end

-- 擂台已走完整的直接伤害公式。把防守方临时闪避和格挡放在那次判定之前。
function M.defensePanel(core,base)
    local x,t=M.sync(core),core.time
    local a=Spirit.panel(core,x,base)
    local dodge=t<x.step and x.pass[1003] or 0
    local rate,boost=0,0
    if t<x.rage and x.rageRune==1141 then
        dodge=dodge+x.surge*(x.rageMax and .025 or .012)
        rate=x.surge*(x.rageMax and .05 or .025)
    end
    if t<x.blockTo then rate=rate+x.blockRate;boost=boost+x.blockPower end
    if t<x.guard then rate=rate+.05;boost=boost+.20 end
    if t<x.spin then a=overlay(a,{[74]=2000,[75]=3000}) end
    if rate==0 and dodge==0 then return a end
    return overlay(a,{[8]=dodge*10000,[72]=rate*10000,[73]=boost*10000})
end

local function scopedSpeed(a,s)
    if not s then return 0 end
    return A.get(a,25,s.id)+A.get(a,16,s.id)+A.get(a,34,S.cfg.groups[s.slot].quality)
end
function M.rate(core,skillId)
    local x=M.sync(core)
    if not x then return 1 end
    local a=Spirit.panel(core,x,require("hero_gear_battle").panel(core))
    local base=S.byId[skillId or x.lastSkill] or active(x,1)
    local t=core.time
    return (1+(Timing.haste(a)+scopedSpeed(a,base))/10000+(t<x.wind and x.windCount*x.windRate or 0)
        +(t<x.haste and .5 or 0)+(t<x.boost and .3 or 0)
        +(t<(core.player.petHasteTo or 0) and core.player.petHaste or 0)
        +(core.player.petCommand or 0)*.1)*M.slowFactor(core,core.player,false)
        *(core.towerFx and core.towerFx.haste and base and base.slot==1 and 1.1 or 1)
end

-- 同一齐射的所有碰撞共用施法对象。若该组未装配，则沿用当前普攻。
function M.begin(core,skipBasic)
    local x=M.sync(core)
    if not x then return end
    local t=core.time
    local a=Spirit.panel(core,x,require("hero_gear_battle").panel(core))
    conditions(core,x,a)
    for _,i in ipairs({5,3,4,2,1}) do
        if i==1 and skipBasic then return end
        local s=active(x,i)
        local tier=s and x.runes[s.id]
        local spec=tier or s
        local usage=s and S.cfg.groups[i].quality
        local fee=s and spec.fee
        if s and fee>0 then
            fee=usage==2 and x.spirit and x.spirit.free and 0 or math.max(0,fee*(1+A.get(a,38,usage)/10000))
        end
        if x.spirit and x.spirit.season and usage==2 then fee=math.max(0,fee+A.get(a,40,usage)) end
        if s and (x.untilTime[s.id] or 0)<=t and fee<=x.energy and canReach(core,s.id,tier) then
            local v,q=tier and tier.rune or 0,tier and tier.grade or 0
            local binding=sourceFor(x,s.id)
            x.applied[s.id]=binding
            x.lastSkill=s.id
            local cd=Timing.cooldown(a,{id=s.id,group=s.id,usage=usage,cd=spec.cd})/1000
            if i==5 then cd=cd*(1-(x.pass[1006] or 0)) end
            x.duration[s.id],x.untilTime[s.id]=cd,t+cd
            local bonus=(A.get(a,95)-Enemy.energyPenalty(core.player,t))/10000+(t<x.restore and .2 or 0)-(core.riftDrain or 0)
            if t<(core.player.petBlessTo or 0) then bonus=bonus+core.player.petCharge end
            if x.lowEnergy then bonus=bonus+x.pass[1008] end
            local restore=spec.restore
            if v==1043 and q>=2 and F.check(104319,s,a,x.random) then restore=restore+30 end
            if v==1071 and q>=2 then
                restore=restore+(q==4 and 40 or 20)
                immunity(x,binding,t+(q==4 and 4 or 2))
            end
            local spent=fee*(1-(t<x.restore and x.refund or 0))
            local extra=Spirit.cast(core,x,s.id,usage)
            if x.spirit then
                restore=restore+A.get(a,39,usage)
                extra=Proc.cast(core,x,s.id,usage,a,extra)
                if x.spirit.season then
                    local gain
                    spent,gain=Rift.cast(core,x,s.id,usage,a,spent)
                    extra=extra+gain
                    a=Spirit.panel(core,x,require("hero_gear_battle").panel(core))
                end
            end
            energy(x,a,restore*math.max(0,1+bonus)+extra,spent)
            if spent>0 and core.towerFx then core.towerFx.spent=true end
            local pet=core.heroGear.petUnit
            if pet and pet.alive and pet.spec.s.item==6030 and pet.args[2] and i>1 then
                pet.energy=math.min(pet.energyCap,pet.energy+pet.energyCap*pet.args[2])
            end
            if x.pass[1007] and spent>0 then
                x.spent=x.spent+spent
                while x.spent>=10 do x.spent=x.spent-10;recover(core,x.pass[1007]) end
            end
            if (i==3 or i==4) and x.pass[1003] then x.step=t+x.effects[1003].duration/1000 end
            if t<x.rage and x.rageRune==1141 then x.surge=math.min(10,x.surge+1) end
            local motion=S.cfg.actions[s.id]
            if s.id==1130 or s.id==1140 then
                immunity(x,binding,t+motion.duration/1000)
            elseif v==1072 and q>=2 then
                x.boost=t+(q==4 and 5 or 3)
            end
            local route=F.action(v,q,x.random)
            local first=route and route.strikes[1]
            local effect=first and first[2]
            local triggered=effect==101110 or effect==101140 or effect==106110 or effect==106140
                or effect==106210 or effect==106240 or effect==106310 or effect==106340
            if x.spirit then
                a=Proc.snapshot(x,Spirit.panel(core,x,require("hero_gear_battle").panel(core)),usage,spent)
                a=Rift.snapshot(x,a,s.id,usage,spent)
            end
            return {s=s,binding=binding,panel=Spirit.castPanel(x,s.id,a),owner=x,wave=core.wave,v=v,q=q,proc=triggered,route=route,
                speed=math.max(.1,1+scopedSpeed(a,s)/13333)}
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
Attack.enemy,Attack.pool,Attack.vuln=enemy,woundPool,vuln
local function hit(core,x,s,a,m,scale,action,cast,element,kind,ally,eid)
    if m.rt and m.rt.entering then return end
    if x.spirit then a=Proc.target(x,m,core.time,a) end
    if x.parent then ally=x end
    local b=enemy(m,core)
    local t=core.time
    local c={level=1,skill=s.id,group=s.id,usage=S.cfg.groups[s.slot].quality,
        scale={scale},kind=kind or "HurtSkill",element=element or "Phy",critType="critSkillDef"}
    if core.arena then
        D.arena(c,core.player,m)
        c.ally=ally~=nil
        if c.usage==1 and not ally and c.kind=="HurtSkill" then
            c.front=core:frontTarget()
            if c.front then b=c.front.panel;c.targetPartner=c.front.spec~=nil end
        end
    end
    local v,q=cast and cast.v or 0,cast and cast.q or 0
    local spec=eid and R.cfg.damage[eid]
    if spec then
        if spec.element==4 then c.element="EleFire" elseif spec.element==5 then c.element="EleIce"
        elseif spec.element==6 then c.element="EleThunder" end
        if spec.crit==0 then c.critType="no" end
    end
    if c.kind~="HurtDot" and not (spec and spec.hit==1)
        and not D.hit(a,b,{hitType="dodge",group=c.group,usage=c.usage},x.random) then
        core:emit("onUnitDodge",c.front or m)
        return nil
    end
    b=Proc.vulnerable(b,c.front or m,t,c)
    local hp=m.hp/math.max(m.maxHp or m.hp,1)
    local rally=t<(ally or x).rally
    local add=(rally and 1.2 or 1)*(not ally and t<x.boost and 1.3 or 1)
    add=add*(1+(core.player.petCommand or 0)*.3)
    if t<(m.petBrand or 0) then add=add*1.2 end
    if t<(m.petVulnerableTo or 0) then add=add*(1+m.petVulnerable*.01) end
    if rally and (ally or x).hitHeal then a=overlay(a,{[57]=(ally or x).hitHeal}) end
    if not ally and t<(core.player.petHasteTo or 0) and (core.player.petRecover or 0)>0 then
        a=overlay(a,{[57]=core.player.petRecover*10000})
    end
    if t<x.storm then
        a=F.storm(a,x.stormStacks)
    end
    if v==1062 and cast.proc then a=overlay(a,{[68]=4000,[70]=10000}) end
    if not ally then
        if x.pass[1000] and hp*10000<=x.effects[1000].threshold then add=add+x.pass[1000] end
        if x.pass[1001] and hp*10000>=x.effects[1001].threshold then add=add+x.pass[1001]*(m.tier=="boss" and 2 or 1) end
        if t<x.brave then add=add+x.stacks*(x.pass[1002] or 0) end
    end
    c.hurtAdd=add*Rift.outgoing(x,m,t,a)*(cast and cast.markFactor or 1)
    if x.spirit and x.spirit.season then Rift.marks.beforeHit(x,m,t,c) end
    if not ally and t<x.rage then
        local sky=x.rageRune==1143
        a=overlay(a,{[68]=sky and 2500 or 1500,[70]=sky and 8000 or 5000,
            [47]=x.rageRune==1142 and x.surge*(x.rageMax and 500 or 250) or 0})
    end
    c.critical=c.kind~="HurtDot" and (Spirit.critical(x,c.usage,hp) or Rift.critical(x,m,c.usage,hp,cast) or D.crit(a,b,c,x.random))
    if c.kind=="HurtCa" then
        c.hurtAddScale,c.matchedLayers={0},0
        if t<x.spin then a=overlay(a,{[75]=3000}) end
    end
    if core.riftAffixes and core.riftAffixes.block(m,c,core) then return nil end
    if core.riftBalance then c.season=core.riftBalance.outgoing end
    if not ally and c.kind=="HurtSkill" then Mastery.before(x,m,a,c) end
    if cast then cast.element=c.element end
    local result=(c.kind=="HurtDot" and D.dot or D.direct)(a,b,c,x.random)
    if core.arena then c.blocked=result.blocked end
    if not ally and t<x.rage and x.rageRune==1142 and c.kind=="HurtSkill" then
        x.surge=math.min(10,x.surge+(c.critical and 2 or 1))
    end
    local p=ally or core.player
    local absorbed=not ally and core.abyss and (core.abyss.absorb or 0)>0
    local amount=not ally and Rift.heal(core,x,a,b,action,c.kind,s.id)
        or H.actionHeal({panel=a,hp=absorbed and 0 or p.hp,maxHp=p.maxHp,absorbs={}},{panel=b},action,math.floor(t*1000),c.kind,s.id)
    if amount>0 then
        if ally then ally.hp=math.min(ally.maxHp,ally.hp+amount) else core:healPlayer(amount) end
    end
    -- 只在对应伤害真正结算时给出表现通知。群攻与密集多段共用特效，不合并伤害。
    local family=c.element=="EleThunder" and 14 or c.element=="EleFire" and 2
        or s.id==1150 and cast and 12 or s.id==1060 and cast and cast.proc and 12
    if eid==411 or c.element=="EleIce" and c.kind~="HurtDot" then
        core:emit("onCombatEffect","frost",m)
    end
    if family and c.kind~="HurtDot" then
        x.nextFx=x.nextFx or {}
        if t>=(x.nextFx[family] or 0) then
            x.nextFx[family]=t+.24
            core:emit("onRuneImpact",family,m)
        end
    end
    c.effectId=eid or (cast and c.kind=="HurtSkill" and s.id*100 or nil)
    if core.invasion then c.basic=not ally and s.slot==1 end
    if core.towerFx then c.ally=ally~=nil end
    core:applyDamage(m,result.totalHurt,v~=0 and R.name(v) or s.name,true,nil,c.critical,c)
    if c.front then return nil end
    if not ally and not cast and eid~=411 and c.kind=="HurtSkill" then
        Mastery.after(core,x,m,a,c)
    end
    -- 反伤已由 thorns 结算含荆棘减免在内的乘区，不再走普通攻击或触发二次反弹。
    if c.kind=="HurtSkill" and m.heroPanel and A.get(b,74)>0 and result.totalHurt>0 then
        local back=D.thorns(b,a,core.arena and D.arena({},m,core.player) or {season=m.riftDamage},x.random)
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
    if not ally then
        if c.kind=="HurtSkill" then Spirit.hit(x,s.id,t) end
        core:emit("onAttackImpact",p,m,c.critical)
    end
    if ally and ally.v==1132 and c.critical and F.check(ally.max and 11321 or 11320,ally.s,a,x.random) then
        energy(ally.parent,require("hero_gear_battle").panel(core),(ally.max and 5 or 3)*(t<ally.restore and 1.2 or 1))
        ultimate(ally.parent,ally.max and 1 or .5)
    end
    -- 青莲续命从稀有起换成 115310 / 115340，仅有直击和回复，不挂 11501。
    if m.alive and cast and wound[s.id] and not (v==1153 and q>=2) then
        -- 创伤池按每跳的 HurtDot 结算灵韵，不把直伤倍率带入池内。
        if core.riftBalance then c.season=nil end
        if t<(m.woundedTo or 0) then b=overlay(b,{[78]=m.heavy}) end
        if x.spirit and x.spirit.flags[16140] then
            c.bleedHaste=math.max(0,A.get(a,42)+A.get(a,25,s.id)
                +(t<x.wind and x.windCount*x.windRate*10000 or 0)+(t<x.haste and 5000 or 0)+(t<x.boost and 3000 or 0))
        end
        Rift.wound(core,x,m,p,a,b,v==1031 and q==4 and 10311 or wound[s.id],c)
        if m.alive and v==1061 and q==4 and c.critical then Rift.wound(core,x,m,p,a,b,10600,c) end
        if v==1152 and q>=2 then m.woundedTo=t+5;m.heavy=q==4 and 10000 or 5000 end
    end
    if x.spirit and x.spirit.flags[1991110] and c.element:sub(1,3)=="Ele" then
        Rift.marks.element(core,x,x.spirit.season,a)
    end
    if x.spirit and cast and c.kind=="HurtSkill" then
        Attack.hit(core,x,m,cast.panel,s.id,c.usage,c.critical)
        Rift.hit(core,x,m,cast.panel,cast,c,ultimate)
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
                elseif eid==105341 and m.tier~="boss" and (not m.riftAffix or m.riftAffix.control(m,core.time,"push")) then m.rt.wx=m.rt.wx+70
                elseif eid==105241 then Enemy.apply(m,core.time,eid)
                elseif eid==106342 then
                    local c={level=1,skill=1060,group=1060,usage=2,element="Phy",kind="HurtSkill"}
                    if m.heroWound then m.corrupt=core.time+6 end
                    local a=cast.panel
                    if core.time<x.storm then a=F.storm(a,x.stormStacks) end
                    Rift.wound(core,x,m,x.parent and x or core.player,a,enemy(m,core),10632,c)
                end
            end
        end
    end
end
local function ignite(core,x,cast,m,eid)
    -- 不同灼烧独立续期，同一个 Buff 重上时取消旧跳数。
    m.burns=m.burns or {}
    -- 已经附着的灼烧独立计时，换招不能留下永远不清理的 burns 标记。
    local token={owner=cast.owner,wave=cast.wave}
    m.burns[eid]=token
    if core.riftAffixes then core.riftAffixes.dotApplied(m,core) end
    if eid==106143 then m.pain=core.time+3 end
    for i=1,6 do
        later(x,token,core.time+i*.5,function()
            if m.alive and m.burns[eid]==token then
                secondary(core,x,cast,m,eid)
                if i==6 and m.burns[eid]==token then m.burns[eid]=nil end
            end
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
            if m.alive then
                core:emit("onCombatEffect","cyclone",m)
                area(core,x,cast,m.rt.wx,z.radius,z.effect)
            end
        end)
    end
end
local function stun(core,x,a,m,base)
    local t=core.time
    local art=m.art
    local random=x and x.random or function() return core.activePetRng:float() end
    if not m.alive or t<(m.immune or 0) or art and (t<(art.immune or 0) or t<(art.stunResist or 0))
        or not Timing.stunAllowed(a,m.heroPanel,random)
        or m.riftAffix and not m.riftAffix.control(m,t) then return false end
    if art and art.spirit then
        Proc.control(m.core,art)
        if Rift.control(m.core,art) then return false end
    end
    local duration=Timing.stunSeconds(m,t,base,a)
    if duration<=0 then return false end
    m.heroStun=math.max(m.heroStun or 0,t+duration)
    if x then Mastery.control(x,t) end
    if x and x.spirit and x.spirit.flags[1993110] then Rift.marks.controlled(m,t) end
    return true
end
M.stun=stun
local function frost(core,x,cast,m)
    m.frost,m.frostTo=0,0
    secondary(core,x,cast,m,411)
    if m.alive and (m.immune or 0)<=core.time and x.random()<=.2 then stun(core,x,cast.panel,m,1.5) end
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
    if m.alive and (m.burstTo or 0)>t and not (m.burstCast.binding and m.burstCast.binding.removed) then
        local source=m.burstCast
        local key=source.q==4 and (crit and 11511 or -11511) or 11510
        if F.check(key,source.s,source.panel,x.random) then
            area(core,x,source,pos,100,source.q==4 and 115142 or 115112)
        end
    end
    if m.alive and t<(m.frostTo or 0) and not (m.frostCast.binding and m.frostCast.binding.removed) then
        m.frost=m.frost+1
        if m.frost>=6 then frost(core,x,m.frostCast,m) end
    end
    if not x.parent then Mastery.after(core,x,m,cast.panel,{critical=crit,element=cast.element or "Phy"},cast) end
    if v==0 or q<2 then return true end
    if v==1011 and cast.proc then
        if m.tier~="boss" and (not m.riftAffix or m.riftAffix.control(m,t,"air")) then m.heroStun=math.max(m.heroStun or 0,t+.25) end
        if max then
            energy(x,cast.panel,10)
            m.slowTo=t+5;m.slow=.30
        end
    elseif v==1012 and crit and (t>=x.ward or x.critShield<=0) then
        x.ward=t+6;x.critShield=shield(core,x,cast.panel,max and .10 or .05)
        if x.spirit and x.spirit.flags[1992130] then Rift.marks.parry(x,t) end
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
        if m.frostCast and m.frostCast.binding and m.frostCast.binding.removed then m.frostTo=0 end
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
        if m.tier~="boss" then stun(core,x,cast.panel,m,.2) end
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

local function allyTarget(core,wx,preferred)
    local best,distance=nil,math.huge
    for _,m in ipairs(core.monsters) do
        if m.alive and m.rt and not m.rt.entering then
            if m==preferred then return m end
            local d=math.abs(m.rt.wx-wx)
            if d<distance then best,distance=m,d end
        end
    end
    return best
end

local function allyDestination(core,target,from,index)
    local x=target.rt.wx
    local gap=math.min(42*index,S.cfg.actions[1010].radius)
    if x<from then return x+gap end
    return math.max(x>=position(core) and position(core) or 0,x-gap)
end

-- 直接站到敌人近侧。首次落位才播召请阵，换敌不刷新攻击计时和助战时限。
local function landAlly(core,ally,target,index)
    ally.target,ally.generalSlot=target,index
    ally.swingAt=nil
    if not target then return end
    ally.wx=allyDestination(core,target,position(core),index)
    if ally.callEffect then
        ally.callEffect=nil
        core:emit("onCombatEffect",1130,ally)
    end
end

summon=function(core,x,s,a,v,max,bonus,target)
    local rate=bonus and Rules[15230].params[1]/10000 or v==1131 and 1 or s.ratios[1]/10000
    local barrier=v==1133 and (max and .30 or .15) or 0
    local kept={}
    for _,old in ipairs(x.allies or {}) do
        if old.bonus~=(not not bonus) and old.alive and old.untilTime>core.time then kept[#kept+1]=old
        else old.alive=false end
    end
    x.allies=kept
    local enemy=allyTarget(core,position(core),target)
    for i=1,(v==1131 and max and 2 or 1) do
        local role=max and ((v==1131 and i==2 and 11) or (v==1132 and 12) or (v==1133 and 13)) or 10
        local panel,basic,extra=F.ally(a,role,rate,x.random)
        local hp=A.get(panel,6)
        local ally={bonus=not not bonus,untilTime=core.time+(bonus and Rules[15230].params[2]/1000 or 15),next=core.time,s=s,panel=panel,v=v,max=max,role=role,
            parent=x,basic=basic,extra=extra,queue=x.queue,random=x.random,storm=0,stormStacks=0,
            wind=0,windCount=0,haste=0,spin=0,
            hp=hp,maxHp=hp,def=A.get(panel,5),atk=A.get(panel,4),alive=true,wx=position(core),callEffect=not bonus and i==1,
            rally=0,restore=0,energy=0,barrier=0}
        x.allies[#x.allies+1]=ally
        landAlly(core,ally,enemy,#x.allies)
    end
    -- 召请完成后给在场单位分别上盾。额外神将也能领盾，后续入场者不补发。
    if barrier>0 then
        x.extraBarrier=shield(core,x,a,barrier)
        local pet=core.heroGear.petUnit
        if pet and pet.alive then pet.generalBarrier=H.shield(a,pet.maxHp,barrier*10000,0,0,0) end
        for _,unit in ipairs(x.allies) do
            unit.barrier=H.shield(a,unit.maxHp,barrier*10000,0,0,0)
        end
    end
end

local function updateAllies(core,x,t)
    for i,ally in ipairs(x.allies) do
        if t>=ally.untilTime or ally.hp<=0 then ally.alive=false end
        if ally.alive then
            -- 先打施法选中的敌人，首击后沿用就近索敌。
            local best=allyTarget(core,ally.wx,not ally.swingAt and ally.target)
            if best~=ally.target then landAlly(core,ally,best,i) end
            ally.generalSlot=i
            if best then
                local dest=allyDestination(core,best,ally.wx,i)
                local speed=A.get(ally.panel,43)*(t<ally.rally and 1.1 or 1)*M.slowFactor(core,ally,true)
                local step=math.max(0,t-(ally.last or t))*speed
                -- 主角冲过目标后，神将仍可回身追击。向前推进时保持原来的跟队下限。
                local floorX=best.rt.wx<position(core) and 0 or position(core)
                ally.wx=math.max(floorX,ally.wx+math.max(-step,math.min(step,dest-ally.wx)))
                if t+1e-8>=ally.next and math.abs(best.rt.wx-ally.wx)<=S.cfg.actions[1010].radius then
                    if x.spirit and x.spirit.flags[16360] and ally.role>10 and t>=(ally.controlAt or 0) then
                        local skill=S.byId[Rules[16360].params[ally.role-10]]
                        ally.controlAt=t+skill.cd/1000
                        M.impact(core,{s=skill,panel=Proc.ally(x,ally.panel,t),owner=ally,wave=core.wave,v=0,q=0},best)
                    end
                    local enemyAura=require("hero_pet_battle").opposingAura(core)
                    local sid,v,q,route,interval=F.allyAction(ally,t,enemyAura and enemyAura[105])
                    local aura=x.spirit and x.spirit.flags[1992080] and require("hero_rift_config").combat[1992081].mods[2][2] or 0
                    ally.next=t+interval/math.max(.01,M.slowFactor(core,ally,false)*(1+aura/10000))
                    -- 仅记录已出手的时间和方向。动画不参与索敌、随机或伤害。
                    ally.swingAt,ally.swingLeft=t,best.rt.wx<ally.wx
                    local effect=route.strikes[1][2]
                    local cast={s=S.byId[sid],panel=Proc.ally(x,ally.panel,t),owner=ally,wave=core.wave,v=v,q=q,route=route,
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
        if ally.alive and ally.target and core.time<ally.untilTime and d<gap then nearest,gap=ally,d end
    end
    if not nearest then return end
    local res=core:resolveHit({atk=m.atk*(1-(m.attackDown or 0)),crit=m.crit,acc=m.acc},nearest,core.layer,nil,
        {canCrit=true,trueHit=true,petTarget=true},core.rng,false)
    local source=enemy(m,core)
    if not D.hit(source,nearest.panel,{hitType="dodge"},x.random) then return {dodged=true} end
    local dmg=math.floor(D.incoming(source,Proc.ally(x,nearest.panel,core.time),res.dmg,res)
        *(core.time<(m.weaken or 0) and .75 or 1)*Enemy.damageRate(m,core.time))
    if m.riftDamage then dmg=math.floor(core.riftAffixes.scale(dmg,m.riftDamage,res)*(m.riftExtraDamage or 1)) end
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
    if not rt or motion.wave~=core.wave then x.motion=nil;x.leap,x.rush=0,0;return end
    local f=math.min(1,(t-motion.start)/motion.duration)
    rt.distance=motion.origin+motion.delta*f
    rt.actorOrigin=math.max(rt.actorOrigin or 0,rt.distance-rt.rules.heroScreenMax)
    if f>=1 then x.motion=nil end
end

local function leapDistance(core,origin,motion)
    local delta=motion.distance
    for _,m in ipairs(core.monsters) do
        if m.alive and m.rt and not m.rt.entering and m.rt.wx<=origin+motion.reach then delta=math.max(delta,m.rt.wx-origin) end
    end
    return math.min(motion.reach,math.max(0,delta)+motion.radius/2)
end

local function rushCenter(origin,motion,index)
    return origin+motion.distance*index*.2/(motion.travel/1000)
end

local function strikeCount(id,nodes)
    return nodes and #nodes or (id==1050 and 6 or (id==1070 or id==1150) and 3 or 1)
end

-- 发射和逐段结算共用半径及中心。踏云击发射时预估落点，结算时使用实际位置。
local function strikeArea(id,motion,row,index,origin,center,travel,landing)
    if travel then
        center=id==1070 and rushCenter(origin,motion,index) or landing
    elseif id==1100 then center=origin end
    return center,row and row[3] or motion.radius
end

-- 近身技在扣费、开冷却和抽动作之前检查可命中目标。使用动作表里的实际分段半径。
-- 擂台原地直接结算，普通远程御剑按原选敌规则。
canReach=function(core,id,tier)
    if not core.realtimePosition or (id~=1070 and id~=1080 and id~=1100) then return true end
    local motion,origin=S.cfg.actions[id],position(core)
    local landing=id==1080 and origin+leapDistance(core,origin,motion) or origin
    local routes=tier and R.cfg.routes[tier.rune*10+tier.grade].routes
    for j=1,routes and #routes or 1 do
        local nodes=routes and R.cfg.actions[routes[j][2]].strikes
        for i=1,strikeCount(id,nodes) do
            local center,radius=strikeArea(id,motion,nodes and nodes[i],i,origin,origin,id~=1100,landing)
            for _,m in ipairs(core.monsters) do
                if near(m,center,radius) and not m.rt.entering then return true end
            end
        end
    end
    return false
end

-- 每个敌人按本次动作的各段覆盖范围只入选一次，不按显示车道距离裁掉后排。
-- 没有直接攻击目标时只施法，不出剑。
function M.swordTargets(core,cast,target)
    local id=cast.s.id
    if id==1090 or id==1110 or id==1120 or id==1130 or id==1140 then return {} end
    local motion=S.cfg.actions[id]
    local nodes=cast.route and cast.route.strikes
    local origin=position(core)
    local travel=(id==1070 or id==1080) and core.realtimePosition
    local landing=travel and id==1080 and origin+leapDistance(core,origin,motion) or origin
    local targets,seen={},{}
    for index=1,strikeCount(id,nodes) do
        local center,radius=strikeArea(id,motion,nodes and nodes[index],index,origin,target.rt.wx,travel,landing)
        for _,m in ipairs(core.monsters) do
            if not seen[m] and near(m,center,radius) and not m.rt.entering then
                seen[m]=true
                if m==target then table.insert(targets,1,m) else targets[#targets+1]=m end
            end
        end
    end
    return targets
end

function M.impact(core,cast,target)
    if cast.done or cast.wave~=core.wave or not core.heroGear or (cast.owner.parent or cast.owner)~=core.heroGear.art then return end
    if cast.binding then
        M.sync(core)
        if cast.binding.removed then return end
        cast.owner.applied[cast.s.id]=cast.binding
    end
    cast.done=true
    local s,x,t,a=cast.s,cast.owner,core.time,cast.panel
    local id,v,q=s.id,cast.v,cast.q
    local special,max=q>=2,q==4
    cast.action={}
    cast.center=target.rt and target.rt.wx or 0
    local motion=S.cfg.actions[id]
    if x.spirit and not cast.echo then
        local usage=S.cfg.groups[s.slot].quality
        local flags=x.spirit.flags
        Rift.impact(core,x,cast,usage,target)
        if usage==2 and Proc.ready(x,16130,t,nil,a) then Attack.zone(core,x,a,161300) end
        local extra=Proc.extra(x,id,t)
        if extra then
            local side=S.byId[R.cfg.runes[extra].parent]
            local route=F.action(extra,4,x.random)
            M.impact(core,{s=side,owner=x,binding=cast.binding,panel=a,v=extra,q=4,wave=core.wave,route=route,echo=true},target)
        end
        if id==1040 then
            -- 多重施法沿用原始灵韵消耗和技能快照
            local initial=x.spirit.buffs[16031]
            local count=initial and initial.stop>t and initial.n or 0
            for i=1,Proc.copies(x,t) do
                later(x,cast,t+motion.duration*i/1000,function()
                    if not (x.spirit and x.spirit.flags[16030]) then return end
                    local copyTarget=target
                    if not target.alive then
                        for _,m in ipairs(core.monsters)do if m.alive then copyTarget=m;break end end
                    end
                    if copyTarget.alive then
                        local stacks=Proc.repeatCast(x,core.time)
                        local panel=Proc.delta(a,47,Rules[16031].mods[1][2]*(stacks-count))
                        M.impact(core,{s=s,owner=x,binding=cast.binding,panel=panel,v=v,q=q,wave=cast.wave,echo=true,route=cast.route},copyTarget)
                    end
                end)
            end
        end
        if flags[16440] or flags[16470] then
            later(x,cast,t+motion.duration/1000,function()
                Proc.finish(core,x,id,usage,require("hero_gear_battle").panel(core))
            end)
        end
    end
    if x.spirit and (x.spirit.flags[16390] or x.spirit.flags[18670]) then
        later(x,cast,t+motion.duration/1000,function()
            Spirit.finish(x,id,S.cfg.groups[s.slot].quality,core.time)
        end)
    end
    local origin=x.parent and x.wx or position(core)
    if not x.parent and (id==1070 or id==1080) then
        -- 防护只随实际动作开启一次。位移、落地伤害和免伤共用同一速度。
        local duration=motion.travel/1000/(cast.speed or 1)
        if id==1080 then x.leap=t+duration else x.rush=t+duration end
        if core.realtimePosition then
            local delta=id==1080 and leapDistance(core,origin,motion) or motion.distance
            x.motion={start=t,origin=origin,delta=delta,wave=core.wave,duration=duration}
        end
    end
    if not x.parent and core.realtimePosition and (id==1050 or id==1070 or id==1080) then
        core:emit("onHeroMotion",cast,target)
    end
    if not x.parent and (id==1090 or id==1110 or id==1120 or id==1140) then
        core:emit("onCombatEffect",id,core.player)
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
        local pet=core.heroGear.petUnit
        if pet and pet.alive then pet.rallyTo,pet.rallyHeal=x.rally,x.hitHeal end
        if x.hitHeal then
            for _,m in ipairs(core.monsters) do if near(m,origin,motion.radius) then vuln(m,t,max and 20 or 10) end end
        elseif v==1112 and special then
            x.stunResist=x.rally
            x.slowResist=x.rally
            if max then x.moveUntil=t+4 end
        end
        for _,unit in ipairs(x.allies or {}) do
            if unit.alive and t<unit.untilTime then
                unit.rally,unit.hitHeal=x.rally,x.hitHeal
                unit.slowResist=x.slowResist
            end
        end
    elseif id==1120 then
        x.restore=t+8
        local pet=core.heroGear.petUnit
        if pet and pet.alive then pet.restoreTo=x.restore end
        x.refund=v==1121 and special and (max and .4 or .2) or 0
        if v==1122 and special then
            for _,m in ipairs(core.monsters) do
                if near(m,origin,motion.radius) then Enemy.apply(m,t,max and 112240 or 112210) end
            end
        end
        for _,unit in ipairs(x.allies or {}) do
            if unit.alive and t<unit.untilTime then unit.restore=x.restore end
        end
    elseif id==1140 then
        x.rage=t+(v==1143 and max and 18 or 12)
        Spirit.rage(x,t)
        x.rageRune,x.rageMax,x.surge=special and v or 0,max,0
    elseif id==1130 then
        summon(core,x,s,a,special and v or 0,max,false,target)
        if max and v==1133 then core:emit("onCombatEffect","pagoda",core.player) end
    else
        if id==1020 and not x.parent then
            local strong=v==1022 and special
            x.windCount=math.min(strong and (max and 8 or 7) or 5,(t<x.wind and x.windCount or 0)+1)
            x.windRate=strong and max and .05 or .04
            x.wind=t+12
        elseif v==1081 and special then
            later(x,cast,t+.98,function()
                x.blockTo=core.time+3;x.blockRate=max and .30 or .15;x.blockPower=max and 2 or .5
                immunity(x,cast.binding or cast,x.blockTo)
            end)
        elseif v==1053 and special then x.spin=t+2.4 end
        -- 飞剑首次接触作为首段时刻，保留动作内各段间隔和位移起落时间。
        local route=cast.route
        local nodes=route and route.strikes
        local count=strikeCount(id,nodes)
        local function pulse(index)
            local row=nodes and nodes[index]
            local eid=row and row[2]
            local scale=eid and R.cfg.damage[eid].scale or s.ratios[1]/(id==1050 and 6 or 1)
            local travel=not x.parent and (id==1070 or id==1080) and core.realtimePosition
            local center,radius=strikeArea(id,motion,row,index,origin,cast.center,travel,position(core))
            local shown=false
            if (travel and id==1080) or (id==1100 and not x.parent) then
                core:emit("onCombatEffect",id,core.player,index)
                shown=true
            end
            for _,m in ipairs(core.monsters) do
                if near(m,center,radius) and strike(core,x,cast,m,scale,eid) then
                    -- 传奇神将只在本次出手首次命中时播放专属效果，后排和后续段沿用剑星。
                    if x.parent and not shown and not cast.generalHit and (x.role==11 or x.role==12) then
                        cast.generalHit=true
                        local key=x.role==12 and "thunderbolt" or x.swingLeft and "cleave_left" or "cleave"
                        core:emit("onCombatEffect",key,m,index)
                    else
                        core:emit("onCombatEffect",id,m,index,shown or x.parent~=nil)
                    end
                    shown=true
                    if id==1100 then stun(core,x,a,m,1+(v==1101 and special and (max and 1 or .5) or 0)) end
                    if id==1070 and m.rt and m.tier~="boss" and not core.arena
                        and (not m.riftAffix or m.riftAffix.control(m,core.time,"push")) then
                        m.rt.wx=m.rt.wx+Timing.pushDistance(m.heroPanel,math.max(115,center+radius-m.rt.wx))
                    end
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
            if delay==0 then pulse(i) else later(x,cast,t+delay/(cast.speed or 1),function()pulse(i)end) end
        end
    end
end
local function endShield(core,x,t)
    if x.guard==0 or t<x.guard and x.barrier>0 then return end
    x.guard,x.barrier=0,0
    Attack.broken(core,x)
    if x.renew>0 and F.check(x.renew==1 and 109141 or 109111,S.byId[1090],require("hero_gear_battle").panel(core),x.random) then
        x.guard=t+6;x.renew=0
        x.barrier=shield(core,x,require("hero_gear_battle").panel(core),x.guardRate)
    elseif x.afterGuard>0 then x.reduction=t+6 end
end

local function regen(core,x)
    local p=core.player
    if p.hp<=0 or p.hp>=p.maxHp then return end
    local now=math.floor(core.time*1000+.5)
    if now<(p.nextRegen or 1000) then return end
    local a=require("hero_gear_battle").panel(core)
    local f=x and x.spirit and x.spirit.flags
    if f and (f[16020] or f[16470] or f[1016110] or A.get(a,104)>0) then
        a=Spirit.panel(core,x,a)
    end
    local amount=H.regenAmount(p,now,a)
    if amount>0 then core:healPlayer(amount) end
end

function M.tick(core)
    local x=M.sync(core)
    if not core.player or core.player.hp<=0 then return end
    if not x then
        if core.heroGear and core.heroGear.main then regen(core) end
        return
    end
    if x.pass[1004] or x.pass[1008] then conditions(core,x,require("hero_gear_battle").panel(core)) end
    local t=core.time
    Spirit.tick(core,x,energy)
    if x.spirit then Proc.tick(core,x,require("hero_gear_battle").panel(core),Attack.broken) end
    if x.riftHp or x.spirit and x.spirit.season then Rift.tick(core,x,require("hero_gear_battle").panel(core),Attack.broken) end
    if core.player.hp<=0 then return end
    regen(core,x)
    move(core,x,t)
    endShield(core,x,t)
    if #x.queue>0 then
        local i=1
        while i<=#x.queue do
            local row=x.queue[i]
            local unit=row.cast.owner
            if row.cast.wave~=core.wave or (row.cast.binding and row.cast.binding.removed)
                or (unit and unit.parent and (not unit.alive or t>=unit.untilTime)) then table.remove(x.queue,i)
            elseif row.at<=t+1e-8 then table.remove(x.queue,i);row.cb()
            else i=i+1 end
        end
    end
    if x.regenTick and x.regenTick<=x.regen and t>=x.regenTick and t<x.regen+1 then
        x.regenTick=x.regenTick+1
        core:healPlayer(H.treatment(require("hero_gear_battle").panel(core),core.player.maxHp*x.regenRate))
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
                if dmg>0 then
                    dmg=Rift.marks.tickDamage(core,x,m,dmg)
                    core:applyDamage(m,dmg,"创伤",true,nil,v.critical,{kind="HurtDot"})
                end
                return m.alive
            end)
            if pool.times>=pool.total then m.heroWound=nil end
        end
    end
    if x.allies then updateAllies(core,x,t) end
end

-- 擂台的命中判定在攻击方，普通战斗在受击方。两条路径只派发一次闪避。
local function dodgeEffects(core,x,a)
    Spirit.dodge(core,x,a)
    Rift.evade(core,x,core.time,false,a)
    Attack.knives(core,x,a,"dodge")
end
function M.onDodge(core)
    local x=M.sync(core)
    if x and x.spirit and core.player.hp>0 then
        dodgeEffects(core,x,Spirit.panel(core,x,require("hero_gear_battle").panel(core)))
    end
end

function M.receive(core,m,dmg,ctx)
    local x=M.sync(core)
    if not m or dmg<=0 then return dmg end
    if m.riftDamage then
        if core.time+1e-7<(core.riftProtectTo or 0) then return 0 end
        dmg=core.riftAffixes.scale(dmg,m.riftDamage,ctx)*(m.riftExtraDamage or 1)
    end
    if not x then
        -- 无神通记录时，resolveHit 已判命中、基础防御与暴击，仅补最终倍率。
        if not core.heroGear or not core.heroGear.main then return dmg end
        local panel=require("hero_gear_battle").panel(core)
        local attacker=enemy(m,core)
        return math.floor(dmg*D.finalMultiplier(attacker,panel)*D.basicMultiplier(attacker,panel,ctx and ctx.basicTid))
    end
    local t,p=core.time,core.player
    if t<x.leap then return 0 end
    if t<(p.petGuardTo or 0) then dmg=dmg*(1-p.petGuard) end
    if p.petShield and p.petShield.guard and t<p.petShield.expiresAt then dmg=dmg*(1-p.petShield.guard) end
    if p.petProtection then dmg=require("hero_pet_actions").absorb(p,t,dmg) end
    if t<x.rush then dmg=dmg*.2 end
    if t<x.rage then dmg=dmg*(x.rageRune==1143 and .75 or .85) end
    if t<(m.weaken or 0) then dmg=dmg*.75 end
    dmg=dmg*Enemy.damageRate(m,t)
    if t<x.reduction then dmg=dmg*(1-x.afterGuard) end
    if t<x.protect then dmg=dmg*.5 end
    local a=Spirit.panel(core,x,require("hero_gear_battle").panel(core))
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
        dodgeEffects(core,x,a)
        if ctx then ctx.dodged=true end
        return 0
    end
    if ctx and not ctx.resolved and ctx.kind=="HurtSkill" and m.heroPanel and A.get(source,50)>0
        and x.random()*10000<=A.get(source,49)-A.get(a,130) then
        ctx.additionalBase=dmg
    end
    if (m.shoutTo or 0)>t and ctx and ctx.crit then
        local rate=ctx.critMultiplier or A.get(source,70)/10000
        if rate>0 then dmg=dmg*math.max(0,rate+Rules[18612].mods[2][2]/10000)/rate end
    end
    if not (ctx and ctx.resolved) then dmg=D.incoming(source,a,dmg,ctx) end
    if not (ctx and ctx.resolved) and A.get(a,158)>0 and x.random(0,10000)<A.get(a,158) then
        dmg=math.floor(dmg*5000/(5000+A.get(a,159))+.5)
    end
    if x.spirit then Attack.receive(core,x,m,ctx,a) end
    if t<x.blockTo then rate=rate+x.blockRate;boost=boost+x.blockPower end
    if t<x.guard then rate=rate+.05;boost=boost+.20 end
    local resolved=ctx and ctx.resolved
    if resolved and ctx.blocked or not resolved and rate>0 and x.random()<rate then
        if not resolved then dmg=math.max(0,dmg-A.get(a,5)*2*boost) end
        if x.spirit then Proc.block(core,x,a);Attack.knives(core,x,a,"block") end
        Rift.evade(core,x,t,true,a)
    end
    if x.spirit then dmg=Proc.absorb(core,x,Rift.receive(core,x,dmg,a,ctx,m),Attack.broken) end
    if t<x.spin then a=overlay(a,{[74]=2000,[75]=3000});energy(x,a,3) end
    local flame=x.runes[1050]
    if flame and flame.rune==1052 and flame.grade==4 and F.check(10521,S.byId[1050],a,x.random) then
        local fire={s=S.byId[1050],binding=sourceFor(x,1050),panel=a,wave=core.wave}
        tornado(core,x,fire,m)
    end
    if t<x.ward and x.critShield>0 then
        local n=math.min(x.critShield,dmg)
        x.critShield,dmg=x.critShield-n,dmg-n
        if x.critShield==0 then Attack.broken(core,x) end
    end
    if x.extraBarrier>0 then
        local n=math.min(x.extraBarrier,dmg)
        x.extraBarrier,dmg=x.extraBarrier-n,dmg-n
        if x.extraBarrier==0 then Attack.broken(core,x) end
    end
    if t<x.guard and x.barrier>0 then
        local absorbed=math.min(dmg,x.barrier)
        dmg,x.barrier=dmg-absorbed,x.barrier-absorbed
        endShield(core,x,t)
    end
    if x.pass[1005] and x.random()<x.pass[1005] then
        local before=x.energy
        x.energy=math.min(A.get(a,94),x.energy+(core.towerFx and core.towerFx.sealed and 2.5 or 5))
        if x.energy>before then core:emit("onCombatEffect","restore",core.player) end
    end
    if not (ctx and ctx.resolved) and m.alive and A.get(a,74)>0 then
        local hit=D.thorns(a,source,{},x.random)
        if hit and hit.main<0 then
            core:applyDamage(m,-hit.main,"荆棘",true,nil,nil,(core.riftBalance or core.invasion) and {kind="HurtCa"} or nil)
            Rift.thorns(x,m,t)
            if m.alive and Proc.ready(x,16450,t) then vuln(m,t,1) end
        end
    end
    return Spirit.guard(core,x,math.floor(dmg))
end
return M
