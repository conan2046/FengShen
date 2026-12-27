-- S1 器灵。只在装配变化时同步标记，计时和伤害记录不进入存档。
local cfg=require("hero_rift_config")
local C,E=cfg.combat,cfg.effects
local A,H,P=require("hero_attributes"),require("hero_health"),require("hero_spirit_proc")
local M={}
local Mastery=require("hero_spirit_mastery")
local function has(x) return x.spirit and x.spirit.season end
-- 生命上限变化仅作用于当前角色实体，保留其他系统对上限的变化。
local function maxHealth(core,x,s,t,a)
    local p=core.player
    local rate=Mastery.health(s,a,t)
    for _,id in ipairs({1011451,1016113})do
        local b=s and s.buffs[id]
        if b and b.stop>t then rate=rate+C[id].mods[1][2]*b.n end
    end
    if not x.riftHp and rate==0 then return end
    local base=p.maxHp-(x.riftHp or 0)
    x.riftHp=rate>0 and math.floor(base*rate/10000) or nil
    p.maxHp=base+(x.riftHp or 0)
    p.hp=math.min(p.hp,p.maxHp)
end
local function active(s,id,t)
    local b=s.buffs[id]
    return b and b.stop>t and b.n or 0
end
local function mark(s,id,t,n)
    local r=C[id]
    s.buffs[id]={n=math.min(r.stacks,active(s,id,t)+(n or 1)),stop=r.ms==0 and math.huge or t+r.ms/1000}
end
local function ready(x,k,t,key)
    local s=has(x)
    if not s or not s.flags[k] then return false end
    local row=C[k]
    key=key or k
    if (s.cd[key] or 0)>t or row.odds<10000 and x.random()*10000>=row.odds then return false end
    if row.cd>0 then s.cd[key]=t+row.cd/1000 end
    return true
end
local function mod(a,key,n)
    for _,v in ipairs(C[key].mods)do a=P.delta(a,v[1],n*v[2],v[3]) end
    return a
