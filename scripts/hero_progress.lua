-- 由业务层传入已核实的功能开启状态。进度、消耗和抽取仅修改独立事务草稿。
local cfg=require("hero_progress_config")
local dailyCfg=require("hero_daily_config")
local Weekly=require("hero_weekly")
local drops=require("hero_drops")
local M={}
function M.activityUnlocked(st)
    return require("hero_main_task").introReached(st,dailyCfg.activity)
end

function M.unlocked(st)
    return require("hero_main_task").introReached(st,dailyCfg.unlock)
end

-- 与七日目标共用首次活动日。按已同步的自然日判断，不随签到换期或七日目标领完重置。
function M.drawLock(st)
    local g,a=cfg.draw,st.activity
    local days=a and tonumber(a.last)-tonumber(a.start)+1 or 0
    local left=st.gear and require("hero_main_task").remaining(st,g.tasks) or g.tasks
    if days<g.openDay then
        if left>0 then return "第"..g.openDay.."天且主线领奖"..g.tasks.."条" end
        return "活动第"..g.openDay.."天开放"
    end
    if left>0 then return "再领"..left.."条主线奖励" end
end

function M.drawUnlocked(st)
    return M.drawLock(st)==nil
end

-- 界面与红点读取同一视图。可直接读取十进制字符串存档，跨日显示不写回。
function M.drawView(st,day)
    local g=cfg.draw
    local d=st.progress and st.progress.draw or {}
    local reset=day and d.day and day>d.day
    local free=g.free-(reset and 0 or tonumber(d.free) or 0)
    local used=reset and 0 or tonumber(d.draws) or 0
    local ads=reset and 0 or tonumber(d.ads) or 0
    local ten=free==0 and tonumber(d.ten)==1
    local cost=ten and g.ten or g.one
    local have=tonumber(st.items[tostring(cost[1])]) or 0
    local left=g.max-used
    return {free=free,ads=g.ads-ads,usedAds=ads,left=left,ten=ten,skip=tonumber(d.skip)==1,
        pity=g.limit-(tonumber(d.pity) or 0),item=cost[1],need=cost[2],have=have,
        ready=M.drawUnlocked(st) and left>=(ten and g.continuous or 1) and (free>0 or have>=cost[2])}
end

function M.available(st,id,pets)
    local row=dailyCfg.tasks[id]
    if not row or not M.unlocked(st) then return false end
    local route=row.route
    if route=="wing" then return require("hero_wing").open(st) end
    if route=="skill" then return require("hero_rune").open(st) end
    if route=="pet" or route=="petRecruit" then return require("hero_pet_roster").available(pets,st) end
    if route=="pasture" then return require("hero_pasture").unlocked(st) end
    if route=="invasion" then
        -- 入口开放后还可能只能预览，首个首领可挑战时才显示功课。
        local invasion=require("hero_invasion")
        return invasion.unlocked(st) and (tonumber(st.actor and st.actor.level) or 0)>=invasion.cfg.bosses[1].level
    end
    if route=="library" or route=="sage" then
        local daily=st.progress and st.progress.daily
        return require("hero_library").unlocked(st,daily and daily.day)
    end
    if route=="rift" then return require("hero_rift").unlocked(st) end
    return route=="battle" or route=="pendingGear"
end

