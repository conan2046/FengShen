-- 420 档共享四卷原任务表。每组只能顺序领奖，按卷保存最后已领的任务 ID。
local S=require("hero_scrolls")
local cfg=require("hero_scroll_tasks_config")
local drops=require("hero_drops")
local M={cfg=cfg}
local packs,positions={},{}
for volume,series in ipairs(cfg) do
    for k,line in ipairs(series) do
        for _,id in ipairs(line.packs) do
            assert(S.cfg.packs[id].volume==volume and not packs[id])
            packs[id]=k
        end
        for i,row in ipairs(line.steps) do positions[row.id]=i end
    end
end

local function book(st,v)
    local p=st.gear.scrolls
    local t=p and p.tasks
    return t and t.volumes[tostring(v)]
end
local function ensure(p,v)
    p.tasks=p.tasks or {volumes={}}
    local volumes,key=p.tasks.volumes,tostring(v)
    volumes[key]=volumes[key] or {days=0,seasons=0,opens={},taken={}}
    return volumes[key]
end
local function collected(st,v)
    local p=st.gear.scrolls
    if not p or not next(p.cards) then return 0 end
    local n=0
    for i=(v-1)*9+1,v*9 do
        if S.progress(st,S.cfg.teams[i].reward)==9 then n=n+1 end
    end
    return n
end
local function progress(st,v,k,b)
    if k==7 then return collected(st,v) end
    if not b then return 0 end
    return tonumber(k==1 and b.days or b.opens[tostring(k)]) or 0
end
local function taken(b,k)
    return b and positions[tonumber(b.taken[tostring(k)])] or 0
end

function M.nextLogin(st,opened)
    for v=1,opened do
        local b=book(st,v)
        if not b or tonumber(b.days)<#cfg[v][1].steps then return v end
    end
end
-- UTC+8 每天只给最早未满的已开放卷计一天。未领取、设备回拨都不能重复记天。
function M.pending(st,day)
    local p=st.gear.scrolls
    local last=p and p.tasks and p.tasks.last
    local today=require("hero_rift").dayNumber(day)
    if last and tonumber(last)>=today then return end
    return M.nextLogin(st,S.availability(st,day)),today
end
function M.login(st,day)
    local v,today=M.pending(st,day)
    if not v then return false end
    local p=st.gear.scrolls
    if not p then p={cards={},claimed={}};st.gear.scrolls=p end
    local new=not S.hasVolumes(p) and not require("hero_main_task").forecastClaimed(st,178)
    local b=ensure(p,v)
    if new then p.tasks.first=today end
    if require("hero_rift").seasonOpen(st,day) then b.seasons=b.seasons|(1<<b.days) end
    b.days=b.days+1
    p.tasks.last=today
    return true
end
function M.opened(p,volume,id,n)
    local k=packs[id]
    if not k then return end -- 兑换包不属于条件 178
    local b=ensure(p,volume)
    local key=tostring(k)
    local steps=cfg[volume][k].steps
    b.opens[key]=math.min((b.opens[key] or 0)+n,steps[#steps].goal)
end
function M.red(st,v)
    local b=book(st,v)
    for k,line in ipairs(cfg[v]) do
        local row=line.steps[taken(b,k)+1]
        if row and progress(st,v,k,b)>=row.goal then return true end
    end
    return false
end
function M.view(st,v)
    local b=book(st,v)
    local result={total=0,claimed=0,ready=0,rows={}}
    for k,line in ipairs(assert(cfg[v],"绘卷无效")) do
        local n=progress(st,v,k,b)
        local got=taken(b,k)
        local endAt=got
        while line.steps[endAt+1] and n>=line.steps[endAt+1].goal do endAt=endAt+1 end
        local count=#line.steps
        local index=math.min(got+1,count)
        local row={k=k,n=n,got=got,endAt=endAt,steps=line.steps,step=line.steps[index],index=index,
            done=got==count,ready=endAt>got,order=endAt>got and 0 or got==count and 2 or 1}
        result.rows[k]=row
        result.total=result.total+count
        result.claimed=result.claimed+got
        result.ready=result.ready+endAt-got
    end
    table.sort(result.rows,function(a,b)
        if a.order~=b.order then return a.order<b.order end
        return a.k<b.k
    end)
    return result
end
function M.rewards(st,v,k,index,day)
    local step=cfg[v][k].steps[index]
    local season=0
    if k==1 then
        local b=book(st,v)
        if b and index<=tonumber(b.days) then
            season=(tonumber(b.seasons)>>(index-1))&1
        elseif require("hero_rift").seasonOpen(st,day) then season=1 end
    end
    return drops.fixed({step.reward},st.actor.profession,{season=season})
end

function M.claim(st,req,opened)
    local v=req.volume
    assert(cfg[v] and v<=opened,"该卷尚未开放")
    local state=M.view(st,v)
    assert(req.claimed==state.claimed,"任务进度已变化，请重新打开")
    local b=ensure(st.gear.scrolls,v)
    local grants,byId={},{}
    for _,row in ipairs(state.rows) do
        if row.ready and (req.op=="taskAll" or row.step.id==req.id) then
            local last=req.op=="taskAll" and row.endAt or row.index
            for i=row.index,last do
                local items=M.rewards(st,v,row.k,i,req.day)
                assert(#items>0,"绘卷奖励缺失")
                for _,g in ipairs(items) do
                    local current=byId[g.itemId]
                    if current then current.count=current.count+g.count
                    else grants[#grants+1]=g;byId[g.itemId]=g end
                end
            end
            b.taken[tostring(row.k)]=row.steps[last].id
        end
    end
    assert(#grants>0,"没有可领取的绘卷任务")
    return grants
end

function M.validate(st,t)
    if t.first then assert(math.tointeger(t.first) and t.first>0 and t.last and t.first<=t.last,"绘卷首日无效") end
    if t.last then assert(math.tointeger(t.last) and t.last>0,"绘卷登录日期无效") end
    for key,b in pairs(t.volumes) do
        local v=tonumber(key)
        local series=cfg[v]
        assert(series and tostring(v)==key and math.tointeger(b.days) and b.days>=0
            and b.days<=#series[1].steps and (b.days==0 or t.last),"绘卷登录记录无效")
        assert(math.tointeger(b.seasons) and b.seasons>=0 and b.seasons<(1<<b.days),"绘卷钥匙记录无效")
        for name,n in pairs(b.opens) do
            local k=tonumber(name)
            local line=series[k]
            assert(line and tostring(k)==name and #line.packs>0 and math.tointeger(n)
                and n>=0 and n<=line.steps[#line.steps].goal,"绘卷开包记录无效")
        end
        for name,id in pairs(b.taken) do
            local k=tonumber(name)
            local row=series[k] and series[k].steps[positions[id]]
            assert(row and tostring(k)==name and row.id==id and progress(st,v,k,b)>=row.goal,"绘卷任务领取记录无效")
        end
    end
end
return M
