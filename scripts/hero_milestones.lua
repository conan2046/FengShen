-- 永久功课只记领取凭证。进度来自征战首通、普通器灵秘境，兼容旧档和跳关。
local config=require("hero_milestones_config")
local drops=require("hero_drops")
local M={story=5,rift=7}
local byId={}
for kind,rows in pairs(config) do
    for _,row in ipairs(rows) do byId[row.id]={kind=kind,row=row} end
end

function M.validate(claims)
    assert(type(claims)=="table","永久功课记录无效")
    for key,v in pairs(claims) do
        local id=math.tointeger(key)
        assert(byId[id] and key==tostring(id) and v==1,"永久功课领取凭证无效")
    end
end

function M.open(st,kind)
    if not config[kind] or not require("hero_progress").unlocked(st) then return false end
    return kind==M.story or require("hero_rift").unlocked(st)
end

local function progress(st,kind)
    local g=st.gear
    if kind==M.story then return tonumber(g.cleared) or 0 end
    return tonumber(g.rift and g.rift.normal) or 0
end

local function claimed(st,id)
    local flags=st.progress and st.progress.milestones
    return flags and flags[tostring(id)]~=nil
end

function M.ready(st,kind)
    if not M.open(st,kind) then return false end
    local n=progress(st,kind)
    for _,r in ipairs(config[kind]) do
        if r.target>n then break end
        if not claimed(st,r.id) then return true end
    end
    return false
end

function M.list(st,kind)
    assert(M.open(st,kind),"功课尚未开放")
    local n=progress(st,kind)
    local rows={}
    for _,r in ipairs(config[kind]) do
        local rank=claimed(st,r.id) and 3 or n>=r.target and 1 or 2
        rows[#rows+1]={id=r.id,target=r.target,reward=r.reward,rank=rank}
    end
    table.sort(rows,function(a,b)
        if a.rank==b.rank then return a.id<b.id end
        return a.rank<b.rank
    end)
    return rows,n
end

function M.rewards(row)
    return drops.fixed({row.reward})
end

function M.claim(st,req,change,credit)
    local task=assert(byId[req.id],"未知永久功课")
    assert(req.group==task.kind and M.open(st,task.kind),"功课尚未开放")
    local id=task.row.id
    assert(not claimed(st,id),"该赏赐已领取")
    assert(progress(st,task.kind)>=task.row.target,"功课尚未达成")
    local grants=M.rewards(task.row)
    for _,g in ipairs(grants) do credit(st,g,change) end
    local p=st.progress
    p.milestones=p.milestones or {}
    p.milestones[tostring(id)]=1
    return {grants=grants,claimed=id}
end
return M
