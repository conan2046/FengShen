-- 掉落队列只保存实例编号。展示时查当前穿戴，换位预览不改装备和存档。
local GD=require("gamedata")
local E=require("equipment")
local icons=require("equipment_icons")
local render=require("hero_compare_ui")
local names=E.rules.attributeBalance.names
local slots={}
for _,row in ipairs(E.config.slots) do slots[row.id]=row.name end
local M={}
local queue,overlay={},nil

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
function M.clear() close();queue={} end
function M.active() return overlay~=nil end
function M.pending() return overlay~=nil or #queue>0 end
function M.enqueue(items)
    local seen={}
    for _,id in ipairs(queue) do seen[id]=true end
    for _,item in ipairs(items or {}) do
        if not seen[item.id] then queue[#queue+1]=item.id;seen[item.id]=true end
    end
end

function M.tick(opt,affixInfo,selected,inspect)
    if overlay or (not selected and #queue==0) then return end
    local adapter=opt.hero and require("hero_gear_view")
    local getState=adapter and adapter.state or opt.getState
    local change=adapter and adapter.change or opt.change
    local state=getState()
    if not state then M.clear();return end
    if inspect then
        local item=E.Find(state,selected)
        if item and adapter then
            overlay=render(opt,{worn=adapter.card(item),inspect=true},close)
        end
        return
    end
    local candidate
    repeat
        candidate=E.Find(state,selected or table.remove(queue,1))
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
        delta=adapter.delta(state,id)
        if not selected then
            local action=require("hero_auto").decision(state.source.gear,candidate,worn,delta)
            if action then
                local ok,err=require("hero_gear_battle").change({action="autoResolve",expected=action,id=id,oldId=oldId})
                if ok then
                    if action=="dismantle" then notify("已自动分解低战力装备","success") end
                    if opt.changed then opt.changed(action,candidate) end
                    return
                end
                notify(err)
            end
        end
        left,right=adapter.card(worn),adapter.card(candidate)
    else
        local draft=E.Copy(state)
        local ok,err=E.Equip(draft,id)
        if not ok then notify(err);return end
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
                close();notify("装备状态已变化，请在行囊查看");return
            end
            local success,msg=change(action,id,oldId)
            if msg then notify(msg,success and "success" or "warning") end
            if success then
                close()
                if opt.changed then opt.changed(action,current) end
            end
        end
        local function choose(kind)
            if not active() or waiting then return end
            if kind=="keep" then close();return end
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
                    swapped=false
                else
                    swapped=not swapped
                    if swapped then notify("已预览替换，分解右侧原装备后生效。点空白保留两件。","info") end
                end
                close();show();return
            end
            local action=kind
            if worn and (kind=="equip" or swapped) then action="replaceDrop" end
            local warning
            if action=="replaceDrop" and delta<0 then
                warning="替换后战力将下降 "..(-delta).."，并分解原装备。确认替换？"
            elseif action=="replaceDrop" and swapped then
                warning="确认穿戴新装备并分解原装备？"
            elseif action=="dismantle" and delta>0 then
                warning="穿戴这件装备可提升 "..delta.." 战力，确认分解它？"
            end
            if warning and opt.confirm then
                waiting=true
                opt.confirm("提示",warning,"确定",function()commit(action)end,{onCancel=function()waiting=false end})
            else commit(action) end
        end
        window=render(opt,{worn=swapped and right or left,new=swapped and left or right,
            delta=swapped and -delta or delta,auto=auto},choose)
        overlay=window
    end
    show()
end
return M
