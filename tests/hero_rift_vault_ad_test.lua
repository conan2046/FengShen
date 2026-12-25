-- 隔离档，显式注入完成标记，不向平台请求广告。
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
local function tx(s,req)
    req.action,req.day,req.now="rift",req.day or day,req.now or now
    local n=s.sequence.gear+1
    local staged,result=S.prepare(S.stage({},s),"gear",n,req)
    local same,again=S.prepare({heroResources=staged},"gear",n,req)
    assert(same==staged and again.duplicate)
    return S.read({heroResources=staged}),result
end
for _,card in pairs(cfg.cards) do
    for _,perk in ipairs(card.perks) do assert(perk~=27) end
end
local s=prepare(1)
s.privilegeCards={{id=5,expireTime=0}}
local w=Q.view(s,day,false,now).week
assert(not Q.vaultUnlocked(w,7) and not Q.vaultUnlocked(w,8) and not w.extra and select(2,Q.ready(w))==6)
assert(not Q.vaultPreview(s,w,7))
local ad={op="unlockVault",week=1,slot=7,videoCompleted=true}
local right={op="unlockVault",week=1,slot=8,videoCompleted=true}
assert(not pcall(tx,s,{op="unlockVault",week=1,slot=7,videoCompleted=false}))
assert(not pcall(tx,s,{op="unlockVault",week=1,slot=8,videoCompleted=true,day="2026-12-28",now=now+7*86400000}))
for _,slot in ipairs({false,1,6,7.5,9,"7"}) do
    assert(not pcall(tx,s,{op="unlockVault",week=1,slot=slot or nil,videoCompleted=true}))
end
local singleRight,ack=tx(s,right)
w=singleRight.gear.rift.current
assert(ack.vaultWeek==1 and ack.vaultSlot==8 and not w.adUnlocked and not w.extra and select(2,Q.ready(w))==7)
assert(not Q.vaultPreview(singleRight,w,7) and Q.vaultPreview(singleRight,w,8))
assert(not pcall(tx,singleRight,right))
local run={op="challenge",floor=1031,count=1,gift=2000004}
local partial,report=tx(singleRight,run)
assert(report.kills>0 and partial.gear.rift.current.cells[7].progress==0)
assert(partial.gear.rift.current.cells[8].progress==math.min(report.kills,Q.target(Q.slot(w,8))))
local unlocked=tx(singleRight,ad)
w=unlocked.gear.rift.current
assert(select(2,Q.ready(w))==8 and Q.vaultPreview(unlocked,w,7) and Q.vaultPreview(unlocked,w,8))
assert(not pcall(tx,unlocked,ad))
local nextState,receipt=tx(unlocked,run)
for i=7,8 do assert(nextState.gear.rift.current.cells[i].progress==math.min(receipt.kills,Q.target(Q.slot(w,i)))) end
local v=Q.view(unlocked,"2026-12-28",false,now+7*86400000)
assert(select(2,Q.ready(v.r.current))==6)
for _,flag in ipairs({"monthly","adUnlocked"}) do
    local old=prepare(1)
    old.gear.rift.current[flag]=1
    assert(select(2,Q.ready(Q.view(old,day).week))==8 and not pcall(tx,old,ad))
