-- 历练浮层，传入已定尺寸的底板节点。以 720 宽为坐标基准，样式不绑定玩法和点击事件。
local UI=require("urhox-libs/UI")
local root="image/fengshen_ui/adventure_"
local scale=1.5
local M={}

-- 引擎默认将源切片宽度直接用作布局单位。只放大目标四角，源切线仍在原像素上。
local function sliced(node,name,edge,renderSlices)
    node:SetStyle{backgroundImage=root..name..".png",backgroundFit="sliced",
        backgroundSlice={edge,edge,edge,edge}}
    local draw=renderSlices or require("evolution_image_slices").Render
    function node:RenderSlicedImage(ctx,handle,iw,ih,l,slice,radius,tint,opacity)
        nvgSave(ctx)
        nvgTranslate(ctx,l.x,l.y)
        nvgScale(ctx,scale,scale)
        draw(self,ctx,handle,iw,ih,{x=0,y=0,w=l.w/scale,h=l.h/scale},slice,0,tint,opacity)
        nvgRestore(ctx)
    end
end

-- pointerX 相对黑底左边，第三版为 504 - 425 = 79。指针覆盖底边 7 像素。
function M.panel(node,pointerX,renderSlices)
    sliced(node,"panel",30,renderSlices)
    node:SetStyle{overflow="visible"}
    node:AddChild(UI.Panel{position="absolute",left=(pointerX-28)*scale,bottom=-25*scale,
        width=56*scale,height=32*scale,backgroundImage=root.."pointer.png",
        backgroundFit="contain",pointerEvents="none"})
end

-- 先装底板再加图标和标题。颜色层在内描边之内，七个活动共享一张底图。
function M.activity(node,color,renderSlices)
    sliced(node,"activity",22,renderSlices)
    if color then
        node:AddChild(UI.Panel{position="absolute",left=6*scale,top=6*scale,bottom=6*scale,
            width=110*scale,borderRadius=12*scale,pointerEvents="none",
            backgroundGradient={type="linear",direction="to-right",from=color,to={255,240,207,255}}})
    end
end

return M
