local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local base=require("hero_yuxu_widgets")
local W=setmetatable({},{__index=base})
function W.image(p,key,x,y,w,h)
    return D.put(p,UI.Panel{backgroundImage="atlas:hero_library:"..key,pointerEvents="none",
        backgroundFit="contain"},x,y,w,h or w)
end
-- 与战力条同一方式在控件中心镜像，左右共用图集帧。
local function mirrored(node,mirror)
    if mirror then
        local original=node.Render
        function node:Render(vg)
            local l=self:GetAbsoluteLayout()
            nvgSave(vg)
            nvgTranslate(vg,2*l.x+l.w,0)
            nvgScale(vg,-1,1)
            original(self,vg)
            nvgRestore(vg)
        end
    end
    return node
end
function W.cloud(p,x,y,w,h,mirror)
    return mirrored(W.art(p,"fx_cloud",x,y,w,h),mirror)
end
function W.pageArrow(p,id,dir,x,y,fn)
    local hit=W.tap(p,id,x,y,152,76,fn)
    mirrored(W.image(hit,"page_arrow",76,38,24,30),dir>0)
    return hit
end
function W.button(p,id,label,x,y,w,h,fn,style,video)
    local b=W.tap(p,id,x,y,w,h,fn)
    local buttons=require("hero_scroll_skin")
    local secondary=style=="pale" or video==true
    buttons.paint(b,secondary,style=="off")
    local shift=video and 23 or 0
    if video then require("hero_entry_icons").video(b,w/2-61,h/2,42) end
    buttons.actionLabel(b,label,w/2+shift,h/2,w-16-2*shift,h-6,math.min(30,h*.41),secondary,style=="off")
    return b
end
return W