end
for i=1,6 do singleRight.gear.rift.current.cells[i].level=60 end
assert(not pcall(tx,singleRight,{op="open",week=1}))
singleRight.gear.rift.current.cells[8].level=60
local seven=tx(singleRight,{op="open",week=1})
assert(not seven.gear.rift.current.cells[7].reward and seven.gear.rift.current.cells[8].reward)
assert(not pcall(tx,seven,ad) and not pcall(tx,seven,{op="claim",week=1,slot=7}))
local _,picked=tx(seven,{op="claim",week=1,slot=8})
assert(#picked.grants==1)
for i=1,6 do s.gear.rift.current.cells[i].level=60 end
local free=tx(s,{op="open",week=1})
assert(not pcall(tx,free,ad))
local _,single=tx(free,{op="claim",week=1,slot=1})
assert(#single.grants==1)
s.privilegeCards={{id=6,expireTime=0}}
local left=tx(s,ad)
assert(Q.vaultUnlocked(left.gear.rift.current,7) and not Q.vaultUnlocked(left.gear.rift.current,8))
local plus=tx(left,right)
assert(plus.gear.rift.current.extra and not pcall(tx,plus,{op="open",week=1}))
for i=7,8 do plus.gear.rift.current.cells[i].level=60 end
plus=tx(plus,{op="open",week=1})
assert(not pcall(tx,plus,{op="claim",week=1,slot=1}))
local done,pair=tx(plus,{op="claim",week=1,slot=1,second=7})
assert(#pair.grants==2 and not pcall(tx,done,{op="claim",week=1,slot=1,second=7}))
print("vault ad permissions, progress, rollover, 6/7/8 slots and claims OK")
-- 仅赛季实际扣钥匙才计点，达到上限后保留余额。未发奖时不创建实例。
assert((done.gear.rift.keyPoints or 0)==0 and nextState.gear.rift.keyPoints==1)
local box=cfg.keyBoxes[1]
local options=Q.boxOptions()
assert(#options==30 and #Q.boxOptions(2)>0 and box.exchangeFee==500 and box.maxPoints==1500)
local b=prepare(1)
b.gear.rift.keyPoints=1499
b=tx(b,{op="challenge",floor=1031,count=3})
assert(b.gear.rift.keyPoints==1500)
local function draw(s,id)
    return tx(s,{op="keyBox",item=id,serial=s.gear.rift.keyClaims or 0})
end
assert(not pcall(draw,b,9999999))
assert(not pcall(draw,s,options[1].id))
for _,row in ipairs(options) do
    local earned,rec=draw(b,row.id)
    assert(#rec.grants==1 and rec.grants[1].itemId==row.id and #rec.powerIds==1)
    local _,_,all=require("hero_spirit").index(earned)
    local obj=all[rec.powerIds[1]]
    assert(obj.id==row.id and obj.level==Q.boxLevel(b.gear.rift))
    assert(earned.gear.rift.keyPoints==1000 and earned.gear.rift.keyClaims==1)
    assert(not pcall(tx,earned,{op="keyBox",item=row.id,serial=0}))
end
local full=prepare(1)
local limit=require("hero_spirit").bagCapacity
full.gear.rift.keyPoints=500
full.powers={nextId=limit+1,list={}}
for i=1,limit do
    full.powers.list[i]=require("hero_special").generate(options[1].id,60,0,i,now,i)
end
local ok,err=pcall(draw,full,options[1].id)
assert(not ok and tostring(err):find("器灵背包已满",1,true),err)
assert(full.gear.rift.keyPoints==500 and full.powers.nextId==limit+1 and not full.random.riftKeyBox)
local nextWeek=Q.view(R.restore(b),"2026-12-28",false,now+7*86400000)
assert(nextWeek.r.keyPoints==1500 and select(2,Q.ready(nextWeek.r.current))==6)
for i=1,3 do b=draw(b,options[i].id) end
assert(b.gear.rift.keyPoints==0 and not pcall(draw,b,options[1].id))
local normal=prepare(1)
normal.gear.riftTask=nil
normal.items["116"]=5
normal=tx(normal,{op="challenge",floor=1,count=1,normal=true})
assert((normal.gear.rift.keyPoints or 0)==0)
-- 守关任务只计蚀梦秘境成功结算的首领，钥匙倍率不增加击败次数。
local bosses,goals={},0
for _,floor in pairs(cfg.floors) do
    if floor.season==1 then bosses[floor.boss]=true end
end
for _,row in pairs(cfg.vault) do
    if row.goal[1]==110 and row.title:find("守关首领",1,true) then
        assert(bosses[row.goal[2]] and row.title:find(Q.target(row).."次",1,true))
        goals=goals+1
    end
end
assert(goals==11 and Q.target(cfg.vault[6])==6)
assert(normal.gear.rift.current.cells[6].progress==0)
assert(nextState.gear.rift.current.cells[6].progress==1 and b.gear.rift.current.cells[6].progress==1)
local almost=prepare(1)
almost.gear.rift.current.cells[6].progress=5
local finished=tx(almost,{op="challenge",floor=1031,count=1})
local goal=finished.gear.rift.current.cells[6]
assert(goal.progress==6 and goal.level==cfg.floors[1031].powerLevel)
print("vault guards: 11 tasks, normal 0, season 1, triple 1, 5 -> 6 complete OK")
print("key box 30 items, cap, actual consumption, repeated claims, normal exclusion OK")
