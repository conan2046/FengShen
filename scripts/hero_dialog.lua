-- 自动设置和功课窗共用同一套 720 宽逻辑坐标、按钮和文本测量。
local UI=require("urhox-libs/UI")
local skin=require("hero_realm_skin")
local ink={74,39,19,255}
local white={255,247,210,255}
local textInset=require("gameui_layout").TEXT_SAFE/1.5
local function put(root,o,x,y,w,h)
    -- 单行居中文字向两端扩展裁切框，不移动文字中心或改变按钮热区。
    if o.props.textAlign=="center" and o.props.whiteSpace=="nowrap" and o.props.pointerEvents=="none" then
        w=w+2*textInset
    end
    o:SetStyle{position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,width=w*1.5,height=h*1.5}
    root:AddChild(o)
    return o
end
local function selection(p,x,y,w,h)
    return put(p,require("ui_atlas_images").selectionFrame(),x,y,w,h or w)
end
-- 已有孔位或品质框时只画加号，货币和步进按钮仍用蓝色圆底。
local symbols={help="jb_ys_05",info="jb_ys_09",slotPlus="js_ys_01"}
local function symbol(p,kind,x,y,size)
    if kind=="plus" or kind=="minus" then
        local assets=require("gamedata").cfg.assets
        -- 减号原帧有透明边距，沿用世界等级页的实显比例。热区由宿主控制。
        local side=kind=="minus" and size*82/66 or size
        return put(p,UI.Panel{backgroundImage=kind=="minus" and assets.ui_btn_minus or assets.ui_btn_plus,
            backgroundFit="contain",pointerEvents="none"},x,y,side,side)
    end
    return put(p,UI.Panel{backgroundImage="atlas:common:image__"..symbols[kind],
        backgroundFit="contain",pointerEvents="none"},x,y,size,size)
end
local function label(str,n,col,stroke,id)
    return UI.Label{id=id,text=str,fontSize=n,fontWeight="bold",lineHeight=1.1,fontColor=col or ink,
        whiteSpace="nowrap",textAlign="center",verticalAlign="middle",pointerEvents="none",
        textStroke=stroke and {width=1.5,color=stroke}}
end
-- 数字和斜杠的可见中心比字体中线高约 2 个设计像素。仅在创建条内文字时补偿一次。
local function progressText(caption)
    caption:SetStyle{top=(caption.props.top or 0)+2}
    return caption
end
local function card(parent,x,y,w,h,opt,id,onBlank)
    local c=put(parent,UI.Panel{id=id,onClick=onBlank or function()end},x,y,w,h)
    skin.paper(c,opt)
    return c
end
local Theme=require("urhox-libs/UI/Core/Theme")
-- 首页和牧场共用同一帧火焰。左右两半按原图集比例裁切，战力变化只更新文字。
local function powerBadge(parent,x,y,w,prefix,id)
    local k,h=w/300,w*96/370
    local host=put(parent,UI.Panel{id=id and id.."_bar",pointerEvents="none"},x,y,w,h)
    for i=0,1 do
        local clip=put(host,UI.Panel{pointerEvents="none",overflow="hidden"},w/2,h/2,w,h)
        local frame=put(clip,UI.Panel{pointerEvents="none",backgroundFit="fill",
            backgroundImage="image/effects/combat_power/efx_main_zhanlitisheng_down.png"},
            (420-i*372)*w/370,-324*w/370,844*w/370,844*w/370)
        if i==1 then
            local render=frame.Render
            function frame:Render(ctx)
                local l=clip:GetAbsoluteLayout()
                nvgSave(ctx);nvgTranslate(ctx,2*l.x+l.w,0);nvgScale(ctx,-1,1)
                render(self,ctx)
                nvgRestore(ctx)
            end
        end
    end
    local caption=label("",30*k*1.11,{255,223,126,255},"#6c260c",id)
    put(host,caption,w/2,h/2+18*k,256*k,30*1.55*k)
    function host:SetPower(value)
        local s=prefix..require("hero_power").format(tostring(value))
        if caption.props.text==s then return end
        local face=Theme.FontFace(nil,"bold")
        local size=30
        while size>20 and UI.MeasureTextWidth(s,Theme.FontSize(size*k*1.11),face)>244*k*1.5 do size=size-1 end
        caption:SetStyle{fontSize=size*k*1.11}
        caption:SetText(s)
    end
    return host
end
local font="sans"
local function word(p,s,x,y,w,h,size,color,stroke,align)
    local n=label(s,size,color,stroke)
    local weight="normal"
    local face=Theme.FontFace(font,weight)
    n:SetStyle{fontFamily=font,fontWeight=weight}
    while size>10 and UI.MeasureTextWidth(s,Theme.FontSize(size),face)>w*1.5-3 do size=size-.5 end
    n:SetStyle{fontSize=size,textAlign=align or "center",fontWeight=weight}
    return put(p,n,x,y,w,h)
end
local function rect(p,x,y,w,h,bg,border,r)
    return put(p,UI.Panel{backgroundColor=bg,borderColor=border,borderWidth=border and 2.5 or 0,
        borderRadius=r or 4,pointerEvents="none"},x,y,w,h)