end
local function shield(core,x,a,id,hp)
    local n=H.shield(a,hp,C[id].params[1],0,0,0)
    if n<=0 then return end
    local list=x.spirit.shields
    if C[id].stacks==1 then
        for i=#list,1,-1 do if list[i].id==id then table.remove(list,i) end end
    end
    list[#list+1]={id=id,hp=n,stop=C[id].ms==0 and math.huge or core.time+C[id].ms/1000}
    core:emit("onShield",n)
end
local Marks=require("hero_mark_battle")(active,mark,ready,mod,shield)
M.marks=Marks
function M.sync(x,f,t)
    local old=has(x)
    local any=f.markSkills~=nil or f.mastery
    for k in pairs(f) do if C[k] then any=true;break end end
    if not any then x.spirit.season=nil;return end
    local s=old or {buffs={},cd={},start=t,last=t,delays={}}
    if old then
        for id in pairs(s.buffs)do
            local key=id==1015141 and 1015140 or id-id%10
            if not f[key] then s.buffs[id]=nil end
        end
        if not f[1010930] then s.spent=nil end
        if not f[1010820] then s.start=t end
        if not f[1010140] then s.brave=nil end
        if not f[1011340] then s.slash=nil end
    end
    s.flags=f
    Marks.sync(s,f,t)
    x.spirit.season=s
end
function M.panel(core,x,a)
    local s=has(x)
    if not s then return a end
    local t,f=core.time,s.flags
    local hp=core.player.hp*10000/math.max(core.player.maxHp,1)
    if f.mastery then a=Mastery.panel(core,x,a,s,t,active(s,1011351,t)>0) end
    for k,b in pairs(s.buffs)do
        if b.stop>t then a=mod(a,k,b.n) end
    end
    if s.marks then a=Marks.panel(core,x,s,a,hp) end
    if f[1010820] then
        local n=math.min(C[1010821].stacks,math.floor((t-s.start)*1000/C[1010822].params[1]))
        if n>0 then a=mod(a,1010821,n) end
    end
    if f[1010440] and (hp>=C[1010440].params[1] or P.shielded(core,x)) then a=mod(a,1010441,1) end
    if f[1010940] and P.shielded(core,x) then a=mod(a,1010941,1) end
    if f[1011250] and hp<C[1011250].params[1] then a=mod(a,1011251,1) end
    if f[1010540] then a=mod(a,1010540,math.floor((10000-hp)/100)) end
    if f[1011450] then a=mod(a,1011450,math.floor((10000-hp)/100)) end
    if f[1010320] then
        local n=A.get(a,72)/10000
        a=P.delta(a,133,n*C[1010320].params[1])
        if active(s,1010321,t)>0 then a=P.delta(a,132,n*C[1010321].params[1]) end
    end
    return a
end
function M.cast(core,x,id,u,a,spent)
    local s=has(x)
    if not s then return spent,0 end
    local t,p,f=core.time,core.player,s.flags
    local extra=f.mastery and Mastery.cast(x,a,id,u,t) or 0
    if u==2 then
        if f[1011020] and s.healAt then s.healAt=s.healAt+C[1011021].params[1]/1000 end
        if f[1010410] then spent=x.energy end
        if f[1010110] and x.energy>=C[1010110].params[1] then mark(s,1010111,t) end
        if f[1011260] and x.random()*10000<A.get(a,68) then mark(s,1011261,t) end
        if active(s,1011231,t)>0 then s.buffs[1011231]=nil;mark(s,1011232,t) end
        for _,key in ipairs({1010240,1011440})do
            if ready(x,key,t) then
                local v=E[key*10].actions
                p.hp=math.max(1,p.hp+math.ceil(p.hp*v[1][5][4]/10000))
                extra=extra+v[2][9][4]+math.floor((1-p.hp/p.maxHp)*v[2][8][4]/100)
                if key==1011440 then s.boost=true end
            end
        end
    elseif u==3 and f[1010610] then mark(s,1010611,t)
    elseif u==4 then
        if f[1011350] then mark(s,1011351,t) end
        if f[1015140] then mark(s,1015141,t) end
        if f[1011030] then mark(s,1011031,t);extra=extra+E[10110301].actions[1][9][4] end
        if ready(x,1011240,t) then
            p.hp=math.max(1,math.ceil(p.maxHp*(1+E[10112400].actions[1][5][4]/10000)))
            shield(core,x,a,1011241,p.maxHp)
            mark(s,1011242,t)
        end
        if f[1016110] then
            for i=1016111,1016112 do
                local n=active(s,i,t)
                s.buffs[i],s.buffs[i+2]=nil,nil
                if n>0 then mark(s,i+2,t,n) end
            end
        end
        if f[1015330] then
            local sum=0
            for _,row in ipairs(s.delays)do sum=sum+row.left end
            s.delays={}
            s.buffs[1015331]=nil
            mark(s,1015331,t,1+math.floor(sum*10000/p.maxHp/cfg.injury[1].step))
        end
    end
    if id==1040 and f[1010230] then mark(s,1010231,t) end
    if id==1040 and f[1011310] and active(s,1011312,t)==0 then
        mark(s,1011311,t);mark(s,1011312,t)
        s.extended=0
        s.force=true
    end
    if id==1040 and ready(x,1011320,t) then mark(s,1011321,t);s.frost=true end
    if id==1050 and f[1015220] then mark(s,1015222,t) end
    if id==1060 and ready(x,1010330,t) then shield(core,x,a,1010331,p.maxHp-p.hp) end
    if id==1060 and f[1011450] then mark(s,1011451,t) end
    maxHealth(core,x,s,t,a)
    if (id==1070 or id==1080) and f[1011110] then mark(s,1011111,t) end
    if id==1100 and f[1011040] then
        local v=E[10110400].actions
        if x.random()<.5 then core:healPlayer(H.treatment(a,p.maxHp*v[1][8][4]/10000))
        else extra=extra+v[2][9][4] end
    end
    if f[1010930] and spent>0 then
        local step=C[1010930].params[1]
        local n=(s.spent or 0)+spent
        s.spent=n%step
        local v=E[10109300].actions[1]
        if x.untilTime[v[4]] then x.untilTime[v[4]]=x.untilTime[v[4]]-math.floor(n/step)*v[5][4]/1000 end
    end
    if ready(x,1011270,t) then
        s.buffs[1011271],s.buffs[1011272]=nil,nil
        mark(s,x.random()<.5 and 1011271 or 1011272,t)
    end
    if s.marks then extra=extra+Marks.cast(core,x,s,id,u,a,spent) end
    return spent,extra
end
function M.snapshot(x,a,id,u,spent)
    local s=has(x)
    if not s then return a end
    if u==2 then
        s.buffs[1010531]=nil
        if s.flags[1010410] then a=P.delta(a,32,spent*C[1010410].params[1],u) end
        if s.boost then s.boost=nil;a=P.delta(a,132,C[1011440].params[1]) end
    end
    if id==1070 or id==1150 then s.buffs[1010221]=nil end
    if id==1050 and s.flags[1015220] then a=P.delta(a,132,C[1015220].params[1]) end
    return a
end
function M.critical(x,m,u,hp,cast)
    local s=has(x)
    if cast and cast.forceCritical then return true end
    return s and s.flags[1011210] and u==2 and ((m.shield or 0)>0 or hp*10000<=C[1011210].params[1])
end
function M.hit(core,x,m,a,cast,c,ultimate)
    local s=has(x)
    if not s then return end
    local t,f,id=core.time,s.flags,c.skill
    if s.marks then Marks.hit(core,x,s,m,a,cast,c) end
    if s.brave and c.usage<=2 then
        s.brave=nil
        require("hero_spirit_attacks").damage(core,x,m,a,E[10101402].actions[1][3][4],"Phy","斗志迸发")
    end
    if id==1060 and m.alive and m.heroWound and ready(x,1011360,t) then
        require("hero_bleed").run(m.heroWound,(t-m.woundAt)*1000,require("hero_spirit_attacks").enemy(m,core),{},x.random,function(v)
            local n=math.max(0,-v.main-v.additional)
            if n>0 then core:applyDamage(m,n,"喷涌",true) end
            return m.alive
        end,{owner=core.player,scale=E[10113600].actions[1][3][4],clear=true})
    end
    if c.critical and active(s,1011311,t)>0 and s.extended<C[1011311].params[1] then
        s.extended=s.extended+1
        s.buffs[1011311].stop=s.buffs[1011311].stop+C[1011311].params[2]/1000
    end
    if P.slowed(m,t) and t>=(m.riftFrost or 0) and ready(x,1011220,t) then
        m.riftFrost=t+C[1011221].ms/1000
        require("hero_spirit_attacks").damage(core,x,m,a,E[10112200].actions[1][3][4],"EleIce","冻伤")
        require("hero_skill_battle").stun(core,x,a,m,C[1011221].params[1]/1000)
    end
    if ready(x,1010310,t) then
        local center=core.realtimePosition and core.realtimePosition.distance or 0
        for _,v in ipairs(core.monsters)do
            if v.alive and v.rt and v.rt.wx>=center and v.rt.wx<=center+C[1010310].params[1] then
                require("hero_spirit_attacks").damage(core,x,v,a,E[10103101].actions[1][3][4],"Phy","旋风")
            end
        end
    end
    if f[1016110] then mark(s,1016111,t) end
    if c.usage==2 then
        if f[1010220] then mark(s,1010221,t) end
        if f[1011410] then mark(s,1011411,t) end
        for _,k in ipairs({1010840,1011410}) do
            if ready(x,k,t) then x.energy=math.min(A.get(a,94),x.energy+E[k*10].actions[1][9][4]) end
        end
    elseif c.critical and f[1011230] then mark(s,1011231,t) end
    if id==1010 and f[1010530] then mark(s,1010531,t) end
    if id==1020 and f[1010630] then mark(s,1010631,t) end
    if id==1030 and f[1010830] then mark(s,1010831,t) end
    if id==1040 then
        if c.critical and ready(x,1011460,t) then
            mark(s,1011461,t)
            x.energy=math.min(A.get(a,94),x.energy+E[10114600].actions[1][9][4])
        end
        if f[1015120] and t>=(s.hammer or 0) and m.alive then
            s.hammer=t+C[1015138].ms/1000
            local rune=cast.v or 0
            local index=(rune>=1041 and rune<=1043) and rune-1040 or 0
            local v=E[10151900+index].actions
            local ele=({[2]="Phy",[4]="EleFire",[5]="EleIce",[6]="EleThunder"})[v[2][4]]
            for _=1,active(s,1015141,t)>0 and 2 or 1 do
                require("hero_spirit_attacks").damage(core,x,m,a,v[2][3][4],ele,"天锤审判")
            end
        end
    end
    if id==1050 and ready(x,1015230,t) then ultimate(x,E[10152300].actions[1][6][4]/1000) end
end
function M.evade(core,x,t,block,a)
    local s=has(x)
    if not s then return end
    if s.flags[1010620] then mark(s,1010621,t) end
    if block and ready(x,1010320,t) then mark(s,1010321,t) end
    if ready(x,1010520,t,block and "block" or "dodge") then
        local center=core.realtimePosition and core.realtimePosition.distance or 0
        for _,v in ipairs(core.monsters)do
            if v.alive and v.rt and math.abs(v.rt.wx-center)<=C[1010520].params[1] then
                for _=1,require("hero_spirit_proc_config")[16230].params[3] do
                    require("hero_spirit_attacks").damage(core,x,v,a,E[10105202].actions[1][3][4],"Phy","飞刃")
                end
            end
        end
    end
end
function M.receive(core,x,dmg,a,ctx,m)
    local s=has(x)
    if not s then return dmg end
    if s.flags.mastery then dmg=Mastery.receive(x,a,s,core.time,dmg) end
    if s.marks then dmg=Marks.receive(core,x,s,m,a,dmg) end
    if s.flags[1016110] then mark(s,1016112,core.time) end
    if s.flags[1010140] and m.rt and active(s,1010143,core.time)==0 then
        local range=require("hero_spirit_proc_config")[18600].params
        local d=math.abs(m.rt.wx-(core.realtimePosition and core.realtimePosition.distance or 0))
        if d>=range[1] and d<=range[2] then
            core.player.stunExpiresAfterRound=nil
            s.brave=true
            mark(s,1010143,core.time);mark(s,1010144,core.time)
        end
    end
    if ctx and s.flags[1010760] then
        local t=core.time
        if ctx.crit and active(s,1010763,t)==0 then mark(s,1010761,t);mark(s,1010763,t) end
        if ctx.kind=="HurtDot" and active(s,1010764,t)==0 then mark(s,1010762,t);mark(s,1010764,t) end
    end
    if s.flags[1011430] and (m.challengeTo or 0)>core.time then dmg=dmg*(1-C[1011432].params[2]/10000) end
    if s.flags[1010510] and active(s,1010510,core.time)>0 then
        s.buffs[1010510].n=s.buffs[1010510].n-1
        return 0
    end
    dmg=dmg*math.max(0,1-A.get(a,133)/10000)
    if s.flags[1015330] and dmg>0 then dmg=H.defer(s.delays,dmg,0) end
    return dmg
end
function M.guard(core,x,dmg)
    local s=has(x)
    if not s or not s.flags[1016210] or dmg<core.player.hp then return dmg end
    local t=core.time
    if not s.saved then
        s.saved=true
        mark(s,1016211,t)
        mark(s,1016212,t)
    end
    if active(s,1016212,t)>0 then return math.max(0,core.player.hp-1) end
    return dmg
end
function M.tick(core,x,a,broken)
    local s=has(x)
    maxHealth(core,x,s,core.time,a)
    if not s then return end
    local t,p=core.time,core.player
    local dt=(t-s.last)*1000
    s.last=t
    if s.marks then Marks.tick(core,x,s,a) end
    if #s.delays>0 then
        H.tickDelays(s.delays,dt,function(main,extra)
            if p.hp<=0 then return end
            local dmg=P.absorb(core,x,-main-extra,broken)
            if dmg>0 then core:applyDamage(p,dmg,"损伤",false) end
        end)
    end
    if p.hp<=0 then return end
    if s.flags[1016110] then
        s.regen=s.regen or t+1
        if t>=s.regen then
            s.regen=s.regen+1
            local n=active(s,1016111,t)
            if n>0 and not x.spirit.regen then
                core:healPlayer(H.treatment(M.panel(core,x,a),p.maxHp*C[1016111].mods[1][2]*n/10000))
            end
        end
    end
    if s.flags[1010510] and p.hp*10000<p.maxHp*C[1010510].params[1] and ready(x,1010510,t) then
        s.buffs[1010510]={n=C[1010510].params[2],stop=t+C[1010510].params[3]/1000}
    end
    if s.flags[1011330] then
        if x.energy*10000>A.get(a,94)*C[1011330].params[1] then
            if not s.buffs[1011331] then mark(s,1011331,t);mark(s,1011332,t) end
        elseif active(s,1011332,t)==0 then s.buffs[1011331]=nil end
    end
    if s.flags[1010420] then
        local step=C[1010420].params[1]/1000
        s.nextRoll=s.nextRoll or s.start+step
        while s.nextRoll<=t do
            mark(s,x.random()<.5 and 1010421 or 1010422,s.nextRoll)
            s.nextRoll=s.nextRoll+step
        end
    end
    if s.flags[1011020] and p.hp*10000<p.maxHp*C[1011020].params[1] and t>=(s.healAt or 0) then
        s.healAt=t+C[1011021].ms/1000
        core:healPlayer(H.treatment(M.panel(core,x,a),p.maxHp*E[10110200].actions[1][8][4]/10000))
    end
    if s.flags[1011030] and active(s,1011031,t)==0 then x.energy=math.min(A.get(M.panel(core,x,a),94),x.energy) end
end
function M.thorns(x,m,t)
    local s=has(x)
    if s and s.flags[1010130] then
        m.riftThorns=math.min(C[1010131].stacks,((m.riftThornsTo or 0)>t and m.riftThorns or 0)+1)
        m.riftThornsTo=t+C[1010131].ms/1000
    end
end
function M.enemy(m,t,a)
    if (m.dazedUntil or 0)>t then a=P.delta(a,7,-1200) end
    if (m.riftThornsTo or 0)>t then a=mod(a,1010131,m.riftThorns) end
    if m.markDebuffs then a=Marks.enemy(m,t,a) end
    return a
end
function M.heal(core,x,a,b,action,kind,id)
    local s=has(x)
    local p=core.player
    local key=s and (s.flags[1011420] and 1011420 or id==1050 and s.flags[1010430] and 1010430)
    if not key then return end
    local missing=math.floor(100*(1-p.hp/p.maxHp))
    local attr=key==1010430 and 114 or 57
    a=P.delta(a,attr,C[key].params[1]*missing,attr==114 and id or nil)
    local convert=id==1050 and (key==1011420 or p.hp==p.maxHp)
    local absorbed=core.abyss and (core.abyss.absorb or 0)>0
    local n=H.actionHeal({panel=a,hp=(convert or absorbed) and 0 or p.hp,absorbs={}},{panel=b},action,math.floor(core.time*1000),kind,id)
    if not convert then return n end
    if n>0 then
        local list=x.spirit.shields
        local row
        for _,v in ipairs(list) do if v.id==key+1 then row=v;break end end
        if not row then row={hp=0,stop=math.huge,id=key+1};list[#list+1]=row end
        local gain=math.min(n,math.max(0,p.maxHp-row.hp))
        row.hp=row.hp+gain
        if gain>0 then core:emit("onShield",gain) end
    end
    return 0
end
function M.wound(core,x,m,owner,a,b,id,c)
    local s=has(x)
    local B=require("hero_bleed")
    if s and owner==core.player then
        if s.marks then Marks.dot(core,x,s,m,a) end
        if s.flags[1011350] then b=P.delta(b,78,C[1011350].params[1]) end
        if s.flags[1011360] then
            local rule=C[1011360].params
            if B.remaining(m.heroWound,b)*10000<=A.get(a,4)*rule[2] then
                b=P.delta(b,78,rule[1])
            end
        end
        if ready(x,1015320,core.time) then
            local power=E[10153200].actions[1]
            local result=B.once(owner,a,b,id,c,x.random,{addScale=power[4],addHurtScale=power[5],critHurtScale=power[6]})
            owner.hp=math.max(1,owner.hp+math.ceil(owner.hp*E[10153201].actions[1][5][4]/10000))
            shield(core,x,a,1015321,owner.maxHp)
            local n=math.max(0,-result.main-result.additional)
            if n>0 then core:applyDamage(m,n,"裂伤",true,nil,result.critical,{kind="HurtDot"}) end
            return
        end
    end
    B.add(require("hero_spirit_attacks").pool(m,core.time),owner,a,b,id,c)
    if core.riftAffixes then core.riftAffixes.dotApplied(m) end
end

function M.control(core,x)
    local s,t=has(x),core.time
    if not s or not s.flags[1010640] or active(s,1010642,t)>0 then return false end
    mark(s,1010642,t)
    core.player.stunExpiresAfterRound=nil
    x.immune=math.max(x.immune or 0,t+C[1010643].ms/1000)
    local a=M.panel(core,x,require("hero_gear_battle").panel(core))
    x.energy=math.min(A.get(a,94),x.energy+E[10106410].actions[1][9][4])
    return true
end

-- 投射范围使用当前横向战场坐标，延迟与半径取自持续效果行。
local function area(core,x,a,key,effect,element,label,multiple)
    local z=cfg.zones[key*10]
    local center=core.realtimePosition and core.realtimePosition.distance or 0
    require("hero_spirit_attacks").wait(core,x,key,z.period/1000,function()
        local t=core.time
        for _,v in ipairs(core.monsters)do
            local d=v.rt and v.rt.wx-center
            if v.alive and d and math.abs(d)<=z.radius and (key==1010340 or d>=0) then
                local scale=E[effect].actions[1][3][4]*(multiple or 1)
                if key==1010120 then v.guideTo=t+C[1010122].ms/1000
                elseif key==1011430 then v.challengeTo=t+C[1011432].ms/1000
                elseif key==1010340 then require("hero_skill_battle").stun(core,x,a,v,C[1010342].ms/1000)
                elseif key==1011340 and v.tier=="boss" then scale=scale*10 end
                require("hero_spirit_attacks").damage(core,x,v,a,scale,element,label)
            end
        end
    end)
end
function M.impact(core,x,cast,u,target)
    local s=has(x)
    if not s then return end
    local a=cast.panel
    if s.marks then Marks.impact(core,x,s,cast,u,target) end
    if u==2 then
        if ready(x,1010120,core.time) then area(core,x,a,1010120,10101210,"Phy","远古之灵") end
        if ready(x,1011430,core.time) then area(core,x,a,1011430,10114310,"Phy","远古之灵") end
        if s.flags[1011340] then s.slash=true end
    elseif u==1 and s.slash and s.flags[1011340] then
        s.slash=nil
        local triple=Mastery.roll(x,a,101340,cast.s.id)
        area(core,x,a,1011340,10113412,"Phy","炎魔斩",triple and 3 or 1)
    end
    if cast.s.id==1040 then
        if s.force then cast.forceCritical=true;s.force=nil end
        if s.frost then s.frost=nil;area(core,x,a,1011320,10113202,"EleIce","霜冻吐息") end
    end
end
function M.loss(core,x,a)
    local s=has(x)
    if not s or not s.flags[1010340] then return end
    s.taken=(s.taken or 0)+1
    if s.taken>=C[1010341].params[1] and core.player.hp>0 then
        s.taken=0
        area(core,x,a,1010340,10103402,"Phy","震慑")
        local p=core.player
        core:healPlayer(H.treatment(a,(p.maxHp-p.hp)*E[10103401].actions[1][8][4]/10000))
        x.immune=math.max(x.immune or 0,core.time+C[1010343].ms/1000)
    end
end
function M.outgoing(x,m,t,a)
    local s=has(x)
    if not s then return 1 end
    local n=A.get(a,132)
    if m.markDebuffs then n=n+Marks.vulnerable(m,t) end
    if s.flags[1010120] and (m.guideTo or 0)>t then n=n+C[1010122].params[1] end
    if s.flags[1011430] and (m.challengeTo or 0)>t then n=n+C[1011432].params[1] end
    if s.flags[1010810] and (t<(m.heroStun or 0) or t<(m.immune or 0)) then n=n+C[1010810].params[1] end
    if m.tier=="boss" then
        if active(s,1011321,t)>0 then n=n+C[1011321].params[1] end
        if active(s,1011351,t)>0 then n=n+C[1011351].params[1] end
    end
    return math.max(0,1+n/10000)
end
return M
