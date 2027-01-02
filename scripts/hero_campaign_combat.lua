-- 新主线房间的敌方实体。外观 tid 和掉落标记归封神波次，属性和命中效果按原 role 解析。
local cfg=require("hero_campaign_combat_config")
local stage=require("hero_config_pages")(cfg.pages)
local A=require("hero_attributes")
local X=require("hero_math")
local D=require("hero_damage")
local timing=require("hero_timing")
local M={stage=stage}
local player=cfg.roles[require("hero_stats_config").professions[2]]

local function choose(list,rng,field)
    if #list==1 then return list[1] end
    local n=0
    for _,v in ipairs(list) do n=n+v[field] end
    local r=rng:nextInt(n)
    for _,v in ipairs(list) do
        r=r-v[field]
        if r<0 then return v end
    end
end

-- 封神即时制扩编后的开局，分别按原房间攻击、生命的百分比修正。
-- 1-2 可能尚无掉装，1-4 开始有密集精英，2-3 起普通房连续四批，首通后才可领首宠。
local opening={
    {85,100},{65,85},{72,82},{60,68},{60,68},  -- 1-1 至 1-5
    {60,68},{60,68},{52,58},{65,72},{80,86},  -- 2-1 至 2-5
    {80,86},{78,82},{70,76},{76,82},         -- 3-1 至 3-4，保留 3-4 的挑战
    {82,87},{88,92},{94,96},                 -- 3-8 恢复表值
}
-- 首领基础生命倍率由 2-5 的 20000 连升至 30000、40000、50000。
local bosses={[8]={42,48},[11]={78,82},[12]={66,70},[13]={84,82}}
local function roomRow(core,plan)
    local rooms=plan.combat
    local row=rooms[plan.bossRoom and #rooms or core.wave]
    local scale=opening[core.layer]
    if not scale then return row end
    if plan.bossRoom then
        if core.layer>=14 then return row end
        scale=bosses[core.layer] or scale
    end
    -- 配置分页和重复挑战共用原行，不能把修正写回表内。
    local adjusted={table.unpack(row)}
    adjusted[1]=(row[1]*scale[1]+50)//100
    adjusted[3]=(row[3]*scale[2]+50)//100
    return adjusted
end

-- 预热和正式生成共用同一房间种子，不消费战斗、装备的随机序列。
function M.formation(core,wave,tier)
    local plan=core.heroGear.plan
    local row=plan.combat[plan.bossRoom and #plan.combat or wave]
    local pool=row[plan.bossRoom and 7 or tier=="elite" and 6 or 5]
    if #pool==0 then pool=#row[5]>0 and row[5] or row[6] end
    local rng=require("hero_random")(((core.seed or 1)+wave+core.layer*101)%0xffffffff+1)
    local ids=choose(pool,rng,1)[2]
    local group=ids[rng:nextInt(#ids)+1]
    local roles,positions={},{}
    for _,entry in ipairs(cfg.groups[group].spawns) do
        local count=entry[1]+rng:nextInt(entry[2]-entry[1]+1)
        for i=1,count do
            roles[#roles+1]=choose(entry[3],rng,2)[1]
            if entry[4] then positions[#roles]={point=entry[4],fraction=(i-1)/count} end
        end
    end
    return roles,group,positions
end

function M.room(core)
    local h=core.heroGear
    local row=roomRow(core,h.plan)
    local roles,group,positions=M.formation(core,core.wave,core.waveType)
    h.combatRoom={row=row,group=group,roles=roles,positions=positions,panels={},deadline=row[4]>0 and core.time+row[4] or nil}
end

function M.profile(row,id)
    local levels,adds,buffs={},{},{}
    for i=1,3 do levels[i]={type=i+3,scale=row[i]-10000.0} end
    for _,a in ipairs(row[8]) do adds[#adds+1]={type=a[1],up=a[2],arg=a[3]} end
    local role=cfg.roles[id]
    local profile={role=role}
    for _,cond in ipairs(row[9]) do
        if cond[2]==role.type then
            for _,pid in ipairs(cond[4]) do
                local spec=cfg.passives[pid]
                if spec.protection[1]>0 then profile.protection=spec.protection end
                if spec.state[1]==1 then profile.body=true end
                if #spec.triggers>0 then profile.trigger=spec.triggers[1] end
                for _,a in ipairs(spec.attrs) do
                    buffs[#buffs+1]={type=a[1],up=X.pow(a[2],1),scale=X.pow(a[3],1),arg=a[5]}
                end
            end
        end
    end
    profile.panel=A.role(id,{level=levels,global=adds,link=buffs})
    return profile
end

function M.populate(core,monsters,first)
    local room=core.heroGear.combatRoom
    for i=first or 1,#monsters do
        local m=monsters[i]
        local id=room.roles[(i-1)%#room.roles+1]
        room.panels[id]=room.panels[id] or M.profile(room.row,id)
        local p=room.panels[id]
        local a=p.panel
        m.campaign,m.heroPanel=p,a
        m.hp,m.maxHp,m.atk,m.def=A.get(a,6),A.get(a,6),A.get(a,4),A.get(a,5)
        m.spd,m.acc,m.crit,m.evasion=A.get(a,43),A.get(a,7),A.get(a,68),A.get(a,8)
        m.counter,m.combo,m.lifesteal,m.controlResist,m.effectHit=0,0,0,0,0
        local basic=assert(cfg.skills[p.role.skills[1]])
        m.ranged=basic.reach>=400
        m.nextHits,m.ready={},{}
        for k,sid in ipairs(p.role.skills) do
            m.ready[k]=core.time+cfg.skills[sid].start/1000
        end
        if p.trigger and p.trigger[1]==1 then m.triggerAt=core.time+p.trigger[6]/1000 end
    end
end

function M.limitDamage(m,damage,t)
    if m.campaign.guard then return m.campaign.guard.absorb(m,damage,t) end
    local hp=m.campaign.protection
    if not hp then return damage end
    local log=m.hpWindow or {}
    m.hpWindow=log
    local used=0
    for i=#log,1,-1 do
        if log[i][1]<=t-hp[1]/1000+1e-8 then table.remove(log,i)
        else used=used+log[i][2] end
    end
    local actual=math.min(damage,math.max(0,X.round(m.maxHp*hp[2]/10000-used)))
    if actual>0 then log[#log+1]={t,actual} end
    return actual
end

-- g.ai.role.skill.release 只为配置了 hitBack 的命中创建位移。
function M.push(core,target,source,eid,override)
    local fx=override or cfg.effects[eid]
    if not fx or fx.hitBack[1]==0 or target.hp<=0 then return end
    local toHero=target.__isPlayer
    local p=toHero and source and source.campaign or target.campaign
    if not p or not toHero and (p.body or p.role.ignore~=0 or (target.immune or 0)>core.time) then return end
    local a=toHero and require("hero_gear_battle").panel(core) or target.heroPanel
    local weight=toHero and player.mass or p.role.mass
    local other=toHero and p.role.mass or player.mass
    local v=fx.hitBack
    local idx=v[1]>=9 and 4 or 6
    local lo,hi=v[idx+1],v[idx+2]
    local d=hi and X.round(lo+core.rng:float()*(hi-lo)) or lo
    if weight>other then d=d*math.max(cfg.rules[1].minMassPercent/100,other/weight) end
    if v[idx-1]==1 then d=-d end
    if v[idx]<0 then d=-d end
    target.campaignPush={left=timing.pushDistance(a,d),speed=math.abs(v[idx])}
end

function M.move(rt,m,dt)
    local v=m.campaignPush
    if not v then return end
    local d=math.min(math.abs(v.left),dt*v.speed)*(v.left<0 and -1 or 1)
    if m.__isPlayer then
        rt.distance=math.max(0,(rt.actorOrigin or rt.distance)+rt.rules.heroScreenMin,rt.distance-d)
    else
        m.rt.wx=math.max(rt.distance,m.rt.wx+d)
    end
    v.left=v.left-d
    if math.abs(v.left)<1e-6 then m.campaignPush=nil end
    return true
end

function M.setup(m)
    local rt=m.rt
    local skill=(m.campaign.skills or cfg.skills)[m.campaign.role.skills[1]]
    rt.atkCd=skill.cd/1000
    rt.atkTimer=m.campaign.guard and 0 or skill.start/1000
    rt.walkSpeed=m.spd
    rt.skill,rt.skillTimer=nil,nil
    rt.reach=skill.reach
end

local elements={[4]="EleFire",[5]="EleIce",[6]="EleThunder"}
local function impact(core,m,id,eid,override,layers)
    local fx=override or cfg.effects[eid]
    if not fx then return end
    local art=require("hero_skill_battle")
    local a=art.enemy(m,core)
    local b=require("hero_gear_battle").panel(core)
    if core.heroGear.art then b=art.defensePanel(core,b) end
    local function random(l,h)
        local f=core.rng:float()
        if l then return l+math.floor(f*(h-l+1)) end
        return f
    end
    for _,v in ipairs(fx.damages) do
        if core.player.hp<=0 or not m.alive and not (override and v[1]==5) then return end
        local c={kind=v[1]==5 and "HurtDot" or "HurtSkill",skill=id,level=1,scale=v[2],
            element=elements[v[3]] or "Phy",critType="critDef",hitType="dodge",effectId=eid,resolved=true,trueHit=true}
        if override then
            if v[3]==3 then c.element="Ele" end
            c.hitType=v[4]==1 and "sure" or "dodge"
            c.critType=v[5]==0 and "no" or "critSkillDef"
            c.guardEffect=fx
            c.season=m.riftDamage
            c.layers,c.multLayer=layers,layers and layers>1
        end
        if not D.hit(a,b,c,random) then
            core:emit("onUnitDodge",core.player)
            art.onDodge(core)
            return
        end
        c.critical=(override~=nil or v[1]~=5) and D.crit(a,b,c,random)
        local result=(override and v[1]==5 and D.dot or D.direct)(a,b,c,random)
        c.blocked,c.crit=result.blocked,c.critical
        local damage=art.receive(core,m,result.totalHurt*(1-(m.attackDown or 0)),c)
        if not c.dodged then
            core:applyDamage(core.player,damage,m.name,false,m,c.critical,c)
            core:emit("onAttackImpact",m,core.player,c.critical)
        elseif override then return false end
    end
    return true
end
M.impact=impact

function M.tick(core,m)
    if m.triggerAt and core.time>=m.triggerAt then
        local z=m.campaign.trigger
        m.triggerAt=m.triggerAt+z[6]/1000
        for _,id in ipairs(z[3]) do impact(core,m,id,id) end
    end
    while m.nextHits[1] and m.nextHits[1][1]<=core.time and m.alive and core.player.hp>0 do
        local hit=table.remove(m.nextHits,1)
        if m.campaign.guard then m.campaign.guard.hit(core,m,hit[2],hit[3])
        else impact(core,m,hit[2],hit[3]) end
    end
end

function M.cast(core,m)
    local t=core.time
    if core.player.hp<=0 or (m.busy or 0)>t then return end
    local ids=m.campaign.role.skills
    local guard=m.campaign.guard
    for i=#ids,1,-1 do
        local sid=ids[i]
        local skill=(m.campaign.skills or cfg.skills)[sid]
        if m.ready[i]<=t and #skill.frames>0 and (not guard or guard.inRange(core,m,skill)) then
            local frame=skill.frames[1]
            if guard then frame=choose(skill.frames,core.riftRandom,1)
            elseif #skill.frames>1 then
                local r=core.rng:float()*100
                for _,v in ipairs(skill.frames) do
                    r=r-v[1]
                    if r<=0 then frame=v;break end
                end
            end
            if #frame[3]>0 or guard then
                local rate
                if guard then
                    rate=math.max(.1,timing.castStep(m.heroPanel,skill,1000)/1000)
                    m.ready[i]=t+timing.cooldown(m.heroPanel,skill)/1000
                else
                    rate=math.max(.1,1+A.get(m.heroPanel,42)/10000)
                    m.ready[i]=t+skill.cd/(1000*math.max(.1,1+A.get(m.heroPanel,44)/10000))
                end
                m.busy=t+frame[2]/(1000*rate)
                m.rt.atkTimer=math.max(0,math.min(table.unpack(m.ready))-t,m.busy-t)
                if i>1 then core:emit("onBossSkill",m,{skill=sid}) end
                core:emit("onUnitAttackStart",m)
                if not require("hero_skill_battle").intercept(core,m) then
                    if guard then guard.motion(core,m,frame[4],rate) end
                    for _,hit in ipairs(frame[3]) do
                        m.nextHits[#m.nextHits+1]={t+hit[1]/(1000*rate),sid,hit[2]}
                    end
                    table.sort(m.nextHits,function(x,y) return x[1]<y[1] end)
                end
                return
            end
        end
    end
end
return M
