local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local base=require("hero_yuxu_widgets")
local slices=require("evolution_image_slices")
local W=setmetatable({},{__index=base})
local corners={shelf=25,cover=22,half=22,open=14,gold=24,jade=15,pale=15,card=19,paper=16,title=16,strip=6,beam=6}
local function render(self,vg,handle,iw,ih,l,edges,radius,tint,opacity)
    local side=edges[1]
    slices.Draw(vg,handle,iw,ih,{0,side,iw-side,iw},{0,side,ih-side,ih},
        slices.axis(l.x,l.w,side*1.5,side*1.5),slices.axis(l.y,l.h,side*1.5,side*1.5),tint,opacity)
end
function W.image(p,key,x,y,w,h)
    local n=corners[key]
    local node=D.put(p,UI.Panel{backgroundImage="image/library/"..key..".png",pointerEvents="none",
        backgroundFit=n and "sliced" or "contain",backgroundSlice=n and {n,n,n,n}},x,y,w,h or w)
    if n then node.RenderSlicedImage=render end
    return node
end
-- 与战力条同一方式在控件中心镜像，左右共用图集帧。
function W.cloud(p,x,y,w,h,mirror)
    local node=W.art(p,"fx_cloud",x,y,w,h)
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
