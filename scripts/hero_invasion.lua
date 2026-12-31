-- 战斗凭据只存本次会话。个人日奖和战绩一起随本地资源事务保存。
local R=require("hero_resources")
local random=require("hero_random")
local progress=require("hero_progress")
local task=require("hero_main_task")
local c=require("hero_invasion_config")
local M={cfg=c}
local fights=setmetatable({},{__mode="k"})
local byId={}
for _,b in ipairs(c.bosses) do byId[b.id]=b end
local function uint(n)
    assert(math.type(n)=="integer" and n>=0,"入侵进度字段无效")
    return n
end
function M.unlocked(st) return task.claimed(st,c.task) end
function M.lockHint(st) return task.stageHint(st,c.task) end
function M.validate(p)
    uint(p.day)
    assert(uint(p.ads)<=c.extra and uint(p.used)<=c.free+p.ads,"入侵次数异常")
    assert(p.previous==0 or byId[p.previous],"昨日首领无效")
    local best=0
    for k,d in pairs(p.records) do
        local b=assert(byId[tonumber(k)],"未知首领")
        local t=c.tiers[b.template]
        assert(k==tostring(b.id) and uint(d)<=t[#t].hp,"历史伤害异常")
    end
    for k,n in pairs(p.first or {}) do
        local b=assert(byId[tonumber(k)],"未知首破首领")
        assert(k==tostring(b.id) and uint(n)<=M.bars(c.tiers[b.template],assert(p.records[k])),"首破层数异常")
    end
    if p.chestSeed then random(p.chestSeed) end
    for k,d in pairs(p.today) do
        assert(uint(d)<=(p.records[k] or -1),"今日伤害异常")
        best=math.max(best,d)
    end
    assert(best==p.best and (best==0 and p.boss==0 or p.today[tostring(p.boss)]==best),"最佳战绩异常")
    if p.leader then assert(p.today[tostring(p.leader)],"当日首领记录无效") end
    local y=p.yesterday
    if y then
        local b=assert(byId[y.boss],"昨日首领无效")
        assert(y.day==p.day-1 and (y.taken==0 or y.taken==1) and y.damage<=(p.records[tostring(y.boss)] or 0)
            and y.bars>0 and y.bars==M.bars(c.tiers[b.template],y.damage)
            and math.type(y.drop)=="integer" and y.drop>=5304 and y.drop<=5308,"昨日战绩无效")
    end
end

local catalog
function M.pool()
    if catalog then return catalog end
    local icons=require("equipment_icons")
    local pool,seen={},{}
    for kind,s in ipairs(require("hero_gem_config").series) do
        pool[kind]={}
        for l=1,12 do
            local id=assert(icons.GemId(s.slot,l))
            local row=R.item(id)
            assert(not seen[id] and row.type==8 and row.gemSlot==s.slot and row.gemLevel==l,"常规宝石配置异常")
            pool[kind][l],seen[id]=id,true
        end
    end
    assert(#pool==12,"需要 12 种独立常规宝石")
    catalog=pool
    return pool
end
function M.pick(pool,rng,choice)
    if rng:nextInt(10000)>=choice.chanceBP then return nil end
    local k=rng:nextInt(#pool)+1
    local roll=rng:nextInt(100)
    for i,w in ipairs(choice.weights) do
        if roll<w then
            local level=choice.grades[i]
            return pool[k][level],k,level
        end
        roll=roll-w
    end
    error("宝石权重不完整")
end
function M.bars(tiers,damage)
    uint(damage)
    local low,high=0,#tiers
    while low<high do
        local mid=(low+high+1)//2
        if damage>=tiers[mid].hp then low=mid else high=mid-1 end
    end
    return low
end
function M.chest(b,n)
    for _,box in ipairs(c.chests) do
        local step=box.step
        if step==0 and n==#c.tiers[b.template] or step<0 and n==-step or step>0 and n%step==0 then
            return box.name,b.grades[math.min(#b.grades,1+box.offset)]
        end
    end
    return "铜箱"
end

-- 只在有效结算的资源草稿内推进。旧档没有 first，按每位首领的历史最佳补齐一次。
local function firstClear(p,pool,totals,ids,seed)
    local rng=random(p.chestSeed or (seed+0x19371)%0xffffffff+1)
    p.first=p.first or {}
    local count=0
    for _,b in ipairs(c.bosses) do
        local key=tostring(b.id)
        if p.records[key] then
            local best=M.bars(c.tiers[b.template],p.records[key])
            for n=(p.first[key] or 0)+1,best do
                local _,level=M.chest(b,n)
                if level then
                    local id=pool[rng:nextInt(#pool)+1][level]
                    if not totals[id] then ids[#ids+1]=id end
                    totals[id]=(totals[id] or 0)+1
                    count=count+1
                end
            end
            p.first[key]=best
        end
    end
    p.chestSeed=rng.state
    return count
end

-- 昨日奖励只认当天成绩，按各自模板计算层数，不能用历史伤害补发。
local function dailyBest(p)
    local winner
    for _,boss in ipairs(c.bosses) do
        local damage=p.today[tostring(boss.id)]
        if damage then
            local bars=M.bars(c.tiers[boss.template],damage)
            if bars>0 and (not winner or bars>winner.bars or bars==winner.bars and
                (damage>winner.damage or damage==winner.damage and boss.id==(p.leader or p.boss))) then
                winner={day=p.day,boss=boss.id,bars=bars,damage=damage,taken=0}
            end
        end
    end
    if winner then
        for _,r in ipairs(c.personal) do
            if r.bars>winner.bars then break end
            winner.drop=r.drop
        end
    end
    return winner
end
M.bosses=byId
function M.view(st,day,selected)
    local today=require("hero_rift").dayNumber(day)
    local choice
    for i,row in ipairs(c.bosses) do
        if selected==row.id or (not selected and (i==1 or st.actor.level>=row.level)) then choice=row end
    end
    assert(choice,"不存在的首领")
    local boss=choice.id
    local locked=st.actor.level<choice.level
    local p=st.gear.invasion
    assert(not p or p.day<=today,"日期回退")
    if not p or p.day<today then
        local yesterday=p and p.day==today-1 and dailyBest(p) or nil
        p={day=today,used=0,ads=0,boss=0,best=0,today={},records=p and p.records or {},previous=0,yesterday=yesterday,
            first=p and p.first,chestSeed=p and p.chestSeed}
    end
    assert(uint(p.ads)<=c.extra and uint(p.used)<=c.free+p.ads,"入侵次数异常")
    local damage=p.today[tostring(boss)] or 0
    local count=M.bars(c.tiers[choice.template],damage)
    local left=c.free+p.ads-p.used
    return {p=p,date=today,boss=boss,used=p.used,ads=p.ads,boxes=count,left=left,
        personal=dailyBest(p),claimable=p.yesterday~=nil and p.yesterday.taken==0,
        choice=choice,locked=locked,damage=damage,history=p.records[tostring(boss)] or 0,
        sweep=not locked and count>0 and left>0,video=not locked and p.used>0 and p.ads<c.extra}
end

function M.menu(st,day)
    if not M.unlocked(st) then return {locked=true,label=select(2,M.lockHint(st))} end
    local v=M.view(st,day)
    if v.claimable then return {label="昨日奖励",red=true} end
    if v.locked then return {label=v.choice.level.."级可挑战",empty=true} end
    return {label="挑战次数 "..v.left.."/"..(c.free+v.ads),empty=v.left==0,red=v.left>0}
end
function M.request(v,op)
    return {action="invasion",op=op,date=v.date,boss=v.boss,used=v.used,ads=v.ads}
end

-- 在 onMonsterHurt 回调中处理溢出伤害，早于击杀判定。同一单位跨条，保留技能与攻击时序。
function M.fight(st,v,play,pets)
    assert(M.unlocked(st) and not v.locked and v.left>0,"尚未解锁或次数不足")
    M.pool()
    local b=v.choice
    local tiers=c.tiers[b.template]
    local limit=tiers[#tiers].hp
    local damage,n=0,0
    local activity={pets=pets,roles={[b.id]={kind=4,attrs=c.attrs[b.template]}},seconds=c.seconds,
        scale={10000,10000,10000},bossSrc=b.spine,bossName=b.name}
    local atk,def
    local function update(m)
        local row=tiers[n+1]
        if not row then m.hp=0;return end
        local values=m.heroPanel.values
        values[4]=math.max(1,math.floor(atk*1.0*tonumber(row.attack)/10000+.5))
        values[5]=math.floor(def*1.0*row.defense/10000+.5)
        m.atk,m.def=values[4],values[5]
        m.maxHp=row.hp-(n>0 and tiers[n].hp or 0)
        m.hp=row.hp-damage
    end
    function activity.initMonster(m)
        atk,def=m.atk,m.def
        update(m)
    end
    function activity.hurt(m,amount,r,core)
        if amount<=0 then return end
        damage=damage+math.min(uint(amount),limit-damage)
        local before=n
        n=M.bars(tiers,damage)
        if core then core.invasion:credit(before,n,damage) end
        if n~=before then
            update(m)
            if core and tiers[n+1] then core:emit("onCombatEffect","phase",m) end
        end
        r.damage,r.boxes=damage,n
    end
    function activity.run(fight,r)
        r.damage,r.boxes,r.total=0,0,#tiers
        return fight(1,{name=b.name},{b.id},function()return 0 end)
    end
    require("hero_invasion_battle").attach(activity,b,tiers)
    local _,_,_,report=require("hero_rift_rooms").run(st,b,st.random.gear,nil,play,nil,nil,activity)
    local token={}
    fights[token]={date=v.date,boss=v.boss,used=v.used,ads=v.ads,damage=damage}
    return token,report
end

function M.apply(st,req,change)
    local day=req.day
    assert(M.unlocked(st),"尚未开放")
    local v=M.view(st,day,req.boss)
    local p=v.p
    assert(req.date==v.date and req.boss==v.boss and req.used==p.used and req.ads==p.ads,"请求已过期")
    if req.op=="personal" then
        local y=assert(p.yesterday,"昨日未达成")
        assert(v.claimable and y.day==v.date-1,"昨日奖励已领取")
        local draft,receipt=R.reward(st,st.sequence.reward+1,{day=day,mode="fixed",ids={y.drop},
            accepts=function(id)return id==105 or id==106 or id==107 end})
        y.taken=1
        draft.gear.invasion=p
        return draft,receipt
    end
    assert(req.op~="rank","旧榜奖励已停用")
    assert(not v.locked,"玩家"..v.choice.level.."级解锁")
    local pool=M.pool()
    if req.op=="video" then
        assert(v.video and req.success==true,"视频未完成或已达上限")
        p.ads=p.ads+1
        st.gear.invasion=p
        return st,{added=1}
    end
    assert(v.left>0 and (req.op=="fight" or req.op=="sweep" and v.sweep),"不能挑战")
    local tiers=c.tiers[v.choice.template]
    local damage=v.damage
    if req.op=="fight" then
        local f=assert(fights[req.result],"没有对应的战斗结果")
        assert(f.date==p.day and f.boss==v.boss and f.used==p.used and f.ads==p.ads,"过期战斗")
        damage=f.damage
    end
    assert(damage<=tiers[#tiers].hp,"超出总血量")
    local n=M.bars(tiers,damage)
    if n==0 then return st,{boxes=0,damage=damage,grants={}} end
    local draft,receipt=R.reward(st,st.sequence.reward+1,{mode="random",day=day,ids={tiers[n].drop},
        stream="invasion",seed=st.random.gear,accepts=function(id)return id==103 or id==105 or id==106 or id==107 end})
    assert(#receipt.grants==2,"通用掉落缺失")
    local rng=random(draft.random.invasion)
    local totals,ids={},{}
    for i=1,n do
        local id=M.pick(pool,rng,v.choice)
        if id then
            if not totals[id] then ids[#ids+1]=id end
            totals[id]=(totals[id] or 0)+1
        end
    end
    p.records[tostring(v.boss)]=math.max(v.history,damage)
    receipt.firstCount=firstClear(p,pool,totals,ids,st.random.gear)
    table.sort(ids)
    for _,id in ipairs(ids) do
        local count=totals[id]
        change(draft,id,count)
        if draft.progress then progress.event(draft,{type=6,itemId=id,count=count}) end
        receipt.grants[#receipt.grants+1]={itemId=id,count=count,kind="item"}
    end
    draft.random.invasion=rng.state
    p.used=p.used+1
    require("hero_seven").record(draft,"invasion",1)
    require("hero_arrival").record(draft,"invasion",1)
    if damage>p.best then p.best,p.boss=damage,v.boss end
    p.today[tostring(v.boss)]=math.max(v.damage,damage)
    local best=dailyBest(p)
    p.leader=best.boss
    receipt.bestBars=best.bars
    draft.gear.invasion=p
    if draft.progress then progress.event(draft,{type=10,adventureId=c.entry,levelId=v.boss,count=1}) end
    if draft.relic then require("hero_relic").credit(draft,5) end
    receipt.boxes,receipt.damage,receipt.boss=n,damage,v.boss
    return draft,receipt
end
return M
