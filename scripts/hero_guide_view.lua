-- 锚点提示复用物品提示底板，保持目标原点击与滚动行为。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local M={}
-- 修仙 fx_ui_Hand_3。位移与透明度的关键帧切线为零，缩放在 0.5 秒保留原切线。
local function curve(t,a,b,duration,slopeA,slopeB)
    return a+(b-a)*t*t*(3-2*t)+duration*t*(t-1)*((t-1)*(slopeA or 0)+t*(slopeB or 0))
end
function M.pose(t)
    t=t%2
    local move=curve(math.min(t*2,1),0,1,1)
    local z
    if t<.5 then z=curve(t*2,120,90,.5,0,-200/3)
    elseif t<.75 then z=curve((t-.5)*4,90,70,.25,-200/3)
    elseif t<1 then z=curve((t-.75)*4,70,90,.25)
    elseif t<1.25 then z=curve((t-1)*4,90,70,.25)
    else z=curve((t-1.25)/.75,70,120,.75) end
    local alpha=t<=1.25 and move or curve((t-1.25)/.75,1,0,1)
    return 29-22.804995*move,50-46.62789*move,z/120,alpha
end
local function motion(layer,r,base)
    local cx,cy=r.x-base.x+r.w/2,r.y-base.y+r.h/2
    local turn=cy>base.h-176 and math.pi or 0
    local reflect=(turn==0 and cx>base.w-138) or (turn~=0 and cx<138)
    local elapsed=0
    local function sprite(id,file,w,h,px,py,duration)
        local widget=UI.Panel{id=id,position="absolute",left=cx-px*w,top=cy-py*h,width=w,height=h,
            backgroundImage="image/guide/"..file..".png",backgroundFit="contain",pointerEvents="none"}
        layer:AddChild(widget)
        local render=widget.Render
        function widget:Render(vg)
            local t=elapsed
            if duration and t>=duration then return end
            local dx,dy,z,a
            if duration then
                local u=t<.5 and t*2 or (t-.5)/(duration-.5)
                z=curve(u,t<.5 and 300 or 90,t<.5 and 90 or 200,1)/300
                a=curve(u,t<.5 and 0 or 1,t<.5 and 1 or 0,1)*.82
                dx,dy=5.83,3.09
            else dx,dy,z,a=M.pose(t) end
            local l=self:GetAbsoluteLayout()
            local x,y=l.x+px*w,l.y+py*h
            nvgSave(vg)
            nvgGlobalAlpha(vg,a)
            nvgTranslate(vg,x,y)
            nvgRotate(vg,turn)
            if reflect then nvgScale(vg,-1,1) end
            nvgTranslate(vg,dx*.8,dy*.8)
            nvgRotate(vg,-math.rad(15.461))
            nvgScale(vg,z,z)
            nvgTranslate(vg,-x,-y)
            render(self,vg)
            nvgRestore(vg)
        end
    end
    local diameter=math.min(240,math.max(168,math.min(r.w,r.h)*1.7))
    sprite("guide_wave_a","ring",diameter,diameter,.5,.5,.75)
    sprite("guide_wave_b","ring",diameter,diameter,.5,.5,1)
    sprite("guide_focus","hand",132,178.5,.26409107,.1006742)
    function layer:Update(dt) elapsed=(elapsed+dt)%2 end
end
local function label(host,text,x,width,size,color)
    host:AddChild(UI.Label{position="absolute",left=x,top=0,width=width,height=72,
        fontSize=size/Theme.FontSize(1),fontWeight="bold",text=text,fontColor=color,
        verticalAlign="middle",textAlign="center",whiteSpace="nowrap",pointerEvents="none"})
end
function M.show(root,node,text,close)
    local w=math.min(860,math.max(430,utf8.len(text)*31+164))
    local panel=require("hero_item_access_ui").tipPanel(root,node,"guide_tip",w,78,22)
    local layer=UI.Panel{id="hero_guide",position="absolute",left=0,top=0,width="100%",height="100%",
        pointerEvents="box-none",zIndex=19000}
    local r=node:GetAbsoluteLayoutForHitTest()
    local base=root:GetAbsoluteLayout()
    motion(layer,r,base)
    if r.y-base.y<118 then panel:SetStyle{top=r.y-base.y+r.h+172}
    elseif r.y-base.y+r.h/2>base.h-176 then panel:SetStyle{top=r.y-base.y-235} end
    label(panel,text,10,w-142,30,{255,246,219,255})
    local skip=UI.Panel{id="guide_skip",position="absolute",right=0,top=0,width=126,height=72,onClick=close}
    label(skip,"知道了",0,120,26,{255,200,101,255})
    panel:AddChild(skip)
    layer:AddChild(panel)
    root:AddChild(layer)
    return layer
end
return M
