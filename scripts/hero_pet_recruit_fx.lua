-- 招募场景按候选位绘制，光柱在灵宠后方，脚下流光与名字牌分层。
local Tween=require("LuaTween")
local ornament=require("hero_realm_skin").ornament
local M={}

function M.stop(c)
    local state=c.petLight
    if not state then return end
    c.petLight=nil
    for _,handle in ipairs(state.handles) do handle:Kill() end
end

local function layer(host,index,q,state)
    local red=q==5
    local r,g,b=255,red and 69 or 157,red and 47 or 22
    local function tint(a) return nvgRGBA(r,g,b,math.floor(a)) end
    local function light(a) return nvgRGBA(255,red and 203 or 238,red and 139 or 151,math.floor(a)) end
    -- 云台脚点位于候选容器 (100,208)，底部不遮挡招募按钮。
    ornament(host,100,48,216,400,function(_,_,vg)
        local t,flash=state.phase,state.flash
        local strength=state.glow*(.87+.13*math.cos(2*math.pi*t))
        local function fill(paint) nvgFillPaint(vg,paint);nvgFill(vg) end
        local function beam(x,w,top,color)
            nvgBeginPath(vg)
            nvgMoveTo(vg,108+x-w,top)
            nvgLineTo(vg,108+x+w,top)
            nvgLineTo(vg,108+.78*x+.78*w,360)
            nvgLineTo(vg,108+.78*x-.78*w,360)
            nvgClosePath(vg)
            fill(nvgLinearGradient(vg,0,top,0,356,tint(0),color))
        end
        beam(0,105,0,tint(strength*82+flash*113))
        beam(0,75,8,tint(strength*73+flash*96))
        beam(0,51,18,light(strength*105+flash*110))
        for i=-2,2 do
            local u=(t+i*.37)%1
            beam(i*40,2+4*u,20+100*u,light(strength*(40+92*math.sin(u*math.pi))))
        end
        nvgSave(vg);nvgTranslate(vg,108,357);nvgScale(vg,1,.245)
        nvgBeginPath(vg);nvgCircle(vg,0,0,106)
        fill(nvgRadialGradient(vg,0,0,14,106,tint(169*strength+80*flash),tint(0)))
        for i=0,1 do
            local u=(t+i*.5)%1
            nvgBeginPath(vg);nvgCircle(vg,0,0,62+40*u)
            nvgStrokeWidth(vg,3);nvgStrokeColor(vg,light((1-u)*231*strength));nvgStroke(vg)
        end
        nvgRestore(vg)
        for i=1,12 do
            local u=(t+i*.618)%1
            local x=108+(i%2==0 and -1 or 1)*(44+(i*19)%45)
            local y=358-260*u
            local size=(2+i%4)*math.sin(math.pi*u)
            nvgBeginPath(vg);nvgMoveTo(vg,x,y-size*2);nvgLineTo(vg,x+size*.65,y)
            nvgLineTo(vg,x,y+size*2);nvgLineTo(vg,x-size*.65,y);nvgClosePath(vg)
            nvgFillColor(vg,light(249*strength));nvgFill(vg)
        end
    end,"pet_column_"..index)
end

function M.mount(c,host,index,quality,refreshed)
    if quality~=4 and quality~=5 then return end
    if not c.petLight then
        local state={phase=0,glow=refreshed and 0 or 1,flash=refreshed and 1 or 0,handles={}}
        c.petLight=state
        -- Value 仅读写标量，句柄表和另外两条轨道均不参与初始值快照。
        local function track(key,target,seconds,ease)
            return Tween.Value(function()return state[key] end,function(v)state[key]=v end,target,seconds,ease)
        end
        state.handles[1]=track("phase",1,2.4,"linear"):SetLoops(-1)
        if refreshed then
            state.handles[2]=track("flash",0,.44,"outCubic")
            state.handles[3]=track("glow",1,.28,"outCubic"):SetDelay(.22)
        end
    end
    layer(host,index,quality,c.petLight)
end
return M
