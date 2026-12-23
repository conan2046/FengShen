-- 独立 Lua 5.4 验收，使用正式配置和战斗函数，隔离资源存档。
package.path="scripts/?.lua;"..package.path
local R,S,P=require("hero_resources"),require("hero_resource_save"),require("hero_companions")
local roster=require("hero_pet_roster")
local state=R.gear(R.fromProfession(2,"2026-12-23"),1,{action="init",seed=42})
state.actor.title,state.actor.level,state.actor.experience=10,103,0
local old={pets={turtle={owned=true,level=6}},formation={"6005_1","",""}}
local function commit(op)
    local n=(state.sequence.companions or 0)+1
    local nextState,result=R.companions(state,n,op,old)
    local read=S.read(S.stage({},nextState))
    assert(select(2,R.companions(read,n,op,old)).duplicate)
    state=read
    return result
end
local function view(uid)
    return roster.read(old,state).index[uid or "6005_1"]
end
local function rejects(op)
    local before=state
    assert(not pcall(commit,op))
    assert(before==state)
end
do
    local growth=require("hero_pet_growth")
    local party={formation={"6005_1","",""}}
    local check={actor=state.actor,items={["6005"]=1},companions={talents={},claimed={},growth={}}}
    assert(not roster.read(party,check).index["6005_1"].canStar)
    check.items["6005"]=2
    local pair=roster.read(party,check).index
    assert(pair["6005_1"].canStar and not pair["6005_2"].canStar)
    local g=check.companions.growth
    g["6005_2"]={pending={10001}}
    local x=roster.read(party,check)
    assert(not x.index["6005_1"].canStar and #growth.materials(x,x.index["6005_1"])==0)
    g["6005_2"],g["6005_1"]=nil,{star=growth.cfg.rules.starLimit}
    assert(not roster.read(party,check).index["6005_1"].canStar)
end
state.items["6005"]=8
state.items["107"]=99
local level={action="level",uid="6005_1",count=10}
rejects(level)
assert(view().level==1 and state.items["107"]==99)
state.items["107"]=3700
commit(level)
assert(view().level==11 and state.items["107"]==0 and view("turtle").level==6)
rejects{action="release",uid=level.uid}
rejects{action="star",uid=level.uid,material=level.uid}
rejects{action="star",uid="6005_2",material=level.uid}
for i=2,6 do
    commit{action="star",uid=level.uid,material="6005_"..i}
    assert(view().star==i-1 and not view("6005_"..i))
end
assert(view("6005_8") and #view().ids==4)
state.items["111"]=80
local wash={action="wash",uid=level.uid,locks={[1]=true}}
local original=table.concat(view().ids,",")
rejects{action="wash",uid=level.uid,locks={true,true,true,true}}
commit(wash)
assert(view().pending[1]==view().ids[1] and state.items["111"]==40 and not view().canStar)
rejects(wash)
rejects{action="reset",uid=level.uid}
commit{action="discard",uid=level.uid}
assert(table.concat(view().ids,",")==original and state.items["111"]==40)
commit(wash)
local ids=table.concat(view().pending,",")
commit{action="keep",uid=level.uid}
assert(not view().pending and table.concat(view().ids,",")==ids)
state.items["105"]=120
local prior=state.items["107"]
commit{action="reset",uid=level.uid}
assert(state.items["105"]==0 and state.items["107"]==prior+3700 and view().level==1 and view().star==5)
commit{action="release",uid="6005_7"}
assert(state.items["107"]==prior+3700+1280 and not view("6005_7") and view("6005_8"))
state.items["6005"]=state.items["6005"]+1
assert(view("6005_9") and not view("6005_2"))
state.items["107"]=130
commit(level)
assert(view().level==2 and state.items["107"]==30)
state.items["6024"],state.items["110"],state.items["105"]=6,1000,3000
for i=2,6 do commit{action="star",uid="6024_1",material="6024_"..i} end
local awaken={action="awaken",uid="6024_1"}
commit(awaken)
local growth=require("hero_pet_growth")
local dog=view("6024_1")
local choices=growth.choices(dog,growth.cfg.awake[602402])
assert(#choices==3 and choices[1]~=choices[2] and choices[2]~=choices[3])
rejects(awaken)
rejects{action="awaken",uid="6024_1",choice=-1}
commit{action="awaken",uid="6024_1",choice=choices[2]}
assert(view("6024_1").ids[5]==choices[2])
assert(view("6024_1").awake==2 and view("6024_1").cap==50 and view("6024_1").aura==2)
rejects(awaken)
commit{action="reset",uid="6024_1"}
assert(view("6024_1").star==5 and view("6024_1").awake==0 and state.items["110"]==1000)
commit(awaken);commit(awaken)
assert(view("6024_1").ids[5]==choices[2])
print("PASS instance identity, transactions, refunds, pending wash, ranks and save roundtrip")
local A=require('hero_attributes')
local G=require('hero_pet_growth')
local B=require('hero_pet_battle')
local P=require('hero_companions')
local System=require("realtime_pet_system")
for _,row in pairs(G.cfg.skills) do
    for n in row.brief:gmatch("{(%d+)}") do assert(row.args[tonumber(n)],row.name) end
end
local _,halo,team=roster.effects({formation={"6024_1","6033_1","6018_1"}},
    {items={["6024"]=1,["6033"]=1,["6018"]=1},actor={level=100}})
assert(halo[1].type==42 and halo[1].up==2000 and halo[2].type==95 and halo[2].up==2000)
assert(team.drain==6 and team.enemy[47]==-1500)
local count,used=0,{}
for _,s in ipairs(P.cfg.species) do
 for _,stage in ipairs{0,3,7,10} do
  if stage==0 or G.cfg.awake[s.item*100+stage] then
   local v=G.fill({uid=s.id,s=s,copy=1,level=40},{talents={},growth={[s.id]={awake=stage}}})
   local owner=A.calculate({{4,20000000},{5,50000000},{6,200000000},{7,10000},{8,1000},{70,15000},{94,100}}, {})
   owner.formation={main=v,traits={}}
   local pet=B.create(owner)
   assert(pet.atk==owner.values[4]*s.inherit[1]/10000 and (s.item==6031 or pet.maxHp==owner.values[6]*s.inherit[3]/10000),s.name)
   assert(pet.attackLeft>0 and pet.attack.id==s.skills[2])
   local m={alive=true,atk=1000000,def=10,maxHp=1e13,hp=1e13,rt={wx=160},energy=60}
   local core={time=0,heroGear={petOwner=owner,art={energy=0}},activePetRng={float=function()return .4 end},monsters={m},player={hp=50,maxHp=100},
    emit=function(self,_,kind)if kind=='skill' then used[s.item]=true end end,
    applyDamage=function(self,u,n)assert(n>=0);u.hp=u.hp-n end,
    healPlayer=function(self,n) self.player.hp=math.min(100,self.player.hp+n) end}
   used[s.item]=nil
   pet.energy=100
   if s.item==6024 then assert(require("hero_pet_actions").reach(pet,174)==480) end
   for j=1,350 do
    core.time=j*.05
    System.Update(core,pet,.05,m)
    if j%20==0 then System.ReceiveAttack(core,pet,m) end
   end
   assert(m.hp<m.maxHp,s.name)
   if s.item==6011 or s.item==6015 then
    pet.energy=100
    require("hero_pet_actions").receive(core,pet,m,{dmg=pet.maxHp*4})
    assert(pet.alive==(s.item==6015))
   end
   if pet.active then assert(used[s.item] or s.item==6015,s.name) end
   count=count+1
  end
 end
end
print("PASS combat scenarios",count)
