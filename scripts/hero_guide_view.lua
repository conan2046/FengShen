-- 修仙 GuideWindow 对白气泡与手势，保持目标原点击与滚动行为。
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
local function motion(layer)
    local turn,reflect
    local elapsed=0
    local function sprite(id,file,px,py,duration)
        local widget=UI.Panel{id=id,position="absolute",
            backgroundImage="image/ui_bg/guide_"..file..".png",backgroundFit="contain",pointerEvents="none"}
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
            local x,y=l.x+px*l.w,l.y+py*l.h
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
        return function(cx,cy,w,h)
            widget:SetStyle{left=cx-px*w,top=cy-py*h,width=w,height=h}
        end
    end
    local waveA=sprite("guide_wave_a","square",.5,.5,.75)
    local waveB=sprite("guide_wave_b","square",.5,.5,1)
    local hand=sprite("guide_focus","g_ys_03",.26409107,.1006742)
    function layer:Update(dt) elapsed=(elapsed+dt)%2 end
    return function(r,width,cx,cy,flipped)
        turn=flipped and math.pi or 0
        reflect=(not flipped and cx>width-138) or (flipped and cx<138)
        local diameter=math.min(240,math.max(168,math.min(r.w,r.h)*1.7))
        waveA(cx,cy,diameter,diameter)
        waveB(cx,cy,diameter,diameter)
        hand(cx,cy,138,186)
    end
end
local function label(host,text,x,width,size,color)
    host:AddChild(UI.Label{position="absolute",left=x,top=0,width=width,height=72,
        fontSize=size/Theme.FontSize(1),fontWeight="bold",text=text,fontColor=color,
        verticalAlign="middle",textAlign="center",whiteSpace="nowrap",pointerEvents="none"})
end
-- 按钮上方的装备属性、材料和确认说明需要保持可读。
local detailAbove={equipment_recommend_confirm=true,detail_upgrade=true,detail_star=true,
    star_confirm=true,mount_star_confirm=true,wing_train=true,wing_confirm=true,crusade_challenge=true}
local function layout(r,base,textWidth,move,node)
    -- 整行可点的复选项将手指对准方框，其他按钮仍居中。
    local cx,cy=r.x-base.x+r.w*(node.guideAnchorX or .5),r.y-base.y+r.h/2
    local flipped=cy>base.h-176
    move(r,base.w,cx,cy,flipped)
    -- 底栏短提示收窄，洞府上方给相邻的自动按钮留出空间。
    local w=math.min(base.w-36,math.max(flipped and 516 or 600,textWidth+212))
    local h=135+math.max(0,math.ceil(textWidth/math.max(1,w-212))-1)*54
    local right=cx>base.w/2
    local below=detailAbove[node.id] and cy+math.max(120,r.h/2+18)+h+18<=base.h
    local above=not below and r.y-base.y>=h+36
    local x=math.max(18,math.min(base.w-w-18,cx-(right and w-86 or 86)))
    -- 气泡与手腕同侧时从指尖留出手势空间，避免再叠加半个按钮高度。
    local distance=r.h/2+18
    if flipped==above then distance=math.max(distance,120) end
    local y=above and cy-h-distance or cy+distance
    y=math.max(18,math.min(base.h-h-18,y))
    return x,y,w,h,right,above
end
function M.show(root,node,text,close,skipText)
    local layer=UI.Panel{id="hero_guide",position="absolute",left=0,top=0,width="100%",height="100%",
        pointerEvents="box-none",zIndex=19000}
    local move=motion(layer)
    local right,above
    local panel=UI.Panel{id="guide_tip",position="absolute",pointerEvents="box-none"}
    local bg=UI.Panel{position="absolute",left=0,top=0,width="100%",height="100%",pointerEvents="none",
        backgroundImage="image/ui_bg/guide_g_ys_04.png",backgroundFit="sliced",backgroundSlice={59,37,37,117}}
    -- 只翻转气泡，文字与跳过按钮保持正向。
    local render=bg.Render
    function bg:Render(vg)
        local l=self:GetAbsoluteLayout()
        nvgSave(vg)
        nvgTranslate(vg,right and 2*l.x+l.w or 0,above and 2*l.y+l.h or 0)
        nvgScale(vg,right and -1 or 1,above and -1 or 1)
        render(self,vg)
        nvgRestore(vg)
    end
    panel:AddChild(bg)
    local textWidth=math.ceil(UI.MeasureTextWidth(text,Theme.FontSize(34),Theme.FontFace()))
    local message=UI.Label{position="absolute",left=30,height=72,fontSize=34,lineHeight=1.15,
        text=text,fontColor={81,86,108,255},verticalAlign="middle",textAlign="left",whiteSpace="normal",pointerEvents="none"}
    panel:AddChild(message)
    local skip=UI.Panel{id="guide_skip",position="absolute",right=25,width=145,height=72,onClick=close}
    label(skip,skipText or "知道了",0,145,34,{37,86,140,255})
    panel:AddChild(skip)
    layer:AddChild(panel)
    local function place(r,base)
        local x,y,w,h
        x,y,w,h,right,above=layout(r,base,textWidth,move,node)
        local top=above and 20 or 40
        panel:SetStyle{left=x,top=y,width=w,height=h}
        message:SetStyle{top=top,width=w-206,height=h-63}
        skip:SetStyle{top=top+(h-135)/2}
    end
    place(node:GetAbsoluteLayoutForHitTest(),root:GetAbsoluteLayout())
    root:AddChild(layer)
    return layer,place
end
return M
