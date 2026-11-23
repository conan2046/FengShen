-- 封神界面适配层；装备规则与数据模型位于 equipment_core.lua。
local UI = require('urhox-libs/UI')
local GD = require('gamedata')
local E = require('equipment')
local Detail = require('equipment_detail_ui')
local M = {}
local names = {hp='生命', atk='攻击', def='防御'}
local icons = {weapon='image/equit/petequip_2101.png',boots='image/equit/petequip_2102.png',
    chest='image/equit/petequip_2103.png',bracer='image/equit/petequip_2104.png',
    amulet='image/equit/equip363.png',ring='image/equit/equip301.png'}
local effectNames = {hpBudget='生命',atkBudget='攻击',defBudget='防御',crit='暴击',
    speed='速度',accuracy='命中',lifesteal='吸血',slotSkillLevel='对应技能等级',
    slashDamage='烈阳斩伤害',flameDamage='焚天诀伤害',shieldEffect='护盾效果',
    healEffect='治疗效果',damage='伤害',basicDamage='普攻伤害',slashBonusVsBurning='烈阳斩对灼烧伤害',
    basicDamageVsBurning='普攻对灼烧伤害',meteorDamage='陨星坠伤害',bloodDamage='血爆伤害',
    critDamage='暴击伤害',thornsDamage='受击反伤',healSkillLevel='治疗技能等级',
    meteorCritChance='陨星坠暴击率',bloodLifesteal='血爆吸血率',speedWhileShielded='持盾时速度',
    healWhileShielded='持盾时治疗效果',lowHpMoveSpeed='生命≤'..tostring(E.rules.lowHpThresholdBp/100)..'%时移动速度',
    shieldDuration='护盾持续时间',flameDuration='焚天诀灼烧持续时间',petDamage='宠物伤害'}
local rng = {float=function() return math.random() end}

local function label(text, size, color)
    return UI.Label{text=text,fontSize=size or 25,fontColor=color or {241,232,214,255},flexShrink=0}
end
local function button(text, width, handler, id)
    local b=UI.Panel{id=id,width=width,height=54,flexShrink=0,backgroundColor={86,67,42,255},
        borderWidth=1,borderColor={190,157,99,255},justifyContent='center',alignItems='center',onClick=handler}
    local caption=label(text,23);b._caption=caption;b:AddChild(caption); return b
end
local function slotDef(id)
    for _, row in ipairs(E.config.slots) do if row.id==id then return row end end
end
local function definition(rows, id)
    for _, row in ipairs(rows) do if row.id==id then return row end end
end
local function itemName(item)
    local realm = E.config.growth[item.realm]
    local q = E.config.quality[item.quality]
    return (realm and realm.realmName or '?')..' · '..(q and q.name or '?')..(slotDef(item.slot).name)
end
local function state() return M.options.getState() end
local function perform(action, ...)
    local ok, message=M.options.change(action, ...)
    if M.options.notify and message then M.options.notify(message) end
    if ok and M.options.changed then M.options.changed() end
    return ok
end
function M.Close(preserveScroll)
    Detail.Close()
    if M.layerOverlay then M.layerOverlay:Destroy();M.layerOverlay=nil end
    if M.socketOverlay then M.socketOverlay:Destroy(); M.socketOverlay=nil end
    if M.overlay then M.overlay:Destroy(); M.overlay=nil end
    if not preserveScroll then M.inventoryScrollY=nil end
end
function M.OpenLayerSelect()
    local options=M.options
    if not options.changeLayer or not options.layerInfo then return end
    if M.layerOverlay then M.layerOverlay:Destroy() end
    local current,best=options.layerInfo()
    local w=math.min(760,options.sw-48);local h=420
    local overlay=UI.Panel{id='equipment_layer_overlay',position='absolute',left=0,top=0,width=options.sw,height=options.sh,
        zIndex=380,backgroundColor={0,0,0,190}}
    local panel=UI.Panel{position='absolute',left=(options.sw-w)/2,top=(options.sh-h)/2,width=w,height=h,
        backgroundColor={29,27,26,255},padding=24,gap=14,borderWidth=2,borderColor={190,157,99,255}}
    panel:AddChild(label('选择已到达的关卡',30))
    panel:AddChild(label('当前 '..tostring(current)..' 层    最高 '..tostring(best)..' 层',24))
    panel:AddChild(label('从所选关卡第 1 波开始，最高进度保留。',22))
    local field=UI.TextField{id='equipment_layer_input',value=tostring(current),placeholder='输入关卡',maxLength=9,
        width=w-48,height=54,fontSize=26}
    panel:AddChild(field)
    local status=label('',21,{255,170,120,255})
    status.id='equipment_layer_status';status.props.id='equipment_layer_status';panel:AddChild(status)
    local function submit()
        local text=field:GetValue()
        if not text or not text:match('^%d+$') then status:SetText('请输入已到达的正整数关卡');return end
        local ok,message=options.changeLayer(tonumber(text))
        if ok then M.Close() else status:SetText(message or '关卡切换失败') end
    end
    field.props.onSubmit=submit
    local actions=UI.Row{height=54,gap=12,flexShrink=0}
    actions:AddChild(button('前往关卡',190,submit,'equipment_layer_confirm'))
    actions:AddChild(button('取消',150,function() overlay:Destroy();M.layerOverlay=nil end))
    panel:AddChild(actions);overlay:AddChild(panel);options.root:AddChild(overlay);M.layerOverlay=overlay
