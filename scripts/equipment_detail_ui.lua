-- 单件装备详情的展示层。真实装备系统接入后通过 Open(item, options) 传入实例。
-- 本模块不生成装备、不修改存档；预览数据只供本地检查。
local UI = require('urhox-libs/UI')
local Theme = require('urhox-libs/UI/Core/Theme')
local GD = require('gamedata')
local LevelBadge = require('ui_item_level_badge')
local Icons = require('equipment_icons')
local M = {overlay = nil}

local WHITE = {244, 235, 214, 255}
local GOLD = {226, 190, 125, 255}
local GREEN = {115, 207, 100, 255}
local MUTED = {151, 150, 148, 255}

function M.StyleActionButton(button, caption, gold, renderSlices)
    button:SetStyle{backgroundImage=gold and 'image/hz_btn_04.png' or 'image/jb_btn_03.png',
        backgroundFit='sliced',backgroundSlice={16,20,16,20},backgroundColor={0,0,0,0},
        borderWidth=0,borderRadius=0}
    if renderSlices then button.RenderSlicedImage=renderSlices end
    caption:SetStyle{fontColor={65,48,29,255},textStroke=false}
end

local function label(text, size, color)
    return UI.Label {text=text, fontSize=size, fontColor=color or WHITE,
        fontFamily='sans', flexShrink=0, whiteSpace='nowrap'}
end

function M.Close()
    if M.overlay then M.overlay:Destroy(); M.overlay=nil end
end

function M.FitVertical(options, desiredHeight, screenInset, offset)
    local minimumTop = math.max(screenInset, options.modalTop and options.modalTop() or screenInset)
    local height = math.min(desiredHeight, math.max(1, options.sh-minimumTop-screenInset))
    local centered = (options.sh-height)/2+(offset or 0)
    local top = math.max(minimumTop, math.min(centered,options.sh-height-screenInset))
    return top,height
end

