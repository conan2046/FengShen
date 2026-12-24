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
    return {bar=bar,panel={values=panel.values,scopes=panel.scopes},power=Power.calculate(panel),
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
    return {power=snapshot.power,aid=snapshot.aid,bar=mapKeys(snapshot.bar,tostring),panel={
        values=mapKeys(snapshot.panel.values,tostring),scopes=mapKeys(snapshot.panel.scopes,tostring)}}
end
local function unit(snapshot,camp)
    local aid=snapshot.aid or {}
    if snapshot.bar["1"] then
        snapshot={power=snapshot.power,bar=mapKeys(snapshot.bar,tonumber),panel={
            values=mapKeys(snapshot.panel.values,tonumber),scopes=mapKeys(snapshot.panel.scopes,tonumber)}}
    end
    local u=Health.new(snapshot.panel)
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
        v.panel={values=setmetatable({[6]=v.maxHp},{__index=v.panel.values}),scopes=v.panel.scopes}
        v.hp=math.min(v.hp,v.maxHp)
        ev.maxHp=v.maxHp
    end
    revive(v,ev)
    ev.remaining=v.hp
    events[#events+1]=ev
end
local function strike(u,v,t,rng,events)
    local s=cast(u,t)
    local ev={time=t,side=u.camp,skill=s.id,damage=0}
    events[#events+1]=ev
    if s.id==1090 then
        u.shields={Health.shield(u.panel,u.maxHp,3000,0,0,0)}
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
    for i=1,hits do
        if Damage.hit(u.panel,v.panel,c,rng) then
            c.critical=Damage.crit(u.panel,v.panel,c,rng)
            local hit=Damage.direct(u.panel,v.panel,c,rng)
            local result=Health.apply(v,hit,t)
            Health.vamp(u,v,result,rng)
            ev.damage=ev.damage+result.lost
            revive(v,ev)
            if v.hp<=0 then break end
        end
    end
    ev.remaining=v.hp
end

-- 对局内的随机数只取自输入种子。先手随机，同帧其后交替，超时看生命占比。
function M.run(left,right,seed)
    local stream=Random(seed)
    local function rng(lo,hi)
        if lo then return lo+stream:nextInt(hi-lo+1) end
        return stream:nextInt(0xffffffff)/0xffffffff
    end
    local a,b=unit(left,1),unit(right,2)
    local events,first,limit,t={},stream:nextInt(2)==0,rule.seconds*1000,0
    while a.hp>0 and b.hp>0 do
        t=math.min(a.nextAt,b.nextAt,a.aidAt,b.aidAt,limit)
        if t>=limit then break end
        for _,u in ipairs({a,b}) do
            if u.guard>0 and t>=u.guard then u.shields={};u.guard=0 end
            Health.regen(u,t)
        end
        local x,y=a,b
        if a.nextAt==t and b.nextAt==t then
            if not first then x,y=b,a end
            first=not first
        elseif a.nextAt>b.nextAt then x,y=b,a end
        if x.aidAt==t then assist(x,y,t,rng,events) end
        if y.hp>0 and y.aidAt==t then assist(y,x,t,rng,events) end
        if x.hp>0 and y.hp>0 and x.nextAt==t then strike(x,y,t,rng,events) end
        if x.hp>0 and y.hp>0 and y.nextAt==t then strike(y,x,t,rng,events) end
    end
    return {won=a.hp>0 and (b.hp<=0 or a.hp/a.maxHp>b.hp/b.maxHp),
        elapsed=t,attackerHp=a.hp,defenderHp=b.hp,events=events}
end
return M
