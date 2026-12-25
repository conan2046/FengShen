-- 独立 Lua 进程运行，测试档通过真实首件任务标记控制开放。
package.path="scripts/?.lua;"..package.path
local function transactions()
local R,save,sp=require("hero_resources"),require("hero_resource_save"),require("hero_special")
local tasks=require("hero_main_task_rows_01")
local old=tasks[272][1]
assert(old==1208)
assert(not require("hero_main_task").claimed({gear={taskIndex=99999}},1206))

local Q=require("hero_spirit")
local st=R.fromProfession(2,"2026-12-21")
st=R.gear(st,1,{action="init",seed=101})
st.actor.level=5
st.gear.taskIndex=272
assert(not Q.open(st))
st.gear.riftTask=1
assert(Q.open(st))
st.powers={nextId=1,list={}}
local function grant(id,uid)
 local v=sp.generate(id,50,34,uid,1000,130013143+uid*199)
 st.powers.list[uid]=v
 st.powers.nextId=uid+1
 return v
end
local wore={10006011,10016021,10026031,10027041,10004051,10003061,10028071,10003081,10004091,10047101,10003111,10004121}
local ids={10006071,10006022,10004041,10006012,10003051,10006081,10016091,10004031,10003121,10002041,10004111,10003061,10004081,10006017,10026021,10003101,10004051,10002071,10002011,10004061,10003111,10003031,10004091,10003071}

st.powers.levels={}
for i,id in ipairs(wore)do grant(id,i);st.powers.levels[tostring(i)]=34 end
for i,id in ipairs(ids)do grant(id,i+12) end
local function act(a)
 st=R.spirit(st,(st.sequence.spirit or 0)+1,a)
 st=save.read(save.stage({},st))
end
for i=1,12 do act{action="equip",uid=i,previous=0} end

local function reject(req)
 local before=st.sequence.spirit
 local ok=pcall(R.spirit,st,before+1,req)
 assert(not ok and st.sequence.spirit==before,req.action)
