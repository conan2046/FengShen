-- 自动设置和功课窗共用同一套 720 宽逻辑坐标、按钮和文本测量。
local UI=require("urhox-libs/UI")
local skin=require("hero_realm_skin")
local ornament=skin.ornament
local ink={74,39,19,255}
local white={255,247,210,255}
local function put(root,o,x,y,w,h)
    o:SetStyle{position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,width=w*1.5,height=h*1.5}
    root:AddChild(o)
    return o
end
local function label(str,n,col,stroke)
    return UI.Label{text=str,fontSize=n,fontWeight="bold",lineHeight=1.1,fontColor=col or ink,
        whiteSpace="nowrap",textAlign="center",verticalAlign="middle",pointerEvents="none",
        textStroke=stroke and {width=3,color=stroke}}
end
local function card(parent,x,y,w,h,opt,id,onBlank)
    local c=put(parent,UI.Panel{id=id,onClick=onBlank or function()end},x,y,w,h)
    skin.paper(c,opt)
    return c
end
local Theme=require("urhox-libs/UI/Core/Theme")
local font="realm-body"
local function word(p,s,x,y,w,h,size,color,stroke,align)
    local n=label(s,size,color,stroke)
    local weight="normal"
    local face=Theme.FontFace(font,weight)
    n:SetStyle{fontFamily=font,fontWeight=weight}
    if stroke then n:SetStyle{textStroke={width=size>27 and 2.8 or 1.8,color=stroke}} end
    while size>10 and UI.MeasureTextWidth(s,Theme.FontSize(size),face)>w*1.5-3 do size=size-.5 end
    n:SetStyle{fontSize=size,textAlign=align or "center",fontWeight=weight}
    return put(p,n,x,y,w,h)
end
local function rect(p,x,y,w,h,bg,border,r)
    return put(p,UI.Panel{backgroundColor=bg,borderColor=border,borderWidth=border and 2.5 or 0,
        borderRadius=r or 4,pointerEvents="none"},x,y,w,h)
end
local function prepare()
    local nvg=UI.GetNVGContext()
    if nvgFindFont(nvg,font)<0 then assert(nvgCreateFont(nvg,font,"Fonts/MiSans-Regular.ttf")>=0) end
end

local function btn(parent,id,text,x,y,cancel,callback,compact)
    local w,h=compact and 122 or 177,compact and 50 or 66
    local item=put(parent,UI.Panel{id=id,onClick=callback},x,y,w,h)
    if cancel then
        ornament(item,88.5,33,177,66,function(path,box)
            box(1,1,175,64,5,0xc99a48,0x4c3018,2.3,0xa77936)
            box(5,5,167,55,2,nil,0xedc672,1)
            for _,s in ipairs({10,167}) do
                path({s,22,s,44},nil,0x805221,1.7)
                path({s-3,14,s,10,s+3,14,s,18},0x815627)
                path({s-3,52,s,48,s+3,52,s,56},0x815627)
            end
        end)
    else skin.confirm(item) end
    if compact then item:GetChildren()[1]:SetStyle{left=0,top=0,width=w*1.5,height=h*1.5} end
    word(item,text,w/2,h/2,w-17,h-13,compact and 28 or 33,{255,237,210,255},cancel and "#5B3816" or "#45201A")
    return item
end
-- 功课、预告和签到共用同一品质格、角标数量与物品预览。
local View=require("hero_reward_view")
local Access=require("hero_item_access_ui")
local tile=require("hero_icon")
local function icon(host,id,x,y,size)
    local item=View.describe(id)
    return put(host,tile("rewards",item.icon,size*1.5),x,y,size,size)
end
local function reward(root,host,row,x,y,size,click,id)
    local v=View.describe(row.itemId)
    local cell=put(host,UI.Panel{id=id,borderColor=v.border,borderWidth=4,borderRadius=10,
        backgroundColor=v.base,onClick=click or function(cell) Access.detail(root,row.itemId,cell) end},x,y,size,size)
    icon(cell,row.itemId,size/2-2,size/2-5,size*.79)
    word(cell,tostring(row.count),size/2-4,size-14,size-9,23,21,white,"#27150B","right")
    return cell
end
return {prepare=prepare,ink=ink,white=white,put=put,label=label,card=card,word=word,rect=rect,
    button=btn,icon=icon,reward=reward}
