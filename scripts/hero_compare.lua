-- 队列只保留实例编号和可选的掉落坐标，不持有怪物控件。出队时按当前穿戴重新比较。
local GD=require("gamedata")
local E=require("equipment")
local icons=require("equipment_icons")
local render=require("hero_compare_ui")
local names=E.rules.attributeBalance.names
local slots={}
for _,row in ipairs(E.config.slots) do slots[row.id]=row.name end
local M={}
local queue,overlay={},nil
local page,stage,homeWindow,lastKept
local batchSize=6

local function describe(item,affixInfo)
    if not item then return end
    local slot=slots[item.slot]
    local data={icon=icons.Item(item),level=item.level or item.realm,quality=item.quality,
        qualityName=E.config.quality[item.quality].name,slotName=slot,
        name=E.config.growth[item.realm].realmName..slot,rows={},values={}}
    local function add(key,name,n,value,extra)
        data.rows[#data.rows+1]={key=key,name=name,value=n,display=value,
            extra=extra,firstExtra=extra and not data.hasExtra}
        data.values[key]=n
        if extra then data.hasExtra=true end
    end
    -- 面板词条与同名基础属性合并，避免同一属性重复成两行。装备栏养成不属于单件。
    local bare=E.Copy(item)
    bare.enhancement=0
    bare.sockets={}
    local stats=E.ItemStats(bare)
    for _,key in ipairs({"atk","def","hp"}) do
        add(key,names[key],stats[key],tostring(stats[key]))
    end
    for _,key in ipairs({"spd","crit","acc","evasion","lifesteal"}) do
        local value=stats[key] or 0
        if value>0 then add(key,names[key],value,tostring(value),true) end
    end
    for _,a in ipairs(item.affixes) do
        local name,value,n,attr=affixInfo(item,a)
        if name and not attr then add("affix_"..a.id,name,n,value,true) end
    end
    return data
end

local function close()
    if overlay then overlay:Destroy();overlay=nil end
end
local function discardHome()
    if homeWindow then homeWindow:Destroy();homeWindow=nil end
end
function M.clear() close();discardHome();queue={};lastKept=nil end

-- 点空白暂存后，再次查看可轮到下一件。只移动浏览位置，不改存档或掉落顺序。
function M.nextPending(items,slot)
    local first,after
    for _,item in ipairs(items) do
        if not slot or item.slot==slot then
            if after then return item end
            first=first or item
            after=item.id==lastKept
        end
    end
    return first
end

-- 征战详情随页面一起收起，保留试穿方向和原实例。
function M.showPage(id,host)
    stage=host
    if id==page then return end
    if overlay and page=="battle" then
        homeWindow,overlay=overlay,nil
        -- 摘下后，其他页面查找同名按钮或引导节点时不会命中旧卡片。
        stage:RemoveChild(homeWindow)
    else
        close()
    end
    page=id
    if id=="battle" and homeWindow then
        overlay,homeWindow=homeWindow,nil
        stage:AddChild(overlay)
    end
end
function M.active() return overlay~=nil end
function M.pending() return overlay~=nil or #queue>0 end
function M.queued(id)
    for _,entry in ipairs(queue) do
        if entry.id==id then return true end
    end
    return false
end
-- 手动保留的物品仍在存档里，但不在待处理队列中。
function M.pendingId(index)
    if not overlay and index<=batchSize and queue[index] then return queue[index].id end
