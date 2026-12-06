-- 封神界面适配层；装备规则与数据模型位于 equipment_core.lua。
local UI = require('urhox-libs/UI')
local IconRowAtlasBatch = require('ui_icon_row_atlas_batch')
local GD = require('gamedata')
local E = require('equipment')
local Detail = require('equipment_detail_ui')
local BagDialogs = require('equipment_bag_dialogs')
local M = {}
local balance = E.rules.attributeBalance
local names = balance.names
local icons = require('equipment_icons')
local effectNames = {hpBudget='生命',atkBudget='攻击',defBudget='防御',crit='暴击',
    speed='速度',accuracy='命中',evasion='闪避',lifesteal='吸血',slotSkillLevel='对应技能等级',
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
local function itemNameParts(item)
    local realm = E.config.growth[item.realm]
    local q = E.config.quality[item.quality]
    return (q and q.name or '?')..slotDef(item.slot).name, realm and realm.realmName or '?'
end
local function itemName(item)
    local name, realm = itemNameParts(item)
    return realm..' · '..name
end
local function state() return M.options.getState() end
local function perform(action, ...)
    local ok, message=M.options.change(action, ...)
    if M.options.notify and message then M.options.notify(message,ok and 'success' or 'warning') end
    if ok and M.options.changed then M.options.changed() end
    return ok
end
function M.CloseGemPicker()
    if M.gemBagOverlay then M.gemBagOverlay:Destroy();M.gemBagOverlay=nil end
end
function M.Close(preserveScroll)
    Detail.Close()
    BagDialogs.Close()
    M.CloseGemPicker()
    if M.layerOverlay then M.layerOverlay:Destroy();M.layerOverlay=nil end
    if M.socketOverlay then M.socketOverlay:Destroy(); M.socketOverlay=nil end
    if M.replaceOverlay then M.replaceOverlay:Destroy(); M.replaceOverlay=nil end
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
local function gemEffectText(gem)
    return names[gem.attr]..' +'..GD.fmtNum(gem.value)
end

local function display(item)
    local enhancementBonus=E.EnhancementBonus(item.slot,item.enhancement or 0)
    local name, realm=itemNameParts(item)
    local view={name=name,realm=realm,quality='q'..item.quality,icon=icons[item.slot],iconText=slotDef(item.slot).name,
        enhancement=item.enhancement or 0,locked=item.locked,
        mainText='战力 '..GD.fmtNum(GD.AttributeCombatPower(E.ItemStats(item))),
        baseLines={},affixLines={},sockets={}}
    for _, key in ipairs(balance.attributes) do
        local base=item.base[key] or 0
        local bonus=enhancementBonus[key] or 0
        if base>0 or bonus>0 then
            view.baseLines[#view.baseLines+1]={name=names[key],base=GD.fmtNum(base),
                bonus=bonus>0 and GD.fmtNum(bonus) or nil}
        end
    end
    for _, affix in ipairs(item.affixes) do
        local row=definition(E.config.affixes,affix.id)
        if row then
            local key=effectNames[row.effect] or row.effect
            local attr=E.rules.effectAttributes[row.effect]
            local value=attr and GD.fmtNum(math.floor(E.AffixAmount(item,row,affix.value)+0.5))
                or (row.unit=='bp' and (tostring(affix.value/100)..'%') or affix.value)
            view.affixLines[#view.affixLines+1]=key..' +'..tostring(value)
        end
    end
    for _, socket in ipairs(item.sockets) do
        local row=socket.state=='gem' and E.GemInfo(socket.id)
        view.sockets[#view.sockets+1]={state=socket.state,name=row and row.name,level=row and row.level,
            quality=row and ('q'..row.quality),icon=row and icons.Gem(row.id),effectText=row and gemEffectText(row)}
    end
    return view
end

-- 所有装备推荐共用同一基础属性战力口径，不包含强化和词条。
function M.IsBetterBaseEquipment(item,worn)
    if not item then return false end
    if not worn then return GD.AttributeCombatPower(item.base)>0 end
    return item.slot==worn.slot and item.id~=worn.id
        and GD.AttributeCombatPower(item.base)>GD.AttributeCombatPower(worn.base)
end

-- 掉落提示逐个复核，避免旧提示覆盖新的穿戴状态。
local recommendQueue = {}
function M.QueueRecommendations(items)
    for _, item in ipairs(items or {}) do recommendQueue[#recommendQueue+1]=item.id end
end
function M.ClearRecommendations()
    recommendQueue={}
    if M.recommendOverlay then M.recommendOverlay:Destroy();M.recommendOverlay=nil end
end
function M.TickRecommendations(options)
    if M.recommendOverlay or BagDialogs.IsOpen() or not options or not options.root then return end
    local s=options.getState()
    if not s then recommendQueue={};return end
    local candidate, worn
    while #recommendQueue>0 do
        local id=table.remove(recommendQueue,1)
        local item=E.Find(s,id)
        local current=item and s.equipped[item.slot] and E.Find(s,s.equipped[item.slot])
        if item and current and item.realm<=s.realm and M.IsBetterBaseEquipment(item,current) then
            candidate,worn=item,current;break
        end
    end
    if not candidate then return end
    local cardGap,sectionGap=36,12
    local cardWidth=math.floor(math.min(900,options.sw-24-cardGap)/2)
    local width=cardWidth*2+cardGap
    local actionHeight=70
    local function cardMetrics(item,compare)
        local v=display(item)
        local count=0
        for _,key in ipairs(balance.attributes) do
            if (item.base[key] or 0)~=0 or (compare and (compare.base[key] or 0)~=0) then count=count+1 end
        end
        local components=1+count+(#v.affixLines>0 and 1+#v.affixLines or 0)
        local bodyHeight=36+count*37+(#v.affixLines>0 and 36+#v.affixLines*36 or 0)
            +math.max(0,components-1)*5+8
        return v,bodyHeight
    end
    local wornView,wornBodyHeight=cardMetrics(worn,nil)
    local candidateView,candidateBodyHeight=cardMetrics(candidate,worn)
    local naturalHeight=40+40+112+48+24+math.max(wornBodyHeight,candidateBodyHeight)+actionHeight+sectionGap
    local top,height=Detail.FitVertical(options,math.min(1500,naturalHeight),40)
    local cardHeight=height-actionHeight-sectionGap
    local overlay=UI.Panel{id='equipment_recommend_overlay',position='absolute',left=0,top=0,
        width=options.sw,height=options.sh,zIndex=420,backgroundColor={0,0,0,175}}
    local container=UI.Panel{id='equipment_recommend_panel',position='absolute',left=(options.sw-width)/2,top=top,
        width=width,height=height,gap=sectionGap}
    local function card(item,title,compare,v,bodyHeight)
        local quality=GD.qById[v.quality] or GD.qById.q1
        local panel=UI.Panel{id=compare and 'equipment_recommend_new_card' or 'equipment_recommend_worn_card',
            width=cardWidth,height=cardHeight,backgroundImage='image/dt_bg_03.png',backgroundFit='sliced',
            backgroundSlice={4,4,4,4},
            borderWidth=2,borderColor=quality.rgba,padding=20,gap=8,flexShrink=0}
        local titleLabel=label(title,30,{226,190,125,255});titleLabel:SetStyle{height=40};panel:AddChild(titleLabel)
        local row=UI.Row{height=112,gap=16,alignItems='center',flexShrink=0}
        local icon=UI.Panel{width=105,height=105,flexShrink=0,backgroundImage=quality.frame,backgroundFit='fill',
            justifyContent='center',alignItems='center'}
        icon:AddChild(UI.Panel{width=96,height=96,backgroundImage=v.icon,backgroundFit='contain',pointerEvents='none'})
        local nameLabel=label(v.name,27,quality.rgba)
        nameLabel:SetStyle{flexShrink=1,minWidth=0,whiteSpace='nowrap'}
        row:AddChild(icon);row:AddChild(nameLabel);panel:AddChild(row)
        local power=GD.AttributeCombatPower(item.base)
        local powerLine=UI.Row{id=compare and 'equipment_recommend_new_power' or 'equipment_recommend_worn_power',
            height=48,gap=8,alignItems='center',flexShrink=0}
        powerLine:AddChild(label('基础战力 '..GD.fmtNum(power),26))
        local difference=compare and power-GD.AttributeCombatPower(compare.base) or 0
        if difference>0 then
            powerLine:AddChild(require('ui_up_arrow').Create(32))
            local increase=label(GD.fmtNum(difference),24,{115,207,100,255})
            increase.id='equipment_recommend_power_increase';increase.props.id=increase.id
            powerLine:AddChild(increase)
        end
        panel:AddChild(powerLine)
        local scroll=UI.ScrollView{width=cardWidth-42,flexGrow=1,flexBasis=0,scrollY=true,showScrollbar=false}
        if options.setupScroll then options.setupScroll(scroll) end
        local body=UI.Panel{width=cardWidth-48,height=bodyHeight,gap=5,paddingBottom=8,flexShrink=0}
        local baseTitle=label('基础属性',27,{226,190,125,255});baseTitle:SetStyle{height=36};body:AddChild(baseTitle)
        for _,key in ipairs(balance.attributes) do
            local value=item.base[key] or 0
            local other=compare and (compare.base[key] or 0) or 0
            if value~=0 or (compare and other~=0) then
                local line=UI.Row{height=37,gap=10,alignItems='center',flexShrink=0}
                line:AddChild(label(names[key]..'  '..GD.fmtNum(value),25))
                if compare and value~=other then
                    if value>other then line:AddChild(require('ui_up_arrow').Create(24))
                    else line:AddChild(UI.Panel{width=24,height=24,backgroundFit='contain',pointerEvents='none',
                        backgroundImage='image/zl_ys_04.png'}) end
                    line:AddChild(label(GD.fmtNum(math.abs(value-other)),23,
                        value>other and {115,207,100,255} or {242,116,105,255}))
                end
                body:AddChild(line)
            end
        end
        if #v.affixLines>0 then
            local affixTitle=label('随机词条',27,{226,190,125,255});affixTitle:SetStyle{height=36};body:AddChild(affixTitle)
            for _,line in ipairs(v.affixLines) do
                local affix=label(line,24);affix:SetStyle{height=36};body:AddChild(affix)
            end
        end
        scroll:AddChild(body);panel:AddChild(scroll)
        return panel
    end
    local cards=UI.Row{width=width,height=cardHeight,gap=cardGap,flexShrink=0}
    cards:AddChild(card(worn,'当前穿戴',nil,wornView,wornBodyHeight))
    cards:AddChild(card(candidate,'获得装备',worn,candidateView,candidateBodyHeight))
    container:AddChild(cards)
    local actions=UI.Row{height=actionHeight,gap=20,justifyContent='center',alignItems='center',flexShrink=0}
    local function close() overlay:Destroy();M.recommendOverlay=nil end
    local function recommendButton(text,gold,id,handler)
        local b=UI.Panel{id=id,width=math.min(220,(width-20)/2),height=actionHeight,
            justifyContent='center',alignItems='center',onClick=handler}
        local caption=label(text,28)
        Detail.StyleActionButton(b,caption,gold,options.renderSlices)
        b:AddChild(caption);return b
    end
    actions:AddChild(recommendButton('暂不替换',false,'equipment_recommend_cancel',close))
    actions:AddChild(recommendButton('替换',true,'equipment_recommend_confirm',function()
        local now=options.getState()
        local nextItem=now and E.Find(now,candidate.id)
        local current=nextItem and now.equipped[nextItem.slot] and E.Find(now,now.equipped[nextItem.slot])
        if not current or current.id~=worn.id or not M.IsBetterBaseEquipment(nextItem,current) then
            if options.notify then options.notify('装备状态已变化，请重新选择') end
            close();return
        end
        local ok,message=options.change('equip',candidate.id)
        if options.notify and message then options.notify(message,ok and 'success' or 'warning') end
        if ok then close();if options.changed then options.changed() end end
    end))
    container:AddChild(actions);overlay:AddChild(container);options.root:AddChild(overlay);M.recommendOverlay=overlay
end
local openReplacement
local function detail(id, onNavigate, replaceSourceId, fromBag)
    local item=E.Find(state(),id)
    if not item then return end
    local equipped=state().equipped[item.slot]==id
    Detail.Open(display(item), {root=M.options.root,sw=M.options.sw,sh=M.options.sh,modalTop=M.options.modalTop,
        setupScroll=M.options.setupScroll,notify=M.options.notify,useActionArt=fromBag,renderSlices=M.options.renderSlices,
        equipText=replaceSourceId and '替换' or equipped and '卸下' or '装备',
        onEquip=function()
            local ok
            if replaceSourceId and state().equipped[item.slot]~=replaceSourceId then
                if M.options.notify then M.options.notify('装备状态已变化，请重新选择') end
                Detail.Close();return
            end
            if state().equipped[item.slot]==id then ok=perform('unequip',item.slot)
            else ok=perform('equip',id) end
            if ok then
                Detail.Close()
                if M.options.bagChanged then M.options.bagChanged() else M.Open(M.options) end
            end
        end,
        onEnhance=equipped and onNavigate and function()
            if onNavigate then onNavigate('enhance',id)
            elseif perform('enhance',id,rng) then
                if M.options.bagChanged then M.options.bagChanged() else M.Open(M.options) end
                detail(id,onNavigate,replaceSourceId,fromBag)
            end
        end or nil,
        onSockets=equipped and onNavigate and function()
            if onNavigate then onNavigate('gem',id)
            else Detail.Close(); M.OpenSockets(id) end
        end or nil,
        onLock=function()
            if perform('lock',id) then
                if M.options.bagChanged then M.options.bagChanged() end
                detail(id,onNavigate,replaceSourceId,fromBag)
            end
        end,
        onReplace=equipped and onNavigate and function() openReplacement(id,onNavigate) end or nil,
        onDismantle=not equipped and not replaceSourceId and M.options.bagChanged and function()
            if M.confirmDismantleId~=id then
                M.confirmDismantleId=id
                if M.options.notify then M.options.notify('再次点击分解确认') end
            elseif perform('dismantle',id) then
                M.confirmDismantleId=nil;Detail.Close();M.options.bagChanged()
            end
        end or nil})
end

openReplacement=function(sourceId,onNavigate,emptySlot)
    local options=M.options
    local s=state();local source=s and E.Find(s,sourceId)
    local slot=source and source.slot or emptySlot
    if not s or not slot or (sourceId and (not source or s.equipped[slot]~=sourceId))
        or (emptySlot and s.equipped[slot]) then
        if options.notify then options.notify('装备状态已变化，请重新选择') end
        return
    end
    local candidates={}
    for _,item in ipairs(s.items) do
        local legacyGrowth=(item.enhancement or 0)>0
        for _,socket in ipairs(item.sockets) do
            if socket.state=='gem' or socket.state=='rune' then legacyGrowth=true;break end
        end
        if item.slot==slot and s.equipped[slot]~=item.id and item.realm<=s.realm
            and not (s.slotGrowth and s.slotGrowth[item.slot] and item.legacyGrowth and legacyGrowth) then
            candidates[#candidates+1]=item
        end
    end
    if #candidates==0 then
        if options.notify then options.notify('暂无可穿戴的装备') end
        return
    end
    table.sort(candidates,function(a,b)
        if a.quality~=b.quality then return a.quality>b.quality end
        return (tonumber(a.id:match('%d+')) or 0)<(tonumber(b.id:match('%d+')) or 0)
    end)
    Detail.Close()
    if M.replaceOverlay then M.replaceOverlay:Destroy() end
    local width=math.min(1000,options.sw-48)
    local columns=math.max(1,math.min(6,math.floor((width-48+7)/157)))
    local listWidth=columns*150+(columns-1)*7
    local top,height=Detail.FitVertical(options,3*157+75+140,24)
    local listHeight=height-140
    local overlay=UI.Panel{id='equipment_replace_overlay',position='absolute',left=0,top=0,
        width=options.sw,height=options.sh,zIndex=340,backgroundColor={0,0,0,180}}
    local panel=UI.Panel{position='absolute',left=(options.sw-width)/2,top=top,
        width=width,height=height,backgroundColor={29,27,26,255},borderWidth=2,borderColor={190,157,99,255}}
    panel:AddChild(UI.Label{position='absolute',left=24,top=20,width=width-120,height=50,
        text='选择'..slotDef(slot).name..(sourceId and '替换装备' or '穿戴装备'),fontSize=30,fontColor={226,190,125,255}})
    local close=UI.Panel{id='equipment_replace_close',position='absolute',right=20,top=15,width=55,height=55,
        backgroundColor={44,35,25,255},borderWidth=2,borderColor={226,190,125,255},
        justifyContent='center',alignItems='center',onClick=function()
            overlay:Destroy();M.replaceOverlay=nil;if sourceId then detail(sourceId,onNavigate) end
        end}
    close:AddChild(label('×',28));panel:AddChild(close)
    local rows={}
    for i,item in ipairs(candidates) do
        local row=math.floor((i-1)/columns)+1
        rows[row]=rows[row] or {};rows[row][(i-1)%columns+1]=item
    end
    while #rows<4 do rows[#rows+1]={} end
    local list=UI.VirtualList{id='equipment_replace_list',position='absolute',left=(width-listWidth)/2,top=80,
        width=listWidth,height=listHeight,itemHeight=150,itemGap=7,showScrollbar=false,data=rows,
        createItem=function()
            ---@type any
            local row=UI.Row{width=listWidth,height=150,gap=7,flexShrink=0}
            row.cells_={}
            for i=1,columns do
                local instance=assert(UI.LoadJSON('ui/bag-cell.ui.json'))
                local cell=assert(instance:GetRoot())
                cell.frame_=assert(instance:Find('quality_frame'));cell.icon_=assert(instance:Find('skill_icon'))
                cell.lock_=UI.Panel{position='absolute',left=0,top=0,width=40,height=23.75,zIndex=10,
                    backgroundImage='image/df_ys_21.png',backgroundFit='fill',pointerEvents='none'}
                cell.caption_=UI.Label{position='absolute',right=10,bottom=7,width=100,height=28,
                    text='',fontSize=22,textAlign='right',fontColor={255,255,255,255},
                    textStroke={width=2,color='#000000'},fontWeight='bold',pointerEvents='none'}
                cell:AddChild(cell.lock_);cell:AddChild(cell.caption_)
                cell.props.onClick=function()
                    local candidate=cell.entry_
                    if not candidate then return end
                    overlay:Destroy();M.replaceOverlay=nil
                    detail(candidate.id,onNavigate,sourceId)
                end
                row:AddChild(cell);row.cells_[i]=cell
            end
            return row
        end,
        bindItem=function(row,data)
            for i,cell in ipairs(row.cells_) do
                local item=data[i];cell.entry_=item
                local quality=item and GD.qById['q'..item.quality] or GD.qById.q1
                cell.frame_:SetStyle{backgroundImage=(quality or GD.qById.q1).frame}
                cell.icon_:SetStyle{backgroundImage=item and icons[item.slot] or ''}
                cell.lock_:SetVisible(item~=nil and item.locked==true)
                cell.caption_:SetText(item and ('Lv'..tostring(item.realm)) or '')
            end
        end}
    if options.setupScroll then options.setupScroll(list.scrollView_) end
    panel:AddChild(list)
    overlay.props.onClick=function() overlay:Destroy();M.replaceOverlay=nil;if sourceId then detail(sourceId,onNavigate) end end
    panel.props.onClick=function() end
    overlay:AddChild(panel);options.root:AddChild(overlay);M.replaceOverlay=overlay
end

function M.OpenEmptySlot(slot, options)
    M.options=options
    openReplacement(nil,nil,slot)
end

function M.GemUpgradeCostText(s,cost)
    cost=cost or balance.gemLevelsPerUpgrade*balance.gemUpgradeEssence
    return '消耗 '..cost..' 符文精华（拥有 '..GD.fmtNum(s.materials.gemEssence)..'）'
end

local function gemDescriptionLines(gem,s,mount)
    local lines={gemEffectText(gem)}
    if gem.level<balance.maxGemLevel then
        local nextLevel,cost=balance.GemUpgrade(gem.level)
        local nextGem=assert(E.GemInfo(balance.GemId(gem.kind,nextLevel)))
        lines[2]='升级后 '..gemEffectText(nextGem)
        if mount then lines[3]=M.GemUpgradeCostText(s,cost) end
    else
        lines[2]='已满级'
    end
    if not mount then
        lines[#lines+1]='分解 '..balance.gemDismantleQuantity..' 个可获得 '..balance.gemDismantleYield..' 个符文精华'
    end
    return lines
end

local function gemTip(gem,s,mainText,mount)
    return {isItem=true,name=gem.name,quality='q'..gem.quality,icon=icons.Gem(gem.id),gemLevel=mount and gem.level or nil,
        mainText=mainText,descriptionLines=gemDescriptionLines(gem,s,mount)}
end

local function gemEntry(gem,count)
    return {kind='gem',id=gem.id,name=gem.name,level=gem.level,quality=gem.quality,
        icon=icons.Gem(gem.id),count=count,badge=count>1 and ('×'..count) or ''}
end

function M.OpenSocketGemDetail(view,options,action,onUse)
    Detail.Open(view,{root=options.root,sw=options.sw,sh=options.sh,modalTop=options.modalTop,
        setupScroll=options.setupScroll,renderSlices=options.renderSlices,useText=action,onUse=onUse})
end

function M.RenderGemSocket(frame,position,status,gemIcon,level,inactive)
    local art,size,id
    if status=='empty' then
        art,size,id='image/js_ys_01.png',52,'equipment_socket_plus_'..position
    elseif status=='locked' then
        art,size,id=GD.cfg.assets.ui_skill_slot_lock,84,'equipment_socket_lock_'..position
    else
        art,size=gemIcon,80
    end
    local inset=(96-size)/2
    frame:AddChild(UI.Panel{id=id,position='absolute',left=inset,top=inset,width=size,height=size,
        backgroundImage=art,backgroundFit='contain',pointerEvents='none',
        imageTint=inactive and {125,125,125,255} or nil})
    if level then
        frame:AddChild(UI.Label{id='equipment_socket_level_'..position,position='absolute',right=5,bottom=4,
            width=80,height=25,zIndex=10,text='Lv'..level,fontSize=17,textAlign='right',
            fontColor={255,255,255,255},fontWeight='bold',textStroke={width=2,color='#000000'},pointerEvents='none'})
    end
end

local function itemDetail(entry, options, mount, socketLevel)
    local view
    local dismantle
    local mainText='拥有 '..tostring(entry.count)
    if entry.kind=='gem' then
        local gem=assert(E.GemInfo(entry.id))
        if socketLevel then gem=assert(E.GemInfo(balance.GemId(gem.kind,socketLevel))) end
        view=gemTip(gem,state(),mainText,mount)
        if not mount and entry.count>=balance.gemDismantleQuantity then
            dismantle=function()
                if not perform('dismantleGem',entry.id) then return end
                M.RefreshBag()
                local remaining=state().gems[entry.id] or 0
                if remaining>0 then itemDetail(gemEntry(gem,remaining),options)
                else Detail.Close() end
            end
        end
    else
        local description=entry.id=='enhance' and '用于强化装备部位，提升装备基础属性。'
            or entry.id=='gemEssence' and '用于升级已镶嵌的装备符文。'
            or '用于提升装备掉落的品质上限。'
        view={isItem=true,name=entry.name,quality='q'..entry.quality,icon=entry.icon,
            mainText=mainText,descriptionLines={description}}
    end
    if mount then return M.OpenSocketGemDetail(view,options,'镶嵌',mount) end
    Detail.Open(view,
        {root=options.root,sw=options.sw,sh=options.sh,modalTop=options.modalTop,setupScroll=options.setupScroll,
        useActionArt=true,renderSlices=options.renderSlices,
        onDismantle=dismantle,
        onUse=options.openItemUse and function()
            Detail.Close()
            options.openItemUse(entry.kind,entry.id)
        end})
end

-- 装备主页复用既有详情与镶嵌窗口，不重新实现存档操作。
function M.ShowDetail(id, options, onNavigate)
    M.options=options
    detail(id,onNavigate)
end
function M.SetOptions(options)
    M.options=options
end

local function makeBagCell(onSelect)
    local instance=assert(UI.LoadJSON('ui/bag-cell.ui.json'))
    local cell=assert(instance:GetRoot())
    cell.frame_=assert(instance:Find('quality_frame'))
    cell.icon_=assert(instance:Find('skill_icon'))
    cell.caption_=UI.Label{position='absolute',right=10,bottom=7,width=100,height=28,zIndex=10,
        text='',fontSize=22,textAlign='right',fontColor={255,255,255,255},
        textStroke={width=2,color='#000000'},fontWeight='bold',pointerEvents='none'}
    cell.badge_=UI.Label{position='absolute',right=38,top=5,width=70,height=28,
        text='',fontSize=18,textAlign='right',fontColor={65,48,29,255},fontWeight='bold',pointerEvents='none'}
    cell:AddChild(cell.caption_);cell:AddChild(cell.badge_)
    cell.props.onClick=function() if cell.entry_ then onSelect(cell.entry_) end end
    return cell
end

local function bindBagCell(cell,entry,showGemLevel)
    cell.entry_=entry
    local quality=entry and GD.qById['q'..entry.quality] or GD.qById.q1
    if cell.frame_.props.backgroundImage~=quality.frame then
        cell.frame_:SetStyle{backgroundImage=quality.frame}
    end
    local iconPath=entry and entry.icon or ''
    if cell.icon_.props.backgroundImage~=iconPath then
        cell.icon_:SetStyle{backgroundImage=iconPath}
    end
    local caption,badge='',''
    if entry then
        if entry.kind=='equipment' or (entry.kind=='gem' and showGemLevel) then
            caption='Lv'..entry.level
            badge=entry.badge or ''
        else
            caption=tostring(entry.count)
        end
    end
    cell.caption_:SetText(caption)
    cell.badge_:SetText(badge)
end

function M.OpenGemBag(id, position)
    local options=M.options
    local s=state()
    local item=s and E.Find(s,id)
    local socket=item and item.sockets[position]
    if not socket or socket.state~='empty' or s.equipped[item.slot]~=id then return end
    local entries={}
    for gemId,count in pairs(s.gems) do
        if E.CanInsert(s,item,position,'gem',gemId) then
            entries[#entries+1]=gemEntry(assert(E.GemInfo(gemId)),count)
        end
    end
    M.OpenGemPicker(options,entries,function(entry)
        itemDetail(entry,options,function()
            if not perform('insert',id,position,'gem',entry.id) then return end
            Detail.Close()
            M.CloseGemPicker()
            if options.bagChanged then options.bagChanged() end
        end,socket.level or 1)
    end, not E.GemsUnlocked(s) and balance.GemUnlockHint() or nil)
end

function M.OpenGemPicker(options,entries,onSelect,emptyMessage,title)
    Detail.Close()
    M.CloseGemPicker()
    table.sort(entries,function(a,b)
        if a.level~=b.level then return a.level>b.level end
        if a.quality~=b.quality then return a.quality>b.quality end
        return a.id<b.id
    end)

    local width=math.min(860,options.sw-48)
    local columns=math.max(1,math.floor((width-40+7)/157))
    local listWidth=columns*157-7
    local rows={}
    for i,entry in ipairs(entries) do
        local row=math.floor((i-1)/columns)+1
        rows[row]=rows[row] or {}
        rows[row][(i-1)%columns+1]=entry
    end
    local height=math.min(options.sh-48,112+math.max(88,math.min(#rows,3)*157))
    local overlay=UI.Panel{id='equipment_gem_bag',position='absolute',left=0,top=0,
        width=options.sw,height=options.sh,zIndex=345,backgroundColor={0,0,0,172},onClick=M.CloseGemPicker}
    local panel=UI.Panel{position='absolute',left=(options.sw-width)/2,top=(options.sh-height)/2,
        width=width,height=height,backgroundColor={29,27,26,255},borderWidth=2,borderColor={190,157,99,255},onClick=function() end}
    panel:AddChild(UI.Label{position='absolute',left=24,top=20,width=width-115,height=50,
        text=title or '可镶嵌符文',fontSize=30,fontColor={226,190,125,255},pointerEvents='none'})
    local close=button('×',55,M.CloseGemPicker,'equipment_gem_bag_close')
    close:SetStyle{position='absolute',right=20,top=14}
    panel:AddChild(close)
    if #rows==0 then
        panel:AddChild(UI.Label{position='absolute',left=24,top=85,right=24,height=52,fontSize=24,
            fontColor={241,232,214,255},textAlign='center',pointerEvents='none',
            text=emptyMessage or '暂无可镶嵌的符文'})
    else
        local list=UI.VirtualList{id='equipment_gem_bag_list',position='absolute',left=(width-listWidth)/2,top=82,
            width=listWidth,height=height-102,itemHeight=150,itemGap=7,showScrollbar=false,data=rows,
            createItem=function()
                ---@type any
                local row=UI.Row{width=listWidth,height=150,gap=7,flexShrink=0}
                local iconBatch=IconRowAtlasBatch.Attach(UI,row,listWidth,150)
                row.cells_={}
                for i=1,columns do
                    local cell=makeBagCell(onSelect)
                    row:AddChild(cell);row.cells_[i]=cell
                    iconBatch:AddIcon(cell.icon_,cell.frame_,cell)
                end
                return row
            end,
            bindItem=function(row,data)
                ---@cast row any
                for i,cell in ipairs(row.cells_) do
                    cell:SetVisible(data[i]~=nil)
                    bindBagCell(cell,data[i],true)
                end
            end}
        if options.setupScroll then options.setupScroll(list.scrollView_) end
        panel:AddChild(list)
    end
    overlay:AddChild(panel);options.root:AddChild(overlay);M.gemBagOverlay=overlay
end

function M.CloseBagDialogs()
    BagDialogs.Close()
end

function M.OpenAutoDelegate()
    local s = state()
    if not s then return end
    Detail.Close()
    BagDialogs.OpenDelegate(M.options,s,function(...)
        if not perform('autoDelegate',...) then return false end
        M.RefreshBag()
        return true
    end)
end

function M.OpenDropUpgrade()
    local s = state()
    if not s then return end
    Detail.Close()
    BagDialogs.OpenDropUpgrade(M.options,s,function()
        if perform('quality') then M.RefreshBag() end
    end)
end

-- 装备与材料共用技能背包的六列虚拟列表，穿戴装备仍引用同一实例。
function M.BuildBag(options)
    BagDialogs.Close()
    M.options=options
    local path='ui/skill-page.ui.json'
    local file=assert(cache:GetFile(path),'加载技能背包模板失败')
    local contents=file:ReadString();file:Close()
    local doc=cjson.decode(contents)
    local pageNode=doc.children[1]
    pageNode.left=1;pageNode.width=options.pageWidth-2
    if type(pageNode.bottom)=='number' then pageNode.bottom=pageNode.bottom+options.bottomInset end
    local listNode=pageNode.children[2]
    local headerNode=pageNode.children[1]
    headerNode.id='equipment_bag_header'
    headerNode.translateY=-10
    headerNode.children[2].visible=false
    pageNode.children[3].text='点击装备或道具查看详情'
    listNode.createItem=function()
            ---@type any
            local row=UI.Row{width=937,height=150,gap=7,justifyContent='center',alignItems='center'}
            local iconBatch=IconRowAtlasBatch.Attach(UI,row,937,150)
            row.cells_={}
            for i=1,6 do
                local cell=makeBagCell(function(entry)
                    if entry.kind=='equipment' then detail(entry.id,nil,nil,true)
                    elseif entry.kind=='material' and entry.id=='quality' then M.OpenDropUpgrade()
                    else itemDetail(entry,options) end
                end)
                local lock=UI.Panel{position='absolute',left=0,top=0,width=40,height=23.75,zIndex=10,
                    backgroundImage='image/df_ys_21.png',backgroundFit='fill',pointerEvents='none'}
                local better=require('ui_up_arrow').Create(28,{position='absolute',right=6,top=6,zIndex=10})
                cell:AddChild(lock);cell:AddChild(better)
                cell.lock_=lock;cell.better_=better
                row:AddChild(cell);row.cells_[i]=cell
                iconBatch:AddIcon(cell.icon_,cell.frame_,cell)
            end
            return row
        end
    listNode.bindItem=function(row,data)
            for i,cell in ipairs(row.cells_) do
                local entry=data[i]
                if not cell.bagBound_ or cell.entry_~=entry then
                    cell.bagBound_=true
                    cell.lock_:SetVisible(entry ~= nil and entry.kind=='equipment' and entry.locked == true)
                    cell.better_:SetVisible(entry ~= nil and entry.kind=='equipment' and entry.better == true)
                    bindBagCell(cell,entry)
                end
            end
        end
    ---@type any
    local instance=assert(UI.UILoader.Load(pageNode,path))
    local page=assert(instance:GetRoot())
    page.RenderSlicedImage=options.renderSlices
    local header=assert(instance:Find('equipment_bag_header'))
    local title=assert(instance:Find('bag_title'))
    local scroll=assert(instance:Find('bag_list'))
    if options.setupScroll then options.setupScroll(scroll.scrollView_) end
    local entries,indicator,gemIndicator=BagDialogs.CreateEntries(M.OpenAutoDelegate,M.OpenDropUpgrade,
        options.renderSlices,options.openSkillGemBag)
    header:AddChild(entries)
    M.bagList=scroll;M.bagTitle=title;M.delegateIndicator=indicator
    M.RefreshBag()
    return page,gemIndicator
end

local function sameBagEntry(previous, entry)
    if previous==entry then return true end
    if not previous or not entry then return false end
    for key,value in pairs(entry) do
        if previous[key]~=value then return false end
    end
    for key in pairs(previous) do
        if entry[key]==nil then return false end
    end
    return true
end

local function updateBagRows(list,rows)
    local current=list:GetData()
    if #current~=#rows then
        local scroll=list.scrollView_
        local x,y=scroll:GetScroll()
        list:SetData(rows)
        if y~=0 then
            scroll:UpdateContentSize()
            local _,height=scroll:GetContentSize()
            scroll:SetScroll(x,math.max(0,math.min(y,height-scroll:GetLayout().h)))
        end
        return
    end

    -- 行数相同时保留高度、滚动和格子，只重绑显示数据有变化的格子。
    local changed=false
    for i,row in ipairs(rows) do
        local currentRow=current[i]
        for column=1,6 do
            if not sameBagEntry(currentRow[column],row[column]) then
                currentRow[column]=row[column]
                changed=true
            end
        end
    end
    if changed then list:Refresh() end
end

function M.RefreshBag()
    if not M.options then return end
    local s=state()
    BagDialogs.RefreshUpgrade(s)
    if not M.bagList then return end
    local entries={}
    if s then
        for _,item in ipairs(s.items) do
            if s.equipped[item.slot]~=item.id then
                local equippedId=s.equipped[item.slot]
                local worn=equippedId and E.Find(s,equippedId)
                entries[#entries+1]={kind='equipment',id=item.id,quality=item.quality,level=item.realm,
                    icon=icons[item.slot],locked=item.locked,better=M.IsBetterBaseEquipment(item,worn),
                    badge=(item.enhancement or 0)>0 and ('+'..item.enhancement) or ''}
            end
        end
        table.sort(entries,function(a,b)
            if a.quality~=b.quality then return a.quality>b.quality end
            return (tonumber(a.id:match('%d+')) or 0)<(tonumber(b.id:match('%d+')) or 0)
        end)
        local gemsByKind={}
        for id,count in pairs(s.gems) do
            local gem=E.GemInfo(id)
            if count>0 and gem then
                local group=gemsByKind[gem.kind]
                if not group then group={};gemsByKind[gem.kind]=group end
                group[#group+1]=gemEntry(gem,count)
            end
        end
        for _,definition in ipairs(balance.gems) do
            local group=gemsByKind[definition.id]
            if group then
                table.sort(group,function(a,b) return a.level>b.level end)
                for _,entry in ipairs(group) do entries[#entries+1]=entry end
            end
        end
        for _,spec in ipairs({{'gemEssence','符文精华','image/pet-ui-icons/essence.png'},
            {'enhance','强化石','image/icon_11002.png'},
            {'quality','品质石','image/equipment_page/05_Icon_General_Gem_Default_002.png'}}) do
            local count=s.materials[spec[1]] or 0
            if count>0 then entries[#entries+1]={kind='material',id=spec[1],name=spec[2],
                icon=spec[3],count=count,quality=1} end
        end
    end
    local rows={}
    for i,entry in ipairs(entries) do
        local n=math.floor((i-1)/6)+1
        rows[n]=rows[n] or {};rows[n][(i-1)%6+1]=entry
    end
    while #rows<4 do rows[#rows+1]={} end
    M.bagTitle:SetText('背包 '..(s and E.BagCount(s) or 0)..'/'..E.rules.bagCapacity)
    M.delegateIndicator:SetVisible(s~=nil and s.autoDelegate.enabled)
    updateBagRows(M.bagList,rows)
end

function M.OpenSockets(id, position)
    if M.socketOverlay then M.socketOverlay:Destroy();M.socketOverlay=nil end
    local s=state()
    local item=s and E.Find(s,id)
    if not item or (position and not item.sockets[position]) then return end
    local w=math.min(820,M.options.sw-48); local h=math.min(position and 330 or 1150,M.options.sh-80)
    local overlay=UI.Panel{id='equipment_socket_overlay',position='absolute',left=0,top=0,width=M.options.sw,height=M.options.sh,
        zIndex=360,backgroundColor={0,0,0,185}}
    local panel=UI.Panel{position='absolute',left=(M.options.sw-w)/2,top=(M.options.sh-h)/2,
        width=w,height=h,backgroundColor={29,27,26,255},padding=22,gap=10,borderWidth=2,borderColor={190,157,99,255}}
    panel:AddChild(label(position and '已镶嵌符文' or '选择孔位与镶嵌材料',30))
    local scroll=UI.ScrollView{id='equipment_socket_scroll',width=w-44,height=h-180,scrollY=true,showScrollbar=false,flexShrink=0}
    if M.options.setupScroll then M.options.setupScroll(scroll) end
    local body=UI.Panel{width=w-55,gap=8,padding=4}
    local unlocked=E.GemsUnlocked(s)
    if not unlocked then body:AddChild(label(balance.GemUnlockHint(),22)) end
    if unlocked then body:AddChild(label(M.GemUpgradeCostText(s),22)) end
    local gems={}
    if unlocked then
        for gemId,count in pairs(s.gems) do
            if count>0 then
                local gem=E.GemInfo(gemId)
                if gem then gems[#gems+1]=gem end
            end
        end
        table.sort(gems,function(a,b) return a.kind==b.kind and a.level>b.level or a.kind<b.kind end)
    end
    local mounted={}
    for _,socket in ipairs(item.sockets) do
        local gem=socket.state=='gem' and E.GemInfo(socket.id)
        if gem then mounted[gem.kind]=true end
    end
    if #item.sockets==0 then body:AddChild(label('该装备没有已开启的孔',24)) end
    for pos=position or 1,position or #item.sockets do
        local socket=item.sockets[pos]
        local row=UI.Row{height=52,gap=8,alignItems='center',flexShrink=0}
        local def=socket.state=='gem' and E.GemInfo(socket.id)
        row:AddChild(label('孔'..pos..'：'..(def and (def.name..' Lv.'..def.level) or socket.state=='locked' and '未解锁' or '空位'),24))
        if def then
            if unlocked and def.level<balance.maxGemLevel then
                row:AddChild(button('升级',100,function()
                    if perform('upgradeGem',nil,id,pos) then M.OpenSockets(id,position) end
                end,'equipment_upgrade_socket_'..pos))
            end
            row:AddChild(button('拆下',100,function()
                if perform('remove',id,pos) then
                    if position then overlay:Destroy();M.socketOverlay=nil
                    else M.OpenSockets(id) end
                end
            end))
        end
        if socket.state=='locked' then row:AddChild(button('解锁 '..E.SocketUnlockCost(pos)..' 石',200,function()
            if perform('unlockSocket',id,pos) then M.OpenSockets(id) end
        end,'equipment_unlock_'..pos)) end
        body:AddChild(row)
        if socket.state=='empty' and unlocked then
            for _,gem in ipairs(gems) do
                if not mounted[gem.kind] then
                    body:AddChild(button(gem.name..' Lv.'..gem.level..' ×'..s.gems[gem.id]..'  镶入孔'..pos,w-70,function()
                        if perform('insert',id,pos,'gem',gem.id) then M.OpenSockets(id) end
                    end,'equipment_insert_gem_'..gem.id..'_'..pos))
                end
            end
        end
    end
    scroll:AddChild(body);panel:AddChild(scroll)
    panel:AddChild(button(position and '关闭' or '返回详情',w-44,function()
        overlay:Destroy();M.socketOverlay=nil
        if not position then detail(id) end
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
    panel:AddChild(label('品质石 '..s.materials.quality..'   强化石 '..s.materials.enhance..'   背包 '..E.BagCount(s)..'/'..E.rules.bagCapacity,23))
    local progress=UI.Row{height=54,gap=8,flexShrink=0}
    progress:AddChild(button('突破',150,function() if perform('breakthrough',rng) then M.Open(options) end end))
    progress:AddChild(button('掉落升级',180,M.OpenDropUpgrade))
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
        if s.equipped[item.slot]~=item.id then
            rows[#rows+1]={kind='item',id=item.id,locked=item.locked,
                text=(item.locked and '🔒 ' or '')..itemName(item)..((item.enhancement or 0)>0 and ' +'..item.enhancement or '')}
        end
    end
    if E.BagCount(s)==0 then rows[#rows+1]={kind='heading',text='击败怪物可获得装备'} end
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
