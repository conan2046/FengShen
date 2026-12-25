-- 纸窗内的题图、分栏和单行说明，均按 720 宽的显示坐标布局。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local ink,deep,muted,green=D.ink,"#903B16","#886144","#226549"
local put,rect,word=D.put,D.rect,D.word
local function text(p,s,x,y,w,n,color,align)
    return word(p,s,x,y,w,n*1.65,n,color or ink,nil,align)
end
local function banner(p,x,y,w,h)
    local v=put(p,UI.Panel{overflow="hidden",pointerEvents="none"},x,y,w,h)
    put(v,UI.Panel{backgroundImage="image/ui_bg/mist_terrace.jpg",backgroundFit="fill",pointerEvents="none"},w/2,h/2+123,w,w)
    return v
end
local function split(p,y,w,x)rect(p,x or 323,y,w or 548,1,"#DCC19E")end
local function rule(p,name,y,x,w)
    local dx=w/4+41
    for _,d in ipairs({-1,1}) do split(p,y,w/2-88,x+d*dx) end
    text(p,name,x,y,170,25,deep)
end
return {text=text,banner=banner,split=split,rule=rule,deep=deep,muted=muted,green=green}
