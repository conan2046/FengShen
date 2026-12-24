-- 技能宝石详情和共用操作按钮样式。
local UI = require('urhox-libs/UI')
local Theme = require('urhox-libs/UI/Core/Theme')
local GD = require('gamedata')
local LevelBadge = require('ui_item_level_badge')
local M = {overlay = nil}

local WHITE = {244, 235, 214, 255}
local GOLD = {226, 190, 125, 255}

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

function M.Open(item, options)
    M.Close()
    if not item or not options or not options.root then return end
    local q = GD.qById[item.quality or 'q1']
    local color = q and q.rgba or {184,196,206,255}
    local instance,err=UI.LoadJSON('ui/equipment-detail.ui.json')
    assert(instance,'加载技能宝石详情 UI 失败: '..tostring(err))
    local function find(id) return assert(instance:Find(id),'技能宝石详情 UI 缺少 '..id) end
    local overlay=assert(instance:GetRoot())
    overlay:SetStyle{width=options.sw,height=options.sh}
    local panel=find('equipment_detail_panel')
    local offsetX=(tonumber(panel.props.left) or 90)-90
    local offsetY=(tonumber(panel.props.top) or 235)-235
    local width=math.min(tonumber(panel.props.width) or 900,options.sw-32)
    local x=(options.sw-width)/2+offsetX
    panel:SetStyle{left=x,width=width,borderColor=color}
    -- 品质色由四边向内淡出；中间保持原底色。
    local shades = {{color[1],color[2],color[3]}}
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
        backgroundImage='image/equipment_detail/frame_white.png',
        backgroundFit='sliced',backgroundSlice={8,8,8,8},
        imageTint=color,pointerEvents='none'}
    panel:AddChild(border)
    find('equipment_detail_title'):SetVisible(true)
    local close=find('equipment_detail_close')
    close.props.onClick=function() M.Close() end

    local innerWidth = width-90
    local scroll=find('equipment_detail_scroll')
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
    assert(header,'加载技能宝石详情头部 UI 失败: '..tostring(headerErr))
    local top=assert(header:GetRoot())
    local icon=assert(header:Find('equipment_detail_quality_icon'))
    icon:SetStyle{backgroundImage=(q and q.frame) or GD.qById.q1.frame}
    if item.icon then icon:AddChild(UI.Panel{width=138,height=138,backgroundImage=item.icon,backgroundFit='contain',pointerEvents='none'})
    elseif item.iconText then icon:AddChild(label(item.iconText,24,WHITE)) end
    if item.gemLevel then
        icon:AddChild(LevelBadge.Create('Lv'..item.gemLevel,'equipment_detail_level'))
    end
    local info=assert(header:Find('equipment_detail_info'))
    info:SetStyle{width=innerWidth-170}
    local nameLabel=assert(header:Find('equipment_detail_item_name'))
    nameLabel:SetText(item.name or '技能宝石')
    nameLabel:SetStyle{fontColor=color}
    local lock=assert(header:Find('equipment_detail_lock'))
    lock:SetVisible(item.locked==true)
    assert(header:Find('equipment_detail_main_text')):SetText(item.mainText or '')
    add(top,180)
    heading('道具描述')
    for _,description in ipairs(item.descriptionLines or {}) do line(description) end
    space(28)
    body:SetStyle{height=totalHeight};scroll:AddChild(body)
    local top,height=M.FitVertical(options,math.min(1450,scroll.props.top+totalHeight+scroll.props.bottom),24,offsetY)
    panel:SetStyle{height=height,top=top}
    local action=find('equipment_detail_action_use')
    action:SetVisible(options.onUse~=nil)
    action.props.onClick=options.onUse
    local caption=find('equipment_detail_action_label_use')
    caption:SetText(options.useText or '使用')
    caption:SetStyle{fontSize=28}
    overlay.props.onClick=function() M.Close() end
    panel.props.onClick=function() end
    options.root:AddChild(overlay); M.overlay=overlay
end

return M
