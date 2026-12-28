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
local awaken={action="awaken",uid="6024_1"}
local growth=require("hero_pet_growth")
for i=2,6 do
    local row,limit,current=growth.awakeStatus(view(awaken.uid),roster.read(old,state))
    assert(row.stage==1 and limit[2]==5 and current==i-2)
    rejects(awaken)
    assert(state.items["110"]==1000)
    commit{action="star",uid="6024_1",material="6024_"..i}
end
state.items["110"]=2
rejects(awaken)
state.items["110"]=3
commit(awaken)
assert(state.items["110"]==0)
state.items["110"]=997
rejects{action="awaken",uid=awaken.uid,stage=1}
local dog=view("6024_1")
local choices=growth.choices(dog,growth.cfg.awake[602402])
assert(#choices==3 and choices[1]~=choices[2] and choices[2]~=choices[3])
rejects(awaken)
rejects{action="awaken",uid="6024_1",choice=-1}
commit{action="awaken",uid="6024_1",choice=choices[2]}
assert(view("6024_1").ids[5]==choices[2])
assert(view("6024_1").awake==2 and view("6024_1").cap==50 and view("6024_1").aura==2)
local _,limit,current=growth.awakeStatus(view(awaken.uid),roster.read(old,state))
assert(limit[2]==3 and limit[3]==2 and current==1)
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
-- 十阶预览与培养用同一份条件，所有物种的每一阶都能生成完整描述。
local seen=0
for _,s in ipairs(P.cfg.species) do
    if G.cfg.awake[s.item*100+1] then
        for n=0,10 do
            local v=G.fill({uid=s.id,s=s,level=40,copy=1},{talents={},growth={[s.id]={star=5,awake=n}}})
            local row,gate=G.awakeStatus(v,{all={v}})
            if n==10 then assert(not row and v.cap==80) else
                seen=seen+1
                assert(row.stage==n+1 and v.cap==40+math.min(4,n//2)*10)
                if gate then
                    local all={}
                    for j=1,gate[2] do all[j]={awake=gate[3]} end
                    assert(not select(2,G.awakeStatus(v,{all=all})))
                end
            end
            for _,k in ipairs{3,4} do
                local skill,lv,args=G.skill(v,k)
                assert(not G.skillText(skill,args):find("{") and lv>=1)
            end
        end
    end
end
assert(seen==190)
local effects=require("hero_pet_actions")
local function fixture(id,stage)
    local s=P.items[id]
    local v=G.fill({uid=s.id,s=s,level=40,copy=1},{talents={},growth={[s.id]={awake=stage}}})
    local owner=A.calculate({{4,100000},{5,50000},{6,2000000},{7,10000},{94,100}}, {})
    owner.formation={main=v,traits={}}
    local p=B.create(owner)
    local m={alive=true,atk=100,def=100,maxHp=1e10,hp=1e10,rt={wx=160}}
    local core={time=1,heroGear={petOwner=owner,art={energy=0}},activePetRng={float=function()return .4 end},
        monsters={m},player={hp=50,maxHp=100},emit=function()end,applyDamage=function(_,u,n)u.hp=u.hp-n end}
    p.attackLeft,p.skillLeft,p.energy=0,0,100
    return core,p,m
end
for i,stage in ipairs{0,3,7,10} do
    local c,p,m=fixture(6024,stage)
    p.attackLeft=10
    effects.update(c,p,1,m)
    local expected=1+A.get(p.panel,42)/10000+(i-1)*.05
    assert(math.abs(10-p.attackLeft-expected)<.00001)
    c,p,m=fixture(6015,stage)
    effects.receive(c,p,m,{dmg=p.maxHp*2})
    assert(p.alive and p.energy==10*(i-1))
    c,p,m=fixture(6034,stage)
    effects.update(c,p,.05,m)
    assert(c.player.petProtection.count==i+1)
    c,p,m=fixture(6027,stage)
    effects.update(c,p,.05,m)
    for j=1,3 do p.attackLeft=0;effects.update(c,p,.01,m) end
    if i==1 then assert(not m.petWeakTo) else
        assert(m.petWeak==1000*(i-1))
        local enemy=require("hero_enemy_effects")
        enemy.update(m,c.time);assert(m.rt.bodyScale==.6)
        enemy.update(m,c.time+3);assert(m.rt.bodyScale==1 and not m.petWeak)
    end
    c,p,m=fixture(6024,stage)
    local halo=roster.halo(p.spec)
    assert(halo[1].up==({2000,2500,3000,3500})[i] and halo[1].up==halo[2].up)
    c,p,m=fixture(6019,stage)
    effects.update(c,p,.05,m)
    c.time=1.99
    effects.update(c,p,.99,m)
    assert(c.heroGear.art.energy==0)
    c.time=2
    effects.update(c,p,.01,m)
    assert(c.heroGear.art.energy==({0,10,15,20})[i])
    c,p,m=fixture(6021,stage)
    effects.update(c,p,.05,m)
    assert(c.player.hp==50 and c.player.petHaste==p.args[1])
    assert(math.abs(c.player.petRecover-p.args[2]*({0,.6,.8,1})[i])<.0001)
    c,p,m=fixture(6021,stage)
    c.player.hp=49
    effects.update(c,p,.05,m)
    assert(math.abs(c.player.petHaste-p.args[1]*({0,.6,.8,1})[i])<.0001 and c.player.petRecover==p.args[2])
    c,p,m=fixture(6023,stage)
    effects.update(c,p,.05,m)
    assert(math.abs((m.petEnergyDown or 0)-.2*(i-1))<.0001)
    c,p,m=fixture(6025,stage)
    p.hp=math.floor(p.maxHp*.5)
    local missing=p.maxHp-p.hp
    effects.update(c,p,.05,m)
    local hitHeal=math.floor(p.atk*A.get(p.panel,57)/10000+.5)
    local left=missing-hitHeal
    assert(p.maxHp-p.hp==left-math.floor(left*.05*(i-1)+.5))
    c,p,m=fixture(6026,stage)
    effects.update(c,p,.05,m)
    assert(math.abs((m.petBreak or 0)-1500*(i-1))<.01)
    c,p,m=fixture(6028,stage)
    effects.update(c,p,.05,m)
    p.attackLeft=10
    effects.update(c,p,1,m)
    assert(math.abs(9-p.attackLeft-A.get(p.panel,42)/10000-({0,.3,.7,1})[i])<.00001)
    c,p,m=fixture(6033,stage)
    assert(p.active.fee==110-10*i)
    p.energy=p.active.fee-1
    effects.update(c,p,.05,m)
    assert(p.attackLeft==p.def.attackIntervalSecBp/10000)
    p.attackLeft,p.energy=0,p.active.fee
    effects.update(c,p,.05,m)
    assert(p.energy==0)
end
print("PASS awakening gates and descriptions",seen,"tier checks",48)

-- 同种上阵优先，卸下后按当前觉醒档的实际加成重选。重置后保留的锁定槽不计数。
do
    local g={
        ["6031_1"]={star=11,level=40,ids={10002,10001}},
        ["6031_2"]={star=10,level=40,awake=10,ids={10003,10002}},
    }
    local st={actor={level=103},items={["6031"]=2},companions={growth=g,talents={},claimed={}}}
    local party={formation={"6031_1","",""}}
    local function chosen()
        local view=roster.read(party,st)
        assert(#view.active==1 and #view.extra==1)
        return view.best[P.items[6031].id].uid
    end
    assert(chosen()=="6031_1")
    party.formation={}
    assert(chosen()=="6031_2")
    g["6031_2"].awake,g["6031_2"].star=0,11
    assert(chosen()=="6031_2")
    g["6031_2"].ids={10003,0,0,0,10004}
    assert(chosen()=="6031_1")
end

-- 主角最终倍率不向灵宠传递。附伤、天兵的叠层与同类天赋相加，刷新时统一重算。
for _,id in ipairs{6021,6024} do
    local c,p,m=fixture(id,0)
    local owner=A.calculate({{4,17299},{5,11081},{6,30019},{7,10000},
        {126,2000},{127,4000},{128,4500},{160,1500}}, {})
    owner.formation={main=p.spec,traits={{type=4,scale=1920},{type=6,scale=1920}}}
    c.heroGear.petOwner=owner
    c.activePetRng.float=function()return .01 end
    p=B.create(owner)
    local function check()
        local n=p.effects and p.effects.stacks or 0
        local function value(i,base,bp)
            local inherited=math.floor(base*p.spec.s.inherit[i]/10000+.5)
            return math.floor(inherited*(10000+bp)/10000+.5)
        end
        local atk=value(1,17299,1920+(id==6021 and 180*n or 0))
        local hp=value(3,30019,1920+(id==6024 and 1500*n or 0))
        assert(p.atk==atk and A.get(p.panel,4)==atk and p.panel.base.atk==atk)
        assert(p.reference.def==value(2,11081,0) and A.get(p.panel,5)==p.reference.def)
        assert(p.maxHp==hp and A.get(p.panel,6)==hp and p.panel.base.hpMax==hp)
    end
    check()
    for i=1,3 do
        p.energy,p.attackLeft=0,0
        effects.update(c,p,.01,m)
        check()
    end
    assert(p.effects.stacks>0)
    p.hp=math.floor(p.maxHp*.6)
    local last=p.hp
    p=B.create(owner,p)
    check()
    assert(p.hp==last)
end
print("PASS pet collection, inheritance and stacks")
