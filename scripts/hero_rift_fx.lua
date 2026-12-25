-- 贴合月下玄门、镇库宝箱、狩猎柜台的封神动效。使用局部时间，不消耗掉落随机数。
local mount=require("hero_realm_skin").ornament
local M={}
local pi,sin,cos=math.pi,math.sin,math.cos
local function glow(c,x,y,r,alpha,cool)
    if r<=0 or alpha<1 then return end
    local red,green,blue=cool and 93 or 255,cool and 253 or 192,cool and 246 or 64
    if cool=="purple" then red,green,blue=204,122,255 end
    nvgBeginPath(c)
    nvgCircle(c,x,y,r)
    nvgFillPaint(c,nvgRadialGradient(c,x,y,0,r,nvgRGBA(red,green,blue,math.floor(alpha)),nvgRGBA(red,green,blue,0)))
    nvgFill(c)
end
local function star(c,x,y,r,a,cool)
    if r<.1 or a<1 then return end
    glow(c,x,y,r*3,a*.6,cool)
    nvgBeginPath(c)
    for j=0,7 do
        local d=j%2==0 and r or r*.22
        local angle=j*pi/4
        local fn=j==0 and nvgMoveTo or nvgLineTo
        fn(c,x+cos(angle)*d,y+sin(angle)*d*1.4)
    end
    nvgClosePath(c)
    nvgFillColor(c,nvgRGBA(cool and 210 or 255,252,cool and 255 or 190,math.floor(a)))
    nvgFill(c)
end
local function effect(parent,key,x,y,w,h,fn,limit)
    local t=0
    local node=mount(parent,x,y,w,h,function(_,_,c)fn(c,t)end,"rift_fx_"..key)
    function node:Update(dt)
        t=t+math.min(dt,.08)
        if limit and t>limit then self:SetVisible(false);self.Update=nil end
    end
    return node