--- item: name, realm, quality (q1..q8), icon, enhancement or gemLevel, baseLines,
--- affixLines, sockets, mainText; strings are display-ready.
--- options: root, sw, sh, setupScroll, notify, onEquip, onEnhance.
function M.Open(item, options)
    M.Close()
    if not item or not options or not options.root then return end
    local q = GD.qById[item.quality or 'q1']
    local color = q and q.rgba or {184,196,206,255}
    local rainbow = item.quality == 'q8'
    local instance,err=UI.LoadJSON('ui/equipment-detail.ui.json')
    assert(instance,'加载装备详情 UI 失败: '..tostring(err))
    local function find(id) return assert(instance:Find(id),'装备详情 UI 缺少 '..id) end
    local overlay=assert(instance:GetRoot())
    overlay:SetStyle{width=options.sw,height=options.sh}
    local panel=find('equipment_detail_panel')
    local offsetX=(tonumber(panel.props.left) or 90)-90
    local offsetY=(tonumber(panel.props.top) or 235)-235
    local width=math.min(tonumber(panel.props.width) or 900,options.sw-32)
    local x=(options.sw-width)/2+offsetX
    panel:SetStyle{left=x,width=width,borderColor=rainbow and {192,157,190,255} or color}
    -- 品质色由四边向内淡出；中间保持原底色。
    local shades = {{color[1],color[2],color[3]}}
    if rainbow then
        local stops={{240,91,92},{239,168,74},{230,216,82},{107,205,120},
            {80,181,224},{129,139,225},{205,116,215}}
        shades={}
        for i=0,27 do
            local progress=i/27*(#stops-1)
            local left=math.min(#stops-1,math.floor(progress)+1)
            local mix=progress-(left-1)
            local a,b=stops[left],stops[left+1]
            shades[#shades+1]={math.floor(a[1]+(b[1]-a[1])*mix+0.5),
                math.floor(a[2]+(b[2]-a[2])*mix+0.5),math.floor(a[3]+(b[3]-a[3])*mix+0.5)}
        end
    end
    local partWidth=width/#shades
    local function fade(shade,direction)
        return {type='linear',direction=direction,
            from={shade[1],shade[2],shade[3],70},to={shade[1],shade[2],shade[3],0}}
    end
    for i,shade in ipairs(shades) do
        panel:AddChild(UI.Panel{position='absolute',left=(i-1)*partWidth,top=0,width=partWidth,height=160,
            pointerEvents='none',backgroundGradient=fade(shade,'to-bottom')})
        panel:AddChild(UI.Panel{position='absolute',left=(i-1)*partWidth,bottom=0,width=partWidth,height=160,
            pointerEvents='none',backgroundGradient=fade(shade,'to-top')})
    end
    panel:AddChild(UI.Panel{position='absolute',left=0,top=0,bottom=0,width=110,
        pointerEvents='none',backgroundGradient=fade(shades[1],'to-right')})
    panel:AddChild(UI.Panel{position='absolute',right=0,top=0,bottom=0,width=110,
        pointerEvents='none',backgroundGradient=fade(shades[#shades],'to-left')})
    -- 图片只承担边框；下层细线在分数缩放时遮住九宫片之间的透明接缝。
    local border = UI.Panel {id='equipment_detail_quality_border',position='absolute',left=0,right=0,top=0,bottom=0,
        backgroundImage=rainbow and 'image/equipment_detail/frame_rainbow.png' or 'image/equipment_detail/frame_white.png',
        backgroundFit='sliced',backgroundSlice=rainbow and {80,80,80,80} or {8,8,8,8},
        imageTint=rainbow and {255,255,255,255} or color,pointerEvents='none'}
    panel:AddChild(border)
    find('equipment_detail_title'):SetVisible(item.isItem==true)
    local close=find('equipment_detail_close')
    close.props.onClick=function() M.Close() end

    local innerWidth = width-90
    local scroll=find('equipment_detail_scroll')
    if not item.isItem then scroll:SetStyle{top=24} end
    if options.onInherit then scroll:SetStyle{bottom=150} end
    if options.setupScroll then options.setupScroll(scroll) end
    local body = UI.Panel {width=innerWidth,flexShrink=0,padding=0,gap=0}
    local totalHeight = 0
    local function add(node, h) body:AddChild(node); totalHeight=totalHeight+h end
    local function space(h) add(UI.Panel{height=h,flexShrink=0},h) end
    local function heading(text)
        space(16)
        local bar=UI.Panel{width=innerWidth,height=46,flexShrink=0,paddingHorizontal=12,justifyContent='center',
            backgroundGradient={type='linear',direction='to-right',from={35,72,59,220},to={20,19,20,0}}}
        bar:AddChild(UI.Label{text=text,fontSize=29,fontColor=GOLD,fontWeight='bold',flexShrink=0})
        add(bar,46)
        add(UI.Panel{width=innerWidth,height=1,backgroundColor={145,119,77,180},flexShrink=0},1)
        space(10)
    end
    local function line(text, tone)
        local current = ''
        local fontSize, fontFace = Theme.FontSize(26), Theme.FontFace(nil, 'normal')
        local function addLine(value)
            add(UI.Label{text=value,width=innerWidth,height=44,fontSize=26,fontColor=tone or WHITE,flexShrink=0},44)
        end
        for _, code in utf8.codes(text) do
            local ch = utf8.char(code)
            if ch == '\n' then
                addLine(current); current = ''
            else
                if current ~= '' and UI.MeasureTextWidth(current..ch,fontSize,fontFace)+8 > innerWidth then
                    addLine(current); current = ''
                end
                current = current..ch
            end
        end
        if current ~= '' or text == '' or text:sub(-1) == '\n' then addLine(current) end
    end
    local header,headerErr=UI.LoadJSON('ui/equipment-detail-header.ui.json')
    assert(header,'加载装备详情头部 UI 失败: '..tostring(headerErr))
    local top=assert(header:GetRoot())
    local icon=assert(header:Find('equipment_detail_quality_icon'))
    icon:SetStyle{backgroundImage=(q and q.frame) or GD.qById.q1.frame}
    if item.icon then icon:AddChild(UI.Panel{width=138,height=138,backgroundImage=item.icon,backgroundFit='contain',pointerEvents='none'})
    elseif item.iconText then icon:AddChild(label(item.iconText,24,WHITE)) end
    local enhancement=item.enhancement or 0
    if item.gemLevel then
        icon:AddChild(LevelBadge.Create('Lv'..item.gemLevel,'equipment_detail_level'))
    elseif enhancement>0 then
        icon:AddChild(LevelBadge.Create('+'..enhancement,'equipment_detail_level'))
    end
    local info=assert(header:Find('equipment_detail_info'))
    info:SetStyle{width=innerWidth-170}
    if not item.isItem then
        assert(header:Find('equipment_detail_name_row')):SetStyle{width=innerWidth-230}
    end
    local nameLabel=assert(header:Find('equipment_detail_item_name'))
    nameLabel:SetText(item.name or '装备')
    nameLabel:SetStyle{fontColor=color}
    local lock=assert(header:Find('equipment_detail_lock'))
    lock:SetVisible(options.onLock~=nil or item.locked==true)
    lock.props.onClick=options.onLock
    local lockImage=assert(header:Find('equipment_detail_lock_image'))
    lockImage:SetStyle{backgroundImage=item.locked and 'image/df_ys_21.png' or 'image/df_ys_21_2.png'}
    local realmLabel=assert(header:Find('equipment_detail_realm'))
    if item.realm then realmLabel:SetText('穿戴境界：'..item.realm) end
    realmLabel:SetVisible(item.realm~=nil)
    assert(header:Find('equipment_detail_main_text')):SetText(item.mainText or '')
    add(top,180)
    if item.isItem then
        heading('道具描述')
        for _,description in ipairs(item.descriptionLines or {}) do line(description) end
        space(28)
    else
    if item.baseLines and #item.baseLines>0 then
    heading('基础属性')
    for _,entry in ipairs(item.baseLines) do
        local row=UI.Row {height=44,gap=10,flexShrink=0}
        row:AddChild(label(entry.name..'  '..entry.base,26,WHITE))
        if entry.bonus then row:AddChild(label('(+'..entry.bonus..')',26,GREEN)) end
        add(row,44)
    end
    end
    if item.affixLines and #item.affixLines>0 then
    heading('随机词条')
    for _,text in ipairs(item.affixLines) do line(text) end
    end
    if item.sockets and #item.sockets>0 then
    heading('镶嵌孔')
    for _,socket in ipairs(item.sockets) do
        if socket.level then
            local row=UI.Row{height=72,gap=16,alignItems='center',flexShrink=0}
            local quality=GD.qById[socket.quality or 'q1'] or GD.qById.q1
            local textColor=quality==GD.qById.q1 and WHITE or quality.rgba
            local frame=UI.Panel{width=64,height=64,flexShrink=0,backgroundImage=quality.frame,
                backgroundFit='fill',justifyContent='center',alignItems='center',pointerEvents='none'}
            if socket.icon then
                frame:AddChild(UI.Panel{width=56,height=56,backgroundImage=socket.icon,backgroundFit='contain',pointerEvents='none'})
            end
            row:AddChild(frame)
            row:AddChild(label(socket.name..'(Lv '..socket.level..')',26,textColor))
            row:AddChild(label(socket.effectText,26,textColor))
            add(row,72)
        else
            local text=socket.state=='locked' and '未解锁' or '空镶嵌孔'
            line('◇  '..text,MUTED)
        end
    end
    end
    space(28)
    end
    body:SetStyle{height=totalHeight};scroll:AddChild(body)
    local top,height=M.FitVertical(options,math.min(1450,scroll.props.top+totalHeight+scroll.props.bottom),24,offsetY)
    panel:SetStyle{height=height,top=top}
    local bottom=find('equipment_detail_actions')
    local actions = {}
    if item.isItem then
        if options.onUse then actions[#actions+1] = {options.useText or '使用',options.onUse,'use'} end
        if options.onEnhance then actions[#actions+1] = {'升级',options.onEnhance,'enhance'} end
    else
        if options.onEnhance then actions[#actions+1] = {'强化',options.onEnhance,'enhance'} end
        if options.onSockets then actions[#actions+1] = {'镶嵌',options.onSockets,'sockets'} end
        if options.onEquip then actions[#actions+1] = {options.equipText or '装备',options.onEquip,'equip'} end
    end
    if options.onReplace then actions[#actions+1] = {'替换',options.onReplace,'replace'} end
    if options.onDismantle then actions[#actions+1] = {'分解',options.onDismantle,'dismantle'} end
    if options.onInherit then
        actions[#actions+1] = {'继承穿戴',options.onInherit,'inherit'}
        local cost=label('继承并穿戴需要 '..tostring(options.inheritCost)..' 强化石',22,MUTED)
        cost:SetStyle{position='absolute',left=40,right=40,bottom=100,height=28,textAlign='center'}
        panel:AddChild(cost)
    end
    for _,id in ipairs({'use','enhance','sockets','equip','replace','dismantle','inherit'}) do
        find('equipment_detail_action_'..id):SetVisible(false)
    end
    for index,spec in ipairs(actions) do
        local button=find('equipment_detail_action_'..spec[3])
        local buttonLabel=find('equipment_detail_action_label_'..spec[3])
        button:SetVisible(true)
        button.props.onClick=function() spec[2](item) end
        buttonLabel:SetText(spec[1])
        if options.useActionArt then M.StyleActionButton(button,buttonLabel,index==2,options.renderSlices) end
        if #actions<=3 then buttonLabel:SetStyle{fontSize=28} end
    end
    overlay.props.onClick=function() M.Close() end
    panel.props.onClick=function() end
    options.root:AddChild(overlay); M.overlay=overlay
end

function M.OpenPreview(options, qualityIndex)
    local index=qualityIndex or 3
    local q=GD.qById['q'..index]
    local balance=require('equipment_attribute_balance')
    local gem=assert(balance.Gem('attack'))
    M.Open({name=(q and q.name or '凡品')..'武器',realm='筑基一阶',quality='q'..index,icon='image/equit/petequip_2101.png',
        enhancement=15,mainText='攻击 19,200',baseLines={{name='攻击',base='9,600',bonus='9,600'}},
        affixLines={'烈阳斩等级 +1','暴击值 +12'},
        sockets={{name=gem.name,icon=Icons.Gem(gem.id),quality='q'..gem.quality,level=gem.level,
            effectText=balance.names[gem.attr]..' +'..GD.fmtNum(gem.value)}, {}}},options)
end

return M
