-- 功能预告按功能编号永久记录。七日签到按本号首次开放日起算，第三期循环。
local features=require("hero_forecast_config")
local sign=require("hero_attendance_config")
local skill=require("hero_skill_config")
local resources=require("hero_resources_config")
local progress=require("hero_progress")
local drops=require("hero_drops")
local date=require("hero_weekly").dayIndex
local M={sign=sign}

local function gate(st,row)
    local target=skill[row.gate]
    if row.gate=="runeTask" or row.gate=="artifactTask" then
        local left=require("hero_main_task").remaining(st,target)
        if left>0 then return false,"再完成 "..left.." 条","主线任务" end
        return true
    end
    if tonumber(st.actor.level)>=target then return true end
    return false,"角色 "..target.." 级","开启"
end

function M.forecast(st)
    local rows={}
    local claimed=st.activity and st.activity.forecast or {}
    for id,row in pairs(features) do
        local open,first,second=gate(st,row)
        local rank=claimed[tostring(id)] and 3 or open and 1 or 2
        rows[#rows+1]={id=id,rank=rank,config=row,first=first,second=second}
    end
    table.sort(rows,function(a,b)
        if a.rank~=b.rank then return a.rank<b.rank end
        return a.config.order<b.config.order
    end)
    return rows
end

local function bit(i) return 1<<(i-1) end
local function cycle(a,n) return (n-tonumber(a.start))//sign.days end
local function day(a,n) return (n-tonumber(a.start))%sign.days+1 end

function M.validate(st)
    local a=st.activity
    assert(a and st.actor and st.gear and math.tointeger(st.sequence.activity or 0)>0,"活动记录缺失")
    for _,key in ipairs({"start","last","seen","claimed"}) do
        local n=a[key]
        assert(type(n)=="number" and math.tointeger(n) and n>=0 and n<=3652058,"签到记录无效")
    end
    local today=day(a,a.last)
    assert(a.start<=a.last and a.seen<bit(today+1) and a.seen&bit(today)~=0 and
        a.claimed&a.seen==a.claimed,"签到日期或凭证无效")
    for key,v in pairs(a.forecast) do
        local id=tonumber(key)
        assert(tostring(id)==key and features[id] and v==1,"预告领取凭证无效")
    end
end

function M.needsSync(st,today)
    return not st.activity or date(today)>tonumber(st.activity.last)
end

function M.calendar(st)
    local a=st.activity
    local now=tonumber(a.last)
    local index=cycle(a,now)
    local period=math.min(index+1,sign.periods)
    local today=day(a,now)
    local rows={}
    for i=1,sign.days do
        local state=i>today and "future" or tonumber(a.claimed)&bit(i)~=0 and "claimed"
            or tonumber(a.seen)&bit(i)~=0 and "ready" or "makeup"
        rows[i]={status=state,group=sign.groups[(period-1)*sign.days+i]}
    end
    return rows,today,index
end

function M.rewards(st,row)
    return drops.fixed({row.group},tonumber(st.actor.profession),{season=0})
end

function M.red(st)
    local a=st.activity
    if not a then return false,false end
    local hasSign=tonumber(a.claimed)~=bit(day(a,tonumber(a.last))+1)-1
    for id,row in pairs(features) do
        if not a.forecast[tostring(id)] and gate(st,row) then return true,hasSign end
    end
    return false,hasSign
end

function M.manualReady(m)
    local level=tonumber(m.level)
    return level>0 and level<#resources.manual and tonumber(m.spent)>=resources.manual[level].need
end

-- 两次观看各自落盘。升级只检查实际累计消耗，不能跳档或再次扣封神石。
local function manualApply(m,req)
    if req.kind=="manualVideo" then
        local goal=resources.activationVideoCount
        local count=m.videoCount or 0
        assert(m.level==0 and count<goal and req.expectedCount==count,"秘典观看进度已变化")
        m.videoCount=count+1
        if m.videoCount==goal then m.level=1 end
    else
        assert(req.target==m.level+1 and M.manualReady(m),"秘典尚未达到升级条件")
        m.level=req.target
    end
    return {level=m.level,videoCount=m.videoCount}
end

function M.apply(st,req,change,balance)
    assert(progress.activityUnlocked(st),"活动尚未开放")
    local n=date(req.day)
    local a=st.activity
    if req.kind=="login" then
        if not a then
            a={start=n,last=n,seen=0,claimed=0,forecast={}}
            st.activity=a
        end
        assert(n>=a.last,"设备日期早于签到记录")
        if cycle(a,n)~=cycle(a,a.last) then a.seen,a.claimed=0,0 end
        a.last=n
        a.seen=a.seen|bit(day(a,n))
        return {}
    end
    assert(a and n==a.last,"活动日期已变化，请重新打开")
    if req.kind=="manualVideo" or req.kind=="manualUpgrade" then
        return manualApply(st.manual,req)
    end
    local grants
    if req.kind=="forecast" then
        local row=assert(features[req.id],"未知预告")
        local key=tostring(math.tointeger(req.id))
        assert(gate(st,row) and not a.forecast[key],"尚未开启或已领取")
        a.forecast[key]=1
        grants={{itemId=row.itemId,count=row.count}}
    else
        local rows,_,index=M.calendar(st)
        local row=assert(rows[req.index],"签到日序无效")
        assert(req.cycle==index and (req.kind=="sign" and row.status=="ready"
            or req.kind=="makeup" and row.status=="makeup"),"签到状态已变化")
        if req.kind=="makeup" then
            assert(balance(st,sign.itemId)>=sign.cost,"金锭不足")
            change(st,sign.itemId,-sign.cost)
        end
        grants=M.rewards(st,row)
        a.claimed=a.claimed|bit(req.index)
        a.seen=a.seen|bit(req.index)
    end
    for _,g in ipairs(grants) do
        change(st,g.itemId,g.count)
        progress.event(st,{type=6,itemId=g.itemId,count=g.count})
    end
    return {grants=grants}
end
return M
