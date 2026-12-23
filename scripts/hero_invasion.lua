-- 天魔入侵只持久化战绩、次数与随机流。战斗和云排行凭据仅在本次会话内有效。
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
    for k,d in pairs(p.today) do
        assert(uint(d)<=(p.records[k] or -1),"今日伤害异常")
        best=math.max(best,d)
    end
    assert(best==p.best and (best==0 and p.boss==0 or p.today[tostring(p.boss)]==best),"最佳战绩异常")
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
        local previous=p and p.day==today-1 and p.best>0 and p.boss or 0
        p={day=today,used=0,ads=0,boss=0,best=0,today={},records=p and p.records or {},previous=previous}
    end
    assert(uint(p.ads)<=c.extra and uint(p.used)<=c.free+p.ads,"入侵次数异常")
    local damage=p.today[tostring(boss)] or 0
    local count=M.bars(c.tiers[choice.template],damage)
    local left=c.free+p.ads-p.used
    return {p=p,date=today,boss=boss,used=p.used,ads=p.ads,boxes=count,left=left,
        choice=choice,locked=locked,damage=damage,history=p.records[tostring(boss)] or 0,
        sweep=not locked and count>0 and left>0,video=not locked and p.used>0 and p.ads<c.extra}
end

function M.menu(st,day)
    if not M.unlocked(st) then return {locked=true,label=select(2,M.lockHint(st))} end
    local v=M.view(st,day)
    if v.p.previous>0 then return {label="昨日榜单",red=true} end
    if v.locked then return {label=v.choice.level.."级可挑战",empty=true} end
    return {label="挑战次数 "..v.left.."/"..(c.free+v.ads),empty=v.left==0,red=v.left>0}
end
function M.request(v,op)
    return {action="invasion",op=op,date=v.date,boss=v.boss,used=v.used,ads=v.ads}
end

-- 在 onMonsterHurt 回调中处理溢出伤害，早于击杀判定。同一单位跨条，保留技能与攻击时序。
function M.fight(st,v,play)
    assert(M.unlocked(st) and not v.locked and v.left>0,"尚未解锁或次数不足")
    M.pool()
    local b=v.choice
    local tiers=c.tiers[b.template]
    local limit=tiers[#tiers].hp
    local damage,n=0,0
    local activity={roles={[b.id]={kind=4,attrs=c.attrs[b.template]}},seconds=c.seconds,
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
    function activity.hurt(m,amount,r)
        if amount<=0 then return end
        damage=damage+math.min(uint(amount),limit-damage)
        local before=n
        n=M.bars(tiers,damage)
        if n~=before then update(m) end
        r.damage,r.boxes=damage,n
    end
    function activity.run(fight,r)
        r.damage,r.boxes,r.total=0,0,#tiers
        return fight(1,{name=b.name},{b.id},function()return 0 end)
    end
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
    if req.op=="rank" then
        assert(p.previous>0,"无昨日奖励")
        local rank=uint(require("hero_invasion_rank").verified(req,v.date-1,p.previous))
        assert(rank>0)
        for _,r in ipairs(c.rank) do
            if rank<=r.cap then
                local draft,receipt=R.reward(st,st.sequence.reward+1,{day=day,mode="fixed",ids={r.drop},
                    accepts=function(id)return id==105 or id==106 or id==107 end})
                p.previous=0
                draft.gear.invasion=p
                return draft,receipt
            end
        end
        error("无有效排名")
    end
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
    table.sort(ids)
    for _,id in ipairs(ids) do
        local count=totals[id]
        change(draft,id,count)
        if draft.progress then progress.event(draft,{type=6,itemId=id,count=count}) end
        receipt.grants[#receipt.grants+1]={itemId=id,count=count,kind="item"}
    end
    draft.random.invasion=rng.state
    p.used=p.used+1
    if damage>p.best then p.best,p.boss=damage,v.boss end
    p.today[tostring(v.boss)]=math.max(v.damage,damage)
    p.records[tostring(v.boss)]=math.max(v.history,damage)
    draft.gear.invasion=p
    if draft.progress then progress.event(draft,{type=10,adventureId=c.entry,levelId=v.boss,count=1}) end
    if draft.relic then require("hero_relic").credit(draft,5) end
    receipt.boxes,receipt.damage,receipt.boss=n,damage,v.boss
    return draft,receipt
end
return M
