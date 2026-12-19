-- 主线按配置顺序只跟踪当前一条。静态条件读取角色快照，增量条件只计接取后的有效结算。
local pages=require("hero_main_task_config")
local lookup=require("hero_config_pages")(pages)
local auto=require("hero_auto")
local M={last=pages[#pages].last}
local titles={[2]="角色达到%d级",[5]="通关第%d关",[7]="消耗%d个混沌石",[8]="击杀%d只怪物",[9]="分解%d件装备"}
local function row(g)
    return lookup(tonumber(g.taskIndex) or 1)
end

function M.validate(g)
    local i,n=g.taskIndex or 1,g.taskAmount or 0
    assert(math.tointeger(i) and i>=1 and i<=M.last+1,"主线任务序号无效")
    local r=row(g)
    assert(math.tointeger(n) and n>=0 and (n==0 or r and r[2]>=7 and n<=r[3]),"主线任务进度无效")
end

function M.record(g,kind,value)
    if not g or value==0 then return end
    local r=row(g)
    if r and r[2]==kind then g.taskAmount=math.min(r[3],(g.taskAmount or 0)+value) end
end

local function progress(st,r)
    if r[2]==2 then return math.min(tonumber(st.actor.level),r[3]) end
    if r[2]==5 then return tonumber(st.gear.cleared)>=r[3] and 1 or 0 end
    return tonumber(st.gear.taskAmount) or 0
end

local function complete(st,r)
    return progress(st,r)==(r[2]==5 and 1 or r[3])
end

local function canAuto(g,r)
    return r[5]==1 and auto.enabled(g) and auto.selected(g,"task")
end

local rewards={}
function M.visible(st)
    local r=row(st.gear)
    if not r then return {} end
    local key=st.actor.profession.."/"..r[4]
    if not rewards[key] then
        local grant=assert(require("hero_drops").fixed({r[4]},tonumber(st.actor.profession))[1])
        rewards[key]={grant=grant,view=require("hero_reward_view").describe(grant.itemId)}
    end
    ---@type {count:integer},{icon:integer,quality:integer}
    local grant,view=rewards[key].grant,rewards[key].view
    local task={code="HERO_"..r[1],sourceId=r[1],kind="hero",target=r[3],
        description=string.format(titles[r[2]],r[3]),reward=grant.count,rewardIcon=view.icon,
        rewardQuality=view.quality,autoTask=r[5]==1}
    return {{task=task,current=progress(st,r),total=r[2]==5 and 1 or r[3],complete=complete(st,r)}}
end

function M.claim(draft,req)
    local g=draft.gear
    local r=assert(row(g),"主线任务已全部完成")
    assert(req.id==r[1] and complete(draft,r),"主线任务已变化或未完成")
    if req.automatic then assert(canAuto(g,r),"本任务不能自动领取") end
    local nextState,receipt=require("hero_resources").reward(draft,draft.sequence.reward+1,
        {mode="fixed",day=req.day,ids={r[4]},accepts=function()return true end})
    nextState.gear.taskIndex=(g.taskIndex or 1)+1
    nextState.gear.taskAmount=nil
    receipt.autoClose=req.automatic==true
    return nextState,receipt
end

return M
