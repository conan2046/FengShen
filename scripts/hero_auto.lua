-- 自动模式属于主线资源段。读取兼容已解码状态与十进制字符串存档。
local cfg=require("hero_auto_config")
local rules=require("hero_resources_config").rules
local M={}
---@type table<string,integer>
M.flags={equip=1,boss=2,task=4}
local options={"low","equip","boss","stop","skip","task"}
local parent={equip="low",stop="boss",skip="boss"}

-- 普通秘境独立于主线和极限试炼。尚无该秘境的通关记录时按 0 层处理。
-- TEMP 本地测试放行（自动打怪测试完删除）：首领挑战/失败停止/快速跳过/自动完成任务按最低档无条件解锁。
local TEST_FREE_KEYS={boss=true,stop=true,skip=true,task=true}
function M.lockReason(g,key)
    if TEST_FREE_KEYS[key] then return end
    local rule=assert(cfg.gates[key],"未知自动模式选项")
    if parent[key] then
        local reason=M.lockReason(g,parent[key])
        if reason then return reason end
    end
    if rule.world>(tonumber(g.world) or 0) then
        return "天命等级达到"..rule.world.."级解锁"
    end
    if rule.rift>0 then
        local floors=g.riftCleared
        if (tonumber(floors and floors[tostring(rule.rift)]) or 0)<rule.floor then
            return "通关普通秘境第"..rule.floor.."层解锁"
        end
    end
end

function M.unread(g,key)
    local flag=M.flags[key]
    return flag~=nil and not M.lockReason(g,key) and ((tonumber(g.autoFlags) or 0)&flag)==0
end

function M.selected(g,key)
    return g.auto and tonumber(g.auto[key])==1 and not M.lockReason(g,key)
end

-- 旧档可能在未解锁时已勾选。清理候选副本，防止达到门槛时静默启用。
function M.restore(g)
    g.autoSpeedSeen=nil
    if g.auto then g.auto.speed=nil end
    if not g.auto and not g.autoFlags then return end
    for _,key in ipairs(options) do
        if M.lockReason(g,key) then
            if g.auto then g.auto[key]=0 end
            if g.autoFlags and M.flags[key] then g.autoFlags=g.autoFlags & ~M.flags[key] end
            if key=="boss" then g.autoUsed=0 end
        end
    end
end
local defaults={enabled=0,low=1,equip=0,boss=0,stop=0,skip=0,task=0,cost=1,count=cfg.count}
---@return table<string,number>
function M.read(g)
    local t={}
    for k,v in pairs(defaults) do t[k]=g and g.auto and tonumber(g.auto[k]) or v end
    if g then
        for _,key in ipairs(options) do
            if t[key]==1 and M.lockReason(g,key) then t[key]=0 end
        end
    end
    return t
end

function M.enabled(g)
    return g and g.auto and tonumber(g.auto.enabled)==1 or false
end

function M.canPay(st)
    return tonumber(st.items[tostring(rules.energyItemId)] or 0)>=rules.costPerSkill*tonumber(st.gear.auto.cost)
end

-- 原存档的 autoSeen 代表已读到的最高档。新增记录只标记实际选择的档位。
function M.unreadCost(g,cost)
    for _,v in ipairs(cfg.costs) do
        if (not cost or cost==v.cost) and v.cost>(tonumber(g.autoSeen) or 1) and tonumber(g.world)>=v.world
            and ((tonumber(g.autoCostFlags) or 0)&(1<<v.cost))==0 then return true end
    end
    return false
end

function M.remind(g)
    return M.unreadCost(g)
        or M.unread(g,"equip") or M.unread(g,"boss") or M.unread(g,"task")
end

function M.worldReady(st)
    local gear=require("hero_gear")
    local g=st.gear
    if g.endsAt then return require("hero_gear_battle").now()>=tonumber(g.endsAt) end
    local world=tonumber(g.world)
    local cost=gear.worlds[world].cost
    return gear.worlds[world+1]~=nil and tonumber(require("hero_resources").balance(st,cost[1]))>=cost[2]
end

function M.validate(g)
    local a=g.auto
    if not a then return end
    for _,key in ipairs({"enabled","low","equip","boss","stop","skip","task"}) do
        assert(a[key]==0 or a[key]==1,"自动开关无效")
    end
    assert(a.equip<=a.low and a.stop<=a.boss and a.skip<=a.boss,"请先开启对应的自动选项")
    local allowed=false
    for _,v in ipairs(cfg.costs) do
        if v.cost==a.cost and g.world>=v.world then allowed=true end
    end
    assert(allowed,"天命等级不足")
    assert(math.tointeger(a.count) and a.count>=1 and a.count<=cfg.count,"挑战次数无效")
    assert((g.autoUsed or 0)>=0 and (g.autoUsed or 0)<=a.count,"已用次数无效")
end

function M.settings(g,req)
    local before=g.auto
    local a={}
    for k in pairs(defaults) do a[k]=req.settings[k] end
    for _,key in ipairs(options) do
        if a[key]==1 then
            local reason=M.lockReason(g,key)
            if reason then error(reason,0) end
        end
    end
    if not before or before.enabled==0 or before.boss==0 or before.count~=a.count
        or a.boss==0 or req.renew then g.autoUsed=0 end
    g.auto=a
    M.validate(g)
    g.autoFlags=(g.autoFlags or 0)|a.equip|(a.boss<<1)|(a.task<<2)
    return {}
end

function M.mayChallenge(g,stage)
    return M.enabled(g) and M.selected(g,"boss") and tonumber(g.autoBlocked)~=stage
        and (tonumber(g.autoUsed) or 0)<tonumber(g.auto.count)
end

function M.begin(g,stage)
    assert(M.mayChallenge(g,stage),"本关无法继续自动挑战")
    g.autoUsed=(g.autoUsed or 0)+1
    -- 成功结算才释放本关，重启或写盘失败不会再扣一次。
    g.autoBlocked=stage
end

function M.fail(g,req)
    assert(g.run==req.run and g.bossRoom and g.autoBlocked==g.stage,"挑战场次已变化")
    if M.selected(g,"stop") then g.auto.enabled=0 end
    return {stopped=g.auto.enabled==0}
end

-- 目标关本身仍需挑战。章节长度按关卡表查询，末章不越界。
function M.target(g,stage,ms)
    local campaign=require("hero_campaign")
    local normal=math.min(stage+1,campaign.last)
    if not M.enabled(g) or not M.selected(g,"skip") or not ms or ms<0 or ms>cfg.seconds*1000 then return normal end
    local chapter=campaign.get(normal).chapter
    local target=normal
    while target<campaign.last and campaign.get(target+1).chapter==chapter do target=target+1 end
    return target
end

function M.decision(g,item,worn,delta)
    if not M.enabled(g) then return end
    if delta>0 and M.selected(g,"equip") and not (worn and cfg.protected[worn.configId]) then
        return worn and "replaceDrop" or "equip"
    end
    if delta<=0 and M.selected(g,"low") and not cfg.protected[item.configId] then return "dismantle" end
end

function M.resolve(draft,req,petState)
    local gear=require("hero_gear")
    local g=draft.gear
    local c=gear.compare(draft,req.id,petState)
    local action=assert(M.decision(g,c.new,c.worn,c.delta),"装备需要手动处理")
    assert(action==req.expected,"装备战力已变化")
    return gear.resolve(draft,{action=action,id=req.id,oldId=req.oldId,now=req.now},c)
end
return M
