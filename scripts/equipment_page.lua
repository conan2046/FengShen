-- 装备主页：复用真实装备实例和现有背包操作，不修改装备规则。
local UI = require('urhox-libs/UI')
local GD = require('gamedata')
local E = require('equipment')
local Inventory = require('equipment_ui')
local M = {mode='character', selectedSlot=nil, selectedSocket=1}
local base='image/equipment_page/'
local art={
    enhance=base..'05_Icon_General_Enhance_Default_001.png',
    gem=base..'05_Icon_General_Gem_Default_002.png',
    close=base..'05_Icon_General_Close_Default_003.png',
    locked=base..'05_Icon_General_LockedSocket_Default_004.png',
    empty=base..'05_Icon_General_EmptyEquipmentSlot_Default_001.png',
    red=base..'05_Icon_General_RedEquipmentSlot_Default_002.png',
    selected=base..'05_Icon_General_SelectedEquipmentSlot_Default_003.png',
    showcase=base..'05_Icon_General_EquipmentShowcase_Default_001.png',
    action=base..'02_Button_PrimaryAction_Default_001.png',
    emptySocket=base..'06_Icon_Item_EmptySocket_Default_004.png',
    attack=base..'06_Icon_Item_AttackGem_Default_001.png',
    life=base..'06_Icon_Item_LifeGem_Default_002.png',
    guard=base..'06_Icon_Item_GuardGem_Default_003.png',
}
local slotIcons={weapon='image/equit/petequip_2101.png',boots='image/equit/petequip_2102.png',
    chest='image/equit/petequip_2103.png',bracer='image/equit/petequip_2104.png',
    amulet='image/equit/equip363.png',ring='image/equit/equip301.png'}
local ink={91,48,25,255}
local green={42,155,63,255}
local rng={float=function() return math.random() end}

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
    p:AddChild(text(caption,0,17,348,48,29))
end
local function shortcut(parent,kind,x)
    local label=kind=='enhance' and '强化' or '宝石'
    local p=picture(parent,art[kind],x,640,88,88,'equipment_page_'..kind,function()
        M.mode=kind;M.selectedSocket=1;M.Refresh()
    end)
    p:AddChild(text(label,-6,80,100,38,23))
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
    if M.mode=='character' then
        local bag=UI.Panel{id='equipment_page_inventory',position='absolute',right=42,top=12,width=155,height=54,
            backgroundColor={225,185,116,255},borderRadius=12,onClick=inventory}
        bag:AddChild(text('背包 / 养成',0,10,155,40,22));panel:AddChild(bag)
    else
        picture(panel,art.close,965,8,62,62,'equipment_page_return',function() M.mode='character';M.Refresh() end)
    end
    local perSide=math.ceil(#E.config.slots/2)
    for index,slot in ipairs(E.config.slots) do
        local left=index<=perSide
        local row=left and index-1 or index-perSide-1
        local x=left and 40 or 908
        local y=70+row*132
        local id=s.equipped[slot.id];local item=id and E.Find(s,id)
        local quality=item and GD.qById and GD.qById['q'..item.quality]
        local frame=item and ((quality and quality.frame) or art.red) or art.empty
        local p=picture(panel,frame,x,y,132,132,'equipment_page_slot_'..slot.id,function()
            M.selectedSlot=slot.id;M.selectedSocket=1
            if M.mode=='character' then
                if item then Inventory.ShowDetail(id,options) else inventory() end
            else M.Refresh() end
        end)
        if item and slotIcons[slot.id] then picture(p,slotIcons[slot.id],12,9,108,92,nil,nil)
        else p:AddChild(text(slot.name,4,40,124,38,23)) end
        if item and (item.enhancement or 0)>0 then p:AddChild(text('+'..item.enhancement,52,92,70,30,20)) end
        if item and M.selectedSlot==slot.id and M.mode~='character' then
            p:AddChild(text('▼',44,-18,44,25,20))
        end
    end
    local item=current()
    if M.mode=='character' then
        picture(panel,art.showcase,265,115,550,480,nil,nil)
        local sp=GD.cfg and GD.cfg.monsters and GD.cfg.monsters.spine
        if sp and UI.Spine then
            panel:AddChild(UI.Spine{position='absolute',left=316,top=100,width=448,height=492,
                src=sp.player,animation=sp.animPlayer.idle,loop=true,objectFit='contain',pma=false,pointerEvents='none'})
        else panel:AddChild(text('人物',390,300,300,60,30)) end
        panel:AddChild(text('点击装备查看详情',335,570,410,38,22))
        shortcut(panel,'enhance',170);shortcut(panel,'gem',820)
    elseif M.mode=='enhance' then
        picture(panel,art.showcase,350,74,380,300,nil,nil)
        if item then
            picture(panel,art.red,478,121,124,124,nil,nil)
            if slotIcons[item.slot] then picture(panel,slotIcons[item.slot],490,128,100,100,nil,nil) end
            local level=item.enhancement or 0
            panel:AddChild(text('+'..level..'  →  +'..math.min(level+1,E.rules.enhanceMaxLevel),350,355,380,42,29))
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
            for i=1,2 do panel:AddChild(text(bonuses[i] or '—',300,402+(i-1)*48,480,40,24,green)) end
            local cost=E.rules.enhanceCostBase+level*E.rules.enhanceCostStep
            panel:AddChild(text('强化石  '..s.materials.enhance..' / '..cost,325,510,430,40,24))
            action(panel,'强化',function() perform('enhance',item.id,rng) end)
        else panel:AddChild(text('请选择已穿戴装备',300,320,480,55,28));action(panel,'装备背包',inventory) end
        shortcut(panel,'gem',820)
    else
        picture(panel,art.showcase,345,70,390,340,nil,nil)
        if item then
            picture(panel,art.red,478,177,124,124,nil,nil)
            if slotIcons[item.slot] then picture(panel,slotIcons[item.slot],489,187,102,102,nil,nil) end
            local positions={{300,88},{682,88},{300,300},{682,300}}
            for i,pos in ipairs(positions) do
                local socket=item.sockets[i]
                local icon=not socket and art.locked or socket.state=='locked' and art.locked
                    or socket.state=='empty' and art.emptySocket or art[socket.id] or art.gem
                picture(panel,icon,pos[1],pos[2],96,96,'equipment_page_socket_'..i,function()
                    if not socket then notify('该装备没有此孔位');return end
                    M.selectedSocket=i;M.Refresh()
                end)
                if M.selectedSocket==i and socket then panel:AddChild(text('▼',pos[1]+24,pos[2]-22,48,25,18)) end
            end
            local socket=item.sockets[M.selectedSocket]
            local desc=not socket and '该装备没有此孔位' or socket.state=='empty' and '空孔：选择宝石或符文'
                or socket.state=='locked' and '未解锁孔位' or ('已镶嵌：'..tostring(socket.id))
            panel:AddChild(text(desc,280,470,520,42,24))
            action(panel,socket and socket.state=='locked' and '解锁孔位' or socket and socket.state~='empty' and '拆下' or '选择镶嵌',function()
                if not socket then notify('该装备没有此孔位')
                elseif socket.state=='locked' then perform('unlockSocket',item.id,M.selectedSocket)
                elseif socket.state=='empty' then Inventory.OpenSockets(item.id)
                else perform('remove',item.id,M.selectedSocket) end
            end)
        else panel:AddChild(text('请选择已穿戴装备',300,320,480,55,28));action(panel,'装备背包',inventory) end
        shortcut(panel,'enhance',170)
    end
    options.root:AddChild(panel)
end
return M