end
function M.enqueue(items,origin)
    local seen={}
    for _,entry in ipairs(queue) do seen[entry.id]=true end
    for _,item in ipairs(items or {}) do
        if not seen[item.id] then
            queue[#queue+1]={id=item.id,origin=origin}
            seen[item.id]=true
        end
    end
end

-- 波间或首批清完后把编号交给结算层。回执成功才出队，坐标、飞入动画和弹窗只在这里处理。
local function consumeDrops(opt,adapter)
    local ids={}
    for i=1,math.min(#queue,batchSize) do ids[i]=queue[i].id end
    local ok,result=require("hero_gear_battle").resolveDrops(ids,opt.battle)
    if not ok then
        if not queue[1].warned and opt.notify then opt.notify(result,"warning") end
        queue[1].warned=true
        return
    end
    local entries={}
    for i=1,result.consumed do entries[i]=table.remove(queue,1) end
    for _,v in ipairs(result.actions) do
        if opt.changed then opt.changed(v.action,adapter.itemView(v.item),entries[v.index].origin,true) end
    end
    if result.consumed==0 then return result.manual end
end

function M.tick(opt,affixInfo,selected,inspect)
    if overlay or (not selected and #queue==0) then return end
    local adapter=opt.hero and require("hero_gear_view")
    local manual
    if adapter and not selected then
        manual=consumeDrops(opt,adapter)
        if not manual then return end
    end
    local getState=adapter and adapter.state or opt.getState
    local change=adapter and adapter.change or opt.change
    local state=manual and adapter.state(manual.state) or getState()
    if not state then M.clear();return end
    if inspect then
        local item=E.Find(state,selected)
        if item and adapter then
            overlay=render(opt,{worn=adapter.card(item,state.source),inspect=true},close,stage)
            overlay.slot=item.slot
        end
        return
    end
    local candidate,entry
    repeat
        if not selected then entry=table.remove(queue,1) end
        candidate=E.Find(state,selected or entry.id)
        if candidate and state.equipped[candidate.slot]~=candidate.id then break end
        candidate=nil
    until selected or #queue==0
    if not candidate then return end
    local id,slot=candidate.id,candidate.slot
    local oldId=state.equipped[slot]
    local worn=oldId and E.Find(state,oldId)
    local function notify(msg,kind) if opt.notify then opt.notify(msg,kind or "warning") end end
    local delta,left,right
    if adapter then
        delta=manual and manual.id==id and manual.delta or adapter.delta(state,id)
        left,right=adapter.card(worn,state.source),adapter.card(candidate)
    else
        local draft=E.Copy(state)
        if not E.Equip(draft,id) then return end
        delta=GD.AttributeCombatPower(E.Stats(draft))-GD.AttributeCombatPower(E.Stats(state))
        left,right=describe(worn,affixInfo),describe(candidate,affixInfo)
    end
    local swapped=false
    if opt.onOpen then opt.onOpen() end
    local function show()
        local auto=GD.main.dismantleOnReplace==true
        local waiting,window=false,nil
        local function active() return overlay~=nil and window==overlay end
        local function commit(action)
            if not active() then return end
            waiting=false
            local now=getState()
            local current=now and E.Find(now,id)
            if not current or current.slot~=slot or now.equipped[slot]~=oldId then
                close()
                if opt.sourceBack then opt.sourceBack() end
                return
            end
            local icon=action~="dismantle" and window:FindById("equipment_recommend_"..(swapped and "worn" or "new").."_icon")
            local rect=icon and icon:GetAbsoluteLayoutForHitTest()
            local origin=rect and rect.w>0 and {x=rect.x+rect.w/2,y=rect.y+rect.h/2}
            local ok
            if adapter then ok=change(action,id,oldId,opt.battle)
            else ok=change(action,id,oldId) end
            if ok then
                close()
                if opt.changed then opt.changed(action,current,origin) end
                if opt.sourceBack then opt.sourceBack() end
            end
        end
        local function choose(kind)
            if not active() or waiting then return end
            if kind=="keep" then
                if adapter then lastKept=id end
                close()
                if opt.sourceBack then opt.sourceBack() end
                return
            end
            if kind=="toggle" or (kind=="equip" and worn and not auto) then
                if kind=="toggle" then
                    local main=GD.main
                    local savedAt,last=main.saveUpdatedAt,main.lastActivityAt
                    main.dismantleOnReplace=not auto
                    local ok,saved=pcall(GD.SaveNow)
                    if not ok or not saved then
                        main.dismantleOnReplace,main.saveUpdatedAt,main.lastActivityAt=auto,savedAt,last
                        notify("选择保存失败，请重试","warning")
                        return
                    end
                else
                    -- 勾选只保存偏好，只有手动替换才切换试穿方向。
                    swapped=not swapped
                end
                close();show();return
            end
            local action=kind
            if worn and (kind=="equip" or swapped) then action="replaceDrop" end
            local warning
            if action=="replaceDrop" and swapped then
                local loss=delta<0 and "替换后战力将下降 "..(-delta).."，" or ""
                warning=loss.."确认穿戴左侧装备并分解右侧原装备？"
            elseif action=="replaceDrop" and delta<0 then
                warning="替换后战力将下降 "..(-delta).."，并分解原装备。确认替换？"
            elseif action=="dismantle" and delta>0 then
                warning="穿戴这件装备可提升 "..delta.." 战力，确认分解它？"
            end
            if warning and opt.confirm then
                waiting=true
                opt.confirm("提示",warning,"确定",function()commit(action)end,{onCancel=function()waiting=false end})
            else commit(action) end
        end
        window=render(opt,{worn=swapped and right or left,new=swapped and left or right,
            delta=swapped and -delta or delta,auto=auto},choose,stage)
        -- 手动查看的实例可能还在自动展示队列里，避免暂存后立即再弹同一件。
        if adapter and selected then
            for i,entry in ipairs(queue) do
                if entry.id==id then table.remove(queue,i);break end
            end
        end
        overlay=window
    end
    show()
end
return M
