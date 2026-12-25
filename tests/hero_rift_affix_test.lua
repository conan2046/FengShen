-- 正式房间和抽取配置。下半段控制词缀组合与时钟，单独验证触发边界。
local Q=require("hero_rift")
local S=require("hero_resource_save")
local R=require("hero_resources")
local cfg=Q.cfg
local day,now="2026-12-21",1797811200000
local function prepare(seed)
    local st=R.restore(R.gear(R.fromProfession(2,day),1,{action="init",seed=7755}))
    st.actor.title,st.actor.level,st.actor.experience=10,103,0
    st.gear.cleared,st.gear.taskIndex,st.gear.riftTask=58,273,2
    st.gear.worn.weapon.attrs[1][2]=100000000
    st.gear.worn.weapon.attrs[2][2]=10000000
    st.skills={active={["1"]=1010,["2"]=1050},passive={},points={}}
    st.sequence.skills=1
    local r=Q.view(st,day).r
    r.cleared,r.pity=30,1
    st.random.riftSeason=seed
    st.items["2000001"]=9
    st.items["2000004"]=1
    return st
end
local F=require("hero_rift_affix")
local Rooms=require("hero_rift_rooms")
local A=require("hero_attributes")
local random=require("hero_random")
local count,seen=0,{}
assert(cfg.floors[2].fight==4153158)
for _,f in pairs(cfg.floors) do
    count=count+1
    local candidates=F.candidates(f)
    assert(#candidates==(f.season==0 and 18 or 23))
    local pool={}
    for i,d in ipairs(candidates) do
        assert(not pool[d.id] and (i==1 or d.sort<candidates[i-1].sort))
        assert(not F.description(d):find("{",1,true))
        pool[d.id]=true
    end
    for k,n in ipairs({0,1,3,4}) do
        local seed=8171*f.id+19
        local a,b=F.roll(f,k,random(seed)),F.roll(f,k,random(seed))
        assert(#a==n)
        local unique={}
        for i,id in ipairs(a) do
            assert(pool[id] and not unique[id] and b[i]==id)
            unique[id],seen[id]=true,true
        end
    end
end
assert(count==1040)
for id in pairs(cfg.affixes) do assert(seen[id],id) end
local f=cfg.floors[1031]
local function run(legacy)
    local labels={}
    local kills=Rooms.run(prepare(1),f,1,nil,function(kind,v)
        if kind=="door" then return v.right.id end
        if kind=="frame" then
            for _,m in ipairs(v.core.monsters) do
                if legacy then assert(not m.riftAffix)
                elseif not m.checked then
                    m.checked=true
                    local n=#m.riftAffix.ids
                    assert(n==({0,1,3,4})[cfg.monsters[m.tid].kind])
                    if n>0 then labels[#labels+1]=m.riftAffix.label end
                end
            end
        end
        return 1
    end,nil,nil,nil,legacy)
    assert(kills)
    return table.concat(labels,"/")
end
local sample=run(false)
assert(sample:find("首领") and sample==run(false) and run(true)=="")
print("rolls",count,sample)
local core,rt=Rooms.newField(prepare(1),nil,1)
F.install(core,f,1)
local function monster(...)
    local m={alive=true,rt={wx=rt.distance},name="妖兽",__isMonster=true,tier="normal",
        heroPanel=A.calculate({{4,100000},{5,100},{6,100000}},{}),hitFlash=0}
    F.spawn(core,m,3,{...})
    core.monsters={m}
    return m
end
local function tick(n) core.time=core.time+n;F.tick(core) end
local function hit(m,n,usage,kind)
    core:applyDamage(m,n,"试剑",true,nil,false,{kind=kind or "HurtSkill",usage=usage})
end
local m=monster(70003,70013,70014,70015,70016,70020,70021,70053)
for k,n in pairs({[74]=2500,[75]=12000,[47]=5000,[8]=3000,[72]=3000,[42]=4000,
    [44]=4000,[65]=5000,[67]=5000,[158]=6000,[159]=6000}) do
    assert(A.get(m.heroPanel,k)==m.riftAffix.base[k]+n,k)
end
assert(m.hp==130000 and m.maxHp==m.hp)
m=monster(70017)
assert(not F.control(m,core.time))
m=monster(70074)
for i=1,5 do assert(F.control(m,core.time) and m.riftAffix.layers==5-i) end
tick(9);assert(m.riftAffix.layers==0)
tick(1);assert(m.riftAffix.layers==5)
m=monster(70075)
hit(m,5000);assert(not F.control(m,core.time))
hit(m,5001);assert(F.control(m,core.time) and A.get(m.heroPanel,48)==m.riftAffix.base[48]-10000)
tick(4);assert(not F.control(m,core.time))
m=monster(70052)
hit(m,1,2,"HurtDot");assert(m.atk==100000)
for i=1,101 do hit(m,1) end
assert(m.atk==150000)
m=monster(70067)
m.hp=50000
for i=1,20 do F.dotApplied(m) end
local hp=m.hp
F.dotApplied(m);assert(hp>50000 and m.hp==hp)
m=monster(70050)
hit(m,70000);assert(not m.riftAffix.recovered)
hit(m,1)
for _=1,11 do tick(1) end
assert(m.hp==59999,m.hp)
m=monster(70051,70065)
m.heroStun=100;m.burns={a=true}
tick(2)
local ctx={kind="HurtSkill"}
assert(not F.block(m,{kind="HurtDot"}) and F.block(m,ctx) and F.block(m,ctx) and not F.block(m,ctx))
tick(18);assert(m.heroStun==0 and not next(m.burns))
local p=core.player
m=monster(70072)
local before=p.hp
hit(m,100,1);assert(p.hp==before)
hit(m,100,2);assert(p.hp==before-200,p.hp-before)
hit(m,100,2);assert(p.hp==before-200)
tick(6);hit(m,100,2);assert(p.hp==before-400)
m=monster(70030,70040,70041,70042)
tick(1)
assert(core.riftSlow==.3 and core.riftWither==.5 and core.riftDrain==.5)
assert(A.get(m.heroPanel,47)==m.riftAffix.base[47]+2500)
before=p.hp
core:healPlayer(100);assert(p.hp==before+50)
m.rt.wx=rt.distance+361
tick(1)
assert(not core.riftSlow and not core.riftWither and not core.riftDrain)
for _,id in ipairs({70001,70002}) do
    m=monster(id)
    before=p.hp
    tick(1);assert(p.hp<before,id)
    m.rt.wx=rt.distance+361
    before=p.hp
    tick(1);assert(p.hp==before)
end
print("rift affix checks OK")
