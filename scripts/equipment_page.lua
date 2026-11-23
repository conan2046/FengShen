-- 装备主页：复用真实装备实例和现有背包操作，不修改装备规则。
local UI = require('urhox-libs/UI')
local GD = require('gamedata')
local E = require('equipment')
local Inventory = require('equipment_ui')
local M = {mode='character', selectedSlot=nil, selectedSocket=1}
local base='image/equipment_page/'
local art={
    enhance=base..'shortcut_enhance_v2.png',
    gem=base..'shortcut_gem_v2.png',
    close=base..'05_Icon_General_Close_Default_003.png',
    locked=base..'05_Icon_General_LockedSocket_Default_004.png',
    empty=base..'05_Icon_General_EmptyEquipmentSlot_Default_001.png',
    red=base..'05_Icon_General_RedEquipmentSlot_Default_002.png',
    selected='image/item_selected.png',
    showcase=base..'05_Icon_General_EquipmentShowcase_Default_001.png',
    action=base..'02_Button_PrimaryAction_Default_001.png',
    emptySocket=base..'06_Icon_Item_EmptySocket_Default_004.png',
    attack=base..'06_Icon_Item_AttackGem_Default_001.png',
    life=base..'06_Icon_Item_LifeGem_Default_002.png',
    guard=base..'06_Icon_Item_GuardGem_Default_003.png',
    levelPlate=base..'level_plate_h58.png',
    attributePlate=base..'attribute_plate_plain_h48.png',
    socketInfo=base..'socket_info_plate_v3.png',
}
local slotIcons={weapon='image/equit/petequip_2101.png',boots='image/equit/petequip_2102.png',
    chest='image/equit/petequip_2103.png',bracer='image/equit/petequip_2104.png',
    amulet='image/equit/equip363.png',ring='image/equit/equip301.png'}
local ink={91,48,25,255}
local green={42,155,63,255}
local rng={float=function() return math.random() end}
local effectNames={atkBudget='攻击',hpBudget='生命',defBudget='防御',
    attackBudget='攻击',lifeBudget='生命',crit='暴击',speed='速度',accuracy='命中'}

local function text(value,x,y,w,h,size,color)
    return UI.Label{position='absolute',left=x,top=y,width=w,height=h,text=value,
        fontSize=size,fontColor=color or ink,textAlign='center',pointerEvents='none'}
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
local function plate(parent,path,x,y,w,h,slice)
    local p=UI.Panel{position='absolute',left=x,top=y,width=w,height=h,
        backgroundImage=path,backgroundFit='sliced',backgroundSlice=slice,pointerEvents='none'}
    if M.options.renderSlices then p.RenderSlicedImage=M.options.renderSlices end
    parent:AddChild(p)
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
-- 展示层可接收最多四条实际属性；不足四条时只显示占位，不虚构效果。
local function socketDetails(parent,title,lines)
    plate(parent,art.socketInfo,285,430,510,190,{16,24,16,24})
    parent:AddChild(text(title,300,439,480,35,23))
    for i=1,4 do
        parent:AddChild(text(lines[i] or '—',305,472+(i-1)*31,470,30,20))
    end
end
local function findSocketDefinition(socket)
    local rows=socket and (socket.state=='gem' and E.config.gems or socket.state=='rune' and E.config.runes)
    for _,row in ipairs(rows or {}) do if row.id==socket.id then return row end end
end
local function socketQualityFrame(socket,definition)
    local quality=socket and socket.quality or definition and definition.quality
    if type(quality)=='string' then quality=tonumber(quality:match('^q?(%d+)$')) end
    if type(quality)~='number' or quality<1 or quality>7 or quality~=math.floor(quality) then quality=1 end
    local q=GD.qById['q'..quality] or GD.qById.q1
    return q.frame
end
local function socketDetailLines(socket,definition)
    local lines={}
    if not socket or not definition then return lines end
    local name=effectNames[definition.effect] or definition.effect
    if socket.state=='gem' and definition.socketBudgetBp then
        local share=0
        for _,row in ipairs(E.config.meta) do if row.key=='socketShareBp' then share=row.value;break end end
        lines[1]=name..'预算  +'..tostring(share*definition.socketBudgetBp/1000000)..'%'
    elseif socket.state=='rune' and definition.value then
        local value=definition.unit=='bp' and (tostring(definition.value/100)..'%') or tostring(definition.value)
        lines[1]=name..'  +'..value
    end
    return lines
end
local function state() return M.options.getState() end
local function current()
    local s=state();local id=s and s.equipped[M.selectedSlot]
    return id and E.Find(s,id) or nil
end
local function notify(message)
    if message and M.options.notify then M.options.notify(message) end
end
local function perform(action,...)
    local ok,message=M.options.change(action,...)
    notify(message)
    if ok and M.options.changed then M.options.changed() end
    if ok then M.Refresh() end
