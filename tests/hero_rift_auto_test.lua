-- 隔离档，不请求广告。通过正式 gear 事务验证计时、预算和掉落回执。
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
local A=require("hero_rift_auto")
local function change(s,req)
    req.action,req.day,req.now="rift",req.day or day,req.now or now
    return R.gear(s,s.sequence.gear+1,req)
end
assert(cfg.season[1].autoHours==24)
for _,card in pairs(cfg.cards) do
    for _,perk in ipairs(card.perks) do assert(perk~=22,"月卡不再提供自动挑战") end
end
local palette=require("hero_gear_view_config").palette
assert(A.qualityName(1)==palette[2].name.."及以下")
for i=2,9 do assert(A.qualityName(i)==palette[i+1].name) end
assert(A.tiers({normal=true})==7)
local s=prepare(8788)
s.gear.riftTask=nil
local v=Q.view(s,day)
assert(v.guide and A.remaining(v.r,now)==0)
assert(not pcall(change,s,{op="unlockAuto",videoCompleted=false}))
local trial=change(s,{op="unlockAuto",videoCompleted=true})
assert(not s.gear.rift.autoUntil and not s.gear.rift.autoPrefs)
s=S.read(S.stage({},trial))
local r=s.gear.rift
assert(A.remaining(r,now)==86400 and A.remaining(r,now+86399999)==1)
assert(A.remaining(r,now+86400000)==0)
assert(not pcall(change,s,{op="unlockAuto",videoCompleted=true}))
assert(change(s,{op="hunt",target=1}).gear.rift.hunt==1)
local renewed=change(s,{op="unlockAuto",videoCompleted=true,now=now+86400000,day="2026-12-22"})
assert(A.remaining(renewed.gear.rift,now+86400000)==86400)
assert(R.balance(s,2000001)==9 and r.extra==0)
s.gear.riftTask=2
local d={left={id=1,stars=3},right={id=2,stars=1}}
assert(A.door(d,1)==1 and A.door(d,2)==2)
d.right.kind=12;assert(A.door(d,1)==2)
d.left.kind=12;assert(A.door(d,2)==1)
d.left.kind,d.right.kind,d.right.stars=1,1,3
assert(A.door(d,1)==1 and A.door(d,2)==1)
local p=A.settings(s,Q.view(s,day),cfg.floors[1031],1,{["2000004"]=1})
assert(p.level==2 and p.budget==9 and cfg.season[1].autoNextSeconds==3)
assert(A.maxBudget(9,5)==5 and A.maxBudget(9,3)==9 and A.maxBudget(9,1)==9)
p.budget=2
local function run(state,plan)
    local req=assert(A.prepare(state,Q.view(state,day),plan,now))
    req.play=function(kind,view)
        if kind=="door" then return A.door(view,plan.road) end
        return 1
    end
    local nextState,result=change(state,req)
    assert(not result.failed and result.floor)
    return nextState,result,A.advance(req)
end
s=change(s,{op="autoPlan",settings=p})
s=S.read(S.stage({},s))
assert(s.gear.rift.autoPrefs["1"].budget==2)
local first,result,more=run(s,p)
assert(more and p.budget==1 and R.balance(first,2000001)==8 and R.balance(first,2000004)==0)
assert(first.gear.rift.cleared==31 and first.gear.rift.autoPrefs["1"].budget==2)
local second,again,repeatMore=run(first,p)
assert(not repeatMore and again.floor==32 and second.gear.rift.cleared==32 and R.balance(second,2000001)==7)
assert(not A.prepare(second,Q.view(second,day),p,now))
local step=A.settings(first,Q.view(first,day),cfg.floors[1031],1)
assert(step.level==2 and step.budget==8)
step.level=1
assert(A.prepare(first,Q.view(first,day),step,now).floor==1031)
step.level=2
assert(A.prepare(first,Q.view(first,day),step,now).floor==1032)
assert(not A.prepare(first,Q.view(first,day),step,now+86400000))
-- 老档曾有铭印托管勾选。恢复偏好时忽略它，照常保留铭印及其回执。
local old=first.gear.rift.autoPrefs["1"]
old.recycleMarks,old.markGrades=1,31
local salvage=A.settings(first,Q.view(first,day),cfg.floors[1031],1)
assert(salvage.markGrades==nil and salvage.recycleMarks==nil)
assert(A.tiers(Q.view(first,day))==9)
assert(A.unlocked(Q.view(first,day),3) and not A.unlocked(Q.view(first,day),4))
salvage.qualities=127
assert(not A.prepare(first,Q.view(first,day),salvage,now))
salvage.qualities=7
local ns,receipt=run(first,salvage)
local _,_,all=require("hero_spirit").index(ns)
for _,uid in ipairs(result.powerIds) do assert(all[uid],"原背包器灵被分解") end
assert((receipt.autoSalvaged or 0)>0)
assert(#receipt.powerIds+receipt.autoSalvaged==#again.powerIds)
assert(#require("hero_reward_view").riftRows(receipt)>0)
local sample=S.read(S.stage({},first))
local marks=require("hero_rift_marks")
local added={itemId=2001101,count=2}
marks.grant(sample,added,"riftSeason")
local uid=assert(result.powerIds[1])
local drops={grants={{kind="power",count=1},added},powerIds={uid}}
A.salvage(sample,drops,{decompose=1,qualities=511,recycleMarks=1,markGrades=31},function()end)
assert(drops.autoSalvaged==1 and drops.grants[1]==added and added.count==2)
for _,id in ipairs(added.markIds) do assert(marks.find(sample.gear.rift,id)) end
print("rift auto ok",receipt.autoSalvaged,"salvaged",#receipt.powerIds,"kept")
