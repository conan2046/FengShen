-- 共用卷轴、弹窗和蓝金操作件。720 宽，宿主负责热区和状态。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local put=D.put
local M={}
-- 禁用态用蓝色底图压低饱和度，保持纹理不透明，避免透出列表底色。
local disabledTint={214,153,126,255}
local edges={dtxz_ys_04={0,18,0,18},js_bg_02={5,8,7,7},js_bg_03={7,7,5,8},qc_bg_02={94,13,70,13},
    jb_bg_02={96,0,123,0},hz_bg_01={78,0,27,0},
    bb_bg_01={28,38,35,31},jb_bg_01={13,12,13,14},
    jb_btn_01={15,21,15,21},jb_btn_02={15,21,15,21}}
function M.art(p,key,x,y,w,h)
    local e=edges[key]
    local node=put(p,UI.Panel{backgroundImage="atlas:common:"..key,
        backgroundFit=e and "sliced" or "fill",backgroundSlice=e,pointerEvents="none"},x,y,w,h)
    if e then node.atlasSliceScale=1.5 end
    return node
end
function M.shortcut(p,x,y,name,kind)
    D.symbol(p,kind,x,y,44)
    put(p,D.label(name,17,"#213F61"),x,y+36,86,30)
end
function M.tab(p,x,y,name,selected,locked,w,h,hasLockIcon)
    local wide=utf8.len(name)>=4
    w,h=w or 132,h or 64
    local active=selected and not locked
    local face=M.art(p,active and "jb_btn_02" or "jb_btn_01",x,y,w,h)
    if locked then face:SetStyle{imageTint=disabledTint} end
    -- 纯文字页签始终居中，仅给实际绘制的锁图标留位。
    local offset=hasLockIcon and not wide and 12 or 0
    put(p,D.label(name,wide and 26 or 29,active and "#A35B21" or "#FFFFFF",
        not active and "#365F88" or nil),x+offset,y,w-8,h-6)
end
-- 宿主控制点击、选中与禁用，换肤只更新底图和文字。高度使用已换算的设计坐标。
local function actionImage(secondary)
    return secondary and "atlas:common:hz_btn_01" or "atlas:common:hz_btn_02"
end
function M.paint(node,secondary,off,caption)
    local h=tonumber(node.props.height) or 99
    local w=tonumber(node.props.width) or 0
    local sliced=w<2*h or w>3*h
    node.atlasSliceScale=math.min(1.5,h/72)
    node:SetStyle{backgroundImage=actionImage(secondary or off),backgroundFit=sliced and "sliced" or "fill",
        backgroundSlice={16,24,16,24},backgroundColor={0,0,0,0},backgroundGradient=false,borderWidth=0,borderRadius=0,
        imageTint=off and disabledTint or {255,255,255,255}}
    if caption then
        caption:SetStyle{fontColor=(secondary or off) and "#FFFFFF" or "#9C5920",
            textStroke=(secondary or off) and {width=1.5,color="#365F88"} or false}
    end
    return node
end
-- 原生 UI.Button 自绘文字和状态，沿用它的点击、按压反馈及 disabled 判定。
function M.paintButton(node,secondary,off)
    M.paint(node,secondary,off)
    local clear={0,0,0,0}
    node:SetStyle{textColor=secondary and {30,68,110,255} or {156,89,32,255},
        disabledTextColor={255,255,255,255},hoverBackgroundColor=clear,pressedBackgroundColor=clear,
        disabledBackgroundColor=clear,boxShadow=false,hoverBoxShadow=false,pressedBoxShadow=false}
    return node
end
function M.actionFace(p,x,y,w,h,secondary,off)
    return M.paint(put(p,UI.Panel{pointerEvents="none"},x,y,w,h),secondary,off)
end
function M.actionLabel(p,name,x,y,w,h,size,secondary,off)
    return put(p,D.label(name,size,(secondary or off) and "#FFFFFF" or "#9C5920",
        (secondary or off) and "#365F88" or nil),x,y,w,h)
end
function M.action(id,name,w,h,cancel,fn,size)
    local b=UI.Panel{id=id,width=w*1.5,height=h*1.5,onClick=fn}
    M.actionFace(b,w/2,h/2,w,h,cancel)
    M.actionLabel(b,name,w/2,h/2,w-12,h-8,size or 32,cancel)
    return b
end
function M.button(p,id,name,x,y,cancel,fn,compact)
    local w,h=compact and 122 or 183,compact and 50 or 72
    return put(p,M.action(id,name,w,h,cancel,fn,compact and 26 or 32),x,y,w,h)
end
function M.card(parent,x,y,w,h,id,background,extra)
    local panel=put(parent,UI.Panel{id=id,onClick=function()end},x,y,w,h)
    -- 仅向下延伸背景，保留原来的内容锚点和点击范围。
    local artHeight=h+(extra or 0)
    M.art(panel,background or "jb_bg_02",w/2,artHeight/2,w,artHeight)
    return panel
end
-- 保留原弹窗的点击区域，叉号使用 common 的原图尺寸。
function M.closeButton(panel,id,close,press,size,right,top,icon,iconY)
    local w=panel.props.width/1.5
    local half=(size or 58)/2
    local b=put(panel,UI.Panel{id=id,onClick=close},w-(right or 11)-half,(top or 10)+half,half*2,half*2)
    M.art(b,icon or "jb_ys_08",half,iconY or half,icon and 42 or 41,icon and 44 or 43)
    if press then press(b,nil,1.05) end
    return b
end
-- 修仙 CommonPanel 的实底和关闭图标，选择窗保留各自的点击区域。
function M.panelClose(panel,id,close,press)
    return M.closeButton(panel,id,close,press,58,11,10,"hz_btn_03")
end
-- hz_bg_01 的蓝色标题区高 68，九宫切片顶边另含 10 像素正文底色。
M.headerHeight=68
-- 兼容绝对定位和由外层居中的容器，背景、标题和关闭键只绘制一次。
function M.frame(panel,title,closeId,close,headerHeight,press)
    local w,h=panel.props.width/1.5,panel.props.height/1.5
    local header=headerHeight or M.headerHeight
    local bg=M.art(panel,"hz_bg_01",w/2,h/2,w,h)
    bg.atlasSliceScale=1.5*header/M.headerHeight
    M.art(panel,"df_ys_16",w/2,header/2,266,54)
    put(panel,D.label(title,36,"#FFFFFF","#204E85"),w/2,header/2,266,54)
    -- 图案与标题同高，保留原 58×58 点击区。
    M.closeButton(panel,closeId,close,press,58,11,10,"hz_btn_03",header/2-10)
    return panel
end
function M.titledCard(parent,x,y,w,h,id,title,closeId,close,headerHeight)
    local panel=put(parent,UI.Panel{id=id,onClick=function()end},x,y,w,h)
    return M.frame(panel,title,closeId,close,headerHeight)
end
-- 部分弹窗首行紧贴顶部，保留悬挂式标题，不把正文挤入通用标题栏。
function M.floatingCard(parent,x,y,w,h,id,title,closeId,close,press)
    local panel=M.card(parent,x,y,w,h,id,"qc_bg_02")
    require("hero_realm_skin").titlePlate(panel,title,w/2,0,math.min(w-144,math.max(266,70+32*utf8.len(title))),36)
    M.panelClose(panel,closeId,close,press)
    return panel
end
function M.heading(panel,title,id,close,press)
    local w=panel.props.width/1.5
    require("hero_realm_skin").titlePlate(panel,title,w/2,48,244,33,52)
    M.closeButton(panel,id,close,press,68,4,3)
end
return M