end
local function action(parent,caption,handler)
    local p=picture(parent,art.action,366,655,348,82,'equipment_page_action',handler)
    if not handler then p:SetStyle({opacity=0.45}) end
    p:AddChild(text(caption,0,17,348,48,29))
end
local function shortcut(parent,kind,x)
    local label=kind=='enhance' and '强化' or '宝石'
    local p=UI.Panel{id='equipment_page_'..kind,position='absolute',left=x,top=615,width=110,height=110,
        backgroundImage=art[kind],backgroundFit='contain',onClick=function()
        M.mode=kind;M.selectedSocket=1;M.Refresh()
    end}
    parent:AddChild(p)
    p:AddChild(text(label,0,106,110,32,23))
end
local function inventory()
    Inventory.Open(M.options)
end
function M.Close()
    if M.panel then M.panel:Destroy();M.panel=nil end
    Inventory.Close()
    M.options=nil
end
function M.Open(options)
    M.Close();M.options=options;M.mode='character';M.selectedSocket=1
    Inventory.SetOptions(options)
    local s=state()
    if not s then notify('装备存档不可用');return end
    M.selectedSlot=nil
    for _,slot in ipairs(E.config.slots) do if s.equipped[slot.id] then M.selectedSlot=slot.id;break end end
    M.selectedSlot=M.selectedSlot or (E.config.slots[1] and E.config.slots[1].id)
    M.Refresh()