end
-- 在火台上方覆盖图集中原有的静态焰芯。每层焰尖、腰部和明暗分别变化。
local function brazier(c,t)
    nvgSave(c)
    nvgTranslate(c,47,127)
    nvgBeginPath(c)
    nvgRect(c,-28,-88,56,88)
    nvgFillPaint(c,nvgLinearGradient(c,0,-88,0,-73,nvgRGBA(12,34,58,0),nvgRGBA(12,34,58,255)))
    nvgFill(c)
    glow(c,0,-20,46,100+16*sin(t*6),true)
    local function layer(w,h,s,r,g,b,a)
        local x=w*.55*sin(s)+w*.19*sin(s*2.6)
        local waist=w*.44*cos(s*1.45)
        nvgBeginPath(c)
        nvgMoveTo(c,-w*.63,0)
        nvgBezierTo(c,-w*1.6,-h*.27,waist-w*.6,-h*.43,waist-w*.42,-h*.65)
        nvgBezierTo(c,waist,-h*.52,x-w*.35,-h*.88,x,-h)
        nvgBezierTo(c,x-w*.09,-h*.62,w*1.4,-h*.35,w*.76,-h*.08)
        nvgLineTo(c,w*.56,0)
        nvgClosePath(c)
        nvgFillPaint(c,nvgLinearGradient(c,0,0,0,-h,nvgRGBA(r,g,b,a),nvgRGBA(r,g,b,a//3)))
        nvgFill(c)
    end
    layer(23,66+9*sin(t*4)+6*cos(t*7),t*4,51,235,250,195)
    layer(16,48+9*sin(t*5.3),t*4.6+1,114,255,252,225)
    layer(11,23+6*cos(t*7),t*5+3,232,255,255,255)
    for i=1,7 do
        local u=(t*(.48+.06*(i%3))+i*.379)%1
        star(c,sin(i*27+t*2)*13+u*6*cos(i),-18-u*100,1.8*sin(pi*u),216*sin(pi*u),true)
    end
    nvgRestore(c)
end
function M.portal(p,extra)
    effect(p,"gate",360,270,276,266,function(c,t)
        local a=math.min(1,t/.45)
        if t<.2 then
            nvgBeginPath(c)
            nvgCircle(c,138,133,109)
            nvgFillColor(c,nvgRGBA(10,28,57,math.floor(185*(1-t/.2))))
            nvgFill(c)
        end
        glow(c,138,133,112,54+76*(1-a)+20*sin(3*t),true)
        for i=1,20 do
            local u=(t*.36+i*.618)%1
            local rad=(36+66*u)*a
            local angle=i*2.4-1.4*t+u
            star(c,138+rad*cos(angle),130+rad*sin(angle),2.7*sin(pi*u),198*sin(pi*u),true)
        end
        star(c,138,74,5+sin(4*t)*2,220)
    end)
    for i,x in ipairs({46,674}) do
        effect(p,"flame"..x,x,832+extra,94,132,function(c,t)brazier(c,t+(i-1)*1.37)end)
    end
end
-- 门型随房间走，左右只影响旋转方向。颜色不依赖入口所在的一侧。
local doorColors={
    [1]={62,202,255},[2]={255,73,26},[3]={255,165,16},[5]={188,108,255}
}
local function doorRing(c,radius,width,color,alpha)
    nvgBeginPath(c)
    nvgCircle(c,0,0,radius)
    nvgStrokeWidth(c,width)
    nvgStrokeColor(c,nvgRGBA(color[1],color[2],color[3],alpha))
    nvgStroke(c)
end
local light={255,249,205}
function M.door(p,x,left,map)
    local kind=map.stars
    local color=doorColors[kind] or doorColors[map.kind==11 and 1 or 3]
    local direction=left and 1 or -1
    return effect(p,left and "left" or "right",x,486,230,284,function(c,t)
        nvgSave(c)
        nvgTranslate(c,115,142)
        nvgScale(c,.73,1)
        local pulse=(1+sin(t*3))*.5
        doorRing(c,111,28,color,math.floor(26+18*pulse))
        doorRing(c,111,16,color,104)
        doorRing(c,111,8,color,248)
        doorRing(c,111,3,light,246)
        -- 双向流光在外环交错，火星留在内圈，避开星级文字。
        for i=1,2 do
            local angle=(i==1 and 1 or -1)*direction*t*2.4+i*pi
            local radius=102+i*6
            nvgBeginPath(c)
            for j=0,18 do
                local a=angle-j*.041
                local fn=j==0 and nvgMoveTo or nvgLineTo
                fn(c,radius*cos(a),radius*sin(a))
            end
            nvgStrokeWidth(c,2)
            nvgStrokeColor(c,nvgRGBA(255,248,194,200))
            nvgStroke(c)
            star(c,radius*cos(angle),radius*sin(angle),5+2*pulse,255)
        end
        for j=1,15 do
            local u=(j*.37+t*.57)%1
            local a=direction*(j*2.4+t*(1.32+j%3*.32))
            local radius=101-26*u
            local s=sin(pi*u)
            local x,y=radius*cos(a),radius*sin(a)
            nvgBeginPath(c)
            nvgMoveTo(c,x,y)
            nvgLineTo(c,x-3*s,y+6*s)
            nvgLineTo(c,x+2*s,y+14*s)
            nvgLineTo(c,x+3*s,y+5*s)
            nvgClosePath(c)
            nvgFillColor(c,nvgRGBA(color[1],color[2],color[3],math.floor(244*s)))
            nvgFill(c)
            if j%3==0 then star(c,x,y,4*s,250*s) end
        end
        nvgRestore(c)
    end)
end
function M.chest(p,opening,opened,claimed)
    effect(p,"vault",360,284,560,318,function(c,t)
        local burst=opening and math.max(0,1-t/1.1) or 0
        local idle=claimed and 12 or opened and 86 or 30
        glow(c,280,169,148,idle+120*burst+11*sin(3*t))
        if opened and not claimed then
            local span=opening and 192*math.min(1,t/.35) or 192
            for _,dir in ipairs({-1,1}) do
                local endX=280+dir*(62+span*.72)
                nvgBeginPath(c)
                nvgMoveTo(c,280+dir*62,159)
                nvgLineTo(c,endX,159)
                nvgStrokeWidth(c,2+burst*4)
                nvgStrokeColor(c,nvgRGBA(255,239,137,math.floor(158+86*burst+10*sin(4*t))))
                nvgStroke(c)
                star(c,endX,159,8*burst,255*burst)
            end
            for i=-3,3 do
                local u=1-burst
                star(c,280+i*(15+36*u),158-u*(140-8*i*i),9*sin(pi*u),250*sin(pi*u))
            end
        end
        for i=1,22 do
            local u=(i*.727+t*.3)%1
            local x=280+math.sin(i*87)*210
            star(c,x,204-u*(115+65*burst),sin(pi*u)*(3+5*burst),(idle+60)*sin(pi*u))
        end
        star(c,280,102,4+2*sin(t*2),195)
    end)
end
function M.flash(p,x,y,index,cool)
    effect(p,"slot"..index,x,y,328,122,function(c,t)
        local age=t-index*.06
        if age<0 then return end
        local u=math.min(1,age*30/7)
        local a=math.max(0,1-math.max(0,age-7/30)*3)
        glow(c,55,61,75,a*180,cool)
        for i=1,10 do
            star(c,55+45*u*cos(i*pi/5),61+45*u*sin(i*pi/5),5*a,235*a,cool)
        end
    end,index*.06+.6)
end
-- 一次性进度条反馈，宽度为已达成部分，保留两端柔光空间。
function M.progressFlash(p,left,y,width)
    if width<=0 then return end
    effect(p,"progress",left+width/2,y,width+40,64,function(c,t)
        local a=math.min(1,t/.07,math.max(0,(.62-t)/.30))
        local w=width*(1-(1-math.min(1,t/.16))^3)
        local function band(pad,h,r,g,b,alpha)
            nvgBeginPath(c)
            nvgRoundedRect(c,20-pad,32-h/2,w+pad*2,h,math.min(6,w/2+pad))
            nvgFillColor(c,nvgRGBA(r,g,b,math.floor(alpha*a)))
            nvgFill(c)
        end
        for i=5,1,-1 do band(i*1.8,21+i*4,255,154,15,18) end
        band(1,22,255,181,15,245)
        band(0,18,255,237,64,255)
        band(0,9+3*sin(t*21),255,255,229,255)
        glow(c,20+w,32,21,220*a)
        for i=1,math.floor(w/20) do
            local x=20+(i-.5)*20
            local pulse=.5+.5*sin(i*17+t*26)
            star(c,x,32+(i%2==0 and 1 or -1)*(9+7*t),1.6+4*pulse,250*a)
        end
    end,.62)
end
local function blink(c)
    -- 原画双眼在画布中的轮廓不同，分别沿眼睑收笔。
    nvgBeginPath(c)
    nvgMoveTo(c,338,120)
    nvgBezierTo(c,361,113,368,125,372,133)
    nvgBezierTo(c,358,145,343,139,338,120)
    nvgMoveTo(c,388,130)
    nvgBezierTo(c,386,116,392,106,407,104)
    nvgBezierTo(c,407,121,403,130,388,130)
    nvgFillColor(c,nvgRGBA(255,222,197,255))
    nvgFill(c)
    nvgBeginPath(c)
    nvgMoveTo(c,340,125)
    nvgBezierTo(c,349,134,360,135,370,131)
    nvgMoveTo(c,389,126)
    nvgBezierTo(c,400,125,404,118,406,112)
    nvgStrokeColor(c,nvgRGBA(56,22,15,255))
    nvgStrokeWidth(c,3)
    nvgStroke(c)
end
function M.counter(p,enter,done)
    effect(p,"hunt",360,259,720,360,function(c,t)
        local u=(t*.5)%1
        glow(c,28,142,68,42+25*sin(t*3))
        for i=1,6 do
            local v=(u+i*.17)%1
            glow(c,62+14*sin(v*pi*2),204-v*86,8+v*9,48*(1-v))
        end
        if (t+1.4)%3.65<.12 or (done and t<.28) then blink(c) end
        local phase=(enter or done) and math.min(1,t/.85) or 1
        if done and phase<1 then
            local a=math.floor(235*math.min(1,(1-phase)*4))
            nvgBeginPath(c)
            nvgMoveTo(c,286,315)
            nvgLineTo(c,286+96*math.min(1,phase*3),313)
            nvgStrokeColor(c,nvgRGBA(91,43,19,a))
            nvgStrokeWidth(c,2)
            nvgStroke(c)
            if phase>.3 then
                nvgBeginPath(c)
                nvgRect(c,381,301,22,22)
                nvgStrokeColor(c,nvgRGBA(188,48,22,a))
                nvgStrokeWidth(c,3)
                nvgStroke(c)
                star(c,392,312,7,a)
            end
        end
        for i=1,12 do
            local v=phase*pi
            star(c,275+math.cos(i*4)*phase*116,298-145*phase+sin(i*2)*40*phase,
                (done and 7 or 3)*sin(v),225*sin(v))
        end
        star(c,647,235,3+sin(t*2)*2,175)
    end)
end
return M
