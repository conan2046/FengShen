local UI = require('urhox-libs/UI')
local E = require('equipment')
local GD = require('gamedata')
local Detail = require('equipment_detail_ui')

local M = {}
local overlay, refreshUpgrade
local INK = {42,35,24,255}
local MUTED = {110,96,72,255}
local TITLE_INK = {91,48,25,255}
local GREEN = {57,115,54,255}
local FRAME = 'image/fengshen_ui/panel_sliced.png'
local SECTION = 'image/Panel_Attr_RowBg_904.png'
local STONE = 'image/equipment_page/05_Icon_General_Gem_Default_002.png'
local COMMON = 'image/ui_btn_common.png'
local SELECTED = 'image/ui_btn_xuanzhong.png'
local BAND_PADDING, BAND_GAP = 14, 8

local function label(text, size, color, id)
    return UI.Label{id=id,text=text,fontSize=size,fontColor=color or INK,flexShrink=0,pointerEvents='none'}
end

local function button(id, text, fontSize, width, height, gold, onClick, renderSlices)
    local node = UI.Panel{id=id,width=width,height=height,flexShrink=0,alignItems='center',justifyContent='center',
        onClick=onClick}
    local caption = label(text,fontSize)
    Detail.StyleActionButton(node,caption,gold,renderSlices)
    node:AddChild(caption)
    return node, caption
end

function M.CreateEntries(onDelegate, onUpgrade, renderSlices, onSkillGems)
    local row = UI.Row{gap=12,alignItems='center',flexShrink=0}
    local delegate = button('equipment_bag_auto_delegate','自动委托',20,158,54,false,onDelegate,renderSlices)
    local indicator = UI.Panel{position='absolute',right=4,top=3,width=17,height=17,
        backgroundImage='image/ui_tishi_hongdian.png',backgroundFit='contain',pointerEvents='none'}
    delegate:AddChild(indicator)
    row:AddChild(delegate)
    row:AddChild((button('equipment_bag_drop_upgrade','掉落升级',20,158,54,true,onUpgrade,renderSlices)))
    local gemIndicator
    if onSkillGems then
        local gems=button('equipment_bag_skill_gems','技能宝石',20,158,54,false,onSkillGems,renderSlices)
        gemIndicator=UI.Panel{position='absolute',right=4,top=3,width=17,height=17,
            backgroundImage='image/ui_tishi_hongdian.png',backgroundFit='contain',pointerEvents='none'}
        gemIndicator:SetVisible(false)
        gems:AddChild(gemIndicator)
        row:AddChild(gems)
    end
    return row, indicator, gemIndicator
end

function M.IsOpen()
    return overlay ~= nil
end

function M.Close()
    refreshUpgrade = nil
    if overlay then overlay:Destroy(); overlay = nil end
end

local function parchment(node, renderSlices)
    node:SetStyle{backgroundImage=FRAME,backgroundFit='sliced',backgroundSlice={90,112,90,112}}
    if renderSlices then node.RenderSlicedImage=renderSlices end
end

local function modal(options, id, title, height)
    M.Close()
    local width = math.min(816, options.sw-40)
    overlay = UI.Panel{id=id..'_overlay',position='absolute',left=0,top=0,width=options.sw,height=options.sh,
        zIndex=410,backgroundColor={0,0,0,170},onClick=M.Close}
    local panel = UI.Panel{id=id..'_panel',position='absolute',left=(options.sw-width)/2,top=(options.sh-height)/2,
        width=width,height=height,paddingHorizontal=42,paddingTop=29,paddingBottom=32,gap=12,onClick=function() end}
    parchment(panel,options.renderSlices)
    local titleBar = UI.Panel{id=id..'_title',height=58,flexShrink=0,alignItems='center',
        justifyContent='center',pointerEvents='none'}
    titleBar:AddChild(label(title,34,TITLE_INK))
    panel:AddChild(titleBar)
    panel:AddChild(UI.Panel{id=id..'_close',position='absolute',right=23,top=22,width=62,height=62,
        backgroundImage='image/xmfs_btn_08.png',backgroundFit='contain',onClick=M.Close})
    overlay:AddChild(panel)
    options.root:AddChild(overlay)
    return panel, width-84
