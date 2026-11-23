-- 单件装备详情的展示层。真实装备系统接入后通过 Open(item, options) 传入实例。
-- 本模块不生成装备、不修改存档；预览数据只供本地检查。
local UI = require('urhox-libs/UI')
local GD = require('gamedata')
local M = {overlay = nil}

local WHITE = {244, 235, 214, 255}
local GOLD = {226, 190, 125, 255}
local GREEN = {115, 207, 100, 255}
local MUTED = {151, 150, 148, 255}

local function label(text, size, color)
    return UI.Label {text=text, fontSize=size, fontColor=color or WHITE,
        fontFamily='sans', flexShrink=0, whiteSpace='nowrap'}
end

function M.Close()
    if M.overlay then M.overlay:Destroy(); M.overlay=nil end
end

--- item: name, quality (q1..q8), icon, enhancement, baseLines,
--- affixLines, sockets, runewordText, mainText; strings are display-ready.
--- options: root, sw, sh, setupScroll, notify, onEquip, onEnhance.
function M.Open(item, options)
    M.Close()
    if not item or not options or not options.root then return end
    local q = GD.qById[item.quality or 'q1']
    local color = q and q.rgba or {184,196,206,255}
    local rainbow = item.quality == 'q8'
    local width = math.min(900, options.sw-32)
    local height = math.min(1450, options.sh-48)
    local x, y = (options.sw-width)/2, (options.sh-height)/2
    local overlay = UI.Panel {id='equipment_detail_overlay', position='absolute', left=0, top=0,
        width=options.sw, height=options.sh, zIndex=350, backgroundColor={0,0,0,170}}
    local panel = UI.Panel {id='equipment_detail_panel', position='absolute', left=x, top=y,
        width=width, height=height, backgroundColor={20,19,20,252}, borderWidth=1,
        borderColor=rainbow and {192,157,190,255} or color}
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
    local title = label(item.preview and '装备详情 · 示例' or '装备详情',36,GOLD)
    title:SetStyle{position='absolute',left=75,right=75,top=22,height=56,textAlign='center'}
    panel:AddChild(title)
    local close = UI.Panel {id='equipment_detail_close',position='absolute',right=24,top=20,
        width=60,height=60,backgroundColor={44,35,25,255},borderWidth=2,borderColor=GOLD,
        justifyContent='center',alignItems='center',onClick=function() M.Close() end}
    close:AddChild(label('×',28,GOLD))
    panel:AddChild(close)

    local innerWidth = width-90
    local scroll = UI.ScrollView {id='equipment_detail_scroll',position='absolute',left=40,right=40,
        top=95,bottom=options.onInherit and 150 or 118,scrollY=true,scrollX=false,showScrollbar=false,padding=0,borderWidth=0}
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
        add(UI.Label{text=text,width=innerWidth,height=44,fontSize=26,fontColor=tone or WHITE,flexShrink=0},44)
    end
    local top = UI.Row {height=180,gap=20,alignItems='center',flexShrink=0}
    local icon = UI.Panel {id='equipment_detail_quality_icon',width=150,height=150,flexShrink=0,
        backgroundImage=(q and q.frame) or GD.qById.q1.frame,backgroundFit='fill',
        justifyContent='center',alignItems='center'}
    if item.icon then icon:AddChild(UI.Panel{width=138,height=138,backgroundImage=item.icon,backgroundFit='contain',pointerEvents='none'})
    elseif item.iconText then icon:AddChild(label(item.iconText,24,WHITE)) end
    local info = UI.Panel {width=innerWidth-170,height=155,justifyContent='center',gap=12,flexShrink=0}
    local nameLabel=label((item.name or '装备')..((item.enhancement or 0)>0 and (' +'..item.enhancement) or ''),30,color)
    nameLabel.id='equipment_detail_item_name';nameLabel.props.id=nameLabel.id;info:AddChild(nameLabel)
    info:AddChild(label(item.mainText or '',38,WHITE));top:AddChild(icon);top:AddChild(info);add(top,180)
    heading('基础属性   强化+'..tostring(item.enhancement or 0))
    for _,entry in ipairs(item.baseLines or {}) do
        local row=UI.Row {height=44,gap=10,flexShrink=0}
        row:AddChild(label(entry.name..'  '..entry.base,26,WHITE))
        row:AddChild(label('(+'..entry.bonus..')',26,GREEN));add(row,44)
    end
    heading('随机词条')
    for _,text in ipairs(item.affixLines or {}) do line(text) end
    if not item.affixLines or #item.affixLines==0 then line('暂无词条',MUTED) end
    heading('镶嵌孔')
    for index,socket in ipairs(item.sockets or {}) do
        local text = socket.state == 'locked' and '未解锁' or (socket.name or '空镶嵌孔')
        line(tostring(index)..'  ◇  '..text,socket.name and socket.state ~= 'locked' and WHITE or MUTED)
    end
    if not item.sockets or #item.sockets==0 then line('无镶嵌孔',MUTED) end
    heading('符文之语'); line(item.runewordText or '未激活',MUTED); space(28)
    body:SetStyle{height=totalHeight};scroll:AddChild(body);panel:AddChild(scroll)
    local bottom = UI.Row {position='absolute',left=40,right=40,bottom=26,height=68,gap=18,justifyContent='center'}
    local actions = {{'强化',options.onEnhance,'enhance'},{options.equipText or '装备',options.onEquip,'equip'}}
    if options.onSockets then actions[#actions+1] = {'镶嵌',options.onSockets,'sockets'} end
    if options.onInherit then
        actions[#actions+1] = {'继承穿戴',options.onInherit,'inherit'}
        local cost=label('继承并穿戴需要 '..tostring(options.inheritCost)..' 强化石',22,MUTED)
        cost:SetStyle{position='absolute',left=40,right=40,bottom=100,height=28,textAlign='center'}
        panel:AddChild(cost)
    end
    for _,spec in ipairs(actions) do
        local button=UI.Panel{id='equipment_detail_action_'..spec[3],width=(width-100-(#actions-1)*18)/#actions,height=68,borderWidth=2,borderColor=GOLD,borderRadius=8,
            backgroundColor=spec[1]=='强化' and {38,90,69,255} or {155,105,43,255},justifyContent='center',alignItems='center',
            onClick=function() if spec[2] then spec[2](item) elseif options.notify then options.notify('装备功能尚未开放') end end}
        button:AddChild(label(spec[1],#actions>3 and 23 or 28,WHITE))
        bottom:AddChild(button)
    end
    panel:AddChild(bottom)
    overlay.props.onClick=function() M.Close() end
    panel.props.onClick=function() end
    overlay:AddChild(panel); options.root:AddChild(overlay); M.overlay=overlay
end

function M.OpenPreview(options, qualityIndex)
    local index=qualityIndex or 3
    local q=GD.qById['q'..index]
    M.Open({preview=true,name='筑基一阶 · '..(q and q.name or '凡品')..'武器',quality='q'..index,icon='image/equit/petequip_2101.png',
        enhancement=15,mainText='攻击 19,200',baseLines={{name='攻击',base='9,600',bonus='9,600'}},
        affixLines={'烈阳斩等级 +1','暴击值 +12'},sockets={{name='攻击宝石'},{}},runewordText='未激活'},options)
end

return M
