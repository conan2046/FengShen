-- 离线主线结算。广告使用完成标记，SDK 成功与否由 UI 入口另验。
package.path="scripts/?.lua;"..package.path
local R,S,P=require("hero_resources"),require("hero_resource_save"),require("hero_companions")
local roster,gear,A=require("hero_pet_roster"),require("hero_gear"),require("hero_attributes")
do
    local V=require("hero_reward_view")
    local seen={}
    for _,s in ipairs(P.cfg.species) do
        local palette=V.petPalette(s)
        local row=V.describe(s.item)
        assert(row.quality==R.item(s.item).quality and row.border==palette.edge and row.base==palette.fill)
        local color=table.concat(palette.edge,",")
        assert(not seen[color] or seen[color]==s.q)
        seen[color]=s.q
    end
    local n=0
    for _ in pairs(seen) do n=n+1 end
    assert(n==5)
    local lion=P.items[6018]
    local edge=V.petPalette(lion).edge
    assert(lion.q==4 and edge[1]>edge[2] and edge[2]>edge[3])
    print("PASS pet frames",#P.cfg.species,n)
end
local st=R.gear(R.fromProfession(2,"2026-12-23"),1,{action="init",seed=85})
st.actor.title,st.actor.level,st.actor.experience=10,103,0
st.items["106"]=100
local pets={formation={"6030_1","",""}}
local function commit(req)
    local seq=(st.sequence.companions or 0)+1
    local nextState=R.companions(st,seq,req,pets)
    local read=S.read(S.stage({},nextState))
    assert(select(2,R.companions(read,seq,req,pets)).duplicate)
    st=read
end
local function reject(req)
    local original=st
    assert(not pcall(commit,req) and original==st)
end
commit{action="open"}
local info=P.refreshInfo(st)
assert(info.left==3 and not info.privileged and info.remaining==20)
local function video()
    return {action="video",round=st.companions.round,day=P.refreshInfo(st).day,videoCompleted=true}
end
reject{action="video",round=1,day=info.day}
reject{action="video",round=1,day=info.day-1,videoCompleted=true}
local first=video()
commit(first)
reject(first)
commit(video())
commit(video())
reject(video())
assert(st.items["106"]==100 and P.refreshInfo(st).left==0)
assert(P.refreshInfo(st,os.time()+86400).left==3)
local function paid()
    commit{action="refresh",round=st.companions.round}
end
paid()
assert(st.items["106"]==90 and P.refreshInfo(st).left==0 and P.refreshInfo(st).remaining==20)
st.privilegeCards={{id=2,expireTime=os.time()-1}}
assert(not P.refreshInfo(st).privileged)
st.privilegeCards[1].expireTime=0
st.companions.wish,st.companions.misses=6026,5
st.companions.pity=19
paid()
local hits=0
for _,r in ipairs(st.companions.offers) do
    if P.items[r.item].q==5 then hits=hits+1;assert(r.item==6026) end
end
assert(hits==1 and st.companions.misses==0 and st.companions.pity==0)
local before=st.companions.pity
commit{action="wish",id=6025}
assert(before==st.companions.pity)
print("PASS video limits, day, currency, stale requests, lifetime and wish guarantees")
local group=P.cfg.books[1]
do
    local bag={items={},companions={claimed={},talents={}}}
    local blank=roster.read({},bag)
    assert(not blank.canStar and not blank.canClaim)
    local g=P.cfg.books[#P.cfg.books]
    for _,id in ipairs(g.members) do bag.items[tostring(id)]=1 end
    local v=roster.read({},bag)
    assert(v.canClaim and v.firstClaim==#P.cfg.books and not v.canStar)
    bag.companions.claimed[tostring(g.id)]=1
    bag.items[tostring(g.members[1])]=2
    local v2=roster.read({},bag)
    assert(v2.canStar and not v2.canClaim and not v2.firstClaim)
end
for _,id in ipairs(group.members) do st.items[tostring(id)]=1 end
st.items["6020"]=2
local req={action="book",id=group.id,level=0,materials={"6020_2"}}
reject(req)
commit{action="claim",id=group.id}
reject(req)
st.companions.growth={["6030_1"]={level=1,star=3,floorLevel=1,awake=0,ids={},ranks={}}}
local upgraded=roster.read(pets,st)
assert(upgraded.byGroup[group.id].canUpgrade and not upgraded.canClaim)
local function stats()
    local a=gear.panel(st,nil,nil,nil,pets)
    return {A.get(a,4),A.get(a,5),A.get(a,6),A.get(a,47),A.get(a,48)}
end
local base=stats()
local beforePanel=gear.panel(st,nil,nil,nil,pets)
reject{action="book",id=group.id,level=0,materials={"6030_1"}}
reject{action="book",id=group.id,level=0,materials={"6020_2","6020_2"}}
commit(req)
reject(req)
assert(st.items["6020"]==1 and st.companions.bookLevels["1"]==1)
local nextStats=stats()
local totals=roster.bookAttributes(st.companions)
for i=1,5 do
    assert(totals[i].scale+totals[i].up==group.levels[1][i+3])
    assert(nextStats[i]>base[i],"missing attribute "..i)
end
print("PASS book",table.concat(base,","),"->",table.concat(nextStats,","))
local afterPanel=gear.panel(st,nil,nil,nil,pets)
local dummy=A.calculate({{4,4000},{5,150},{6,100000}}, {})
local function damage(a,b)
    local ctx={kind="HurtAttack",element="Phy",level=1,scale={10000},critical=false}
    return require("hero_damage").direct(a,b,ctx,function(lo,hi)
        if lo then return (lo+hi)//2 end
        return .5
    end).totalHurt
end
local out1,out2=damage(beforePanel,dummy),damage(afterPanel,dummy)
local in1,in2=damage(dummy,beforePanel),damage(dummy,afterPanel)
assert(out1<out2 and in1>in2)
print("PASS fixed roll damage",out1,out2,in1,in2)
for _,g in ipairs(P.cfg.books) do
    for lv,row in ipairs(g.levels) do
        assert(row[4]==row[5] and row[5]==row[6])
        local a=roster.bookAttributes({bookLevels={[tostring(g.id)]=tostring(lv)}})
        for i=1,5 do assert(a[i].up+a[i].scale==row[i+3]) end
    end
end
print("PASS all 1300 book levels")
