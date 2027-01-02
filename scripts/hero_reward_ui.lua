local UI=require("urhox-libs/UI")
local tile=require("hero_icon")
local View=require("hero_reward_view")
local Theme=require("urhox-libs/UI/Core/Theme")
local fit=require("ui_mobile_type").fit
local M={}
local gold={255,212,94,255}
local white={255,245,212,255}
local function label(id,value,size,color)
    return UI.Label{id=id,text=value,fontSize=size,lineHeight=1.12,fontWeight="bold",
        textAlign="center",verticalAlign="middle",fontColor=color or white,whiteSpace="nowrap",
        textStroke={width=1.5,color="#361807"},pointerEvents="none"}
end

-- 全屏遮罩的操作提示统一锚在屏幕下方，避开五入口，独立于卡片高度。
local function bottomHint(overlay,id,text)
    local hint=label(id,text,28)
    hint:SetStyle{position="absolute",bottom=165,width=208,height=54,alignSelf="center",verticalAlign="middle",
        backgroundColor={31,17,9,206},borderRadius=12}
    overlay:AddChild(hint)
    return hint
end

local function itemIcon(row,size)
    if row.mount then return require("ride_visual").icon(row.mount,size) end
    if row.mark then return require("hero_marks_art")(row.id,size) end
    if row.huntCard then
        local node=UI.Panel{width=size,height=size,pointerEvents="none",flexShrink=0}
        node:AddChild(UI.Panel{position="absolute",top=size*.12,left=size*.07,width=size*.86,height=size*.78,
            backgroundImage=View.huntArt(row.huntCard.huntId),backgroundFit="contain",pointerEvents="none"})
        local stars=label(nil,row.huntCard.star.."星",size*.146,gold)
        stars:SetStyle{position="absolute",left=0,top=0,width=size,height=size*.19}
        node:AddChild(stars)
        return node
    end
    if row.pet then
        return UI.Panel{backgroundImage=row.pet.art,backgroundFit="contain",width=size,height=size,pointerEvents="none"}
    end
    if row.spirit or row.equipment then
        local art=require("hero_art")
        local slot=row.equipment and row.equipment.slot or require("hero_spirit").slots[row.spirit.slot]
        local frame=UI.Panel(art.frame(slot,row.quality))
        frame:SetStyle{width=size,height=size,alignItems="center",justifyContent="center",pointerEvents="none"}
        frame:AddChild(UI.Panel{width=size*.78,height=size*.78,pointerEvents="none",
            backgroundImage=art.icon(slot,row.equipment and row.id or row.spirit.art),backgroundFit="contain"})
        return frame
    end
    if not row.rune then return tile("rewards",row.icon,size) end
    local host=UI.Panel{width=size,height=size,flexShrink=0,pointerEvents="none"}
    require("hero_rune_ui").seal(host,row.rune,row.runeGrade,size/2,size/2,size,false)
    return host
end
local fx=require("hero_item_fx")
-- 货币栏与按钮共用原图，只有奖励展示需要挂品质特效。
M.plainIcon=itemIcon
function M.itemIcon(row,size,frameSize)
    local widget=itemIcon(row,size)
    if not row.rune then fx.attach(widget,row,frameSize or size/1.5) end
    return widget
end
local function cell(row,index,inspect)
    local frame=UI.Panel{id="hero_reward_item_"..index,width=150,height=150,
        borderRadius=10,borderWidth=5,borderColor=row.border,alignItems="center",justifyContent="center",
        backgroundColor=row.pet and row.base or nil,
        backgroundGradient=not row.pet and {type="linear",direction="to-bottom",from={46,20,15,255},to=row.base} or nil,
        onClick=function(anchor)inspect(row,anchor)end}
    if row.spirit or row.equipment or row.rune then
        frame=UI.Panel{id="hero_reward_item_"..index,width=150,height=150,onClick=function(anchor)inspect(row,anchor)end}
    elseif row.mount then
        local style=require("hero_art").frame("helmet",row.quality)
        style.id,style.width,style.height="hero_reward_item_"..index,150,150
        style.alignItems,style.justifyContent="center","center"
        style.onClick=function(anchor) inspect(row,anchor) end
        frame=UI.Panel(style)
    end
    -- 绘卷卡面铺满品质框内沿，图标类物品保留原留白。
    local portrait=type(row.icon)=="string" and row.icon:match("^atlas:hero_scrolls_")
    local icon=itemIcon(row,(row.spirit or row.equipment or row.rune) and 150 or portrait and (150-2*5) or 126)
    if portrait then icon:SetStyle{borderRadius=5} end
    frame:AddChild(icon)
    if not row.rune then fx.attach(frame,row,100) end
    if row.amount~="" then
        local number=label("hero_reward_amount_"..index,row.amount,fit(row.amount,26,136,Theme.FontFace(nil,"bold")),{255,255,255,255})
        number:SetStyle{position="absolute",bottom=0,right=5,width=136,height=39,textAlign="right",textStroke={width=1.5,color="#1d0a06"}}
        frame:AddChild(number)
    end
    local outer=UI.Panel{width=180,height=row.rune and 222 or 209,alignItems="center",gap=6,pointerEvents="box-none"}
    outer:AddChild(frame)
    if row.rune then
        -- 720 宽下每列间隔 122，名称框 116。把所属神通单列，成符与碎片保持同字号。
        local rune=require("hero_rune").cfg.runes[row.rune]
        local text=row.runeGrade>0 and rune.nameCN or row.name
        local title=label("hero_reward_name_"..index,text,fit(text,21,174,Theme.FontFace(nil,"bold")))
        title:SetStyle{width=174,height=30}
        outer:AddChild(title)
        local parent=label("hero_reward_skill_"..index,require("hero_skill").byId[rune.parent].name,21,{255,207,132,255})
        parent:SetStyle{width=174,height=30}
        outer:AddChild(parent)
    else
        local face=Theme.FontFace(nil,"bold")
        local size=fit(row.name,25,174,face)
        if size<21 then
            local split=utf8.offset(row.name,math.ceil(utf8.len(row.name)/2)+1)
            local first,last=row.name:sub(1,split-1),row.name:sub(split)
            size=math.min(fit(first,21,174,face),fit(last,21,174,face))
            local name=label("hero_reward_name_"..index,first.."\n"..last,size)
            name:SetStyle{width=174,height=78,whiteSpace="normal"}
            outer:SetStyle{height=234}
            outer:AddChild(name)
        else
            local name=label("hero_reward_name_"..index,row.name,size)
            name:SetStyle{width=174,height=45}
            outer:AddChild(name)
        end
    end
    return outer