end
local function display(item)
    local enhance={}
    for _, row in ipairs(E.config.enhance) do enhance[row.key]=row.value end
    local view={name=itemName(item),quality='q'..item.quality,icon=icons[item.slot],iconText=slotDef(item.slot).name,
        enhancement=item.enhancement or 0,mainText=item.kind==E.rules.runeBaseKind and '符文底材' or '装备',
        baseLines={},affixLines={},sockets={}}
    for _, key in ipairs({'hp','atk','def'}) do
        local base=item.base[key] or 0
        if base>0 then
            local bonus=math.floor(base*enhance.baseBonusAtReferenceBp/10000*(item.enhancement or 0)/enhance.referenceLevel+0.5)
            view.baseLines[#view.baseLines+1]={name=names[key],base=GD.fmtNum(base),bonus=GD.fmtNum(bonus)}
            if view.mainText=='装备' then view.mainText=names[key]..' '..GD.fmtNum(base+bonus) end
        end
    end
    for _, affix in ipairs(item.affixes) do
        local row=definition(E.config.affixes,affix.id)
        if row then
            local key=effectNames[row.effect] or row.effect
            local value=affix.value
            if row.unit=='bp' then
                local attr=({hpBudget='hp',atkBudget='atk',defBudget='def'})[row.effect]
                value=attr and GD.fmtNum(math.floor((item.budget[attr] or 0)*value/10000+0.5))
                    or (tostring(value / 100)..'%')
            end
            view.affixLines[#view.affixLines+1]=key..' +'..tostring(value)
        end
    end
    for _, socket in ipairs(item.sockets) do
        local row=socket.state=='gem' and definition(E.config.gems,socket.id)
            or socket.state=='rune' and definition(E.config.runes,socket.id)
        view.sockets[#view.sockets+1]={state=socket.state,name=row and row.name}
    end
    local word=E.Runeword(item)
    view.runewordText=word and (word.name..' · '..(effectNames[word.effect] or word.effect)..' +'
        ..(word.unit=='bp' and (tostring(word.value/100)..'%') or tostring(word.value))) or '未激活'
    return view
end
local function detail(id)
    local item=E.Find(state(),id)
    if not item then return end
    local wornId=state().equipped[item.slot]
    local worn=wornId and E.Find(state(),wornId)
    local canInherit=E.rules.inheritEnabled==1 and worn and worn.id~=id
        and (worn.enhancement or 0)>0 and (item.enhancement or 0)==0
    Detail.Open(display(item), {root=M.options.root,sw=M.options.sw,sh=M.options.sh,
        setupScroll=M.options.setupScroll,notify=M.options.notify,
        equipText=state().equipped[item.slot]==id and '卸下' or '装备',
        onEquip=function()
            local ok
            if state().equipped[item.slot]==id then ok=perform('unequip',item.slot)
            else ok=perform('equip',id) end
            if ok then M.Open(M.options); detail(id) end
        end,
        onEnhance=function()
            if perform('enhance',id,rng) then M.Open(M.options); detail(id) end
        end,
        inheritCost=canInherit and E.InheritCost(worn) or nil,
        onInherit=canInherit and function()
            if perform('inherit',wornId,id) then M.Open(M.options); detail(id) end
        end or nil,
        onSockets=function() Detail.Close(); M.OpenSockets(id) end})
end

-- 装备主页复用既有详情与镶嵌窗口，不重新实现存档操作。
function M.ShowDetail(id, options)
    M.options=options
    detail(id)
end
function M.SetOptions(options)
    M.options=options
end

function M.OpenSockets(id)
    if M.socketOverlay then M.socketOverlay:Destroy() end
    local item=E.Find(state(),id); if not item then return end
    local w=math.min(820,M.options.sw-48); local h=math.min(1150,M.options.sh-80)
    local overlay=UI.Panel{id='equipment_socket_overlay',position='absolute',left=0,top=0,width=M.options.sw,height=M.options.sh,
        zIndex=360,backgroundColor={0,0,0,185}}
    local panel=UI.Panel{position='absolute',left=(M.options.sw-w)/2,top=(M.options.sh-h)/2,
        width=w,height=h,backgroundColor={29,27,26,255},padding=22,gap=10,borderWidth=2,borderColor={190,157,99,255}}
    panel:AddChild(label('选择孔位与镶嵌材料',30))
    local scroll=UI.ScrollView{id='equipment_socket_scroll',width=w-44,height=h-180,scrollY=true,showScrollbar=false,flexShrink=0}
    if M.options.setupScroll then M.options.setupScroll(scroll) end
    local body=UI.Panel{width=w-55,gap=8,padding=4}
    if #item.sockets==0 then body:AddChild(label('该装备没有已开启的孔',24)) end
    for pos,socket in ipairs(item.sockets) do
        local row=UI.Row{height=52,gap=8,alignItems='center',flexShrink=0}
        local def=socket.state=='gem' and definition(E.config.gems,socket.id)
            or socket.state=='rune' and definition(E.config.runes,socket.id)
        row:AddChild(label('孔'..pos..'：'..(def and def.name or socket.state=='locked' and '未解锁' or '空位'),24))
        if def then row:AddChild(button('拆下',100,function()
            if perform('remove',id,pos) then M.OpenSockets(id) end
        end)) end
        if socket.state=='locked' then row:AddChild(button('解锁 '..E.SocketUnlockCost(pos)..' 石',200,function()
            if perform('unlockSocket',id,pos) then M.OpenSockets(id) end
        end,'equipment_unlock_'..pos)) end
        body:AddChild(row)
        if socket.state=='empty' then
            for _, kind in ipairs({'gem','rune'}) do
                local inventory=kind=='gem' and state().gems or state().runes
                local defs=kind=='gem' and E.config.gems or E.config.runes
                for _, material in ipairs(defs) do
                    local count=inventory[material.id] or 0
                    if count>0 then
                        body:AddChild(button(material.name..' ×'..count..'  镶入孔'..pos,w-70,function()
                            if perform('insert',id,pos,kind,material.id) then M.OpenSockets(id) end
                        end,'equipment_insert_'..kind..'_'..material.id..'_'..pos))
                    end
                end
            end
        end
    end
    scroll:AddChild(body);panel:AddChild(scroll)
    panel:AddChild(button('返回详情',w-44,function()
        overlay:Destroy();M.socketOverlay=nil;detail(id)
    end))
    overlay:AddChild(panel);M.options.root:AddChild(overlay);M.socketOverlay=overlay
end

function M.Open(options)
    M.Close(true); M.options=options
    local s=state()
    if not s then if options.notify then options.notify('装备存档不可用') end; return end
    local w=math.min(980,options.sw-24); local h=math.min(1600,options.sh-24)
    local overlay=UI.Panel{id='equipment_inventory_overlay',position='absolute',left=0,top=0,width=options.sw,height=options.sh,
        zIndex=300,backgroundColor={0,0,0,175}}
    local panel=UI.Panel{id='equipment_inventory_panel',position='absolute',left=(options.sw-w)/2,top=(options.sh-h)/2,width=w,height=h,
        backgroundColor={25,24,23,255},padding=20,gap=8,borderWidth=2,borderColor={188,151,90,255}}
    local title=UI.Row{height=55,justifyContent='space-between',alignItems='center',flexShrink=0}
    title:AddChild(label('装备与境界',32));title:AddChild(button('关闭',100,function() M.Close() end));panel:AddChild(title)
    local realm=E.config.growth[s.realm]
    panel:AddChild(label(realm.realmName..'  修为 '..s.exp..'/'..E.ExpRequired(s)..'  品质上限 '..E.config.quality[s.quality].name,25))
    panel:AddChild(label('品质石 '..s.materials.quality..'   强化石 '..s.materials.enhance..'   背包 '..#s.items..'/'..E.rules.bagCapacity,23))
    local progress=UI.Row{height=54,gap=8,flexShrink=0}
    progress:AddChild(button('突破',150,function() if perform('breakthrough',rng) then M.Open(options) end end))
    progress:AddChild(button('提升品质',180,function() if perform('quality') then M.Open(options) end end))
    progress:AddChild(button(s.meditating and '停止打坐' or '开始打坐',180,function() if perform('meditation') then M.Open(options) end end))
    if options.changeLayer and options.layerInfo then
        progress:AddChild(button('选择关卡',150,function() M.OpenLayerSelect() end,'equipment_select_layer'))
    end
    panel:AddChild(progress)
    local rows={{kind='heading',text='已穿戴'}}
    for _, slot in ipairs(E.config.slots) do
        local id=s.equipped[slot.id];local item=id and E.Find(s,id)
        rows[#rows+1]={kind='slot',id=id,text=slot.name..'：'..(item and itemName(item) or '空')}
    end
    rows[#rows+1]={kind='heading',text='装备背包'}
    for _, item in ipairs(s.items) do
        rows[#rows+1]={kind='item',id=item.id,locked=item.locked,
            text=(item.locked and '🔒 ' or '')..itemName(item)..((item.enhancement or 0)>0 and ' +'..item.enhancement or '')}
    end
    if #s.items==0 then rows[#rows+1]={kind='heading',text='击败怪物可获得装备'} end
    local scroll=UI.VirtualList{id='equipment_inventory_scroll',width=w-40,height=h-275,itemHeight=54,itemGap=7,
        data={},showScrollbar=false,bounces=true,poolBuffer=3,flexShrink=0,
        createItem=function()
            local row=UI.Row{height=54,gap=6,flexShrink=0}
            row._heading=label('',28,{226,190,125,255});row:AddChild(row._heading)
            row._main=button('',w-300,function() local data=row._entry;if data and data.id then detail(data.id) end end)
            row._lock=button('',90,function() local data=row._entry
                if data and data.id and perform('lock',data.id) then M.Open(options) end end)
            row._dismantle=button('',90,function()
                local data=row._entry;local id=data and data.id;if not id then return end
                if M.confirmDismantleId~=id then
                    M.confirmDismantleId=id;M.Open(options)
                    if options.notify then options.notify('再次点击确认分解') end
                else
                    M.confirmDismantleId=nil
                    if perform('dismantle',id) then M.Open(options) end
                end
            end)
            row:AddChild(row._main);row:AddChild(row._lock);row:AddChild(row._dismantle)
            return row
        end,
        bindItem=function(row,data)
            row._entry=data
            local heading=data.kind=='heading';local isItem=data.kind=='item'
            row._heading:SetVisible(heading);row._main:SetVisible(not heading)
            row._lock:SetVisible(isItem);row._dismantle:SetVisible(isItem)
            local id=isItem and ('equipment_item_'..data.id) or nil
            row._main.id=id;row._main.props.id=id
            local lockId=isItem and ('equipment_lock_'..data.id) or nil
            local dismantleId=isItem and ('equipment_dismantle_'..data.id) or nil
            row._lock.id=lockId;row._lock.props.id=lockId
            row._dismantle.id=dismantleId;row._dismantle.props.id=dismantleId
            if heading then row._heading:SetText(data.text) else
                row._main:SetStyle{width=isItem and w-300 or w-70}
                row._main._caption:SetText(data.text)
                if isItem then
                    row._lock._caption:SetText(data.locked and '解锁' or '锁定')
                    row._dismantle._caption:SetText(M.confirmDismantleId==data.id and '确认' or '分解')
                end
            end
        end}
    -- 首次挂树前 Yoga 的布局高度可能是 NaN；使用已知视口高度，避免错误地创建整包控件。
    function scroll:CalculateVisibleRange()
        local count=#self.props.data
        if count==0 then return 0,0 end
        local offset=self.scrollOffset_ or 0
        if offset~=offset or offset==math.huge or offset==-math.huge then offset=0 end
        offset=math.max(0,offset)
        local first=math.max(1,math.floor(offset/self.rowHeight_)+1)
        local last=math.min(count,math.ceil((offset+h-275)/self.rowHeight_))
        return math.min(first,count),math.max(math.min(last,count),math.min(first,count))
    end
    scroll:SetData(rows)
    local view=scroll.scrollView_
    local onScroll=view.props.onScroll
    view.props.onScroll=function(self,x,y)
        if y~=y or y==math.huge or y==-math.huge then y=0;self.state.scrollY=0 end
        M.inventoryScrollY=y
        if onScroll then onScroll(self,x,y) end
    end
    if options.setupScroll then options.setupScroll(view) end
    local maxScroll=math.max(0,#rows*61-(h-275))
    view:SetScrollDirect(0,math.max(0,math.min(M.inventoryScrollY or 0,maxScroll)))
    panel:AddChild(scroll);overlay:AddChild(panel);options.root:AddChild(overlay);M.overlay=overlay
end
return M
