-- 活动专属素材来自修仙的七日签到、任务和成就预制体。外层弹窗和按钮共用 common。
local UI=require("urhox-libs/UI")
local put=require("hero_dialog").put
local S=require("hero_scroll_skin")
local M={}

local function art(p,key,x,y,w,h,edges)
    local node=put(p,UI.Panel{backgroundImage="atlas:hero_activity:"..key,pointerEvents="none",
        backgroundFit=edges and "sliced" or "fill",backgroundSlice=edges},x,y,w,h)
    if edges then node.atlasSliceScale=1.5 end
    return node
end

function M.card(p,x,y,w,h)
    return art(p,"df_ys_08",x,y,w,h,{14,96,54,68})
end

function M.taskRow(body,height,withPoint)
    local row=UI.Panel{width=840,height=height,flexShrink=0,pointerEvents="box-none"}
    body:AddChild(row)
    M.card(row,280,height/3,558,height/1.5-3)
    if withPoint then art(row,"cj_ys_05",47.5,height/3,93,height/1.5-3,{12,36,17,10}) end
    return row
end

function M.achievement(cell)
    art(cell,"cj_ys_08",280,76,558,149,{60,25,19,25})
end

-- 顶部书法与底部轮廓按原像素显示，只扩展中段。签到图内已有标题。
local function signSlice(self,vg,handle,iw,ih,l,edges,radius,tint,opacity)
    local slices=require("evolution_image_slices")
    local top,bottom=edges[1],edges[3]
    slices.Draw(vg,handle,iw,ih,{0,0,iw,iw},{0,top,ih-bottom,ih},
        {l.x,l.x,l.x+l.w,l.x+l.w},slices.axis(l.y,l.h,top*1.5,bottom*1.5),tint,opacity)
end

function M.attendance(host,w,h,close)
    local p=put(host,UI.Panel{onClick=function()end},360,644,w,h)
    local bg=put(p,UI.Panel{pointerEvents="none",backgroundImage="image/ui_bg/qr_bg_01.png",
        backgroundFit="sliced",backgroundSlice={241,0,110,0}},w/2,391,672,1094)
    bg.RenderSlicedImage=signSlice
    S.closeButton(p,"attendance_close",close,nil,58,8,-101,"hz_btn_03")
    return p
end

function M.seven(host,close)
    local panel=put(host,UI.Panel{onClick=function()end},360,640,720,1192)
    -- 统一用画面坐标排版，卷轴上下装饰固定，只伸长纯色中段。
    local bg=put(panel,UI.Panel{pointerEvents="none",backgroundImage="image/ui_bg/rwlb_bg_01.png",
        backgroundFit="sliced",backgroundSlice={427,0,224,0}},360,580,690,1192)
    bg.RenderSlicedImage=signSlice
    S.closeButton(panel,"seven_close",close,nil,58,37,36,"hz_btn_03")
    return put(panel,UI.Panel{pointerEvents="box-none"},360,596,720,1280)
end

function M.day(b,w,wide,ready,signed,top)
    local card
    if ready or wide then
        card=art(b,"qr_ys_05",w/2,90,w,180,{61,16,12,16})
    else
        -- 154 以下压缩留白，让原图分隔线位于奖励下方。
        card=art(b,"qr_ys_03",w/2,90,w,180,{top or 154,14,9,14})
    end
    if signed then card:SetStyle{opacity=.57} end
end

return M
