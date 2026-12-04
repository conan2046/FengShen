-- 装备主页：复用真实装备实例和现有背包操作，不修改装备规则。
local UI = require('urhox-libs/UI')
local GD = require('gamedata')
local E = require('equipment')
local Inventory = require('equipment_ui')
local LevelBadge = require('ui_item_level_badge')
local M = {mode='character', selectedSlot=nil, selectedSocket=nil}
local base='image/equipment_page/'
local art={
    enhance=base..'shortcut_enhance_v2.png',
    gem=base..'shortcut_gem_v2.png',
    close=base..'05_Icon_General_Close_Default_003.png',
    empty=base..'05_Icon_General_EmptyEquipmentSlot_Default_001.png',
    emptyPlus='image/js_ys_01.png',
    red=base..'05_Icon_General_RedEquipmentSlot_Default_002.png',
    selected='image/item_selected.png',
    showcase=base..'05_Icon_General_EquipmentShowcase_Default_001.png',
    action=base..'02_Button_PrimaryAction_Default_001.png',
    emptySocket=base..'06_Icon_Item_EmptySocket_Default_004.png',
    levelPlate=base..'level_plate_h58.png',
    attributePlate=base..'attribute_plate_plain_h48.png',
}
local slotIcons=require('equipment_icons')
local balance=E.rules.attributeBalance
local ink={91,48,25,255}
local green={42,155,63,255}
local rng={float=function() return math.random() end}

local function text(value,x,y,w,h,size,color)
    return UI.Label{position='absolute',left=x,top=y,width=w,height=h,text=value,
        fontSize=size,fontColor=color or ink,textAlign='center',pointerEvents='none'}
end
local function attributeTransition(attr,current,nextValue)
    return balance.names[attr]..'  '..GD.fmtNum(current)..' → '..GD.fmtNum(nextValue)
end
local function materialCost(available,required)
    return GD.fmtNum(available)..' / '..(required and GD.fmtNum(required) or '—')
end
local function picture(parent,path,x,y,w,h,id,onClick)
    local p=UI.Panel{id=id,position='absolute',left=x,top=y,width=w,height=h,
        backgroundImage=path,backgroundFit='contain',onClick=onClick,
        pointerEvents=onClick and 'auto' or 'none'}
    parent:AddChild(p)
    return p
end
-- 个别图标的透明边距不对称，按可见内容修正，避免看起来偏离框中心。
local iconOffsets={boots={0.04,-0.015},amulet={0.026,0.006},ring={0.01,0.006}}
local function equipmentIcon(parent,slot,frameSize,iconSize)
    local icon=slotIcons[slot]
    if not icon then return end
    local offset=iconOffsets[slot] or {0,0}
    local margin=(frameSize-iconSize)/2
    picture(parent,icon,margin+iconSize*offset[1],margin+iconSize*offset[2],iconSize,iconSize,nil,nil)
end
local function equippedGemIcons(parent,item)
    local strip
    local iconWidth=23
    local iconStep=(100-iconWidth)/(E.rules.maxSockets-1)
    for index,socket in ipairs(item.sockets) do
        local icon=socket.state=='gem' and slotIcons.Gem(socket.id)
        if icon then
            if not strip then
                strip=UI.Panel{id='equipment_slot_gems_'..item.slot,position='absolute',left=8,right=8,
                    bottom=8,height=31,pointerEvents='none'}
                parent:AddChild(strip)
            end
            local left=string.format('%.4f%%',(index-1)*iconStep)
            picture(strip,icon,left,0,iconWidth..'%',31,'equipment_slot_gem_'..item.slot..'_'..index,nil)
        end
    end
end
local function selectedFrame(parent,size)
    -- 复用宠物栏的透明选中框，叠加后不遮挡品质底框或物品图标。
    for inset=0,8,2 do
        local border=UI.Panel{position='absolute',left=inset,top=inset,
            width=size-inset*2,height=size-inset*2,backgroundImage=art.selected,
            backgroundFit='sliced',backgroundSlice={12,12,12,12},pointerEvents='none'}
        parent:AddChild(border)
    end
