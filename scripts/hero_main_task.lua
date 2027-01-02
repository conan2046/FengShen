-- 主线按配置顺序只跟踪当前一条。静态条件读取角色快照，增量条件只计接取后的有效结算。
local pages=require("hero_main_task_config")
local lookup=require("hero_config_pages")(pages)
local auto=require("hero_auto")
local M={last=pages[#pages].last}
local campaign=require("hero_campaign")
local titles={[2]="角色达到%d级",[5]="通关 %s",[7]="消耗%d个封神石",[8]="击杀%d只怪物",[9]="分解%d件装备"}
local function row(g)
    return lookup(tonumber(g.taskIndex) or 1)
end

-- 旧档的任务游标不会随推关进度移动。以下是改版前通关 59、88、949 的固定序号。
local function previousTarget(g,r)
    local i=g.taskIndex or 1
    if i<=277 then return r[3] end
    if i>7393 then return ({[7]=100,[8]=336,[9]=6})[r[2]] end
    if i<=508 then
        -- 60～88 关旧的 1、2 件分解档分别紧跟在 48、96 杀后。
        if r[2]==8 then return r[3]*2 end
        if r[2]==9 then return lookup(i-1)[3]==24 and 1 or 2 end
    end
    return ({[7]=35,[8]=96,[9]=2})[r[2]]
end

function M.migrateKills(g)
    if not g.taskAmount or g.taskAmount==0 then return end
    local r=row(g)
    local target=r and r[2]==8 and previousTarget(g,r)
    local old=({[48]=5,[96]=10,[336]=35})[target]
    if old then
        local n=g.taskAmount
        assert(math.tointeger(n) and n>=0 and n<=old,"旧击杀任务进度无效")
        g.taskAmount=n*target//old
    end
end

-- 分解目标下调后保留已处理的件数，够领即封顶，不转入下一条任务。
function M.migrateRecycle(g)
    local n=g.taskAmount
    if not n or n==0 then return end
    local r=row(g)
    if not r or r[2]~=9 then return end
    local old=({[1]=5,[2]=10,[6]=30})[previousTarget(g,r)]
    assert(old and math.tointeger(n) and n>=0 and n<=old,"旧装备分解任务进度无效")
    g.taskAmount=math.min(n,r[3])
end

function M.migratePace(g)
    local n=g.taskAmount
    if not n or n==0 then return end
    local r=row(g)
    assert(r and r[2]>=7 and math.tointeger(n) and n>=0 and n<=previousTarget(g,r),"旧主线任务进度无效")
    g.taskAmount=math.min(n,r[3])
end

-- 仅在本次成功领取前置任务时排入。旧档即使停在相同游标，也不回填已错过的教学。
local lessons,after=pages.lessons,{}
for id,r in pairs(lessons) do after[r.after]=id end
titles[1],titles[4],titles[11]="累计获得%d灵晶","进阶至筑基Ⅰ","穿戴%d件灵品及以上装备"
titles[27]="参与%d次封神擂台"
titles[17],titles[18]="羽翼投入%d份材料","羽翼累计投入%d份材料"
titles[12],titles[13]="上阵%d只灵宠","招募%d只灵宠"
titles[14],titles[15]="灵宠升级%d次","灵宠升星%d次"

-- 主线游标指向当前待领奖任务。按累计条数开放的功能共用此口径。
function M.remaining(st,target)
    local claimed=(tonumber(st.gear.taskIndex) or 1)-1
    return math.max(0,target-claimed)
end

-- 活动、功课与七日目标按实际领奖条数开放。三条前期教学单独落档，不在旧游标中。
local introLessons={"1008","1016","1030"}
function M.introReached(st,target)
    if not (st and st.gear) then return false end
    local left=M.remaining(st,target)
    if left==0 then return true end
    local claims=st.gear.lessonClaims
    if not claims or left>#introLessons then return false end
    for _,id in ipairs(introLessons) do
        if tonumber(claims[id])==1 then left=left-1 end
    end
    return left<=0
end

-- 与秘境共用建号日。界面读档和事务草稿分别可能是字符串和数字。
function M.calendarGate(st,day,days,tasks)
    local first=tonumber(st.gear.rift and st.gear.rift.first)
    local date=day or time and require("hero_gear_battle").day() or st.manual and st.manual.day
    local age=first and date and require("hero_rift").dayNumber(date)-first+1 or 1
    local left=M.remaining(st,tasks)
    return age>=days and left==0,math.max(0,days-age),left
end

function M.forecastClaimed(st,id)
    local taken=st.activity and st.activity.forecast
    return taken and tonumber(taken[tostring(id)])==1 or false
end

function M.buildingOpen(st,day,rule,key,id)
    if not (st and st.gear and st.actor) then return false end
    if rule.openNow==1 or st.gear[key] or M.forecastClaimed(st,id) then return true end
    return (M.calendarGate(st,day,rule.days,rule.tasks))
end

function M.calendarHint(days,tasks)
    return "第"..days.."天且完成"..tasks.."条主线任务后开放"
end

-- 旧存档使用压缩后的任务序号。独立补做首件链，不移动原任务游标和累计量。
local stageTasks,anchors={},{}
local gems=require("hero_gem_config")
for i=1,M.last do
    local r=lookup(i)
    if after[r[1]] then anchors[r[1]]=i end
    if r[2]==5 then stageTasks[r[1]]=i end
    if r[1]==gems.task then break end
end
local pastureIndex,trigger=stageTasks[1061],stageTasks[1205]
titles[10]="完成%d次灵兽牧场"
titles[28],titles[29]="参与%d次器灵秘境","装配%d件器灵"
titles[30]="镶嵌%d颗装备宝石"
local function bridge(g)
    if g.lessonId then return lessons[tonumber(g.lessonId)] end
    local i=tonumber(g.taskIndex) or 1
    -- 只给本版领取 1061 的角色插入任务，停在 1063 的老档保留原进度。
    if i==pastureIndex+1 and tonumber(g.pastureTask)==0 then return {1062,10,1,7,1} end
    if i==stageTasks[gems.task]+1 and tonumber(g.gemTask)==0 then
        return {gems.tutorial,30,1,gems.reward,1}
    end
    if i<=trigger then return end
    local after=tonumber(g.riftTask) or 0
    if after>=2 then return end
    local t=require("hero_rift_config").tasks[1206+after]
    return {t.id,t.kind,t.target,t.reward,t.automatic}
end

-- 迁移时会跳过尚未接入的任务。只认已领取的源任务 ID，不用数量推断。
function M.claimed(st,id)
    if not st or not st.gear then return false end
    if lessons[id] then return tonumber((st.gear.lessonClaims or {})[tostring(id)])==1 end
    if id==gems.tutorial then return tonumber(st.gear.gemTask)==1 end
    if id==1062 then return tonumber(st.gear.pastureTask)==1 end
    if id==1206 or id==1207 then return (tonumber(st.gear.riftTask) or 0)>=id-1205 end
    local last=math.min(M.last,tonumber(st.gear.taskIndex or 1)-1)
    if stageTasks[id] then return stageTasks[id]<=last end
    for i=1,last do
        if lookup(i)[1]==id then return true end
    end
    return false
end

function M.validate(g)
    assert(not g.gemTask or g.gemTask==0 or g.gemTask==1,"宝石任务进度无效")
    assert(not g.pastureTask or g.pastureTask==0 or g.pastureTask==1,"牧场任务进度无效")
    assert(not g.riftTask or g.riftTask==1 or g.riftTask==2,"秘境任务进度无效")
    local i,n=g.taskIndex or 1,g.taskAmount or 0
    assert(math.tointeger(i) and i>=1 and i<=M.last+1,"主线任务序号无效")
    for key,done in pairs(g.lessonClaims or {}) do
        assert(lessons[tonumber(key)] and done==1,"教学任务领取记录无效")
    end
    if g.lessonId then
        local t=assert(lessons[g.lessonId],"未知教学任务")
        local prev=t.after
        while lessons[prev] do
            assert(g.lessonClaims and g.lessonClaims[tostring(prev)]==1,"教学任务前置未领取")
            prev=lessons[prev].after
        end
        local anchor=lookup(i-1)
        -- 旧档可能正在做 1061 之后插入的羽翼教学，完成后接回牧场。
        if g.lessonId==1057 and i==pastureIndex+1 then prev=1061 end
        assert(anchor and anchor[1]==prev and not (g.lessonClaims and g.lessonClaims[tostring(g.lessonId)]),"教学任务顺序无效")
        local amount=g.lessonAmount or 0
        assert(math.tointeger(amount) and amount>=0 and amount<=t[3],"教学任务进度无效")
    else assert(not g.lessonAmount,"缺少教学任务") end
    if g.taskCrystals then
        assert(math.tointeger(g.taskCrystals) and g.taskCrystals>=0 and g.taskCrystals<=lessons[1008][3],"灵晶累计无效")
    end
    local r=row(g)
    assert(math.tointeger(n) and n>=0 and (n==0 or r and r[2]>=7 and n<=r[3]),"主线任务进度无效")
end

function M.record(g,kind,value)
    if not g or value==0 then return end
    if kind==1 then
        if (g.taskIndex or 1)<=anchors[1007] or g.lessonId==1008 then
            g.taskCrystals=math.min(lessons[1008][3],(g.taskCrystals or 0)+value)
        end
        return
    end
    if g.lessonId then
        local t=lessons[g.lessonId]
        if t[2]==kind then g.lessonAmount=math.min(t[3],(g.lessonAmount or 0)+value) end
        return
    end
    if bridge(g) then return end
    local r=row(g)
    if r and r[2]==kind then g.taskAmount=math.min(r[3],(g.taskAmount or 0)+value) end
end

local function worn(g,r)
    local gear=require("hero_gear")
    local count=0
    for _,item in pairs(g.worn) do
        if gear.item(tonumber(item.configId)).quality>=r.quality then count=count+1 end
    end
    return math.min(count,r[3])
end

function M.equipped(g)
    if g.lessonId==1030 then g.lessonAmount=math.max(g.lessonAmount or 0,worn(g,lessons[1030])) end
end

local function progress(st,r,pets)
    local g=st.gear
    if r[2]==1 then
        local crystal=require("hero_resources_config").rules.crystalItemId
        return math.min(r[3],math.max(tonumber(g.taskCrystals) or 0,tonumber(st.items[tostring(crystal)]) or 0))
    end
    if r[2]==4 then return tonumber(st.actor.title)>=r[3] and 1 or 0 end
    if r[2]==11 then return math.max(tonumber(g.lessonAmount) or 0,worn(g,r)) end
    if r[2]==12 then
        local view=require("hero_pet_roster").read(pets,st)
        return next(view.slots) and 1 or 0
    end
    if r[2]==18 then
        -- 每阶已完成的投入加当前祝福值，兼容没有累计字段的旧档。
        local w,W=g.wing or {},require("hero_wing")
        local n=tonumber(w.bless) or 0
        for id=1,(tonumber(w.id) or 1)-1 do
            n=n+W.level(id).cost
            if n>=r[3] then break end
        end
        return math.min(n,r[3])
    end
    if r[2]==17 and g.wing and tonumber(g.wing.id)==require("hero_wing").last then return r[3] end
    if lessons[r[1]] then return tonumber(g.lessonAmount) or 0 end
    if r[2]==30 then return math.min(r[3],require("hero_gems").equipped(st)) end
    if r[2]==10 then return st.gear.pasture and tonumber(st.gear.pasture.passed)>0 and 1 or 0 end
    if r[2]==28 then return math.min(r[3],tonumber(st.gear.riftAttempts) or 0) end
    if r[2]==29 then
        local n=0
        for _,uid in pairs(st.skills and st.skills.powerSlots or {}) do if tonumber(uid)>0 then n=n+1 end end
        return math.min(n,r[3])
    end
    if r[2]==2 then return math.min(tonumber(st.actor.level),r[3]) end
    if r[2]==5 then return tonumber(st.gear.cleared)>=r[3] and 1 or 0 end
    return tonumber(st.gear.taskAmount) or 0
end

local function total(r)
    return (r[2]==5 or r[2]==4) and 1 or r[3]
end

-- 源表中的通关任务包含穿插的教学，存档游标只数常规任务。
function M.stageRemaining(st,id)
    local index=assert(stageTasks[id],"未知通关任务")
    local g=st.gear
    local left=M.remaining(st,index)
    -- 1062 独立于旧档游标。尚未领过 1061 的角色也会接到它。
    local cursor=tonumber(g.taskIndex) or 1
    for id,pos in pairs(anchors) do
        if index>pos and (cursor<=pos or tonumber(g.lessonId)==after[id]) then left=left+1 end
    end
    if index>pastureIndex and (cursor<=pastureIndex or tonumber(g.pastureTask)==0) then
        left=left+1
    end
    if index>trigger then left=left+math.max(0,2-(tonumber(g.riftTask) or 0)) end
    return left
end

-- 仅供尚未开放的历练入口使用。已过关也可能停在前面的主线任务。
function M.stageHint(st,id)
    local target=lookup(stageTasks[id])
    local stage=campaign.label(target[3])
    local left=M.stageRemaining(st,id)
    if progress(st,target)<total(target) then
        return "还差 "..left.." 条主线任务，需通关 "..stage,"通关 "..stage
    end
    if left>1 then
        return "已通关 "..stage.."，还差 "..left.." 条主线任务需完成并领奖","主线差"..left.."条"
    end
    return "请领取 "..stage.." 的主线任务奖励","领取任务奖励"
end

local function canAuto(g,r)
    return r[5]==1 and auto.enabled(g) and auto.selected(g,"task")
end

local rewards={}
function M.visible(st,pets)
    local r=bridge(st.gear) or row(st.gear)
    if not r then return {} end
    local key=st.actor.profession.."/"..r[4]
    if not rewards[key] then
        local grant=assert(require("hero_drops").fixed({r[4]},tonumber(st.actor.profession))[1])
        rewards[key]={grant=grant,view=require("hero_reward_view").describe(grant.itemId)}
    end
    ---@type {count:integer},{icon:integer,quality:integer}
    local grant,view=rewards[key].grant,rewards[key].view
    local task={code="HERO_"..r[1],sourceId=r[1],kind="hero",target=r[3],rewardSpirit=view.spirit and grant.itemId,
        description=string.format(titles[r[2]],r[2]==5 and campaign.label(r[3]) or r[3]),
        reward=grant.count,rewardIcon=view.icon,rewardItemId=grant.itemId,
        rewardQuality=view.quality,autoTask=r[5]==1,guideKind=r[2],
        guideId=require("hero_guide_routes").task(r[1],r[2])}
    local count=progress(st,r,pets)
    return {{task=task,current=count,total=total(r),complete=count==total(r)}}
end

function M.claim(draft,req,pets)
    local g=draft.gear
    local extra=bridge(g)
    local r=assert(extra or row(g),"主线任务已全部完成")
    assert(req.id==r[1] and progress(draft,r,pets)==total(r),"主线任务已变化或未完成")
    if req.automatic then assert(canAuto(g,r),"本任务不能自动领取") end
    local plan={mode="fixed",day=req.day,ids={r[4]},accepts=function()return true end}
    if r[1]==1206 then
        plan.firstSpirit,plan.stream,plan.seed=true,"firstSpirit",draft.random.gear
        plan.power={level=require("hero_rift_config").floors[1].powerLevel,createdAt=req.now}
    end
    local nextState,receipt=require("hero_resources").reward(draft,draft.sequence.reward+1,plan)
    local nextGear=nextState.gear
    if lessons[r[1]] then
        nextGear.lessonClaims=nextGear.lessonClaims or {}
        nextGear.lessonClaims[tostring(r[1])]=1
        nextGear.lessonId,nextGear.lessonAmount=nil,nil
        if r[1]==1008 then nextGear.taskCrystals=nil end
    elseif r[1]==gems.tutorial then
        nextState.gear.gemTask=1
    elseif r[1]==1062 then
        nextState.gear.pastureTask=1
    elseif extra then
        nextState.gear.riftTask=(g.riftTask or 0)+1
    else
        nextState.gear.taskIndex=(g.taskIndex or 1)+1
        if nextGear.taskIndex==require("hero_skill_config").artifactTask+1 then
            require("hero_arrival").sync(nextState)
        end
        if r[1]==1061 then nextState.gear.pastureTask=0 end
        if r[1]==gems.task then nextState.gear.gemTask=0 end
        nextState.gear.taskAmount=nil
    end
    local id=after[r[1]]
    if id and not M.claimed(nextState,id) then
        nextGear.lessonId=id
        -- 旧档可能已花掉 1003 的固定灵晶奖励。仅用可核实的已领奖数量保底，不再次发奖。
        if id==1008 and (nextGear.taskCrystals or 0)<lessons[id][3] then
            local crystal=require("hero_resources_config").rules.crystalItemId
            local guaranteed=0
            for i=1,nextGear.taskIndex-1 do
                local grants=require("hero_drops").fixed({lookup(i)[4]},tonumber(nextState.actor.profession))
                for _,grant in ipairs(grants) do
                    if grant.itemId==crystal then guaranteed=guaranteed+grant.count end
                end
            end
            nextGear.taskCrystals=math.min(lessons[id][3],math.max(nextGear.taskCrystals or 0,guaranteed))
        end
        M.equipped(nextGear)
    end
    receipt.autoClose=req.automatic==true
    return nextState,receipt
end

return M