end

local function band(height, id)
    return UI.Row{id=id,height=height,flexShrink=0,paddingHorizontal=BAND_PADDING,gap=BAND_GAP,alignItems='center',
        justifyContent='space-between',backgroundImage=SECTION,backgroundFit='fill'}
end

local function openRealmMenu(options, trigger, realms, chosen, selectRealm)
    local bounds = trigger:GetAbsoluteLayoutForHitTest()
    local width, targetHeight = bounds.w, 692
    local below = bounds.y+bounds.h+5
    local belowSpace, aboveSpace = options.sh-below-16, bounds.y-21
    local openBelow = belowSpace>=targetHeight or belowSpace>=aboveSpace
    local height = math.min(targetHeight,openBelow and belowSpace or aboveSpace)
    local top = openBelow and below or bounds.y-height-5
    local dismiss = UI.Panel{id='equipment_auto_delegate_realm_menu',position='absolute',left=0,top=0,
        width=options.sw,height=options.sh,zIndex=10}
    local function close() dismiss:Destroy() end
    dismiss.props.onClick = close
    local panel = UI.Panel{id='equipment_auto_delegate_realm_panel',position='absolute',left=bounds.x,top=top,
        width=width,height=height,backgroundImage='image/evolution/Panel_MaterialPicker_Default.png',
        backgroundFit='sliced',backgroundSlice={34,34,34,34},
        paddingHorizontal=17,paddingVertical=15,onClick=function() end}
    if options.renderSlices then panel.RenderSlicedImage=options.renderSlices end

    local listWidth, itemHeight = width-34, 60
    local list = UI.VirtualList{id='equipment_auto_delegate_realm_list',width=listWidth,height=height-30,
        itemHeight=itemHeight,itemGap=4,showScrollbar=false,flexShrink=0,data=realms,
        createItem=function()
            ---@type any
            local cell=UI.Panel{height=itemHeight,width=listWidth,paddingHorizontal=16,justifyContent='center'}
            cell.caption_=label('',24)
            cell:AddChild(cell.caption_)
            cell.props.onClick=function()
                selectRealm(cell.realm_)
                close()
            end
            return cell
        end,
        bindItem=function(cell,realm)
            ---@cast cell any
            cell.realm_=realm
            cell:SetStyle{backgroundImage=realm.value==chosen and SELECTED or COMMON,backgroundFit='fill'}
            cell.caption_:SetText(realm.label)
        end}
    if options.setupScroll then options.setupScroll(list.scrollView_) end
    panel:AddChild(list)
    dismiss:AddChild(panel)
    overlay:AddChild(dismiss)
    for i, realm in ipairs(realms) do
        if realm.value==chosen then list:ScrollToIndex(i);break end
    end
end

