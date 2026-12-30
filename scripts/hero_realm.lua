-- 等级、世界等级、首通读取正式进度。只有本阶段的体力、击杀与领取标记随晋升重置。
local cfg=require("hero_realm_config")
local source=require("hero_origin_config").titles
local M={}
---@type table<number,table>
local ranks={}
---@type table<number,table>
local tasks={}
for id,title in ipairs(source) do
    local meta=assert(cfg.titles[id])
    ---@type table<number, table>
    local byKind={}
    local rank={id=id,name=meta.name,stage=meta.stage,cap=title.cap,tasks=byKind}
    for _,attr in ipairs(title.attributes) do rank[attr[1]]=(rank[attr[1]] or 0)+attr[2] end
    for i,key in ipairs(title.goals) do
        local row=assert(cfg.tasks[key])
        local task={title=row.title,kind=row.kind,target=row.target,stage=row.stage,rewards=row.rewards,
            id=key,bit=1<<(i-1)}
        assert(task.title==id and not rank.tasks[task.kind],"境界任务配置不一致")
        rank.tasks[task.kind]=task
        tasks[key]=task
    end
    assert(#title.goals==3 and rank.tasks[2].target==title.cap)
    ranks[id]=rank
end

local function state(st)
    if not st.realm then st.realm={title=st.actor.title,claimed=0,spent=0,kills=0} end
    return st.realm
end

local function amount(st,t)
    if t.kind==2 then return st.actor.level end
    if t.kind==3 then return st.gear.world end
    if t.kind==5 then return tonumber(st.gear.cleared)>=t.stage and 1 or 0 end
    return st.realm and st.realm[t.kind==7 and "spent" or "kills"] or 0
end

function M.migratePace(r)
    local goal=ranks[r.title].tasks[8]
    if goal and r.title>=35 then
        assert(math.tointeger(r.kills) and r.kills>=0 and r.kills<=20000,"旧境界击杀进度无效")
        r.kills=math.min(r.kills,goal.target)
    end
end

function M.validate(st)
    local r=st.realm
    if not r then return end
    assert(st.gear and r.title==st.actor.title,"境界存档不一致")
    local rank=ranks[r.title]
    for _,v in ipairs({"claimed","spent","kills"}) do
        assert(type(r[v])=="number" and math.tointeger(r[v]) and r[v]>=0,"境界进度无效")
    end
    assert(r.claimed<=7 and r.spent<=((rank.tasks[7] or {}).target or 0)
        and r.kills<=((rank.tasks[8] or {}).target or 0),"境界任务进度越界")
    for _,t in pairs(rank.tasks) do
        if r.claimed&t.bit~=0 then assert(amount(st,t)>=t.target,"已领境界任务进度不足") end
    end
end

function M.record(st,kind,count)
    if not st.gear or not ranks[st.actor.title+1] then return end
    local t=ranks[st.actor.title].tasks[kind]
    if not t then return end
    local r=state(st)
    local key=kind==7 and "spent" or "kills"
    r[key]=math.min(t.target,r[key]+count)
end

function M.view(st)
    -- 战斗提醒直接读取十进制存档字段，避免为三个目标解码整份背包。
    local id=tonumber(st.actor.title)
    local data={rank=ranks[id],next=ranks[id+1],tasks={}}
    if not data.next then return data end
    local mask=tonumber(st.realm and st.realm.claimed) or 0
    data.canUpgrade=mask==7
    data.remind=data.canUpgrade
    for i,key in ipairs(source[id].goals) do
        local t=tasks[key]
        local n=math.min(t.target,tonumber(amount(st,t)))
        local got=mask&t.bit~=0
        local ready=not got and n>=t.target
        data.tasks[i]={id=key,kind=t.kind,target=t.target,stage=t.stage,value=n,claimed=got,ready=ready,
            rewards=t.rewards}
        if ready then data.remind=true end
    end
    return data
end

-- 只在资源事务副本中改动。界面只提交预期阶段和任务编号。
function M.apply(st,req,change)
    local id=st.actor.title
    assert(req.title==id and ranks[id+1],"境界已变化")
    local r=state(st)
    if req.action=="realmClaim" then
        local t=tasks[req.task]
        assert(t and t.title==id and r.claimed&t.bit==0,"任务已领取或阶段已变化")
        assert(amount(st,t)>=t.target,"任务尚未完成")
        local grants=require("hero_drops").fixed(t.rewards,st.actor.profession)
        for _,v in ipairs(grants) do
            change(st,v.itemId,v.count)
            if st.progress then require("hero_progress").event(st,{type=6,itemId=v.itemId,count=v.count}) end
        end
        r.claimed=r.claimed|t.bit
        return {grants=grants,claimed=t.id}
    end
    assert(req.action=="realmPromote" and r.claimed==7 and st.actor.level==ranks[id].cap,"请先完成并领取三个任务")
    M.validate(st)
    local a=st.actor
    st.actor=require("hero_origin").gain({profession=a.profession,title=id+1,level=a.level,experience=0},a.experience)
    st.realm=nil
    return {previous=ranks[id],current=ranks[id+1]}
end
return M