end
local function findSocketDefinition(socket)
    return socket and socket.state=='gem' and E.GemInfo(socket.id) or nil
end
local function socketQualityFrame(socket,definition)
    local quality=definition and definition.quality or socket and socket.quality
    if type(quality)=='string' then quality=tonumber(quality:match('^q?(%d+)$')) end
    local maxQuality=math.ceil(balance.maxGemLevel/balance.gemQualityLevels)
    if type(quality)~='number' or quality<1 or quality>maxQuality or quality~=math.floor(quality) then quality=1 end
    local q=GD.qById['q'..quality] or GD.qById.q1
    return q.frame
end
local function state() return M.options.getState() end
local function current()
    local s=state();local id=s and s.equipped[M.selectedSlot]
    return id and E.Find(s,id) or nil
end
local function notify(message, kind)
    if message and M.options.notify then M.options.notify(message,kind or 'warning') end
end
local function perform(action,...)
    local ok,message=M.options.change(action,...)
    notify(message,ok and not (action=='enhance' and message=='强化失败') and 'success' or 'warning')
    if ok and M.options.bagChanged and (action=='upgradeGem' or action=='remove') then M.options.bagChanged() end
    if ok and M.options.changed then M.options.changed() end
    if ok then M.Refresh() end
end
local function inventory()
    Inventory.Open(M.options)
end
function M.Close()
    if M.panel then M.panel:Destroy();M.panel=nil end
    M.slotWidgets={}
    Inventory.Close()
    M.options=nil
end
function M.Open(options, mode)
    M.Close();M.options=options;M.mode='character';M.selectedSocket=nil
    Inventory.SetOptions(options)
    local s=state()
    if not s then notify('装备存档不可用');return end
    M.selectedSlot=nil
    for _,slot in ipairs(E.config.slots) do if s.equipped[slot.id] then M.selectedSlot=slot.id;break end end
    M.selectedSlot=M.selectedSlot or (E.config.slots[1] and E.config.slots[1].id)
    if mode=='enhance' or mode=='gem' then M.mode=mode end
    M.Refresh()
