-- 器灵追加伤害走正式伤害公式和扣血入口，不再次产生同类被动。
local C=require("hero_spirit_proc_config")
local P=require("hero_spirit_proc")
local D=require("hero_damage")
local B=require("hero_bleed")
local A=require("hero_attributes")
local S=require("hero_spirit_battle")
local Mastery=require("hero_spirit_mastery")
local M={}
local function pos(core)
    return core.realtimePosition and core.realtimePosition.distance or 0
end
local function near(m,center,r)
    return m.alive and m.rt and math.abs(m.rt.wx-center)<=r
end
local function wait(core,x,k,delay,cb)
    local wave=core.wave
    x.queue[#x.queue+1]={cast={wave=wave,owner=x},at=core.time+delay,cb=function()
        if core.wave==wave and x.spirit and x.spirit.flags[k] then cb() end
    end}
end
M.wait=wait
local function damage(core,x,m,a,n,element,label,usage)
    if not m.alive then return end
    local b=M.enemy(m,core)
    local c={kind="HurtSkill",element=element or "Phy",scale={n},level=1,critType="critSkillDef"}
    b=P.vulnerable(b,m,core.time,c)
    if x.spirit and x.spirit.season then c.hurtAdd=require("hero_rift_battle").outgoing(x,m,core.time,a) end
    c.usage=usage
    c.critical=usage==2 or D.crit(a,b,c,x.random)
    if core.riftAffixes and core.riftAffixes.block(m,c,core) then return end
    if core.riftBalance then c.season=core.riftBalance.outgoing end
    if core.arena then D.arena(c,core.player,m) end
    Mastery.before(x,m,a,c)
    local r=D.direct(P.target(x,m,core.time,a),b,c,x.random)
    if core.arena then c.blocked=r.blocked end
    core:applyDamage(m,r.totalHurt,label,true,nil,c.critical,c)
    Mastery.after(core,x,m,a,c)
end
M.damage=damage
local function burst(core,x,m)
    if not (m.alive and m.heroWound) then return end
    local pool=m.heroWound
    B.run(pool,(core.time-m.woundAt)*1000,M.enemy(m,core),{},x.random,function(v)
        local n=math.max(0,-v.main-v.additional)
        if n>0 then core:applyDamage(m,n,"喷涌",true,nil,nil,core.riftBalance and {kind="HurtDot"} or nil) end
        return m.alive
    end,{owner=core.player,scale=C[16000].params[1],clear=false})
end
function M.zone(core,x,a,id)
    local z=C[id]
    local owner=id//10
    local center=pos(core)
    for i=1,z.times do
        wait(core,x,owner,z.period*i/1000,function()
            for _,m in ipairs(core.monsters)do
                if near(m,center,z.radius) then
                    if id==162700 then
                        local c={level=1,kind="HurtSkill",element="Phy"}
                        if x.spirit.flags[16140] then c.bleedHaste=math.max(0,A.get(a,42)) end
                        require("hero_rift_battle").wound(core,x,m,core.player,a,M.enemy(m,core),16271,c)
                        M.vuln(m,core.time,1)
                    elseif id==186100 then
                        m.shoutTo=core.time+C[18612].duration/1000
                        if not core.arena and (m.immune or 0)<=core.time and (not m.riftAffix or m.riftAffix.control(m,core.time,"push")) then
                            m.rt.wx=m.rt.wx+require("hero_timing").pushDistance(m.heroPanel,z.radius)
                        end
                    elseif id==186200 then
                        damage(core,x,m,a,C[18620].params[2],"Phy","斗志昂扬")
                        require("hero_skill_battle").stun(core,x,a,m,C[18622].duration/1000)
                    elseif id==161300 and m.rt.wx>=center then
                        damage(core,x,m,a,C[16130].params[1],"Phy","远古之灵")
                    elseif id==163500 then damage(core,x,m,a,C[16350].params[1],"Ele","碎盾") end
                end
            end
        end)
    end
end
local function panel(core,x)
    return S.panel(core,x,require("hero_gear_battle").panel(core))
end
function M.broken(core,x)
    if x.spirit and x.spirit.flags[16350] then M.zone(core,x,panel(core,x),163500) end
end
-- 侧视战场以左右两向投射，沿途穿透。共享最大射程。
function M.knives(core,x,a,channel)
    if not P.ready(x,16230,core.time,channel,a) then return end
    local r=C[16230].params
    local center=pos(core)
    for _,m in ipairs(core.monsters)do
        if near(m,center,r[2]) then
            for i=1,r[3] do damage(core,x,m,a,r[1],"Phy","飞刃") end
        end
    end
end
function M.hit(core,x,m,a,id,u,critical)
    local s,t=x.spirit,core.time
    P.hit(x,t,id,u,critical)
    if P.ready(x,16270,t,nil,a) then M.zone(core,x,a,162700) end
    if P.ready(x,16180,t,nil,a) then
        local r=C[16180].params
        local center=pos(core)
        for _,v in ipairs(core.monsters)do
            if near(v,center,r[2]) and v.rt.wx>=center then damage(core,x,v,a,r[1],"Phy","旋风") end
        end
    end
    if not m.alive then return end
    if P.boost(x,t,u) then damage(core,x,m,a,C[18600].params[3],"Phy","斗志迸发") end
    if id==1060 and s.flags[16000] then
        m.spiritWound=math.min(C[16001].stacks,((m.spiritWoundTo or 0)>t and m.spiritWound or 0)+1)
        m.spiritWoundTo=t+C[16001].duration/1000
        if P.ready(x,16000,t) then burst(core,x,m) end
    end
    if P.slowed(m,t) and t>=(m.spiritFrostTo or 0) and P.ready(x,16290,t) then
        m.spiritFrostTo=t+C[16291].duration/1000
        damage(core,x,m,a,C[16290].params[1],"EleIce","冻伤")
        require("hero_skill_battle").stun(core,x,a,m,C[16290].params[2]/1000)
    end
end
function M.receive(core,x,m,ctx,a)
    P.received(core,x,m,ctx,a)
    if P.ready(x,16480,core.time) then burst(core,x,m) end
end
return M