function M.OpenDelegate(options, state, save)
    local panel, width = modal(options,'equipment_auto_delegate','自动委托',570)
    local initial = state.autoDelegate
    local selected = {}
    for _, id in ipairs(initial.qualities) do selected[id] = true end
    ---@type table<number, {chip: Panel, caption: Label}>
    local qualityButtons = {}
    local minimumRealm = initial.minimumRealm
    local enabled = initial.enabled

    local controls = band(64,'equipment_auto_delegate_switch')
    controls:AddChild(label('自动分解新掉落的装备',27))
    local toggle = UI.Panel{height=44,width=44,alignItems='center',pointerEvents='none',
        justifyContent='center',backgroundImage=GD.qById.q1.frame,backgroundFit='contain'}
    local mark = label('✓',32,INK)
    toggle:AddChild(mark)
    controls:AddChild(toggle)
    panel:AddChild(controls)
    panel:AddChild(label('分解背包内指定品质',29))
    local row
    for i, def in ipairs(E.config.quality) do
        if (i-1)%4==0 then
            row = UI.Row{gap=8,height=49,flexShrink=0}
            panel:AddChild(row)
        end
        local chip = UI.Panel{id='equipment_auto_quality_'..def.id,width=math.floor((width-24)/4),height=49,
            flexShrink=0,flexDirection='row',gap=8,alignItems='center',justifyContent='center',
            backgroundFit='fill'}
        local frame = (GD.qById['q'..def.id] or GD.qById.q1).frame
        chip:AddChild(UI.Panel{width=31,height=31,backgroundImage=frame,backgroundFit='contain',pointerEvents='none'})
        local caption = label(def.name,25)
        chip:AddChild(caption)
        qualityButtons[def.id] = {chip=chip,caption=caption}
        row:AddChild(chip)
    end

    local realms = {{value=0,label='不设境界条件'}}
    local realmLabels = {[0]=realms[1].label}
    for i, realm in ipairs(E.realms) do
        local name = i==1 and realm.name or realm.name..'及以上'
        realms[#realms+1] = {value=realm.id,label=name}
        realmLabels[realm.id] = name
    end
    local realmRow = UI.Row{id='equipment_auto_delegate_realm_row',height=66,flexShrink=0,paddingHorizontal=8,
        gap=12,alignItems='center',justifyContent='space-between'}
    realmRow:AddChild(label('保留指定装备境界',28))
    local picker = UI.Panel{id='equipment_auto_delegate_realm',width=271,height=60,flexShrink=0,
        flexDirection='row',alignItems='center',justifyContent='space-between',paddingHorizontal=20,
        backgroundImage='image/Dropdown_Bg.png',backgroundFit='fill'}
    local pickerText = label('',24)
    picker:AddChild(pickerText)
    picker:AddChild(UI.Panel{width=22,height=16,backgroundImage='image/Dropdown_Arrow.png',
        backgroundFit='contain',pointerEvents='none'})
    realmRow:AddChild(picker)
    panel:AddChild(realmRow)

    local actions = UI.Row{height=62,justifyContent='center',flexShrink=0}
    local confirm = button('equipment_auto_delegate_save','保存设置',26,174,60,true,function()
        if enabled and not next(selected) and minimumRealm==0 then return end
        local qualities = {}
        for _, def in ipairs(E.config.quality) do
            if selected[def.id] then qualities[#qualities+1] = def.id end
        end
        if save(enabled,qualities,minimumRealm) then M.Close() end
    end,options.renderSlices)
    actions:AddChild(confirm)
    panel:AddChild(actions)

    local function refresh()
        mark:SetVisible(enabled)
        for _, def in ipairs(E.config.quality) do
            local control = qualityButtons[def.id]
            local checked = selected[def.id]
            control.chip:SetStyle{backgroundImage=checked and SELECTED or COMMON,
                opacity=minimumRealm==0 and 1 or 0.56}
            control.caption:SetText(checked and '✓ '..def.name or def.name)
        end
        local empty = enabled and not next(selected) and minimumRealm==0
        confirm:SetStyle{opacity=empty and 0.5 or 1}
        pickerText:SetText(realmLabels[minimumRealm] or realms[1].label)
    end
    for id, control in pairs(qualityButtons) do
        control.chip.props.onClick = function()
            if minimumRealm~=0 then return end
            selected[id] = not selected[id] or nil
            refresh()
        end
    end
    controls.props.onClick = function() enabled=not enabled; refresh() end
    picker.props.onClick = function()
        openRealmMenu(options,picker,realms,minimumRealm,function(realm)
            minimumRealm=realm.value
            refresh()
        end)
    end
    refresh()
end

local function chanceText(bp)
    return string.format('%.2f%%',bp/100)
end

function M.OpenDropUpgrade(options, state, upgrade)
    local panel, width = modal(options,'equipment_drop_upgrade','掉落升级',864)
    local columnWidth = (width-2*BAND_PADDING-2*BAND_GAP)/3
    local function tableText(text, size, align, color)
        local node = label(text,size,color)
        node:SetStyle{width=columnWidth,textAlign=align}
        return node
    end
    local header = UI.Row{id='equipment_drop_upgrade_table_head',height=37,paddingHorizontal=BAND_PADDING,
        gap=BAND_GAP,alignItems='center',flexShrink=0}
    header:AddChild(tableText('装备品质',25,'left',MUTED))
    header:AddChild(tableText('当前',25,'right'))
    header:AddChild(tableText('升级后',25,'right'))
    panel:AddChild(header)
    ---@type table<number, {current: Label, next: Label}>
    local rows = {}
    local tablePanel = UI.Panel{gap=5,flexShrink=0}
    for _, def in ipairs(E.config.quality) do
        local row = band(46*1.25,'equipment_drop_odds_'..def.id)
        local frame = (GD.qById['q'..def.id] or GD.qById.q1).frame
        local quality = UI.Row{width=columnWidth,gap=8,alignItems='center',flexShrink=0}
        quality:AddChild(UI.Panel{width=32,height=32,backgroundImage=frame,backgroundFit='contain',pointerEvents='none'})
        quality:AddChild(label(def.name,27))
        local current, next = tableText('',27,'right'),tableText('',27,'right')
        row:AddChild(quality)
        row:AddChild(current)
        row:AddChild(next)
        tablePanel:AddChild(row)
        rows[def.id] = {current=current,next=next}
    end
    panel:AddChild(tablePanel)
    local footer = UI.Panel{height=160,alignItems='center',flexShrink=0,gap=8}
    local costRow = UI.Row{height=70,gap=9,justifyContent='center',alignItems='center',flexShrink=0}
    local costFrame = UI.Panel{width=70,height=70,backgroundImage=GD.qById.q2.frame,backgroundFit='contain',
        pointerEvents='none'}
    costFrame:AddChild(UI.Panel{width=70,height=70,backgroundImage=STONE,backgroundFit='contain',pointerEvents='none'})
    costRow:AddChild(costFrame)
    local costText = UI.Panel{justifyContent='center',gap=2}
    local holding = label('',24,TITLE_INK,'equipment_drop_upgrade_stones')
    local hint = label('已达最高品质',20,TITLE_INK,'equipment_drop_upgrade_blocked')
    costText:AddChild(holding)
    costText:AddChild(hint)
    costRow:AddChild(costText)
    footer:AddChild(costRow)
    local action = UI.Panel{id='equipment_drop_upgrade_confirm',width=348,height=82,flexShrink=0,
        backgroundImage='image/equipment_page/02_Button_PrimaryAction_Default_001.png',backgroundFit='contain',
        justifyContent='center',alignItems='center'}
    action:AddChild(label('升级',30,TITLE_INK))
    footer:AddChild(action)
    panel:AddChild(footer)

    local lastQuality, lastStones
    refreshUpgrade = function(now)
        local stock = now.materials.quality
        if now.quality==lastQuality and stock==lastStones then return end
        local info = E.DropUpgradeInfo(now)
        if now.quality~=lastQuality then
            for _, def in ipairs(E.config.quality) do
                local row, key = rows[def.id],'q'..def.id
                local before = info.currentOdds[key]
                local after = info.nextOdds and info.nextOdds[key]
                row.current:SetText(chanceText(before))
                row.current:SetStyle{fontColor=before==0 and MUTED or INK}
                row.next:SetText(after and chanceText(after) or '—')
                local afterColor = (not after or after==0) and MUTED or INK
                if after and after>before then afterColor=GREEN end
                row.next:SetStyle{fontColor=afterColor}
            end
        end
        holding:SetText(GD.fmtNum(stock)..' / '..(info.cost and GD.fmtNum(info.cost) or '—'))
        local atCap = info.cost==nil
        local canUpgrade = info.cost~=nil and stock>=info.cost
        action.props.onClick = not atCap and function()
            if canUpgrade then
                upgrade()
            elseif options.notify then
                options.notify('品质石不足','warning')
            end
        end or nil
        action:SetStyle{opacity=canUpgrade and 1 or 0.45}
        hint:SetVisible(atCap)
        lastQuality,lastStones = now.quality,stock
    end
    refreshUpgrade(state)
end

function M.RefreshUpgrade(state)
    if refreshUpgrade and state then refreshUpgrade(state) end
end

return M
