-- 独立进程。正式生成、装配、存档、主线刷怪及伤害链，控制组只移除被测被动，不改变装备。
package.path="scripts/?.lua;"..package.path
local GD=require("gamedata")
local H=require("hero_gear_battle")
local R=require("hero_resources")
local save=require("hero_resource_save")
local Q=require("hero_spirit")
local T=require("battle_realtime_data")
local RT=require("battle_realtime")
local Battle=require("battle")
local S=require("hero_skill")
local B=require("hero_skill_battle")
local P=require("hero_spirit_proc")
local SB=require("hero_spirit_battle")
local A=require("hero_attributes")
local F=require("hero_rune_battle")
local Attack=require("hero_spirit_attacks")
local cfg=Q.cfg
local prevTime=time
time={GetElapsedTime=function()return 1 end}
GD.LoadAll()
GD.SaveNow=function()return true end
GD.RequestCombatSave=function() end
GD.UploadRank=function() end
local ids,items={},{}
local ordinary=require("hero_spirit_config")
for id in pairs(ordinary.passives)do ids[#ids+1]=id end
for id in pairs(ordinary.items)do items[#items+1]=id end
table.sort(ids);table.sort(items)
local function gear(id)
    local st=R.gear(R.fromProfession(2,"2026-12-21"),1,{action="init",seed=101})
    st.actor.level=5;st.gear.taskIndex=273;st.gear.riftTask=2
    st.powers={nextId=1,list={}}
    local used,names={},{}
    local function equip(k)
        local row=cfg.items[k]
        if used[row.slot] then return false end
        used[row.slot]=true
        local i=st.powers.nextId
        st.powers.list[i]=require("hero_special").generate(k,1,0,i,1000,130013143+i*199)
        st.powers.nextId=i+1
        st=R.spirit(st,(st.sequence.spirit or 0)+1,{action="equip",uid=i,previous=0})
        names[#names+1]=k
        return true
    end
    for _,k in ipairs(items)do
        if cfg.items[k].effect==id then equip(k);break end
    end
    for suit,r in pairs(cfg.sets)do for _,tier in ipairs(r.tiers)do
        if tier[2]==id then
            for _,k in ipairs(items)do if cfg.items[k].suit==suit then equip(k) end;if #names==tier[1] then break end end
            if id==1711 or id==101631 then equip(10002011) end
        end
    end end
    local section=save.stage({},st)
    local read=save.read(section)
    local _,pass=Q.effects(Q.index(read))
    assert(pass[id],"missing passive")
    return section.heroResources,table.concat(names,"+")
end
local core,x,m,p,rt,roll,a,hits,crit,units
local function begin(section)
    local run={mode="main",layer=1,bestLayer=1,bestWave=1,startWave=1,alloc={},bag={},equip=GD.defaultEquip(),
        locked={},dex={},free=0,kills=0,simSeed=123}
    GD.main={equipmentState=assert(require("equipment").NewState()),bestLayer=1,battleMode="realtime",heroResources=save.stage({},save.read({heroResources=section})).heroResources}
    GD.session.mode="main";GD.session.run=run
    core=Battle.new(run,T);core:applyPassives()
    rt=RT.new(core);rt:Begin();core:startNextWave();rt:spawnCurrentWave()
    p=core.player;m=core.monsters[1]
    for i,v in ipairs(core.monsters)do v.rt.wx=rt.distance+(i-1)*1500;v.hp,v.maxHp=10000000,10000000 end
    a=H.panel()
    x=assert(B.sync(core))
    roll=.50
    x.random=function(lo,hi) if lo then return (lo+hi)//2 end return roll end
    hits,crit,units=0,0,0
    core.events.onDamage=function(target,n) if target==m then hits=hits+1;units=units+n end end
    core.events.onMonsterHurt=function(target,n,src,isCrit) if target==m and isCrit then crit=crit+1 end end
end
local function panel()return SB.panel(core,x,H.panel()) end
local function tick(dt)
    local t=core.time+dt
    while core.time<t-1e-8 do core.time=math.min(t,core.time+.025);B.tick(core) end
end
local function start(id)
    local s=S.byId[id]
    x.bar={[tostring(s.slot)]=id}
    x.untilTime[id]=0
    return assert(B.begin(core),"cannot cast "..id)
end
local function cast(id,v,q)
    if x.energy<40 then x.energy=60 end
    local c=start(id)
    if v then c.v,c.q=v,q or 4;c.route=F.action(v,c.q,x.random) end
    rt:swordHit({volley={art=c}},m)
    return c
end
local function receive(n,ctx)
    local v=B.receive(core,m,n,ctx or {trueHit=true})
    core:applyDamage(p,v,"测试敌人",false,m)
    return v
end
local function damage(id,dt)
    local before=m.hp
    cast(id)
    if dt then tick(dt) end
    return before-m.hp
end
local tests={}
local function test(k,label,fn)
    assert(not tests[k]);tests[k]={label,fn}
end
for k,id in pairs({[15000]=1150,[15010]=1010,[15030]=1030,[15050]=1020,[15200]=1060,[15220]=1050,
        [16010]=1060,[16040]=1040,[16070]=1050,[16320]=1060,[16330]=1040,[16340]=1050,[16420]=1010})do
    test(k,"命中扣血",function()
        if k==16330 then roll=.01 end
        local n=damage(id)
        if k==16010 or k==16320 then local hp=m.hp;tick(1.01);return n,hp-m.hp end
        if k==16040 then x.energy=0;start(1010);return n,x.energy end
        if k==16070 then return n,A.get(a,49) end
        if k==16420 then return n,x.energy end
        return n
    end)
end
for k,id in pairs({[15020]=1130,[15090]=1150,[15190]=1070,[16410]=1080,[16550]=1090})do
    test(k,"冷却秒数",function()cast(id);if k==16550 then return x.duration[id],x.barrier end;return x.duration[id] end)
end
test(15040,"法天象地回能",function()roll=.25;start(1140);return x.energy end)
test(15060,"格挡扣血",function()roll=.10;return receive(300) end)
test(15070,"5秒回能",function()tick(5.01);return x.energy end)
test(15080,"基础回能",function()start(1010);return x.energy end)
test(15100,"急速及到期",function()roll=.10;start(1010);local n=B.rate(core);tick(6.01);return n-B.rate(core) end)
test(15110,"掌控减伤",function()start(1100);return receive(100) end)
test(15120,"闪避回血",function()a.values[8]=2500;p.hp=1;local n=0;x.random=function()n=n+1;return n==1 and .99999 or .2 end;B.receive(core,m,10,{});return p.hp end)
test(15130,"附伤扣血",function()roll=.08;return damage(1010) end)
test(15140,"核心暴击及扣血",function()roll=(A.get(a,68)+500)/10000;local n=damage(1040);return crit,n end)
test(15150,"基础额外回能",function()start(1010);return x.energy end)
test(15160,"高血量增伤",function()return damage(1010)end)
test(15170,"创伤跳伤",function()cast(1030);local hp=m.hp;tick(1.01);return hp-m.hp end)
test(15180,"番天印暴击",function()roll=(A.get(a,68)+500)/10000;cast(1040);return crit end)
test(15210,"定时治疗",function()p.hp=1;tick(5.01);return p.hp end)
test(15230,"击杀后仙灵攻击",function()
    roll=.05;local victim=core.monsters[2]
    core:applyDamage(victim,victim.hp,"击杀",true);tick(.35)
    return hits
end)
test(16000,"喷涌及治疗衰减",function()
    roll=.23;local n=damage(1060)
    return n,require("hero_health").treatment(Attack.enemy(m,core),1000)
end)
test(16020,"剑阵回血及追加终极",function()
    roll=.22;p.hp=1;cast(1150);tick(1.1)
    return p.hp,x.allies and #x.allies or 0
end)
test(16030,"番天印连发",function()roll=.2;cast(1040);tick(2.5);return hits,units end)
test(16050,"仙灵生命与在场减伤",function()cast(1130);return x.allies[1].maxHp,receive(200) end)
test(16060,"剑舞投射物",function()roll=.45;cast(1050,1051);tick(2.1);return hits end)
test(16080,"法天象地攻速及回能",function()cast(1140);x.energy=0;tick(1.01);return B.rate(core),x.energy end)
test(16090,"基础后伤害与核心后回能",function()
    local n=damage(1010);cast(1040);x.energy=0;start(1010);return n,x.energy
end)
test(16100,"濒死剩余生命",function()receive(p.maxHp*2);return p.hp end)
test(16110,"散件攻防",function()return damage(1010),receive(100) end)
test(16120,"能量增伤",function()x.energy=90;return damage(1010) end)
test(16130,"远古之灵命中",function()roll=.2;cast(1040);tick(.61);return hits end)
test(16140,"急速改变创伤跳数",function()
    a.values[42]=3000;cast(1030);local pool=m.heroWound;tick(.45);return pool.times
end)
test(16150,"重置终极冷却",function()
    roll=.1;x.bar={["5"]=1150,["3"]=1100};x.untilTime[1150]=12;B.begin(core);return x.untilTime[1150]
end)
test(16160,"能耗增伤",function()return damage(1040) end)
test(16170,"周期物理增伤",function()roll=.2;tick(8.01);return damage(1010)end)
test(16180,"龙卷追加命中",function()roll=.1;cast(1010);return hits end)
test(16190,"格挡护盾",function()a.values[72]=2000;roll=.001;return receive(500)end)
test(16200,"减速目标增伤",function()m.moveSlowTo=5;m.moveSlow=.2;return damage(1010)end)
test(16210,"附近敌人减伤",function()tick(1.01);return receive(300)end)
test(16220,"闪避后回能",function()a.values[8]=2500;roll=.99999;B.receive(core,m,10,{});start(1010);return x.energy end)
test(16230,"格挡飞刃",function()a.values[72]=2000;roll=.001;receive(100);return hits end)
test(16240,"免控",function()roll=.1;receive(10);return core:applyPlayerControl(301,1,m) and 1 or 0 end)
test(16250,"圣盾逐层消耗",function()tick(5.01);local n=0;for i=1,4 do n=n+receive(10) end;return n end)
test(16260,"斩杀线暴击",function()m.hp=m.maxHp*.45;cast(1040);return crit end)
test(16270,"四轮乱射及创伤",function()roll=.15;cast(1010);tick(1.55);return m.vulnerable or 0,units end)
test(16280,"核心耗能与伤害",function()x.energy=95;local n=damage(1040);return x.energy,n end)
test(16290,"减速冻伤控制",function()m.moveSlowTo=1;roll=.15;cast(1010);return hits,m.heroStun or 0 end)
test(16300,"残血急速与击中恢复",function()p.hp=1;cast(1010);return B.rate(core),p.hp end)
test(16310,"暴击后免耗",function()a.values[68]=2000;roll=.001;x.energy=100;cast(1040);local before=x.energy;start(1040);return before-x.energy end)
test(16350,"碎盾伤害",function()cast(1090);receive(x.barrier+10);tick(.4);return units end)
test(16360,"传奇仙灵施放掌控",function()cast(1130,1132);tick(1.1);return hits,x.allies[1].maxHp end)
test(16370,"法天象地减冷却",function()roll=.25;x.rage=2;local c=start(1010);x.bar["3"]=1100;x.untilTime[1100]=10;B.impact(core,c,m);return x.untilTime[1100] end)
test(16380,"剑阵剩余冷却",function()roll=.2;x.untilTime[1150]=10;cast(1010);return x.untilTime[1150] end)
test(16390,"位移后减伤",function()cast(1070);tick(1.2);return receive(100) end)
test(16400,"振军令追加聚元令",function()roll=.2;cast(1110);return x.restore end)
test(16430,"核心损血与护盾",function()roll=.2;cast(1040);return p.hp,receive(300) end)
test(16440,"终极结束回能及上限",function()x.energy=A.get(a,94);cast(1150);tick(.8);return x.energy end)
test(16450,"反伤扣血与易伤",function()a.values[74]=3000;roll=.25;receive(100);return units,m.vulnerable or 0 end)
test(16460,"番天印后减伤",function()cast(1040);return receive(100)end)
test(16470,"剑舞期间每秒恢复",function()p.hp=1;cast(1050);tick(1.01);return p.hp end)
test(16480,"受击喷涌",function()roll=.03;cast(1030);local hp=m.hp;receive(10);return hp-m.hp end)
test(16490,"断脉斩叠闪避",function()for i=1,5 do cast(1030)end;roll=.93;return B.receive(core,m,100,{}) end)
test(16500,"金光斩后核心暴伤",function()a.values[68]=2000;roll=.001;cast(1010);return damage(1040)end)
test(16510,"狂锋诀附伤",function()roll=.001;cast(1020);return damage(1010)end)
test(16520,"变身比例与暴伤",function()roll=.001;local n=damage(1010);return P.body(x,core.time),n end)
test(16530,"格挡后敌人攻速",function()roll=.001;receive(10);return B.slowFactor(core,m,false)end)
test(16540,"持盾格挡",function()cast(1090);roll=.12;return receive(x.barrier+200)end)
test(16560,"震地诀治疗",function()p.hp=1;roll=.3;cast(1100);return p.hp end)
test(16640,"分别抗暴及抗附伤",function()
    local ctx={crit=true,trueHit=true,critMultiplier=2}
    receive(10,ctx);local n=receive(100,ctx)
    m.heroPanel=Attack.enemy(m,core);m.heroPanel.values[50]=10000
    receive(10,{trueHit=true,additionalBase=10})
    return n,receive(100,{trueHit=true,additionalBase=100})
end)
test(16650,"对盾增伤",function()m.shield=100;return damage(1010)end)
test(16660,"眩晕后圣盾",function()assert(core:applyPlayerControl(301,1,m));return receive(100)end)
test(18600,"远程受击后追加伤害",function()m.rt.wx=rt.distance+300;receive(10);cast(1010);return hits end)
test(18610,"大额受击后削弱暴击",function()receive(p.maxHp*.2);tick(.51);return receive(100,{trueHit=true,crit=true,critMultiplier=2}) end)
test(18620,"20次承伤后回血眩晕",function()p.hp=p.maxHp//2;for i=1,20 do receive(5)end;tick(.22);return p.hp,m.heroStun or 0,units end)
test(18630,"持续伤害恢复与减伤",function()p.hp=p.maxHp//2;receive(10,{trueHit=true,kind="HurtDot"});return p.hp,receive(100,{trueHit=true,kind="HurtDot",continuation=true})end)
test(18670,"核心结束急速",function()cast(1040);tick(.8);return B.rate(core)end)
-- 以下是各列实际结算的预期方向，减少生命或剩余能量表示代价，降低冷却或承伤表示收益。
local down={[15020]=true,[15060]=true,[15090]=true,[15110]=true,[15190]=true,
    [16150]=true,[16190]=true,[16210]=true,[16240]=true,[16250]=true,[16310]=true,[16370]=true,
    [16380]=true,[16390]=true,[16410]=true,[16430]=true,[16460]=true,[16490]=true,
    [16530]=true,[16540]=true,[16640]=true,[16660]=true,[18610]=true}
local dir={[16000]="+-",[16050]="+-",[16110]="+-",[16280]="-+",[16550]="-+",[18630]="+-"}
local function compare(key,off,on)
    local j=0
    for n in on:gmatch("[^/]+")do
        j=j+1
        local before=assert(tonumber(off[j]))
        local after=assert(tonumber(n))
        local less=down[key] or dir[key] and dir[key]:sub(j,j)=="-"
        assert(less and after<before or not less and after>before,"direction "..j.." "..before.." -> "..after)
    end
    assert(j>0 and j==#off and (not dir[key] or #dir[key]==j))
end
local function check(id)
    local section,equipped=gear(id)
    local entry=cfg.passives[id]
    local key=entry.buffs[1]
    local case=assert(tests[key],key)
    local function result()
        begin(section)
        local values={case[2]()}
        for i,v in ipairs(values) do assert(type(v)=="number");values[i]=string.format("%.5g",v) end
        return table.concat(values,"/")
    end
    cfg.passives[id]={attrs={},buffs={}}
    local ok,off=pcall(result)
    cfg.passives[id]=entry
    assert(ok,off)
    local on=result()
    assert(x.spirit and x.spirit.flags[key],"装配后缺少效果")
    print("SPIRIT_ROW",id,key,equipped,case[1],off,on)
    local fields={}
    for v in off:gmatch("[^/]+")do fields[#fields+1]=v end
    compare(key,fields,on)
    -- 同一个战斗对象内换件，走版本更新，不重建面板缓存替代卸下。
    local state=save.read(GD.main)
    local target
    for _,v in ipairs(state.powers.list)do
        local r=cfg.items[v.id]
        if r.effect==id or r.suit>0 then target=v;break end
    end
    local uid=state.powers.nextId
    for _,k in ipairs(items)do
        local r=cfg.items[k]
        if r.slot==target.type and r.suit==0 and r.effect~=id then
            state.powers.list[uid]=require("hero_special").generate(k,1,0,uid,1000,653+uid)
            state.powers.nextId=uid+1
            break
        end
    end
    local function switch(to,from)
        state=R.spirit(state,state.sequence.spirit+1,{action="equip",uid=to,previous=from})
        GD.main.heroResources=save.stage({},state).heroResources
        B.sync(core)
    end
    switch(uid,target.uid)
    assert(not (x.spirit and x.spirit.flags[key]),"换下仍生效")
    switch(target.uid,uid)
    assert(x.spirit.flags[key],"重装未生效")
end
local function automatic()
    local function fight(with)
        local section=gear(1501)
        local st=save.read({heroResources=section})
        st=R.skills(st,st.sequence.skills+1,{action="active",slot=1,id=1010})
        local entry=cfg.passives[1501]
        if not with then cfg.passives[1501]={buffs={},attrs={}} end
        begin(save.stage({},st).heroResources)
        rt.state="combat"
        m.rt.wx=rt.distance+120
        for i=1,300 do
            rt:Update(1/60)
            if hits>0 then break end
        end
        cfg.passives[1501]=entry
        assert(hits>0 and m.hp==10000000-units and tonumber(x.bar["1"])==1010,"飞剑未命中")
        return units
    end
    local off,on=fight(false),fight(true)
    assert(on>off)
    print("SPIRIT_AUTO",off,on)
end
local function edges()
    local function load(id) begin(gear(id)) end
    load(1709)
    cast(1010)
    assert(A.get(panel(),47)==A.get(a,47)+4000)
    tick(4.99);assert(A.get(panel(),47)>A.get(a,47))
    tick(.02);assert(A.get(panel(),47)==A.get(a,47))
    load(1644);x.energy=A.get(a,94);cast(1150);tick(1)
    assert(x.energy==A.get(a,94)+50);tick(6.1);assert(x.energy==A.get(a,94))
    load(1643);roll=.1
    cast(1010);assert(#x.spirit.shields==0)
    cast(1040);cast(1040);assert(#x.spirit.shields==1)
    tick(3.01);cast(1040);assert(#x.spirit.shields==2)
    load(1629);roll=.15;m.moveSlowTo=2
    cast(1010);cast(1010);assert(hits==3)
    tick(.51);cast(1010);assert(hits==5)
    load(1725);tick(5.1);assert(receive(10)==0);assert(receive(10)==0);assert(receive(10)==0);assert(receive(10)>0)
    load(1647);p.hp=1;cast(1050);tick(1.3)
    local after=p.hp;tick(1);assert(p.hp==after)
    load(1618);roll=.15;cast(1010);assert(hits==1)
    roll=.1499;cast(1010);assert(hits==3)
    load(1652);roll=.05;cast(1010);assert(P.body(x,0)==1.5);tick(15.01);assert(P.body(x,core.time)==1)
    load(1656);x.energy=0;roll=.75;start(1100);assert(x.energy==20)
    load(1523);roll=.02
    for i=2,3 do core:applyDamage(core.monsters[i],10000000,"击杀",true) end
    assert(#x.allies==1);tick(15.1);assert(not x.allies[1].alive)
    load(1866);assert(core:applyPlayerControl(301,1,m));tick(10.1);assert(receive(10)>0)
    load(1860);receive(10);assert(not P.immune(x,0))
    m.rt.wx=300;receive(10);assert(P.immune(x,0));cast(1010);assert(not P.immune(x,0))
    local n=hits;receive(10);cast(1010);assert(hits==n+1)
    load(1861);receive(100);tick(.6);assert(not m.shoutTo)
    load(1863);p.hp=1
    for i=1,12 do receive(1,{kind="HurtDot",trueHit=true}) end
    assert(A.get(panel(),102)-A.get(a,102)==10000)
    tick(5.1);assert(A.get(panel(),102)==A.get(a,102))
    load(1704);roll=.39;cast(1040);tick(2.5);assert(hits==2)
    load(1704);roll=.40;cast(1040);tick(2.5);assert(hits==1)
    load(1701);roll=.49
    for i=1,11 do cast(1060) end
    assert(m.spiritWound==10 and A.get(Attack.enemy(m,core),54)==-5000)
    tick(10.01);assert(A.get(Attack.enemy(m,core),54)==0)
    load(1702);roll=.1;cast(1150);tick(.8);cast(1150);tick(.8);assert(x.spirit.layers[16020]==6 and x.allies[1].alive)
    tick(10.1);assert(A.get(panel(),104)==A.get(a,104))
    load(1705);cast(1130);assert(A.get(panel(),47)==A.get(a,47)+1500)
    x.allies[1].alive=false;assert(A.get(panel(),47)==A.get(a,47))
    load(1713);roll=.25;cast(1040);tick(.7);assert(hits==1)
    load(1717);roll=.7;tick(8.01);assert(A.get(panel(),66)==A.get(a,66)+3000)
    tick(6.01);assert(A.get(panel(),66)==A.get(a,66))
    load(1723);a.values[72]=2000;roll=.1
    m.rt.wx=50;core.monsters[2].rt.wx=-50;receive(10);assert(hits==3 and core.monsters[2].hp<10000000)
    receive(10);assert(hits==3);tick(.51);receive(10);assert(hits==6)
    load(1735);cast(1090);tick(6.5);assert(hits>0)
    load(1740);roll=.2;cast(1120);assert(x.rally>0)
    load(1744);x.energy=95;cast(1150);tick(.6);assert(x.energy==95)
    load(1750);a.values[68]=2000;roll=.001;cast(1010)
    local crit1=damage(1040);local crit2=damage(1040);assert(crit1>crit2)
    load(1752);local count=0
    x.random=function(lo,hi)
        if lo then return (lo+hi)//2 end
        count=count+1;return count==1 and .01 or .8
    end
    start(1010);assert(P.body(x,0)==.5 and B.rate(core)>1)
    load(1864);local ctx={trueHit=true,crit=true,critMultiplier=2}
    receive(10,ctx);assert(receive(100,ctx)==65)
    tick(3.1);assert(receive(100,ctx)==100);assert(receive(100,ctx)==100)
    tick(2);receive(10,ctx);assert(receive(100,ctx)==65)
    automatic()
    print("SPIRIT_EDGES","ok")
end
local function stat(id,arg) return A.get(panel(),id,arg) end
local function shields()
    local n=0
    if not x.spirit then return n end
    for _,v in ipairs(x.spirit.shields)do n=n+v.hp end
    return n
end
local function paired(id,section,name,label,expected,disable,restore,fn)
    local function run()
        begin(section)
        x.energy=100
        p.maxHp,p.hp=10000,5000
        local v={fn()}
        assert(#v>0,"empty result")
        return v
    end
    disable()
    local ok,off=pcall(run)
    restore()
    assert(ok,off)
    local on=run()
    local exact=tonumber(expected)
    assert(#off==#on and #on==(exact and 1 or #expected))
    print("RIFT_ROW",id,name,label,expected,table.concat(off,"/"),table.concat(on,"/"))
    for i,v in ipairs(on)do
        local d=v-off[i]
        local sign=expected:sub(i,i)
        assert(exact and math.abs(d-exact)<1e-6 or not exact and (sign=="+" and d>0 or sign=="-" and d<0 or sign=="=" and d==0),label.." "..off[i].." -> "..v)
    end
end
local cases={
    [11]={"核心暴击","1500",function() start(1040);return stat(35,2) end},
    [12]={"远古之灵","+",function() roll=.1;return damage(1040,.7) end},
    [13]={"荆棘反击","+",function() a.values[74]=10000;receive(100);return units end},
    [14]={"远程斗志","+",function() m.rt.wx=rt.distance+500;receive(10);return damage(1010) end},
    [21]={"创伤跳数","+",function() return tests[16140][2]() end},
    [22]={"核心后冲击","+",function() cast(1040);m.rt.wx=rt.distance+150;return damage(1070,.8) end},
    [23]={"番天印减伤","-",function() start(1040);return receive(1000) end},
    [24]={"消血回能","-+",function() roll=.1;start(1040);return p.hp,x.energy end},
    [31]={"旋风命中","+",function() return tests[16180][2]() end},
    [32]={"格挡后强化","300",function() a.values[72]=2000;roll=.001;receive(50);return stat(132) end},
    [33]={"残血护盾","-",function() roll=.1;start(1060);return receive(1000) end},
    [34]={"三十击回血","+",function() for i=1,30 do receive(10) end;return p.hp end},
    [41]={"核心消耗及伤害","-+",function() local n=damage(1040);return x.energy,n end},
    [42]={"周期物伤","+",function() roll=.2;tick(8.01);return damage(1010) end},
    [43]={"满血剑舞护盾","+",function() p.hp=p.maxHp;a.values[57]=200;cast(1050);tick(.8);return shields() end},
    [44]={"健康核心暴伤","8000",function() p.hp=p.maxHp;return stat(36,2) end},
    [51]={"低血圣盾","-",function() p.hp=1000;tick(.1);return receive(100) end},
    [52]={"格挡飞刃","+",function() return tests[16230][2]() end},
    [53]={"基础后核心暴伤","6000",function() cast(1010);return stat(36,2) end},
    [54]={"半血减伤","-",function() receive(1);return receive(1000) end},
    [61]={"掌控强化","2000",function() start(1100);return stat(132) end},
    [62]={"格挡回复","4000",function() a.values[72]=2000;roll=.001;receive(10);return stat(95) end},
    [63]={"狂锋附伤","+",function() cast(1020);return stat(49) end},
    [64]={"受控回能","30",function() x.energy=0;core:applyPlayerControl(301,1,m);return x.energy end},
    [71]={"截脉伤害","+",function() return damage(1060,.5) end},
    [72]={"番天伤害","+",function() return damage(1040) end},
    [73]={"剑舞伤害","+",function() return damage(1050,.8) end},
    [74]={"碎盾伤害","+",function() return tests[16350][2]() end},
    [75]={"格挡减速","-",function() return tests[16530][2]() end},
    [76]={"暴击抗性","3000",function() receive(100,{trueHit=true,crit=true});return stat(69) end},
    [81]={"受控增伤","+",function() m.heroStun=1;return damage(1010) end},
    [82]={"十二层强化","1200",function() tick(12.1);return stat(132) end},
    [83]={"破伤闪避","+",function() cast(1030);return stat(8) end},
    [84]={"核心回能","2",function() roll=.1;cast(1040);return x.energy end},
    [91]={"仙灵命中与血量","++",function() return tests[16360][2]() end},
    [92]={"狂暴减冷却","-1",function() roll=.1;x.rage=2;local c=start(1010);x.bar["3"]=1100;x.untilTime[1100]=10;B.impact(core,c,m);return x.untilTime[1100] end},
    [93]={"剑阵减冷却","-",function() x.untilTime[1150]=10;start(1040);start(1040);return x.untilTime[1150] end},
    [94]={"带盾格挡","1500",function() cast(1090);return stat(72) end},
    [101]={"基础伤害回能","++",function() x.energy=50;local n=damage(1010);return n,x.energy end},
    [102]={"低血恢复","6000",function() p.hp=2000;tick(.1);return p.hp end},
    [103]={"终极回能","40",function() x.energy=0;start(1140);return x.energy end},
    [104]={"震地回血","2500",function() roll=.1;start(1100);return p.hp end},
    [111]={"位移减伤","-",function() start(1070);return receive(100) end},
    [112]={"额外令","+",function() return tests[16400][2]() end},
    [113]={"掌控冷却","-",function() start(1100);return x.untilTime[1100] end},
    [114]={"玄罡护盾","+",function() cast(1090);return x.barrier end},
    [121]={"对盾必暴","+",function() m.shield=10;roll=.9;cast(1040);return crit end},
    [122]={"冻伤命中与眩晕","++",function() return tests[16290][2]() end},
    [123]={"暴击后核心省能","5",function() a.values[68]=10000;cast(1010);x.energy=80;start(1040);return x.energy end},
    [124]={"终极扣血护盾","-+",function() roll=.1;start(1140);return p.hp,shields() end},
    [125]={"残血增伤","+",function() p.hp=10;return damage(1010) end},
    [126]={"暴击率转急速","3500",function() a.values[68]=8000;start(1040);return stat(42) end},
    [127]={"巨人体型","0.5",function() roll=.1;start(1010);return P.body(x,core.time) end},
    [131]={"首击暴击","+",function() roll=.9;cast(1040);return crit end},
    [132]={"霜冻结算","+",function() m.tier="boss";return damage(1040,.7) end},
    [133]={"狂热基础强化","10000",function() tick(.1);return stat(32,1) end},
    [134]={"炎魔斩","+",function() cast(1040);return damage(1010,.8) end},
    [135]={"创伤跳伤","+",function() cast(1030);local hp=m.hp;tick(1.1);return hp-m.hp end},
    [136]={"创伤放大","+",function() roll=.9;cast(1030);local hp=m.hp;tick(1.1);return hp-m.hp end},
    [141]={"命中回能","3",function() roll=.1;cast(1040);return x.energy end},
    [142]={"剑舞转盾","+",function() a.values[57]=200;cast(1050);tick(.8);return shields() end},
    [143]={"挑战命中","+",function() roll=.1;return damage(1040,.7) end},
    [144]={"消血回能增伤","-++",function() roll=.1;local n=damage(1040);return p.hp,x.energy,n end},
    [145]={"截脉血量上限","500",function() start(1060);return p.maxHp end},
    [146]={"番天暴击减伤","2500",function() a.values[68]=10000;cast(1040);return stat(133) end},
    [511]={"番天套伤害","+",function() return damage(1040) end},
    [512]={"天锤审判","+",function() return damage(1040,.5) end},
    [513]={"终极体型","0.2",function() start(1140);return P.body(x,core.time) end},
    [521]={"剑舞套伤害","+",function() return damage(1050,.8) end},
    [522]={"剑舞后增伤","2000",function() start(1050);return stat(132) end},
    [523]={"剑舞减终极冷却","-",function() local c=start(1050);x.bar["5"]=1140;x.untilTime[1140]=20;roll=.2;rt:swordHit({volley={art=c}},m);tick(1);return x.untilTime[1140] end},
    [531]={"截脉套伤害","+",function() return damage(1060,.5) end},
    [532]={"裂伤消血护盾","-+",function() roll=.01;cast(1030);return p.hp,shields() end},
    [533]={"延迟伤害","-500",function() return receive(1000) end},
    [611]={"受击转能量上限","2",function() receive(10);start(1140);return stat(94) end},
    [621]={"致死保留生命","1",function() receive(p.hp*10);return math.max(0,p.hp) end},
    [631]={"散件增伤","+",function() return damage(1010) end},
}
local function compareSeason(id)
    local case=assert(cases[id-101000],id)
    local section,name=gear(id)
    local entry=cfg.passives[id]
    paired(id,section,name,case[1],case[2],function() cfg.passives[id]={attrs={},buffs={}} end,
        function() cfg.passives[id]=entry end,case[3])
end
-- 铭印 199203 按减伤后的伤害判定。用当前面板反推普通命中的输入，校验实际掉血。
local function receiveAfterReduction(expected)
    local ctx={trueHit=true}
    local rate=require("hero_damage").incoming(B.enemy(m,core),panel(),1,ctx)
    local before=p.hp
    local actual=receive(expected/rate,ctx)
    assert(actual==expected and before-p.hp==expected,
        ("铭印 199203 预期受伤 %d，结算 %s，扣血 %s"):format(expected,actual,before-p.hp))
end
local marks={
    [101]={"蓄力拳伤","+",function() roll=.05;start(1100);return damage(1010) end},
    [102]={"光束伤害","+",function() return damage(1040,.4) end},
    [103]={"腐化跳伤","+",function() return damage(1030,1.1) end},
    [104]={"光环跳伤","+",function() return damage(1030,1.1) end},
    [105]={"掌控怒吼","+",function() return damage(1100,.5) end},
    [106]={"暴击闪光","+",function() a.values[68]=10000;return damage(1010,1) end},
    [107]={"流星伤害","+",function() return damage(1040,2.3) end},
    [108]={"基础伤害及护盾","++",function() local n=damage(1010);return n,shields() end},
    [109]={"征服急速","800",function() roll=.1;cast(1040);return stat(42) end},
    [110]={"基础眩晕","2",function() roll=.1;cast(1010);return m.heroStun or 0 end},
    [111]={"熔岩伤害","+",function() roll=.1;cast(1040,1041);tick(.8);return units end},
    [112]={"裂口减伤","-",function() cast(1140);return receive(100) end},
    [201]={"寒冷减速","-",function() roll=.05;cast(1010);tick(.8);return B.slowFactor(core,m,false) end},
    [202]={"低血护盾","+",function() receive(1100);tick(.05);return shields() end},
    [203]={"受击核心增伤","+",function() receiveAfterReduction(1500);return damage(1040) end},
    [204]={"核心铭印击飞","+",function() cast(1010);return m.heroStun or 0 end},
    [205]={"核心铭印回血","4000",function() cast(1010);tick(3);return p.hp end},
    [206]={"击退及定身","+-",function() roll=.1;cast(1010);return m.rt.wx,B.slowFactor(core,m,true) end},
    [207]={"核心铭印闪避","2500",function() cast(1010);return stat(8) end},
    [208]={"仙灵伤害","+",function() cast(1130,1132);tick(2);return units end},
    [209]={"核心铭印强化","6000",function() cast(1010);return stat(132) end},
    [210]={"高血减伤","-",function() p.hp=p.maxHp;return receive(1000) end},
    [211]={"体型","0.15",function() return P.body(x,core.time) end},
    [212]={"消血狂热","-+",function() tick(8.1);return p.hp,stat(132) end},
    [213]={"暴击护盾招架","3000",function() a.values[68]=10000;cast(1010,1012);return stat(158) end},
    [214]={"狂锋额外伤害","+",function() return damage(1020,.4) end},
    [215]={"截脉前附加破伤","+",function() roll=.1;local c=start(1040);x.bar["1"]=1030;B.impact(core,c,m);tick(.6);return units end},
    [216]={"剑气次数","5",function() damage(1050,1);return hits end},
    [217]={"踉跄反制","+",function() cast(1060);tick(.5);units=0;rt:strike(m,p,false,false);return units end},
    [218]={"眩晕弱化","+-",function() roll=.01;cast(1040);return m.heroStun or 0,receive(100) end},
    [225]={"破阵冲击","+",function() m.rt.wx=rt.distance+150;return damage(1070,.9) end},
    [226]={"跃空聚敌","-",function() local v=core.monsters[2];v.rt.wx=rt.distance+240;cast(1080);tick(1.3);return math.abs(v.rt.wx-rt.distance) end},
    [227]={"首领震地冷却","-2",function() m.tier="boss";cast(1100);tick(.5);return x.untilTime[1100] end},
    [228]={"玄罡抗暴","4000",function() cast(1090);return stat(120) end},
    [229]={"振军令减终极冷却","-",function() cast(1110);x.bar={["2"]=1040,["5"]=1140};x.untilTime[1140]=15;B.begin(core);return x.untilTime[1140] end},
    [230]={"聚元延长","0.5",function() cast(1120);start(1040);return x.restore end},
    [301]={"附伤概率","500",function() return stat(49) end},
    [302]={"六秒急速","1200",function() tick(6.1);return stat(42) end},
    [303]={"耗能转附伤","+",function() a.values[49]=2000;for i=1,8 do x.energy=100;start(1040) end;return stat(50) end},
    [304]={"持续伤害","2500",function() return stat(51) end},
    [305]={"创伤强化","+",function() cast(1030);tick(1.2);return stat(132) end},
    [306]={"烈毒跳伤","+",function() cast(1030);local hp=m.hp;tick(1.2);return hp-m.hp end},
    [307]={"核心暴伤","2500",function() return stat(36,2) end},
    [308]={"掌控减抗","+",function() a.values[68]=10000;start(1100);return damage(1010) end},
    [309]={"暴率转强化","700",function() a.values[68]=9000;roll=.2;start(1040);return stat(132) end},
    [310]={"减伤","-",function() p.hp=5000;return receive(1000) end},
    [311]={"控制加深","+",function() cast(1100);tick(.4);return damage(1010) end},
    [312]={"随机急速上限","8000",function() roll=.05;tick(12);return stat(42) end},
    [313]={"能量恢复","1500",function() return stat(95) end},
    [314]={"获能减冷却","-",function() x.energy=0;x.untilTime[1100]=80;for i=1,15 do x.energy=0;x.bar={["1"]=1010,["3"]=1100};x.untilTime[1010]=0;B.begin(core) end;return x.untilTime[1100] end},
    [315]={"核心回能","+",function() x.energy=40;start(1040);return x.energy end},
}
local function compareMark(id)
    local rift=require("hero_rift_config")
    local row=rift.markSkills[id]
    local def=marks[id-199000]
    local day="2026-12-21"
    local st=R.restore(R.gear(R.fromProfession(2,day),1,{action="init",seed=7755}))
    st.actor.level=5
    st.skills={active={["1"]=1010},passive={},points={}}
    st.sequence.skills=1
    st.gear.cleared,st.gear.taskIndex,st.gear.riftTask=58,273,2
    local r=require("hero_rift").view(st,day).r
    r.cleared=800
    local M=require("hero_rift_marks")
    local names={}
    local function wear(skill,element)
        local item
        for k,v in pairs(rift.marks)do if v.skill==skill and (not item or item<k) then item=k end end
        M.grant(st,{itemId=assert(item,skill),count=1},"gear")
        local v=r.marks[#r.marks]
        if element then
            for _,level in pairs(rift.markLevels)do
                if level.levelGroup==rift.marks[item].levelGroup then v.level=math.max(v.level,level.level) end
            end
            v.elements={element,element,element,element}
        end
        st=R.gear(st,st.sequence.gear+1,{action="rift",op="wearMark",uid=v.uid,previous=v.level,worn=0,day=day,now=1797811200000})
        r=st.gear.rift
        names[#names+1]=item
    end
    local resonance
    for _,v in ipairs(rift.resonance)do if v.skill==id then resonance=v end end
    if resonance then
        for i=1,resonance.threshold//4 do wear(({199219,199231,199202})[i],resonance.element) end
    else
        wear(id)
        if id==199204 or id==199205 or id==199207 or id==199209 then wear(199108) end
    end
    local section=save.stage({},st).heroResources
    local _,_,flags=M.effects(save.read({heroResources=section}).gear.rift)
    local name=table.concat(names,"+")
    if not def then
        assert(row.applicable==0 and not flags[id])
        begin(section)
        assert(not x.spirit or not x.spirit.flags[id*10])
        print("MARK_EXCLUDED",id,name)
        return
    end
    assert(flags[id],"inactive")
    paired(id,section,name,def[1],def[2],function()
        if resonance then resonance.skill=0 else row.applicable=0 end
    end,function()
        if resonance then resonance.skill=id else row.applicable=1 end
    end,def[3])
    assert(x.spirit.flags[id*10])
    if id==199110 then
        local boosted=damage(1010)
        assert(m.heroStun==2)
        tick(10.1);roll=.3
        assert(damage(1010)<boosted and m.heroStun==2)
    elseif id==199108 then
        local hp=shields()
        cast(1010);assert(shields()==hp)
        tick(5.1);assert(shields()==0)
        cast(1010);assert(shields()==hp)
    elseif id==199202 then
        tick(6.1);receive(100);tick(.1);assert(shields()==0)
    elseif id==199203 then
        tick(2.1)
        local normal=damage(1040)
        tick(3.1)
        receiveAfterReduction(1499)
        assert(damage(1040)==normal)
        receiveAfterReduction(1500)
        assert(damage(1040)>normal)
    elseif id==199207 or id==199209 then
        tick(2.6)
        assert(x.spirit.season.buffs[id*10+1].stop<core.time)
    elseif id==199230 then
        for i=1,10 do x.energy=100;start(1040) end
        assert(x.restore==12)
    end
    local v=r.marks[resonance and #r.marks or 1]
    st=R.gear(st,st.sequence.gear+1,{action="rift",op="wearMark",uid=v.uid,previous=v.level,worn=v.uid,day=day,now=1797811200000})
    GD.main.heroResources=save.stage({},st).heroResources
    core.heroGear.main=GD.main
    B.sync(core)
    assert(not x.spirit or not x.spirit.flags[id*10],"卸下仍生效")
end
local function markSuite()
    local bad,total=0,0
    for id in pairs(require("hero_rift_config").markSkills)do
        total=total+1
        local ok,err=pcall(compareMark,id)
        if not ok then bad=bad+1;print("MARK_FAIL",id,err) end
    end
    print("MARK_TOTAL",total,bad)
    assert(total==75 and bad==0)
end
if arg and arg[1]=="marks" then markSuite();return end
local function season()
    local rift=require("hero_rift_config")
    items={}
    for k in pairs(rift.spirits)do items[#items+1]=k end
    table.sort(items)
    local function load(id)
        begin(gear(id))
        assert(x.spirit.season,id)
        x.energy=100
    end
    for k,row in pairs(rift.sets)do
        local worn,n={},0
        for _,id in ipairs(items)do
            local v=cfg.items[id]
            if v.suit==k and not worn[v.slot] then
                worn[v.slot]={id=id};n=n+1
                local _,pass=Q.effects(worn)
                for _,tier in ipairs(row.tiers)do assert((pass[tier[2]]==true)==(n>=tier[1])) end
            end
        end
    end
    load(101511)
    assert(A.get(panel(),23,1040)>=6000)
    load(101136)
    roll=.9;cast(1030)
    local function woundAmount() return require("hero_bleed").remaining(m.heroWound,Attack.enemy(m,core)) end
    local initial=woundAmount()
    local entry=m.heroWound.map[p]
    entry.flat=101*A.get(panel(),4)
    local before=woundAmount()
    cast(1030)
    local added=woundAmount()-before
    assert(added>0 and math.abs(initial/added-1.8)<.01,"创伤超过阈值后不应继续放大")
    roll=.5;cast(1060);assert(woundAmount()>before)
    roll=.49;cast(1060);assert(woundAmount()<before)
    print("WOUND_LIMIT",initial,added)
    load(101011)
    x.energy=49;local low=start(1040)
    x.energy=50;local high=start(1040)
    assert(A.get(high.panel,35,2)-A.get(low.panel,35,2)==1500)
    tick(2.1);assert(stat(35,2)==A.get(low.panel,35,2))
    load(101512)
    local dmg=damage(1040,.5)
    assert(dmg>0 and x.spirit.season.hammer and hits>=2)
    load(101513)
    start(1140)
    assert(P.body(x,0)==1.2 and A.get(panel(),132)>=3000)
    tick(6.1);assert(P.body(x,core.time)==1)
    load(101522)
    local before=A.get(panel(),132)
    local spin=start(1050)
    assert(A.get(spin.panel,132)==before+2000-4500)
    tick(2.1);assert(A.get(panel(),132)==before)
    load(101523)
    local c=start(1050)
    x.bar["5"]=1140;x.untilTime[1140]=20;roll=.2
    rt:swordHit({volley={art=c}},m);tick(1)
    assert(x.untilTime[1140]<20)
    load(101533)
    p.maxHp,p.hp=10000,10000
    assert(receive(1000)==500)
    tick(.55)
    assert(p.hp==9450,p.hp)
    start(1140)
    assert(#x.spirit.season.delays==0 and A.get(panel(),132)>=1000)
    tick(.6);assert(p.hp==9450)
    load(101532)
    p.maxHp,p.hp=10000,10000;roll=.01
    damage(1030,.3)
    assert(p.hp==7000 and #x.spirit.shields>0 and not m.heroWound)
    load(101532)
    p.maxHp,p.hp=10000,10000;roll=.4
    damage(1030,.3)
    assert(p.hp==10000 and #x.spirit.shields==0 and m.heroWound)
    load(101611)
    damage(1010,.3);receive(10)
    local b=x.spirit.season.buffs
    assert(b[1016111] and b[1016112])
    local cap=A.get(panel(),94)
    start(1140)
    assert(not b[1016111] and not b[1016112] and A.get(panel(),94)==cap+2)
    load(101621)
    receive(p.hp*10);assert(p.hp==1)
    tick(1);receive(100);assert(p.hp==1)
    tick(.6);assert(A.get(panel(),133)>=6500)
    receive(100);assert(p.hp<=0)
    load(101631)
    assert(A.get(panel(),132)>=600 and A.get(panel(),133)>=300)
    SB.sync(x,{spirits={ordinary=true}},core.time)
    assert(not x.spirit.season)
    print("S1_SET","6 suits / wear, combat and timers OK")
    local count,bad=0,0
    local function exercise(id)
        load(id)
        roll=.01
        p.maxHp,p.hp=100000,50000
        for _,k in ipairs({1010,1020,1030,1040,1050,1060,1070,1100,1140,1150})do
            x.energy=100
            m.hp=m.maxHp
            m.moveSlowTo=core.time+2
            cast(k)
            tick(.8)
            receive(50,{trueHit=true,crit=true,kind="HurtDot"})
        end
        tick(1.1)
    end
    for id in pairs(rift.passives)do
        if not ordinary.passives[id] then
            count=count+1
            local ok,err=pcall(function() compareSeason(id);exercise(id) end)
            if not ok then bad=bad+1;print("S1_FAIL",id,err) end
        end
    end
    print("S1_PAIRED",count,bad)
    assert(count==77 and bad==0)
end
if arg and arg[1]=="season" then season();return end
local function run()
    local bad=0
    for _,id in ipairs(ids)do
        local ok,err=pcall(check,id)
        if not ok then bad=bad+1;print("SPIRIT_FAIL",id,cfg.passives[id].buffs[1],err) end
    end
    local ok,err=pcall(edges)
    time=prevTime
    assert(ok,err)
    print("SPIRIT_TOTAL",#ids,#ids-bad,bad)
    assert(#ids==169 and bad==0)
    season()
    markSuite()
end
run()
