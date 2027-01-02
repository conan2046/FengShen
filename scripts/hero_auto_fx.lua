-- 首页装饰使用 720 宽基准，随宿主销毁，不接管点击。
local ornament=require("hero_realm_skin").ornament
local M={}
local function diamond(host,x,y,id)
    local o=ornament(host,x,y,18,18,function(path)
        path({9,1,17,9,9,17,1,9},0xef1910,0x3e130e,2)
        path({5,9,9,5,12,8},0xff6650)
    end,id)
    return o
end
M.diamond=diamond

function M.task(host,progress)
    local guide=require("hero_guide")
    local compare=require("hero_compare")
    local t=0
    local effect=ornament(host,121.5,36,269,89,function(line,box,c)
        for i=5,0,-1 do
            local d=i*1.15
            nvgBeginPath(c)
            nvgRoundedRect(c,14-d,9-d,241+d*2,71+d*2,6+d)
            nvgStrokeWidth(c,2.5)
            nvgStrokeColor(c,nvgRGBA(83,211,255,math.floor(12+(5-i)*8)))
            nvgStroke(c)
        end
        nvgBeginPath(c)
        nvgRoundedRect(c,13.5,8.5,242,72,6)
        local u=(math.sin(t*math.pi*2)+1)*.5
        nvgStrokeWidth(c,2.6)
        nvgStrokePaint(c,nvgLinearGradient(c,0,5+75*u,269,80-75*u,nvgRGBA(174,245,255,math.floor(76+u*178)),nvgRGBA(194,255,255,math.floor(252-u*158))))
        nvgStroke(c)
        local p=(t*.73)%1
        for i=0,1 do
            local x=25+218*(i==1 and p or 1-p)
            local y=i==1 and 9 or 80
            nvgBeginPath(c);nvgRoundedRect(c,x-30,y-2,60,4,2)
            nvgFillPaint(c,nvgLinearGradient(c,x-30,y,x+28,y,nvgRGBA(124,244,255,0),nvgRGBA(246,255,255,212)))
            nvgFill(c)
        end
        local cy=41-math.sin(t*math.pi*2)*5
        line({235,cy-17,245,cy-17,242,cy+4,238,cy+4},0xb6f4ff,0x629ca8,1.2)
        line({240,cy+9,244,cy+13,240,cy+17,236,cy+13},0xb6f4ff,0x629ca8,1)
        -- 任务仍可领取，保留亮框和感叹号，手势交给当前引导。
        if guide.active() or compare.active() then return end
        local phase=t%1
        local rad=math.min(46,math.max(0,(phase-.21)*170))
        if phase>.21 and phase<.66 then
            local alpha=math.max(0,math.min(1,(.66-phase)*3.4))
            nvgBeginPath(c);nvgCircle(c,136,45,rad+4)
            nvgFillPaint(c,nvgRadialGradient(c,136,45,math.max(0,rad-10),rad+4,nvgRGBA(255,219,91,0),nvgRGBA(255,225,100,math.floor(135*alpha))))
            nvgFill(c)
            nvgBeginPath(c);nvgCircle(c,136,45,rad)
            nvgStrokeColor(c,nvgRGBA(255,246,182,math.floor(250*alpha)));nvgStrokeWidth(c,3.5);nvgStroke(c)
        end
        local k=.5+.5*math.cos((phase-.26)*math.pi*2)
        nvgSave(c)
        nvgTranslate(c,136+(1-k)*20,45+(1-k)*18)
        line({0,4,1,0,6,0,17,12,21,10,26,13,30,13,36,18,39,26,37,33,27,39,19,38,8,30,7,25,10,22,16,24},0xffedcb,0x422716,2)
        line({18,13,21,18,24,17,26,22,29,20,31,24},nil,0x855132,1.7)
        line({11,24,17,26,20,30},nil,0x855132,1.5)
        line({22,37,38,27,45,35,29,46},0x8cc7bb,0x482914,2)
        line({27,42,42,32,45,36,30,47},0xffbd5d,0x502916,1.5)
        line({24,36,38,28,40,30,26,39},0xffc86a,0x64381a,1.2)
        nvgRestore(c)
    end,"hero_task_fx")
    effect:SetVisible(false)
    local active=false
    function effect:Update(dt)
        if active then t=(t+dt)%100 end
    end
    return function(on)
        if on==active then return end
        active,t=on,0
        effect:SetVisible(on)
        host:SetStyle{backgroundColor=on and {51,105,147,114} or {47,117,168,39},borderRadius=on and 11 or 20}
        progress:SetStyle{fontColor=on and {255,244,95,255} or {34,84,127,255},
            textStroke={width=on and 1.5 or 0,color="#28557C"}}
    end
end

function M.spin(foot,face,center,arrows)
    local t,enabled,active=0,false,false
    local shine=ornament(foot,32,33,66,66,function(line,box,c)
        nvgBeginPath(c);nvgCircle(c,33,33,31)
        nvgStrokeColor(c,nvgRGBA(255,243,124,math.floor(180+70*math.sin(t*6))))
        nvgStrokeWidth(c,2.2);nvgStroke(c)
        nvgBeginPath(c);nvgCircle(c,33+30*math.sin(t*5),33+30*math.cos(t*5),3)
        nvgFillColor(c,nvgRGBA(255,255,208,246));nvgFill(c)
    end)
    shine:SetVisible(false)
    function shine:Update(dt)
        if not active then return end
        t=(t+dt)%4
        arrows:SetStyle{rotate=t*270%360,transformOrigin="center"}
    end
    return function(on,short)
        -- 底色表示自动开关，箭头和流光表示当前可继续出战。
        local running=on and not short
        if enabled==on and active==running then return end
        enabled,active,t=on,running,0
        shine:SetVisible(running)
        arrows:SetStyle{rotate=0}
        center:SetStyle{backgroundColor=on and "#FFDF84" or "#E8F7FF"}
        face:SetStyle{borderColor=on and "#7C3F15" or "#356D9D",
            backgroundColor=on and "#FFB12A" or "#9BD7FC"}
    end
end
return M
