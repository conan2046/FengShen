-- 境界晋升装饰层。每个装饰作为 UI 控件随布局、层级和弹窗销毁。
local UI=require("urhox-libs/UI")
local function rgb(n,a) return nvgRGBA(n>>16,(n>>8)&255,n&255,a or 255) end
local function ornament(root,x,y,w,h,draw,id)
    local node=UI.Panel{id=id,position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,width=w*1.5,height=h*1.5,pointerEvents="none"}
    function node:Render(ctx)
        local l=self:GetAbsoluteLayout()
        if l.w<=0 or l.h<=0 then return end
        nvgSave(ctx)
        nvgTranslate(ctx,l.x,l.y)
        nvgScale(ctx,l.w/w,l.h/h)
        local function path(points,fill,edge,size)
            nvgBeginPath(ctx)
            nvgMoveTo(ctx,points[1],points[2])
            for i=3,#points,2 do nvgLineTo(ctx,points[i],points[i+1]) end
            if fill then
                nvgClosePath(ctx)
                nvgFillColor(ctx,rgb(fill))
                nvgFill(ctx)
            end
            if edge then nvgStrokeWidth(ctx,size or 1);nvgStrokeColor(ctx,rgb(edge));nvgStroke(ctx) end
        end
        local function box(left,top,width,height,r,fill,border,line,tail)
            nvgBeginPath(ctx)
            nvgRoundedRect(ctx,left,top,width,height,r)
            if fill then
                if tail then nvgFillPaint(ctx,nvgLinearGradient(ctx,0,top,0,top+height,rgb(fill),rgb(tail)))
                else nvgFillColor(ctx,rgb(fill)) end
                nvgFill(ctx)
            end
            if border then nvgStrokeWidth(ctx,line or 1);nvgStrokeColor(ctx,rgb(border));nvgStroke(ctx) end
        end
        draw(path,box,ctx)
        nvgRestore(ctx)
    end
    root:AddChild(node)
    return node
end
local M={}
M.ornament=ornament
-- 主操作按钮共用色值，供 UI 渐变与 NanoVG 边框使用。
M.primary={top=0x5bb142,bottom=0x277733,shadow=0x205327}
function M.primaryGradient()
    local function rgba(c) return {c>>16,(c>>8)&255,c&255,255} end
    return {type="linear",direction="to-bottom",from=rgba(M.primary.top),to=rgba(M.primary.bottom)}
end
local function corners(ctx,path,w,h,d,shade,accent)
    for i=0,3 do
        local sx=i%2==0 and 1 or -1
        local sy=i<2 and 1 or -1
        nvgSave(ctx)
        nvgTranslate(ctx,sx==1 and d or w-d,sy==1 and d or h-d)
        nvgScale(ctx,sx,sy)
        path({0,20,0,6,6,0,20,0},nil,shade,1.3)
        path({0,13,6,13,6,6,13,6,13,0},nil,accent,1.3)
        path({0,0,4,0,0,4},accent)
        nvgRestore(ctx)
    end
end
-- 征战功能窗共用九宫纸面与浅蓝标题。
function M.paper(p,opt)
    p:SetStyle{backgroundImage="image/fengshen_ui/panel_sliced.png",
        backgroundFit="sliced",backgroundSlice={90,112,90,112}}
    p.RenderSlicedImage=opt.renderSlices
end
-- 与五行聚灵阵同源。窄页眉缩短中段，长标题只延长中段，左右纹样保持比例。
function M.titlePlate(p,txt,x,y,w,font,h)
    h=h or 57
    w=w or 266
    local plate=UI.Panel{position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,
        width=w*1.5,height=h*1.5,pointerEvents="none",backgroundImage="atlas:common:df_ys_23",
        backgroundFit="sliced",backgroundSlice={7,34,8,34}}
    plate.atlasSliceScale=1.5*h/54
    p:AddChild(plate)
    local pad=math.floor(h*.53)
    local size=font or 40
    local Theme=require("urhox-libs/UI/Core/Theme")
    local face=Theme.FontFace(nil,"bold")
    while size>18 and UI.MeasureTextWidth(txt,Theme.FontSize(size),face)>(w-2*pad)*1.5 do size=size-1 end
    plate:AddChild(UI.Label{position="absolute",left=0,top=-1,width=w*1.5,height=h*1.5,
        text=txt,fontSize=size,fontWeight="bold",fontColor="#355677",lineHeight=1.1,
        whiteSpace="nowrap",textAlign="center",verticalAlign="middle",pointerEvents="none"})
    return plate