end
function M.Refresh()
    if not M.options then return end
    if M.panel then M.panel:Destroy() end
    local options=M.options;local s=state();if not s then return end
    local panel=UI.Panel{id='equipment_page',position='absolute',left=options.pageLeft or 0,
        top=options.pageTop or 1000,width=1080,height=options.pageHeight or 760,zIndex=30,
        backgroundImage='image/fengshen_ui/panel_sliced.png',backgroundFit='sliced',
        backgroundSlice={90,112,90,112}}
    if options.renderSlices then panel.RenderSlicedImage=options.renderSlices end
    M.panel=panel
    local title=M.mode=='enhance' and '装备强化' or M.mode=='gem' and '宝石镶嵌' or '装备'
    panel:AddChild(text(title,330,12,420,48,32))
    if M.mode~='character' then
        picture(panel,art.close,800,8,62,62,'equipment_page_return',function() M.mode='character';M.Refresh() end)
    end
    local perSide=math.ceil(#E.config.slots/2)
    for index,slot in ipairs(E.config.slots) do
        local left=index<=perSide
        local row=left and index-1 or index-perSide-1
        local x=left and 40 or 890
        local y=70+row*165
        local id=s.equipped[slot.id];local item=id and E.Find(s,id)
        local quality=item and GD.qById and GD.qById['q'..item.quality]
        local frame=(quality and quality.frame) or (GD.qById.q1 and GD.qById.q1.frame) or art.empty
        local p=picture(panel,frame,x,y,150,150,'equipment_page_slot_'..slot.id,function()
            -- 以点击时的穿戴状态为准，空栏或已卸下的装备不打开详情。
            local latest=state()
            local equippedId=latest and latest.equipped[slot.id]
            if not equippedId or not E.Find(latest,equippedId) then return end
            M.selectedSlot=slot.id;M.selectedSocket=1
            if M.mode=='character' then Inventory.ShowDetail(equippedId,options)
            else M.Refresh() end
        end)
        if item and slotIcons[slot.id] then equipmentIcon(p,slot.id,150,126)
        else p:AddChild(text(slot.name,4,50,142,38,23,{190,190,190,255})) end
        if item and (item.enhancement or 0)>0 then p:AddChild(text('+'..item.enhancement,70,112,70,30,20)) end
        if item and M.selectedSlot==slot.id and M.mode~='character' then
            selectedFrame(p,150)
        end
    end
    local item=current()
    if M.mode=='character' then
        picture(panel,art.showcase,265,115,550,480,nil,nil)
        local sp=GD.cfg and GD.cfg.monsters and GD.cfg.monsters.spine
        if sp and UI.Spine then
            local bounds=require('spine_bounds')[sp.player]
            local height=340
            local width=bounds and height*bounds.w/bounds.h or 448
            local bodyFrac=sp.playerBodyFrac or (bounds and bounds.rootFrac) or 0.5
            local hero=UI.Spine{position='absolute',left=540-width*bodyFrac,top=175,width=width,height=height,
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
            panel:AddChild(hero)
        else panel:AddChild(text('人物',390,300,300,60,30)) end
        shortcut(panel,'enhance',410);shortcut(panel,'gem',560)
    elseif M.mode=='enhance' then
        picture(panel,art.showcase,350,74,380,300,nil,nil)
        plate(panel,art.levelPlate,340,338,400,58,{28,52,28,52})
        plate(panel,art.attributePlate,360,405,360,48,{23,25,23,25})
        plate(panel,art.attributePlate,360,461,360,48,{23,25,23,25})
        plate(panel,art.attributePlate,380,520,320,48,{23,25,23,25})
        if item then
            local quality=GD.qById['q'..item.quality]
            local frame=picture(panel,(quality and quality.frame) or GD.qById.q1.frame,478,121,124,124,nil,nil)
            equipmentIcon(frame,item.slot,124,100)
            local level=item.enhancement or 0
            panel:AddChild(text('+'..level..'   →   +'..math.min(level+1,E.rules.enhanceMaxLevel),350,347,380,42,29,{255,238,202,255}))
            local bonuses={};local enhance={}
            for _,row in ipairs(E.config.enhance) do enhance[row.key]=row.value end
            for _,key in ipairs({'atk','hp','def'}) do
                local val=item.base[key] or 0
                if val>0 then
                    local factor=enhance.baseBonusAtReferenceBp/10000/enhance.referenceLevel
                    local now=math.floor(val*factor*level+0.5)
                    local nextValue=math.floor(val*factor*math.min(level+1,E.rules.enhanceMaxLevel)+0.5)
                    bonuses[#bonuses+1]=({atk='攻击',hp='生命',def='防御'})[key]..'  '..GD.fmtNum(val+now)..'   +'..GD.fmtNum(nextValue-now)
                end
            end
            for i=1,2 do panel:AddChild(text(bonuses[i] or '—',300,409+(i-1)*56,480,40,24,green)) end
            local cost=E.rules.enhanceCostBase+level*E.rules.enhanceCostStep
            panel:AddChild(text('强化石  '..s.materials.enhance..' / '..cost,325,524,430,40,24))
            action(panel,'强化',function() perform('enhance',item.id,rng) end)
        else
            picture(panel,GD.qById.q1.frame,478,121,124,124,nil,nil)
            panel:AddChild(text('请选择已穿戴装备',300,275,480,44,25))
            panel:AddChild(text('—   →   —',350,347,380,42,29,{255,238,202,255}))
            panel:AddChild(text('攻击  —     +—',300,409,480,40,24,green))
            panel:AddChild(text('生命  —     +—',300,465,480,40,24,green))
            panel:AddChild(text('强化石  '..s.materials.enhance..' / —',325,524,430,40,24))
            action(panel,'强化',nil)
        end
    else
        picture(panel,art.showcase,345,70,390,340,nil,nil)
        if item then
            local quality=GD.qById['q'..item.quality]
            local frame=picture(panel,(quality and quality.frame) or GD.qById.q1.frame,478,177,124,124,nil,nil)
            equipmentIcon(frame,item.slot,124,102)
            local positions={{300,88},{682,88},{300,300},{682,300}}
            for i,pos in ipairs(positions) do
                local socket=item.sockets[i]
                local definition=findSocketDefinition(socket)
                local frame=picture(panel,socketQualityFrame(socket,definition),pos[1],pos[2],96,96,'equipment_page_socket_'..i,function()
                    if not socket then notify('该装备没有此孔位');return end
                    M.selectedSocket=i;M.Refresh()
                end)
                if not socket then frame:AddChild(text('—',0,24,96,40,24,{190,190,190,255}))
                elseif socket.state=='locked' then frame:AddChild(text('锁',0,24,96,40,23,{190,190,190,255}))
                elseif socket.state=='empty' then frame:AddChild(text('+',0,15,96,60,38,{190,190,190,255}))
                elseif socket.state=='gem' and art[socket.id] then picture(frame,art[socket.id],8,8,80,80,nil,nil)
                else frame:AddChild(text(socket.state=='rune' and '符' or '?',0,24,96,40,23)) end
                if M.selectedSocket==i and socket then selectedFrame(frame,96) end
            end
            local socket=item.sockets[M.selectedSocket]
            local definition=findSocketDefinition(socket)
            local desc=not socket and '该装备没有此孔位' or socket.state=='empty' and '空孔：选择宝石或符文'
                or socket.state=='locked' and '未解锁孔位' or (definition and definition.name or '未知镶嵌物')
            socketDetails(panel,desc,socketDetailLines(socket,definition))
            action(panel,socket and socket.state=='locked' and '解锁孔位' or socket and socket.state~='empty' and '拆下' or '选择镶嵌',function()
                if not socket then notify('该装备没有此孔位')
                elseif socket.state=='locked' then perform('unlockSocket',item.id,M.selectedSocket)
                elseif socket.state=='empty' then Inventory.OpenSockets(item.id)
                else perform('remove',item.id,M.selectedSocket) end
            end)
        else
            picture(panel,GD.qById.q1.frame,478,177,124,124,nil,nil)
            for _,pos in ipairs({{300,88},{682,88},{300,300},{682,300}}) do
                picture(panel,GD.qById.q1.frame,pos[1],pos[2],96,96,nil,nil)
            end
            socketDetails(panel,'请选择已穿戴装备',{})
            action(panel,'选择镶嵌',nil)
        end
    end
    options.root:AddChild(panel)
end
return M