end
local _,bag,all=Q.index(st)
assert(#bag==24)
-- 固定装配下，相对同槽空置的战力增量。候选评分不能改变已装配的肩甲。
local function checkScore(uid,expected)
 local v=assert(all[uid])
 local actual=Q.score(st,v)
 assert(actual==expected,("器灵 %d 评分应为 %d，实为 %s"):format(v.id,expected,tostring(actual)))
end
checkScore(3,1266)
checkScore(20,972)
checkScore(7,13000)
assert(st.skills.powerSlots["3"]==3)
local req={action="passiveLoadout",slots={},read={},previous=st.sequence.skills,powers=st.skills.powerSlots}
st=R.skills(st,st.sequence.skills+1,req)
assert(st.skills.powerSlots["3"]==3)
act{action="lock",uid=20}
reject{action="salvage",ids={20}}
reject{action="salvage",ids={3}}
act{action="lock",uid=20}
reject{action="salvage",ids={20,20}}
reject{action="roll",uid=20,index=1,cost=1}
reject{action="upgrade",cost=40,steps=1}
st.items["120"]=40
local levels,n,cost=Q.plan(st)
assert(n==1 and cost==40 and levels[1]==35)
act{action="upgrade",steps=n,cost=cost}
assert(st.items["120"]==0 and st.powers.levels["1"]==35)
st.items["121"]=1
act{action="roll",uid=20,index=1,cost=1}
assert(st.powers.pending and st.items["121"]==0)
reject{action="salvage",ids={20}}
reject{action="roll",uid=20,index=2,cost=2}
local e=st.powers.pending.entry
act{action="choose",uid=20,replace=true}
assert(not st.powers.pending and st.powers.list[20].randomAttributes[1].entryId==e.entryId)
reject{action="choose",uid=20,replace=true}
st.items["121"]=5
act{action="roll",uid=20,index=2,cost=2}
act{action="choose",uid=20,replace=false}
reject{action="roll",uid=20,index=3,cost=3}
assert(st.items["121"]==3 and Q.returns(st,st.powers.list[20])[121]==5)
print("save,lock,refine,upgrade OK")

act{action="salvage",ids={20}}
assert(st.items["120"]==81 and st.items["121"]==8)
local copy,receipt=R.spirit(st,st.sequence.spirit,{action="salvage",ids={20}})
assert(receipt.duplicate and copy==st and #st.powers.list==35)
reject{action="salvage",ids={20}}
assert(not pcall(R.skills,st,st.sequence.skills+1,req))
print('salvage and replay OK')
local A=require("hero_attributes")
local B=require("hero_skill_battle")
local GD=require("gamedata")
local H=require("hero_gear_battle")
local T=require("battle_realtime_data")
local RT=require("battle_realtime")
local Battle=require("battle")
local prevTime=time
time={GetElapsedTime=function()return 1 end}
GD.LoadAll()
local function attack()
 local run={mode="main",layer=1,bestLayer=1,bestWave=1,startWave=1,alloc={},bag={},equip=GD.defaultEquip(),
    locked={},dex={},free=0,kills=0,simSeed=123}
 GD.main={equipmentState=assert(require("equipment").NewState()),bestLayer=1,battleMode="realtime",
    heroResources=save.stage({},st).heroResources}
 GD.session.mode="main";GD.session.run=run
 local core=Battle.new(run,T)
 core:applyPassives()
 local rt=RT.new(core)
 rt:Begin()
 core:startNextWave()
 rt:spawnCurrentWave()
 local m=assert(core.monsters[1])
 m.rt.wx=rt.distance
 m.hp,m.maxHp=10000000,10000000
 local a=H.panel()
 local x=assert(B.sync(core))
 x.random=function(lo,hi) if lo then return (lo+hi)//2 end return .51 end
 local cast={s=require("hero_skill").byId[1050],panel=a,owner=x,wave=core.wave,v=0,q=0}
 local hits,sum=0,0
 core.events.onDamage=function(target,n)
    if target==m then hits,sum=hits+1,sum+n end
 end
 B.impact(core,cast,m)
 for i=1,120 do core.time=i/60;B.tick(core) end
 assert(hits==6 and #x.queue==0 and sum==10000000-m.hp)
 return 10000000-m.hp,A.get(a,23,1050),A.get(a,49)
end
local initial=attack()
act{action="equip",uid=34,previous=3}
local two,bonus,proc=attack()
-- 相同装备和随机序列，仅临时抬高两件门槛，分离换甲属性与套装本身的影响。
local tier=Q.cfg.sets[Q.cfg.items[wore[4]].suit].tiers[1]
assert(tier[1]==2 and tier[2]==1706)
tier[1]=3
local control=attack()
tier[1]=2
assert(two>control)
print("fixed loadout, tier off/on",control,two)
act{action="equip",uid=15,previous=4}
local one,base,plain=attack()
act{action="equip",uid=4,previous=15}
local restored=attack()
assert(restored==two and two>one and bonus-base==10000 and proc-plain==2000)
print("six hits",initial,two,one,restored)
time=prevTime
st.gear.riftTask=nil
assert(not Q.open(st) and not pcall(R.spirit,st,st.sequence.spirit+1,{action="lock",uid=2}))
end
local function legacy()
local R=require("hero_resources")
local C=require("hero_special_config")
local S=require("hero_special")
local skill=require("hero_skill")
local lookup=require("hero_config_pages")
local group,entry=lookup(C.groups),lookup(C.entries)
local st=R.fromProfession(2,"2026-12-21")
st=R.gear(st,1,{action="init",seed=101})
st.actor.level=5
local function sample()
 for _,page in ipairs(C.powers)do
  for id,row in pairs(require(page.module))do
   if row.profession==2 and row.season==1 then
    for _,g in ipairs(row.groups)do for _,k in ipairs(group(g).entries)do
     if entry(k[1]).effect[1]==147 then
      for i=1,90 do
       local v=S.generate(id,1,0,1,1,79999+52391*i)
       for _,e in ipairs(v.randomAttributes)do
        if e.type==147 and skill.byId[e.arg] and not skill.byId[e.arg].slot then return v,e end
       end
      end
     end
    end end
   end
  end
 end
end
local v,e=sample()
st.powers={nextId=2,list={v}}
st=R.restore(st)
local prev=require("hero_gear").panel(st)
st=R.skills(st,1,{action="passiveLoadout",previous=0,slots={},read={},powers={[tostring(v.type)]=1}})
local save=require("hero_resource_save")
st=save.read(save.stage({},st))
local a=require("hero_attributes")
local after=require("hero_gear").panel(st)
assert(a.get(after,147,e.arg)-a.get(prev,147,e.arg)==e.up)
print('147 legacy',v.id,e.arg,e.up,#skill.powerAttributes(st))
st=R.skills(st,2,{action="passiveLoadout",previous=1,slots={},read={},powers={}})
assert(a.get(require("hero_gear").panel(st),147,e.arg)==a.get(prev,147,e.arg))
print('legacy remove OK')
end
local function catalog()
    local cfg=require("hero_spirit_config")
    local View=require("hero_reward_view")
    local n=0
    for id,row in pairs(cfg.items)do
        local r=View.describe(id)
        assert(r.quality==row.quality and r.spirit==row and #r.description>0,id)
        n=n+1
    end
    assert(n==265)
end
local function timed()
local old=package.loaded.hero_gear_battle
local A=require("hero_attributes")
local B=require("hero_spirit_battle")
local core={time=0,player={hp=1000,maxHp=1000}}
local a=A.calculate({{4,100},{5,100},{6,1000},{94,100}}, {})
a.spirits={[16060]=true,[15070]=true,[15100]=true,[15110]=true,[16100]=true,[16490]=true,[16080]=true,[16260]=true}
local roll=.2
local x={rage=0,random=function()return roll end}
B.sync(x,a,0)
local empowered=B.castPanel(x,1050,a)
assert(A.get(empowered,123)-A.get(a,123)==10000 and B.castPanel(x,1040,a)==a)
local F=require("hero_rune_battle")
local function fixed()return .45 end
local skill=require("hero_skill").byId[1050]
assert(F.check(105110,skill,empowered,fixed) and not F.check(105110,skill,a,fixed))
B.cast(core,x,1010,1)
assert(A.get(B.panel(core,x,a),42)==0)
roll=.19999
B.cast(core,x,1010,1)
assert(A.get(B.panel(core,x,a),42)==2500)
assert(B.critical(x,2,.45) and not B.critical(x,2,.451) and not B.critical(x,1,.3))
for i=1,7 do B.hit(x,1030,0) end
assert(A.get(B.panel(core,x,a),8)==1500)
assert(B.guard(core,x,1000)==999)
core.time=4
assert(B.guard(core,x,1000)==1000)
core.time=6
assert(A.get(B.panel(core,x,a),42)==0)
B.cast(core,x,1090,3)
assert(A.get(B.panel(core,x,a),48)==1500)
core.time=12
assert(A.get(B.panel(core,x,a),8)==0 and A.get(B.panel(core,x,a),48)==0)
local sum=0
package.loaded.hero_gear_battle={panel=function()return a end}
B.tick(core,x,function(_,_,n) sum=sum+n end)
assert(sum==40)
x.rage=14
B.rage(x,12)
assert(A.get(B.panel(core,x,a),54)==2000)
core.time=14
B.tick(core,x,function(_,_,n) sum=sum+n end)
assert(sum==48 and A.get(B.panel(core,x,a),54)==0)
core.time=30
assert(B.guard(core,x,1100)==999)
a.spirits=nil
B.sync(x,a,30)
assert(B.panel(core,x,a)==a and B.guard(core,x,1100)==1100)
print("proc, timer, guard, stacks, unequip OK")
package.loaded.hero_gear_battle=old
end
catalog()
transactions()
legacy()
timed()