end
function M.heading(p,txt,id,close,press)
    local width=p.props.width/1.5
    M.titlePlate(p,txt,width/2,0,math.min(width-144,math.max(266,70+32*utf8.len(txt))),36)
    M.closeButton(p,id,close,press)
end
function M.closeButton(p,id,close,press)
    -- 浅色叉号与浅色云纹分离，图像和点击区同步放大。
    local b=UI.Panel{id=id,position="absolute",right=16.5,top=15,width=87,height=87,
        alignItems="center",justifyContent="center",onClick=close}
    b:AddChild(UI.Panel{width=75,height=75,borderRadius=38,backgroundColor={145,62,31,255},
        borderWidth=2,borderColor={255,191,115,255},pointerEvents="none"})
    b:AddChild(UI.Panel{position="absolute",left=6,top=6,width=75,height=75,
        backgroundImage="image/xmfs_btn_08.png",backgroundFit="contain",pointerEvents="none"})
    p:AddChild(b)
    if press then press(b,nil,1.05) end
end
---@type table<number,table>
local badges={
    {0x574b45,0x766b61,0x90857c,0xb8aea2,0x71675c,{251,239,215,255},"#493825"},
    {0x6a4126,0x925831,0xb27242,0xd3a26e,0x8a512e,{255,228,196,255},"#693720"},
    {0x30496d,0x466e9f,0x7596bd,0xacccec,0x426c94,{211,241,255,255},"#213e6b"},
    {0x563768,0x845fa4,0xa482bd,0xc9a7dc,0x805c99,{236,201,255,255},"#51286F"},
    {0x785227,0xb89842,0xd8bc66,0xf3db8c,0xa18437,{255,235,166,255},"#745523"},
    {0x6d2623,0x9d4333,0xc45e4c,0xec9171,0x973e2c,{255,227,171,255},"#631d18"},
}
function M.badge(p,x,y,stage)
    local shade=badges[stage] or badges[3+(stage-3)%4]
    ornament(p,x,y,228,52,function(line,box)
        line({1,26,15,1,213,1,227,26,213,51,15,51},shade[2],shade[1],2.3)
        line({5,26,18,5,210,5,223,26,210,47,18,47},shade[3])
        line({18,6,210,6},nil,shade[4],1.2)
        for _,s in ipairs({22,206}) do box(s-4,22,8,8,4,shade[5]) end
    end)
    return shade
end
function M.arrow(p,y)
    ornament(p,314,y,18,18,function(path)
        path({1,0,18,9,1,18,7,9},0x866c56)
    end)
end
function M.band(p,y)
    ornament(p,314,y,538,40,function(path)
        path({0,0,259,0,272,20,259,40,0,40},0xcfbda7)
        path({268,0,538,0,538,40,268,40,281,20},0xcbbaa3)
    end)
end
function M.task(p,got,ready)
    ornament(p,88,128,176,256,function(line,box,c)
        box(1,1,174,254,2,got and 0xac967c or ready and 0xd7b775 or 0xb8a184,0x846145,2)
        box(5,5,166,246,2,nil,got and 0xbca98e or 0xd7c3a5,1.3)
        corners(c,line,176,256,6,0xc9b695,0xe1cba7)
    end)
end
function M.confirm(p)
    ornament(p,88.5,33,177,66,function(line,box,c)
        box(1,1,175,64,5,M.primary.top,0x3c211b,2.4,M.primary.bottom)
        box(5,5,167,55,2,nil,0x9acb71,1)
        corners(c,line,177,66,4,M.primary.shadow,0xe4c47e)
    end)
end
return M