end

-- 单只到账和合成成功沿用领奖队列。只读取回执对应的展示数据，关闭时没有结算动作。
local function showcase(card,info)
    local put=require("hero_dialog").put
    local pet=info.pet
    local p=put(card,UI.Panel{id=pet and "obtain_pet" or "obtain_relic",pointerEvents="none"},360,280,720,560)
    local function text(id,value,x,y,width,size,color)
        put(p,label(id,value,size*1.5,color),x,y,width,46)
    end
    local tint=info.color
    require("hero_realm_skin").ornament(p,360,171,310,310,function(_,_,vg)
        nvgBeginPath(vg)
        nvgCircle(vg,155,155,155)
        nvgFillPaint(vg,nvgRadialGradient(vg,155,155,15,155,
            nvgRGBA(tint[1],tint[2],tint[3],180),nvgRGBA(103,48,0,0)))
        nvgFill(vg)
        nvgBeginPath(vg)
        nvgEllipse(vg,155,248,93,11)
        nvgFillColor(vg,nvgRGBA(6,16,36,140))
        nvgFill(vg)
    end)
    local w=pet and math.min(288,pet.w,208*pet.w/pet.h) or 184
    local h=pet and w*pet.h/pet.w or w
    local icon=pet and itemIcon(info,w) or info.portrait
    put(p,icon,360,264-h/2,w,h):Animate{duration=.32,keyframes={[0]={opacity=0,translateY=25},[1]={opacity=1,translateY=0}}}
    text("hero_reward_name_1",info.name,360,305,620,32,tint)
    text(nil,pet and "继承比例" or "常驻加成",360,371,500,22,gold)
    if pet then
        for i,k in ipairs({1,3,2}) do
            text("obtain_rate_"..i,("%s +%g%%"):format(({"攻击","生命","防御"})[i],pet.inherit[k]/100),
                175+(i-1)*185,419,182,24)
        end
        local skills={}
        for slot=1,4 do
            local skill=require("hero_pet_growth").skill({s=pet,level=1,step=1,aura=1},slot)
            if skill then skills[#skills+1]=skill end
        end
        local span=math.min(188,684/math.max(1,#skills))
        for i,skill in ipairs(skills) do
            local x=360+(i-(#skills+1)/2)*span
            require("hero_fullscreen").glyph(p,skill.icon,x-56,492,48)
            text("obtain_skill_"..i,skill.name,x+24,492,span-54,math.min(22,math.floor((span-56)/utf8.len(skill.name))))
        end
    else
        for i,value in ipairs(info.attrs) do
            text("obtain_attr_"..i,value,360,456+(i-(#info.attrs+1)/2)*55,650,25)
        end
    end
end

local function render(root,rows,preview,advance,inspect,more,heading,info)
    local summary=type(heading)=="table" and heading
    if summary then heading=summary.title end
    local overlay=UI.Panel{id="hero_reward_sheet",position="absolute",left=0,top=0,
        width="100%",height="100%",zIndex=root.heroShopRaised and 11100 or 620,backgroundColor={0,0,0,190},
        alignItems="center",justifyContent="center",onClick=advance}
    local length=math.ceil(#rows/5)
    local lineHeight=222
    for _,row in ipairs(rows) do
        if row.rune or utf8.len(row.name)>6 then lineHeight=252;break end
    end
    local card=UI.Panel{id="hero_reward_card",width="100%",height=info and 840 or 120+length*lineHeight+(summary and (summary.note and 124 or 62) or 0),
        borderBottomWidth=3,borderColor={243,176,70,255},
        backgroundGradient={type="linear",direction="to-bottom",from={138,63,16,229},to={59,22,11,219}},
        alignItems="center",justifyContent="center",paddingTop=45,pointerEvents="box-none"}
    -- 云纹贴近标题，金线平分剩余空间，避免短标题沿用长标题的空白。
    local head=UI.Row{position="absolute",top=-56,width="100%",height=112,alignItems="center",
        justifyContent="center",paddingHorizontal=heading and 17 or 0,gap=15,pointerEvents="none"}
    local function line()
        return UI.Panel{width=heading and 0 or 206,flexGrow=heading and 1 or 0,height=3,backgroundColor=gold}
    end
    head:AddChild(line())
    head:AddChild(tile("rewards",16,68))
    local title=label("hero_reward_title",heading or (preview and "奖励预览" or "恭喜获得"),info and 51 or heading and 35 or 55,{255,239,143,255})
    if heading then title:SetStyle{maxWidth=760,flexShrink=0} end
    title:SetStyle{textStroke={width=1.5,color="#7A2D00"}}
    head:AddChild(title)
    head:AddChild(tile("rewards",16,68))
    head:AddChild(line())
    card:AddChild(head)
    if info then showcase(card,info) end
    if summary then card:AddChild(label("hero_reward_result",summary.result,34,gold)) end
    for r=1,length do
        local line=UI.Row{width=math.min(5,#rows)*183,height=lineHeight,pointerEvents="box-none",gap=3}
        for i=(r-1)*5+1,math.min(r*5,#rows) do line:AddChild(cell(rows[i],i,inspect)) end
        card:AddChild(line)
    end
    if summary and summary.note then card:AddChild(label("hero_reward_note",summary.note,31,{169,255,170,255})) end
    overlay:AddChild(card)
    overlay.actionHint=bottomHint(overlay,"hero_reward_hint",more and "点击继续" or "点击关闭")
    root:AddChild(overlay)
    return overlay
end

-- 队列只消费展示页，点击、关闭、查看详情不会再次发奖。
local function display(root,queue)
    local page=queue[1]
    local overlay,detail
    local function advance()
        if detail or not overlay then return end
        overlay:Destroy()
        overlay=nil
        table.remove(queue,1)
        if queue[1] then display(root,queue) end
    end
    local function inspect(row,anchor)
        if detail or not overlay or root.heroItemDetail then return end
        overlay.actionHint:SetVisible(false)
        detail=true
        require("hero_item_access_ui").detail(root,row.id,anchor,function()
            detail=nil
            if overlay then overlay.actionHint:SetVisible(true) end
        end,row.powerUid,row.markUid,advance)
    end
    if page.victory then
        overlay=require("hero_rift_settle_ui")(root,page.rows,advance,inspect,M.itemIcon,page.setupScroll)
    else
        overlay=render(root,page.rows,page.preview,advance,inspect,page.more,page.heading,page.showcase)
    end
    if page.autoClose then
        local delay=page.victory and require("hero_rift_config").season[1].autoNextSeconds or 2
        local elapsed,last=0
        local function countdown()
            if not page.victory then return end
            local n=math.ceil(delay-elapsed)
            if n==last or n<=0 then return end
            last=n
            overlay.actionHint:SetText(string.format("点击空白处关闭（%d）",n))
        end
        countdown()
        function overlay:Update(dt)
            if detail then return end
            elapsed=elapsed+dt
            if elapsed>=delay then
                self.Update=nil
                advance()
                if page.nextRun and not queue[1] then page.nextRun() end
            else
                countdown()
            end
        end
    end
end

function M.isOpen(root)
    return root.heroRewardQueue~=nil and #root.heroRewardQueue>0
end

local function push(root,page)
    local queue=root.heroRewardQueue or {}
    root.heroRewardQueue=queue
    queue[#queue+1]=page
    if #queue==1 then display(root,queue) end
end

function M.enqueueRiftVictory(root,receipt,setupScroll,nextRun,autoClose)
    if receipt.failed or receipt.duplicate then return end
    push(root,{victory=true,rows=View.riftRows(receipt),setupScroll=setupScroll,
        autoClose=autoClose or nextRun~=nil,nextRun=nextRun})
end

function M.relic(root,name,grade,portrait,attrs)
    push(root,{rows={},heading="灵宝合成成功",showcase={name=name,portrait=portrait,attrs=attrs,
        color=({{121,204,255,255},{212,147,255,255},{255,180,57,255},{255,152,103,255}})[grade]}})
end

function M.enqueue(root,ok,receipt,preview,heading)
    local pages=View.pages(ok,receipt)
    local one=#pages==1 and #pages[1]==1 and pages[1][1]
    if not preview and not heading and one and one.pet and one.count==1 then
        push(root,{rows={},heading="获得灵宠",autoClose=receipt.autoClose,
            showcase={name=one.name,pet=one.pet,color=View.petPalette(one.pet).fill}})
        return
    end
    for i,rows in ipairs(pages) do
        push(root,{rows=rows,preview=preview,more=i<#pages,autoClose=receipt.autoClose,heading=heading})
    end
end
return M
