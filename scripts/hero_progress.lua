-- 由业务层传入已核实的功能开启状态。进度、消耗和抽取仅修改独立事务草稿。
local cfg=require("hero_progress_config")
local drops=require("hero_drops")
local M={}
local function check(n,min,max)
    assert(type(n)=="number" and math.tointeger(n) and n>=min and n<=(max or 9007199254740991),"进度数值无效")
    return n
end

function M.validate(p,validDay)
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
    if p.draw then
        local d=p.draw
        validDay(d.day)
        check(d.free,0,cfg.draw.free)
        check(d.draws,d.free,cfg.draw.max)
        check(d.pity,0)
        check(d.random,1,0xffffffff)
    end
end

-- 仅在首次开放或日期前进时刷新。旧档没有周期日期时保留已有积分。
function M.refresh(draft,day,change,balance)
    local daily=draft.progress and draft.progress.daily
    if daily and day>daily.day then
        local id=cfg.daily.pointItem
        change(draft,id,-balance(draft,id))
        daily.day,daily.counts,daily.claimed=day,{},{}
    end
    local d=draft.progress and draft.progress.draw
    if d and day>d.day then d.day,d.free,d.draws=day,0,0 end
end

-- OfflineTaskProgress.applyOfflineTaskEvent。只消费已验证的业务事件。
local supported={[6]=true,[7]=true,[8]=true,[9]=true,[10]=true,[13]=true,[14]=true,
    [15]=true,[16]=true,[17]=true,[46]=true}
function M.event(draft,event)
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
            and (kind~=10 or g[2]==event.adventureId and (g[3]==0 or g[3]==event.levelId)) then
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

local function claim(draft,request,change)
    local daily=draft.progress.daily
    local row=assert(cfg.goals[request.id],"进度不存在")
    local key=tostring(math.tointeger(request.id))
    assert(daily.counts[key]==row.target and not daily.claimed[key],"未达成或已领取")
    local rewards=drops.fixed(row.rewards)
    -- OfflineCharacterService 11026 限制每日积分、活跃奖励两种物品。
    assert(#rewards==1 and rewards[1].itemId==(row.kind==2 and cfg.daily.pointItem or 105),"进度奖励类型错误")
    daily.claimed[key]=1
    credit(draft,rewards[1],change)
    return {grants=rewards,claimed=request.id}
end

local function draw(draft,req,change)
    local g=cfg.draw
    local d=draft.progress.draw or {day=req.day,free=0,draws=0,pity=0,random=check(req.seed,1,0xffffffff)}
    local count=req.mode=="ten" and g.continuous or 1
    assert(d.draws+count<=g.max,"当日抽取已达上限")
    if req.mode=="free" then
        assert(d.free<g.free,"免费次数不足")
        d.free=d.free+1
    else
        assert(req.mode=="one" or req.mode=="ten","抽取方式无效")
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

function M.apply(draft,req,change,balance)
    assert(draft.actor,"缺少角色")
    local open=assert(req.open,"缺少功能状态")
    draft.progress=draft.progress or {}
    local p=draft.progress
    if open[cfg.daily.feature]==true and not p.daily then
        p.daily={day=req.day,claimed={},counts={}}
    end
    M.refresh(draft,req.day,change,balance)
    if req.kind=="draw" then
        assert(open[cfg.draw.feature]==true,"抽取未开放")
        return draw(draft,req,change)
    end
    assert(open[cfg.daily.feature]==true,"进度未开放")
    if req.kind=="claim" then return claim(draft,req,change) end
    if req.kind=="event" then
        assert(req.event.type~=7 and req.event.type~=8,"施法和击杀由对应结算登记")
        M.event(draft,req.event)
    else assert(req.kind=="sync","未知进度请求") end
    return {}
end
return M