-- 兼容读档后的十进制字符串与事务内的数值。
function M.ready(st,kind,pets)
    local d=st.progress and st.progress.daily
    local ids={}
    if d and M.unlocked(st) then
        for id,g in pairs(cfg.goals) do
            local k=tostring(id)
            if g.kind==kind and not d.claimed[k] and tonumber(d.counts[k])==g.target
                and (kind==6 or M.available(st,id,pets)) then ids[#ids+1]=id end
        end
    end
    table.sort(ids)
    return ids
end
local function check(n,min,max)
    assert(type(n)=="number" and math.tointeger(n) and n>=min and n<=(max or 9007199254740991),"进度数值无效")
    return n
end

function M.validate(p,validDay)
    if p.milestones~=nil then require("hero_milestones").validate(p.milestones) end
    if p.daily then
        validDay(p.daily.day)
        for key,value in pairs(p.daily.counts) do
            local id=math.tointeger(key)
            local row=assert(cfg.goals[id],"未知进度")
            assert(tostring(id)==key)
            check(value,0,row.target)
        end
        for key,v in pairs(p.daily.claimed) do
            assert(v==1 and p.daily.counts[key]==cfg.goals[tonumber(key)].target,"领取凭证无效")
        end
    end
    Weekly.validate(p,check)
    if p.draw then
        local d=p.draw
        validDay(d.day)
        check(d.free,0,cfg.draw.free)
        check(d.ads or 0,0,cfg.draw.ads)
        check(d.ten or 0,0,1)
        check(d.skip or 0,0,1)
        check(d.draws,d.free+(d.ads or 0),cfg.draw.max)
        check(d.pity,0)
        check(d.random,1,0xffffffff)
    end
end

-- 仅在首次开放或日期前进时刷新。旧档没有周期日期时保留已有积分。
function M.refresh(draft,day,change,balance)
    local daily=draft.progress and draft.progress.daily
    if daily then Weekly.refresh(draft.progress,day) end
    if daily and day>daily.day then
        local id=cfg.daily.pointItem
        change(draft,id,-balance(draft,id))
        daily.day,daily.counts,daily.claimed=day,{},{}
    end
    local d=draft.progress and draft.progress.draw
    if d and day>d.day then d.day,d.free,d.ads,d.draws=day,0,0,0 end
end

-- 读档同步和战斗结算都在自己的事务里补齐首次开放，不能依赖打开界面。
function M.ensure(draft,day,change,balance)
    if M.unlocked(draft) then
        draft.progress=draft.progress or {}
        draft.sequence.progress=draft.sequence.progress or 1
        draft.progress.daily=draft.progress.daily or {day=day,claimed={},counts={}}
    end
    M.refresh(draft,day,change,balance)
end

-- OfflineTaskProgress.applyOfflineTaskEvent。只消费已验证的业务事件。
local supported={[6]=true,[7]=true,[8]=true,[9]=true,[10]=true,[13]=true,[14]=true,
    [15]=true,[16]=true,[17]=true,[46]=true,[47]=true,[150]=true}
function M.event(draft,event,pets)
    local daily=draft.progress and draft.progress.daily
    if not daily then return end
    local kind=event.type
    assert(supported[kind],"无法确认的进度事件")
    check(event.count,1)
    if kind==6 then check(event.itemId,1)
    elseif kind==10 then check(event.adventureId,1) check(event.levelId,1)
    elseif kind==16 then check(event.total,event.count) end
    for id,row in pairs(cfg.goals) do
        local g,key=row.goal,tostring(id)
        if kind==g[1] and not daily.claimed[key] and (kind~=6 or event.itemId==g[2])
            and (kind~=10 or g[2]==event.adventureId and (g[3]==0 or g[3]==event.levelId))
            and (not draft.gear or row.kind==6 or M.available(draft,id,pets)) then
            local old=daily.counts[key] or 0
            if kind==7 or kind==16 then assert(g[3]==0,"非累加目标") end
            daily.counts[key]=math.min(row.target,old+event.count)
        end
    end
end

local function credit(draft,row,change)
    change(draft,row.itemId,check(row.count,1))
    M.event(draft,{type=6,itemId=row.itemId,count=row.count})
end

local function claim(draft,request,change,pets)
    local daily=draft.progress.daily
    local row=assert(cfg.goals[request.id],"进度不存在")
    if draft.gear then
        assert(M.unlocked(draft) and (row.kind==6 or M.available(draft,request.id,pets)),"功课未开放")
    end
    local key=tostring(math.tointeger(request.id))
    assert(daily.counts[key]==row.target and not daily.claimed[key],"未达成或已领取")
    local rewards=drops.fixed(row.rewards)
    -- OfflineCharacterService 11026 限制每日积分、活跃奖励两种物品。
    assert(#rewards==1 and rewards[1].itemId==(row.kind==2 and cfg.daily.pointItem or 105),"进度奖励类型错误")
    daily.claimed[key]=1
    credit(draft,rewards[1],change)
    if row.kind==2 then
        local w=draft.progress.weekly
        w.score=check(w.score+rewards[1].count,0)
    end
    return {grants=rewards,claimed=request.id}
end

local function draw(draft,req,change)
    local g=cfg.draw
    if draft.gear then
        local lock=M.drawLock(draft)
        assert(not lock,lock)
        assert(req.day==require("hero_gear_battle").day() and Weekly.dayIndex(req.day)==draft.activity.last,
            "日期已变化，请重新祈珍")
    end
    local d=draft.progress.draw or {day=req.day,free=0,draws=0,pity=0,random=check(req.seed,1,0xffffffff)}
    assert(d.day==req.day,"丹炉日期无效")
    if req.kind=="drawSetting" then
        assert(req.key=="skip" or req.key=="ten" and d.free==g.free,"祈珍选项不可用")
        d[req.key]=check(req.value,0,1)
        draft.progress.draw=d
        return {setting=req.key}
    end
    local count=req.mode=="ten" and g.continuous or 1
    assert(d.draws+count<=g.max,"当日抽取已达上限")
    if req.mode=="free" then
        assert(d.free<g.free,"免费次数不足")
        d.free=d.free+1
    elseif req.mode=="video" then
        assert(req.completed==true and req.usedAds==(d.ads or 0) and req.usedAds<g.ads,"视频未完成或次数已变化")
        d.ads=req.usedAds+1
    else
        assert(req.mode=="one" or req.mode=="ten","抽取方式无效")
        if draft.gear then assert(d.free==g.free,"请先使用免费次数") end
        local cost=g[req.mode]
        change(draft,cost[1],-cost[2])
    end
    local grants={}
    for _=1,count do
        local id=d.pity+1>=g.limit and g.guaranteed or g.group
        local rows,seed=drops.randomized({id},draft.actor.profession,d.random)
        assert(#rows>0,"抽取掉落为空")
        local hit=false
        for _,v in ipairs(rows) do
            assert(v.kind=="item","抽取出现非物品奖励")
            credit(draft,v,change)
            grants[#grants+1]=v
            if v.itemId==g.target then hit=true end
        end
        d.pity,d.random,d.draws=hit and 0 or check(d.pity+1,0),seed,d.draws+1
    end
    draft.progress.draw=d
    return {grants=grants,pity=d.pity,draws=d.draws}
end

function M.apply(draft,req,change,balance,pets)
    assert(draft.actor,"缺少角色")
    local open=assert(req.open,"缺少功能状态")
    local alchemy=req.kind=="draw" or req.kind=="drawSetting"
    if draft.gear and not alchemy then
        assert(M.unlocked(draft),"每日功课尚未开放")
        assert(req.kind~="event","征战功课只接受实际结算")
    end
    draft.progress=draft.progress or {}
    local p=draft.progress
    if open[cfg.daily.feature]==true and not p.daily then
        p.daily={day=req.day,claimed={},counts={}}
    end
    M.refresh(draft,req.day,change,balance)
    if alchemy then
        assert(open[cfg.draw.feature]==true,"抽取未开放")
        return draw(draft,req,change)
    end
    assert(open[cfg.daily.feature]==true,"进度未开放")
    if req.kind=="claimMilestone" then
        return require("hero_milestones").claim(draft,req,change,credit)
    end
    if req.kind=="claimWeekly" or req.kind=="buyWeekly" then
        assert(M.unlocked(draft) and not req.advanced and not req.group,"周赏请求无效")
        assert(p.daily.day==req.day and req.period==p.weekly.period,"周赏期次已变化")
        if req.kind=="buyWeekly" then return Weekly.buy(draft,req.price,change,balance) end
        return Weekly.claim(draft,change)
    end
    if req.kind=="claim" then assert(req.day==p.daily.day,"功课日期已变化") end
    if req.kind=="claimAll" then
        assert(req.group==2 or req.group==6,"未知功课分类")
        assert(req.day==p.daily.day,"功课日期已变化")
        local ids=M.ready(draft,req.group,pets)
        assert(#ids>0,"暂无可领取的赏赐")
        local total,item=0,nil
        for _,id in ipairs(ids) do
            local grant=claim(draft,{id=id},change,pets).grants[1]
            item=grant.itemId
            total=total+grant.count
        end
        return {grants={{itemId=item,count=total}},claimed=ids}
    end
    if req.kind=="claim" then return claim(draft,req,change,pets) end
    if req.kind=="event" then
        assert(req.event.type~=7 and req.event.type~=8,"施法和击杀由对应结算登记")
        M.event(draft,req.event)
    else assert(req.kind=="sync","未知进度请求") end
    return {}
end
return M