end
function M.Refresh()
    if not M.options then return end
    if M.panel then M.panel:Destroy() end
    local options=M.options;local s=state();if not s then return end
    local path=M.mode=='enhance' and 'ui/equipment-enhance.ui.json'
        or M.mode=='gem' and 'ui/equipment-sockets.ui.json' or 'ui/equipment-page.ui.json'
    local instance,err=UI.LoadJSON(path)
    assert(instance,'加载装备页面 UI 失败: '..tostring(err))
    local canvas=assert(instance:GetRoot())
    canvas:SetStyle{width=options.sw,height=options.sh}
    local panel=assert(instance:Find('equipment_page'),'装备页缺少页面容器')
    local leftOffset=tonumber(panel.props.left) or 0
    local topOffset=(tonumber(panel.props.top) or 1000)-1000
    local heightOffset=(tonumber(panel.props.height) or 760)-760
    panel:SetStyle{left=(options.pageLeft or 0)+leftOffset,top=(options.pageTop or 1000)+topOffset,
        height=(options.pageHeight or 760)+heightOffset}
    if options.renderSlices then panel.RenderSlicedImage=options.renderSlices end
    M.panel=canvas
    M.slotWidgets={}
    local title=M.mode=='enhance' and '装备强化' or M.mode=='gem' and '符文镶嵌' or '装备'
    assert(instance:Find('equipment_page_title')):SetText(title)
    local showcase=instance:Find('equipment_page_showcase')
    if M.mode=='character' then
        assert(showcase,'装备页缺少角色展示框')
        for _,kind in ipairs({'enhance','gem'}) do
            local shortcut=assert(instance:Find('equipment_page_'..kind))
            shortcut.props.onClick=function() M.mode=kind;M.selectedSocket=nil;M.Refresh() end
        end
    else
        local back=assert(instance:Find('equipment_page_return'))
        back.props.onClick=function() M.mode='character';M.Refresh() end
    end
    for index,slot in ipairs(E.config.slots) do
        local id=s.equipped[slot.id];local item=id and E.Find(s,id)
        local quality=item and GD.qById and GD.qById['q'..item.quality]
        local frame=(quality and quality.frame) or (GD.qById.q1 and GD.qById.q1.frame) or art.empty
        local p=assert(instance:Find('equipment_page_slot_'..slot.id),'装备页缺少槽位 '..slot.id)
        p:SetStyle{backgroundImage=frame}
        p.props.onClick=function()
            -- 以点击时的穿戴状态为准。
            local latest=state()
            local equippedId=latest and latest.equipped[slot.id]
            if not equippedId or not E.Find(latest,equippedId) then
                Inventory.OpenEmptySlot(slot.id,options);return
            end
            M.selectedSlot=slot.id;M.selectedSocket=nil
            if M.mode=='character' then Inventory.ShowDetail(equippedId,options,function(mode,id)
                local latestState=state()
                if not latestState or latestState.equipped[slot.id]~=id then
                    notify('装备状态已变化');return
                end
                Inventory.Close()
                M.selectedSlot=slot.id;M.selectedSocket=nil;M.mode=mode
                M.Refresh()
            end)
            else M.Refresh() end
        end
        M.slotWidgets[slot.id]=p
        if item and slotIcons[slot.id] then equipmentIcon(p,slot.id,150,126)
        else
            local content=UI.Panel{position='absolute',left=0,top=0,width=150,height=150,
                justifyContent='center',alignItems='center',pointerEvents='none'}
            content:AddChild(UI.Label{width=150,height=38,text=slot.name,fontSize=23,
                fontColor={190,190,190,255},textAlign='center',verticalAlign='middle',pointerEvents='none'})
            content:AddChild(UI.Panel{width=60,height=60,backgroundImage=art.emptyPlus,
                backgroundFit='contain',pointerEvents='none'})
            p:AddChild(content)
        end
        if item and item.locked then
            p:AddChild(UI.Panel{position='absolute',left=0,top=0,width=40,height=23.75,zIndex=10,
                backgroundImage='image/df_ys_21.png',backgroundFit='fill',pointerEvents='none'})
        end
        if item then
            equippedGemIcons(p,item)
            if (item.enhancement or 0)>0 then
                p:AddChild(LevelBadge.Create('+'..item.enhancement,'equipment_slot_enhancement_'..slot.id))
            end
        end
        if item and M.selectedSlot==slot.id and M.mode~='character' then
            selectedFrame(p,150)
        end
    end
    local item=current()
    if M.mode=='character' then
        local sp=GD.cfg and GD.cfg.monsters and GD.cfg.monsters.spine
        if sp and UI.Spine then
            local bounds=require('spine_bounds')[sp.player]
            local height=340
            local width=bounds and height*bounds.w/bounds.h or 448
            local bodyFrac=sp.playerBodyFrac or (bounds and bounds.rootFrac) or 0.5
            local hero=UI.Spine{position='absolute',left=275-width*bodyFrac,top=60,width=width,height=height,
                src=sp.player,animation=sp.animPlayer.idle,loop=true,objectFit='contain',pma=false,pointerEvents='none'}
            if bounds then
                function hero:Render(nvg)
                    local inst=self.spineInstance_
                    local l=self:GetAbsoluteLayout()
                    if not inst or not inst:IsLoaded() or not l or l.w<=0 or l.h<=0 then return end
                    local scale=math.min(l.w/bounds.w,l.h/bounds.h)
                    local cx=l.x+(l.w-bounds.w*scale)*0.5
                    local cy=l.y+(l.h-bounds.h*scale)*0.5
                    inst:SetScale(scale,-scale)
                    inst:SetPosition(cx-bounds.x*scale,cy+(bounds.h+bounds.y)*scale)
                    if not self._equipmentPoseReady then inst:Update(0);self._equipmentPoseReady=true end
                    nvgSpineRender(nvg,inst)
                end
            end
            showcase:AddChild(hero)
        else showcase:AddChild(text('人物',125,185,300,60,30)) end
    elseif M.mode=='enhance' then
        local function find(id) return assert(instance:Find(id),'强化页缺少 '..id) end
        for _,id in ipairs({'enhance_level_plate','enhance_attr_plate_1','enhance_attr_plate_2'}) do
            local node=find(id)
            if options.renderSlices then node.RenderSlicedImage=options.renderSlices end
        end
        local frame=find('enhance_item_frame')
        local empty=find('enhance_empty')
        local blockedLabel=find('enhance_blocked')
        local actionButton=find('equipment_page_action')
        local caption=find('equipment_page_action_text')
        caption:SetText('强化')
        empty:SetVisible(not item)
        blockedLabel:SetVisible(false)
        find('enhance_level_plate'):SetVisible(item~=nil)
        for i=1,2 do find('enhance_attr_plate_'..i):SetVisible(false) end
        if item then
            local quality=GD.qById['q'..item.quality]
            frame:SetStyle{backgroundImage=(quality and quality.frame) or GD.qById.q1.frame}
            equipmentIcon(frame,item.slot,124,100)
            local level=item.enhancement or 0
            find('enhance_level'):SetText('+'..level..'   →   +'..math.min(level+1,E.rules.enhanceMaxLevel))
            local bonuses={}
            local now=E.EnhancementBonus(item.slot,level)
            local nextBonus=E.EnhancementBonus(item.slot,math.min(level+1,E.rules.enhanceMaxLevel))
            local cap=E.EnhancementBonus(item.slot,E.rules.enhanceMaxLevel)
            for _,key in ipairs(balance.attributes) do
                if (cap[key] or 0)>0 then
                    local base=item.base[key] or 0
                    bonuses[#bonuses+1]=attributeTransition(key,base+(now[key] or 0),base+(nextBonus[key] or 0))
                end
            end
            for i,line in ipairs(bonuses) do
                if #bonuses<=2 then
                    find('enhance_attr_'..i):SetText(line)
                    find('enhance_attr_plate_'..i):SetVisible(true)
                else
                    local plate=UI.Panel{position='absolute',left=190+((i-1)%2)*358,
                        top=434+math.floor((i-1)/2)*64,width=342,height=48,backgroundImage=art.attributePlate,
                        backgroundFit='sliced',backgroundSlice={23,25,23,25},pointerEvents='none'}
                    plate:AddChild(text(line,0,0,342,48,22));panel:AddChild(plate)
                end
            end
            local cost=E.EnhancementCost(level)
            find('enhance_cost'):SetText(materialCost(s.materials.enhance,cost))
            local atCap=level>=E.rules.enhanceMaxLevel
            local insufficient=s.materials.enhance<cost
            if atCap then
                blockedLabel:SetText('已达到强化上限')
                blockedLabel:SetVisible(true)
            elseif insufficient then
                actionButton.props.onClick=function() notify('强化石不足') end
            else
                actionButton.props.onClick=function() perform('enhance',item.id,rng) end
            end
            actionButton:SetStyle{opacity=(atCap or insufficient) and 0.45 or 1}
        else
            find('enhance_cost'):SetText(materialCost(s.materials.enhance))
            actionButton.props.onClick=nil
            actionButton:SetStyle{opacity=0.45}
        end
    else
        local function find(id) return assert(instance:Find(id),'镶嵌页缺少 '..id) end
        local attrPlate=find('socket_attr_plate')
        if options.renderSlices then attrPlate.RenderSlicedImage=options.renderSlices end
        local itemFrame=find('socket_item_frame')
        local desc='请选择已穿戴装备'
        local selected,gem
        local position=M.selectedSocket
        if item then
            local quality=GD.qById['q'..item.quality]
            itemFrame:SetStyle{backgroundImage=(quality and quality.frame) or GD.qById.q1.frame}
            equipmentIcon(itemFrame,item.slot,124,102)
            selected=item.sockets[position]
            gem=findSocketDefinition(selected)
            desc=#item.sockets==0 and '该装备无孔，请更换有孔装备' or not selected and '点击孔位选择符文' or selected.state=='empty' and '空孔：选择符文'
                or selected.state=='locked' and '未解锁孔位' or (gem and (gem.name..' Lv.'..gem.level) or '未知镶嵌物')
        end
        for i=1,4 do
            local frame=find('equipment_page_socket_'..i)
            local socket=item and item.sockets[i]
            local definition=findSocketDefinition(socket)
            frame:SetStyle{backgroundImage=socketQualityFrame(socket,definition)}
            if item then
                frame.props.onClick=function()
                    if not socket then notify('换上有更多孔位的同部位装备后可解锁');return end
                    M.selectedSocket=i;M.Refresh()
                    if socket.state=='empty' and E.GemsUnlocked(s) then Inventory.OpenGemBag(item.id,i) end
                end
            end
            local gemIcon=definition and slotIcons.Gem(socket.id)
            if not item or (socket and socket.state=='empty') then
                Inventory.RenderGemSocket(frame,i,'empty')
            elseif not socket or socket.state=='locked' then
                Inventory.RenderGemSocket(frame,i,'locked')
            elseif gemIcon then
                Inventory.RenderGemSocket(frame,i,'gem',gemIcon,definition.level)
            else frame:AddChild(text('?',0,24,96,40,23)) end
            if M.selectedSocket==i and socket then selectedFrame(frame,96) end
        end
        find('socket_detail_title'):SetText(desc)
        local blocked, insufficient
        local costPlate=find('socket_cost_plate')
        attrPlate:SetVisible(gem~=nil)
        costPlate:SetVisible(gem~=nil)
        if gem then
            local nextLevel,cost=balance.GemUpgrade(gem.level)
            local nextGem=assert(E.GemInfo(balance.GemId(gem.kind,nextLevel)))
            find('socket_attr'):SetText(attributeTransition(gem.attr,gem.value,nextGem.value))
            local atCap=gem.level>=balance.maxGemLevel
            local available=s.materials.gemEssence
            find('socket_cost'):SetText(materialCost(available,not atCap and cost or nil))
            blocked=atCap and '已满级' or not E.GemsUnlocked(s) and balance.GemUnlockHint()
            insufficient=available<cost
        elseif selected and selected.state=='empty' and not E.GemsUnlocked(s) then
            blocked=balance.GemUnlockHint()
        end
        local hint=find('socket_blocked')
        hint:SetText(blocked or '')
        hint:SetVisible(blocked~=nil)
        local removeButton=find('socket_detail_remove')
        removeButton:SetVisible(gem~=nil)
        if gem then removeButton.props.onClick=function() perform('remove',item.id,position) end end
        local actionButton=find('equipment_page_action')
        find('equipment_page_action_text'):SetText(gem and '升级'
            or selected and selected.state=='locked' and '解锁孔位' or '选择镶嵌')
        if gem and not blocked then
            actionButton.props.onClick=function()
                if insufficient then
                    notify('符文精华不足')
                    return
                end
                perform('upgradeGem',nil,item.id,position)
            end
        elseif selected and selected.state=='empty' and not blocked then
            actionButton.props.onClick=function() Inventory.OpenGemBag(item.id,position) end
        elseif selected and selected.state=='locked' then
            actionButton.props.onClick=function() perform('unlockSocket',item.id,position) end
        end
        actionButton:SetStyle{opacity=(actionButton.props.onClick and not insufficient) and 1 or 0.45}
    end
    options.root:AddChild(canvas)
end

function M.SlotWidget(slot) return M.slotWidgets and M.slotWidgets[slot] end
return M
