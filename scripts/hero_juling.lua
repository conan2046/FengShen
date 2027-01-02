-- 阵内余额不占用背包物品编号。读档、红点与界面都按同一锚点投影，只有事务推进锚点。
local C=require("hero_juling_config")
local M={cfg=C}
local F=require("hero_farm")
-- 看主线首通记录，不用当前挑战层或任务领奖游标。
local unlockStage=29
M.unlockStage=unlockStage
function M.unlocked(g)
    return (tonumber(g and g.cleared) or 0)>=unlockStage
end
function M.lockHint()
    return "通关征战 "..require("hero_campaign").label(unlockStage).." 后开启五行聚灵阵"
end
local legacyLimits={}
for i,row in ipairs(C.levels) do
    local limits={}
    local costs=i==#C.levels and C.levels[i-1].cost or row.cost
    for j,v in ipairs(costs) do limits[j]=v*C.limit end
    legacyLimits[i]=limits
end
local mats={"wood","herb","iron"}
local roots={"jin","mu","shui","huo","tu"}
local function integer(n,lo,hi)
    assert(type(n)=="number" and math.tointeger(n) and n>=lo and n<=hi,"聚灵阵数据异常")
end
function M.validate(s)
    integer(s.level,1,#C.levels)
    local r=C.levels[s.level]
    integer(s.at,1,9007199254740)
    integer(s.qi,0,r.cap)
    integer(s.cycle,0,r.ticks-1)
    for _,key in ipairs(roots) do integer(s[key],0,s.level) end
    local limits=legacyLimits[s.level]
    if s.farmAt then return F.check(s,integer,limits) end
    assert(not (s.workers or s.food or s.field1),"灵田缺少结算时间")
    for i,key in ipairs(mats) do integer(s[key],0,limits[i]) end
end

function M.attributes(s)
    local rows={}
    for i,key in ipairs(roots) do
        local spec=C.roots[i]
        if s[key]>0 then rows[#rows+1]={type=spec.attr,up=spec.step*s[key]} end
    end
    return rows
end

local function elapsed(s,now)
    return math.max(0,(now-tonumber(s.at))//C.tick)
end
local function balance(s,row,i,ticks)
    local have=tonumber(s[mats[i]])
    local cost=row.cost[i]
    if cost==0 then return have end
    -- 差分取整。保留不满一套时已计的进度，灵根升级不改变产出速度。
    local cycle=tonumber(s.cycle)
    local n=math.min(ticks,C.limit*row.ticks)
    return math.min(cost*C.limit,have+(cycle+n)*cost//row.ticks-cycle*cost//row.ticks)
end
function M.ready(s,now)
    if not s or tonumber(s.level)==#C.levels then return false end
    local row=C.levels[tonumber(s.level)]
    local v=M.view(s,now)
    for i,cost in ipairs(row.cost) do
        if v[mats[i]]<cost then return false end
    end
    return true
end

-- 既可读取已解码的事务草稿，也可读主档十进制字符串。视觉更新不反序列化整份存档。
function M.view(s,now)
    local v={}
    for key,value in pairs(s) do v[key]=tonumber(value) end
    local row=C.levels[v.level]
    local n=elapsed(v,now)
    if v.farmAt then
        F.advance(v,now)
    else
        for i,key in ipairs(mats) do v[key]=balance(s,row,i,n) end
    end
    v.qi=math.min(row.cap,v.qi+math.min(n,row.cap)*row.rate)
    v.cycle=v.farmAt and 0 or (v.cycle+n)%row.ticks
    v.at=v.at+n*C.tick
    return v
end
function M.material(v,i) return v[mats[i]] end
function M.rank(v,i) return v[roots[i]] end

function M.apply(g,req)
    if not M.unlocked(g) then error(M.lockHint()) end
    local now=req.now//1000
    local old=g.juling
    if req.op=="start" then
        assert(not old,"聚灵阵已开启")
        g.juling={level=1,at=now,qi=C.initialQi,cycle=0,wood=0,herb=0,iron=0,
            jin=0,mu=0,shui=0,huo=0,tu=0}
        F.init(g.juling,now)
    else
        assert(old and old.level==req.level,"聚灵阵等级已变化")
        local v=M.view(old,now)
        if req.op=="migrate" then
            assert(not v.farmAt,"灵田已开启")
            v.cycle=0
            F.init(v,math.max(now,v.at))
        elseif req.op=="array" then
            assert(C.levels[v.level+1],"聚灵阵已满级")
            assert(M.ready(v,now),"升级材料不足")
            for i,key in ipairs(mats) do v[key]=v[key]-C.levels[v.level].cost[i] end
            v.level,v.cycle=v.level+1,0
            -- 新等级开始完整周期，满仓期间不追补。
            v.at=math.max(now,v.at)
        elseif req.op=="root" then
            assert(roots[req.index],"无效的灵根")
            local key=roots[req.index]
            assert(v[key]==req.rank,"灵根等阶已变化")
            assert(v[key]<v.level,"请先提升聚灵阵等级")
            local cost=C.ranks[v[key]].cost
            assert(cost>0 and v.qi>=cost,"灵气不足")
            v.qi,v[key]=v.qi-cost,v[key]+1
        else
            assert(v.farmAt,"请先开启灵田")
            F.apply(v,req)
        end
        g.juling=v
    end
    M.validate(g.juling)
    return {level=g.juling.level}
end
return M
