-- 只处理独立资源段。旧档没有此段时返回 legacy，由迁移入口决定后续处理。
-- 保留根表的其它字段，绝不由这里补发、清空资产或写入文件。
---@type HeroResourceLedger
local R=require("hero_resources")
local M={}
local function convert(t,encode,parent)
    local result={}
    for key,value in pairs(t) do
        if type(value)=="table" then
            result[key]=convert(value,encode,key)
        elseif key=="skillPlanName" then
            assert(type(value)=="string","神通方案名称无效")
            result[key]=value
        elseif (parent=="manual" or parent=="daily" or parent=="draw") and key=="day" then
            result[key]=value
        elseif encode then
            result[key]=tostring(assert(math.tointeger(value)))
        else
            assert(type(value)=="string" and value:match("^%d+$"),"战斗资源字段无效")
            result[key]=assert(math.tointeger(value))
        end
    end
    return result
end

-- cjson 有效位数可能小于安全整数位数。新版计数按十进制字符串保存。
function M.read(main)
    assert(type(main)=="table","主档无效")
    local section=main.heroResources
    if section==nil then return nil,"legacy" end
    assert(type(section)=="table" and (section.version=="1" or section.version=="2"),"战斗资源版本无效")
    local state=convert(section,false)
    local g,arena=state.gear,main.heroArena
    -- 旧档仅在解码副本中补算仍可核实的主动胜场。随下一次资源写入固化，含零胜。
    if g and (g.arenaWins==nil or g.arenaChallenges==nil) and arena and arena.logs then
        local seen={}
        local wins,total=0,0
        for _,row in ipairs(arena.logs) do
            local id=tonumber(row.id)
            if id and not seen[id] and row.defending==false and (not row.skipped or row.count) then
                seen[id]=true
                local count=tonumber(row.count) or 1
                total=total+count
                if row.won==true then wins=wins+count end
            end
        end
        g.arenaWins=g.arenaWins or wins
        local seven=state.activity and state.activity.seven
        g.arenaChallenges=g.arenaChallenges or math.max(total,g.arenaWins,seven and seven.arena or 0)
    end
    return R.restoreDecoded(state)
end

-- 读档入口同步一次十进制快照，首页、功课和境界在第一次战斗提交前也显示新进度。
function M.loadSection(main)
    local state=M.read(main)
    if R.needsTaskMigration(main.heroResources) then return convert(state,true) end
    return main.heroResources
end

-- 已发布资源段不直接参与事务。空闲帧解码并验证一份私有草稿，
-- 正式使用前再逐字节核对来源。草稿一经取出即作废，回滚也不能复用。
local prepared
function M.clearPrepared()
    prepared=nil
end

function M.prepareNext(main)
    local source=main.heroResources
    if prepared and prepared.main==main and prepared.source==source then return false end
    prepared={main=main,source=source}
    -- 旧档的胜场需要从另一个资源段补算，仍在正式事务内处理。
    if (source.gear.arenaWins==nil or source.gear.arenaChallenges==nil) and main.heroArena and main.heroArena.logs then return false end
    local ok,text=pcall(cjson.encode,source)
    if not ok then return false end
    local valid,draft=pcall(M.read,main)
    if valid then prepared.text,prepared.draft=text,draft end
    return true
end

local function combatDraft(main)
    local p=prepared
    prepared=nil
    if p and p.draft and p.main==main and p.source==main.heroResources
        and p.source.gear and not ((p.source.gear.arenaWins==nil or p.source.gear.arenaChallenges==nil)
            and main.heroArena and main.heroArena.logs) then
        local ok,text=pcall(cjson.encode,p.source)
        if ok and text==p.text then return p.draft end
    end
    return assert(M.read(main))
end

-- 只读试转。保留不可直接兑换的所有原字段，试算用独立副本，拒绝覆盖已有资源段。
local function clone(value,stack)
    if type(value)~="table" then return value end
    assert(not stack[value],"存档字段存在循环")
    stack[value]=true
    local result={}
    for key,v in pairs(value) do result[key]=clone(v,stack) end
    stack[value]=nil
    return result
end

function M.trial(main,job,day)
    assert(type(main)=="table" and main.heroResources==nil,"只能试转无资源段的原档")
    local draft=clone(main,{})
    local state=R.fromProfession(job,day)
    draft.heroResources=convert(state,true)
    local restored=M.read(draft)
    return draft,require("hero_origin").panel(restored.actor,nil,true)
end

function M.stage(main,state)
    M.read(main)
    local draft={}
    for k,v in pairs(main) do draft[k]=v end
    draft.heroResources=convert(R.restore(state),true)
    return draft
end