end

-- 热区独立于文字，下划线按自适应后的实测字宽绘制。
local function link(p,id,s,x,y,w,h,size,click,color,stroke)
    color=color or "#126395"
    local b=put(p,UI.Panel{id=id,onClick=click},x,y,w,h)
    local n=word(b,s,w/2,h/2-1,w-6,h,size,color,stroke)
    local width=UI.MeasureTextWidth(s,Theme.FontSize(n.props.fontSize),Theme.FontFace(font,"normal"))/1.5
    rect(b,w/2,h/2+n.props.fontSize*.52,math.min(width,w-6),1.5,color)
    return b
end
-- 空背包的提示和操作按实际字宽整体居中，只有带下划线的文字响应点击。
local function emptyLink(p,id,hint,x,y,w,click)
    local action="立即前往"
    local face=Theme.FontFace(font,"normal")
    local size=24
    local function width(s)
        return math.ceil(UI.MeasureTextWidth(s,Theme.FontSize(size),face)/1.5)
    end
    while size>18 and width(hint)+width(action)+18>w do size=size-1 end
    local tail=width(action)+16
    local lead=math.min(w-tail,width(hint)+2)
    word(p,hint,x-tail/2,y-1,lead,60,size,"#325D80")
    return link(p,id,action,x+lead/2,y,tail,60,size,click,"#147348")
end
local function btn(parent,id,text,x,y,cancel,callback,compact)
    local w,h=compact and 122 or 177,compact and 50 or 66
    local item=put(parent,UI.Panel{id=id,onClick=callback},x,y,w,h)
    local caption=word(item,text,w/2,h/2,w-17,h-13,compact and 28 or 33)
    require("hero_scroll_skin").paint(item,cancel,false,caption)
    return item
end
-- 功课、预告和签到共用同一品质格、角标数量与物品预览。
local View=require("hero_reward_view")
local Access=require("hero_item_access_ui")
local tile=require("hero_icon")
local fx=require("hero_item_fx")
local function drawIcon(host,item,x,y,size)
    local id=item.id
    if item.mark then return put(host,require("hero_marks_art")(id,size*1.5),x,y,size,size) end
    if item.mount then return put(host,require("ride_visual").icon(item.mount,size*1.5),x,y,size,size) end
    return put(host,tile("rewards",item.icon,size*1.5),x,y,size,size)
end
local function icon(host,id,x,y,size,frameSize)
    local item=View.describe(id)
    local widget=drawIcon(host,item,x,y,size)
    -- 货币、消耗和按钮只画图标。品质特效由奖励格或明确传入的外框承载。
    if frameSize then fx.attach(host,item,frameSize) end
    return widget
end
-- 只用于独立的持有量栏。兑换单价、确认消耗和材料进度保留各自布局。
local function wallet(p,id,x,y,amount,key,need)
    rect(p,x,y,166,40,{25,61,103,235},"#94C9F4",20)
    icon(p,id,x-60,y,46)
    local count=put(p,label("",22,white,nil,key),x+18,y,114,40)
    Access.hit(p,id,x,y,166,50,need)
    local function update(n)
        local s=require("gamedata").fmtNum(n)
        local face=Theme.FontFace(nil,"bold")
        local size=22
        while size>13 and UI.MeasureTextWidth(s,Theme.FontSize(size),face)>168 do size=size-1 end
        count:SetStyle{fontSize=size}
        count:SetText(s)
    end
    update(amount)
    return update
end
local function prize(parent,row,x,y,side,id,click)
    local item=View.describe(row.itemId)
    local b=put(parent,UI.Panel{id=id,onClick=click,pointerEvents=not click and "none" or nil},x,y,side,side)
    local c=side/2
    put(b,UI.Panel{backgroundImage="atlas:hero_equipment:equip_quality_"..item.quality.."_helmet",
        backgroundFit="contain",pointerEvents="none"},c,c,side,side)
    icon(b,row.itemId,c,c-2,side*.76)
    word(b,tostring(row.count),c-1,side*.78,side*.8,26,side<70 and 17 or 20,"#FFFFFF","#39230f","right")
    return b
end
local function reward(root,host,row,x,y,size,click,id)
    local v=View.describe(row.itemId)
    local cell=put(host,UI.Panel{id=id,borderColor=v.border,borderWidth=4,borderRadius=10,
        backgroundColor=v.base,onClick=click or function(cell) Access.detail(root,row.itemId,cell) end},x,y,size,size)
    drawIcon(cell,v,size/2-2,size/2-5,size*.79)
    fx.attach(cell,v,size)
    word(cell,tostring(row.count),size/2-4,size-14,size-9,23,21,white,"#27150B","right")
    return cell
end
return {prize=prize,ink=ink,white=white,put=put,selection=selection,label=label,card=card,word=word,rect=rect,link=link,emptyLink=emptyLink,
    button=btn,symbol=symbol,icon=icon,wallet=wallet,reward=reward,powerBadge=powerBadge,progressText=progressText}