-- 一批只解码和编码一次。每笔沿用原结算函数，序号、随机状态和房间号按队列顺序传递。
local combatActions={start=true,kill=true,room=true,boss=true,autoFail=true}
function M.prepareCombat(main,queue,runId)
    assert(#queue>0,"空战斗队列")
    local state=combatDraft(main)
    local receipts={}
    for i,req in ipairs(queue) do
        local result
        if req.action~="cast" then
            assert(combatActions[req.action],"无效的战斗队列请求")
            req.run=runId
        end
        state,result=R.applyCombat(state,req,main.pets)
        if req.action=="start" then runId=result.run end
        assert(result and not result.duplicate,"战斗回执无效")
        receipts[i]=result
    end
    return convert(state,true),receipts
end

function M.prepareDrops(main,ids,now,day,before,preview)
    local draft=combatDraft(main)
    local result=R.resolveDrops(draft,ids,now,day,main.pets,before,preview)
    if #result.actions==0 then
        if result.manual then result.manual.state=draft end
        return main.heroResources,result
    end
    return convert(draft,true),result
end

-- 同日在线计时和灵田自然生产可以连续更新（例如玩家停在选门界面）。
-- 只为这类写入保留相同标记，弱键不会持有历史存档，也不向存档添加字段。
local clockGroup=setmetatable({},{__mode="k"})
local function linkClocks(before,after)
    local group=clockGroup[before] or {}
    clockGroup[before],clockGroup[after]=group,group
end
function M.onlyOnlineTime(before,after)
    return clockGroup[before]~=nil and clockGroup[before]==clockGroup[after]
end

-- 双方使用相同的存档表示。保留本局新增的活动与战斗进度。
function M.syncOnlineTime(target,source)
    if target.sequence.activity~=source.sequence.activity then
        target.activity.online=source.activity.online
        target.sequence.activity=source.sequence.activity
    end
    if source.gear and source.gear.juling then target.gear.juling=source.gear.juling end
end

-- 只替换自然生产变化的分支，不占用玩家操作的 gear 序号，也不使进行中的秘境失效。
local function shallow(t)
    local copy={}
    for k,v in pairs(t) do copy[k]=v end
    return copy
end
function M.settleFarm(section,now)
    local gear=section and section.gear
    local s=gear and gear.juling
    if not s or not s.farmAt then return section end
    local F=require("hero_farm")
    if now-tonumber(s.farmAt)<F.cfg.tick or
        (s.men1=="0" and s.men2=="0" and s.men3=="0" and s.men4=="0") then return section end
    local J=require("hero_juling")
    local v=J.view(s,now)
    if v.food==tonumber(s.food) and v.wood==tonumber(s.wood)
        and v.herb==tonumber(s.herb) and v.iron==tonumber(s.iron) then return section end
    J.validate(v)
    local nextSection=shallow(section)
    nextSection.gear=shallow(gear)
    nextSection.gear.juling=convert(v,true)
    linkClocks(section,nextSection)
    return nextSection
end

---@return table section
---@return table receipt
function M.prepare(main,kind,sequence,...)
    local current=assert(M.read(main))
    ---@type table,table
    local nextState,receipt
    if kind=="cast" then
        nextState,receipt=R.cast(current,sequence,...)
    elseif kind=="mail" then
        nextState,receipt=R.mail(current,sequence,...)
    elseif kind=="compose" then
        local req=(...)
        if req.op=="gift" then
            local clock=require("hero_gear_battle")
            req=clone(req,{})
            req.day,req.now=clock.day(),clock.now()
        end
        nextState,receipt=R.compose(current,sequence,req)
    elseif kind=="activity" then
        nextState,receipt=R.activity(current,sequence,(...),main.bestLayer,main.pets)
    elseif kind=="adCoupon" then
        error("广告券由服务器结算")
    elseif kind=="couponShop" then
        nextState,receipt=R.couponShop(current,sequence,(...),main.bestLayer)
    elseif kind=="companions" then
        nextState,receipt=R.companions(current,sequence,(...),main.pets)
    elseif kind=="relic" then
        nextState,receipt=R.relic(current,sequence,...)
    elseif kind=="spirit" then
        nextState,receipt=R.spirit(current,sequence,...)
    elseif kind=="skills" then
        nextState,receipt=R.skills(current,sequence,...)
    elseif kind=="gear" then
        nextState,receipt=R.gear(current,sequence,(...),main.pets)
    elseif kind=="reward" then
        nextState,receipt=R.reward(current,sequence,...)
    elseif kind=="progress" then
        nextState,receipt=R.progress(current,sequence,(...),main.pets)
    else
        nextState,receipt=R.settle(current,kind,sequence,...)
    end
    if receipt.duplicate then return main.heroResources,receipt end
    local section=convert(nextState,true)
    local req=(...)
    local live=main.heroResources
    if kind=="activity" and req.kind=="onlineTime" and current.manual.day==nextState.manual.day then
        linkClocks(live,section)
    elseif kind=="gear" and req.action=="rift" and req.op=="challenge" and req.play then
        -- 秘境每次从协程返回都已核验资源来源。
        M.syncOnlineTime(section,live)
    end
    return section,receipt
end
-- 每笔消费的本地效果、确认序号和服务端余额一起落盘，保存失败沿用资源回滚。
function M.prepareCouponReceipt(main,data)
    local old=main.heroResources
    local key=require("hero_coupon_rules").key
    local order=data.pending
    ---@type table,table
    local section,result
    if order and tonumber(old.sequence.couponReceipt or 0)<order.receipt then
        local kind,req=require("hero_coupon_rules").request(order)
        local shadow={heroResources={},bestLayer=main.bestLayer,pets=main.pets,heroArena=main.heroArena}
        for k,v in pairs(old) do shadow.heroResources[k]=v end
        local items={}
        for k,v in pairs(old.items) do items[k]=v end
        items[key]=tostring(data.balance+order.cost)
        shadow.heroResources.items=items
        local today=require("hero_gear_battle").day()
        if (order.kind=="shop" and require("hero_coupon_shop").needsRecovery(order,today))
            or (order.kind=="encounterExchange" and order.day<today) then
            local restored
            restored,result=R.recoverCoupon(M.read(shadow),order)
            section=M.stage(shadow,restored).heroResources
        else
            section,result=M.prepare(shadow,kind,tonumber(old.sequence[kind] or 0)+1,req)
        end
        assert(not result.duplicate and tonumber(section.items[key] or 0)==data.balance,"广告券订单金额不符")
        section.sequence.couponReceipt=tostring(order.receipt)
    else
        if tonumber(old.items[key] or 0)==data.balance then return old,{duplicate=true} end
        section,result={},{}
        for k,v in pairs(old) do section[k]=v end
        section.items={}
        for k,v in pairs(old.items) do section.items[k]=v end
        section.items[key]=tostring(data.balance)
    end
    return section,result
end
return M
