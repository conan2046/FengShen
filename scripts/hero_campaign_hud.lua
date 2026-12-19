-- 720 宽逻辑尺寸。普通房、回刷和独立首领房共用主线房间进度。
local UI=require("urhox-libs/UI")
local C=require("hero_campaign")
local ornament=require("hero_realm_skin").ornament
local M={}
local function put(host,node,x,y,w,h)
    node:SetStyle{position="absolute",left=(x-w/2)*1.5,top=(y-h/2)*1.5,width=w*1.5,height=h*1.5}
    host:AddChild(node)
    return node
end
local function label(host,text,x,y,w,n,fg,edge,id)
    return put(host,UI.Label{id=id,text=text,fontSize=n,fontWeight="bold",textAlign="center",
        verticalAlign="middle",whiteSpace="nowrap",lineHeight=1.05,fontColor=fg,
        textStroke={width=2,color=edge},pointerEvents="none"},x,y,w,n+15)
end
local art={{16,2,96,124},{144,2,96,124},{2,133,124,118},{130,131,124,122}}
local function sprite(p,i,x,y,w,h,id)
    local a=art[i]
    local node=put(p,UI.Panel{id=id,overflow="hidden",pointerEvents="none"},x,y,w,h)
    local sx,sy=1.5*w/a[3],1.5*h/a[4]
    node:AddChild(UI.Panel{position="absolute",left=-a[1]*sx,top=-a[2]*sy,width=256*sx,height=256*sy,
        backgroundImage="image/ui_atlases/hero_campaign.png",backgroundFit="fill",pointerEvents="none"})
    return node
end
local function stone(p,x,variant,lit,done)
    local edge=lit and 0x71371c or 0x564736
    local face=done and 0x99d8bb or lit and 0xffcd78 or 0xcac1ac
    local shade=done and 0x519e8c or lit and 0xde8036 or 0x968f82
    ornament(p,x,62,50,46,function(line,box)
        local k=variant%5
        local base={2,12,8,12,8,7,15,3+k,35,4,41,8,41,13,48,13,48,33,42,33,42,39,33,43,14,42,8,38,8,33,2,33}
        line(base,shade,edge,2)
        line({3,13,9,13,9,8,15,4+k,35,5,40,9,40,14,47,14,47,29,40,29,40,35,33,39,15,38,9,35,9,29,3,29},face)
        line({11,14,11,10,16,6+k,33,7},nil,lit and 0xfff0b7 or 0xf0e3ce,2)
        if done then
            line({13,22,18,17,23,22,34,11,39,16,23,33},0xfff7d0,0x305343,2)
        end
    end)
end
local function spark(line,x,y,r)
    line({x,y-r,x+r*.25,y-r*.24,x+r*.8,y,x+r*.23,y+r*.25,x,y+r,x-r*.24,y+r*.25,x-r*.8,y,x-r*.25,y-r*.24},0xffffc8,0xe58019,1)
end
local function flame(p)
    local t=0
    -- 原始锚点(31/63,45.39794/100.52)，Y 轴从下向上，宿主不能裁掉外圈。
    local cx,cy=23.5,50+6.687+(0.451631-.5)*100.52
    local halo=ornament(p,cx,cy,63,100.52,function(line,box,c)
        local intro=math.min(1,t/.52)
        local beat=(math.sin(t*5)+1)*.5
        for i=0,2 do
            nvgBeginPath(c)
            nvgCircle(c,31,47,22+beat*4+i*2)
            nvgStrokeWidth(c,5-i)
            nvgStrokeColor(c,nvgRGBA(255,109+45*i,12,135-30*i))
            nvgStroke(c)
        end
        if intro<1 then
            nvgBeginPath(c)
            nvgCircle(c,31,47,7+intro*31)
            nvgStrokeWidth(c,6-4*intro)
            nvgStrokeColor(c,nvgRGBA(255,245,153,math.floor(255*(1-intro))))
            nvgStroke(c)
        end
    end,"hero_gate_aura")
    sprite(p,2,23,50,46,65,"hero_gate_open")
    ornament(p,cx,cy,63,100.52,function(line,box,c)
        for i=0,5 do
            local k=(t*.77+i*.31)%1
            local x=31+(-1)^i*(16+math.sin(k*6+i)*8)
            spark(line,x,76-68*k,1+4*math.sin(k*math.pi))
        end
        local f=(t*1.3)%1
        line({24,73,30,61,32,65,36,56-6*f,39,68,35,73},0xfff5a4)
    end,"hero_gate_sparks")
    function halo:Update(dt)
        t=t+dt
    end
end
local function paint(p,layer,done,combat,boss,ready)
    p:ClearChildren()
    local row,rooms=C.get(layer)
    local count=#rooms
    local visible=math.min(4,count)
    local first=math.min(count-visible,math.floor(done/3)*3)
    local w=visible*50
    local x=170-w/2-10
    label(p,"【普通】封神路 "..(row.chapter-999).."-"..row.sort,157,22,241,21,"#FFCF61","#54270F","hero_room_title")
    ornament(p,160,62,w+50,20,function(_,box)
        box(0,3,w+50,14,6,0xb99b76,0x60391e,2)
        box(1,4,math.min(w+48,48+50*(done-first)),11,5,0xffbb60)
    end)
    put(p,require("hero_icon")("actions",3,69),x-25,62,47,56)
    for i=1,visible do
        local k=first+i
        local cx=x+(i-.5)*50
        stone(p,cx,(row.chapter+row.sort+3*k)%5,k<=done+1,k<=done)
        if k>done then
            local r=rooms[k]
            if combat and k==done+1 then
                local blades=require("hero_skill_ui").parts.icon(p,13,cx*1.5,62*1.5,50)
                local age=0
                function blades:Update(dt)
                    age=age+dt
                    self:SetStyle{top=68-3*math.sin(age*6)}
                end
            else
                local enemy=sprite(p,r[1]==0 and r[2]>0 and 4 or 3,cx,61,32,30)
                if k>done+1 then enemy:SetStyle{opacity=.66} end
            end
        end
    end
    local host=put(p,UI.Panel{pointerEvents="box-none"},170+w/2+15,53,53,86)
    local gate=put(host,UI.Panel{id="hero_boss_entry",pointerEvents=ready and "auto" or "none",
        onClick=ready and p.open or nil},30,43,46,100)
    local gateX=170+w/2+18.5
    if ready then
        flame(gate)
        label(p,"挑战首领",gateX,89,90,17,"#FFE990","#852607","hero_boss_caption")
    else
        sprite(gate,boss and 2 or 1,23,50,46,65,"hero_gate")
        if not boss and done<count then
            label(p,math.floor(done/count*100+.5).."%",gateX,84.203,60,16,"#FFF2C9","#402013","hero_room_percent")
        end
    end
end
function M.create(wave,open)
    local p=put(wave.parent,UI.Panel{id="hero_room_progress",pointerEvents="box-none",visible=false},360,53,340,106)
    p.open=open
    function p:sync(rt)
        local core=rt and rt.core
        local session=core and core.heroGear
        if not session then
            if self:IsVisible() then
                self:SetVisible(false)
                wave:SetStyle{height=72}
                wave:SetVisible(true)
                self.layer=nil
            end
            return
        end
        if not self:IsVisible() then
            -- 旧 HUD 上的附属状态也按新高度向下让位。
            wave:SetVisible(false)
            wave:SetStyle{height=self.props.height-12}
            self:SetVisible(true)
        end
        local top=math.max(0,wave.props.top-12)
        if self.props.top~=top then self:SetStyle{top=top} end
        local layer=core.layer
        local boss=session.plan.bossRoom~=nil
        local g=session.main.heroResources.gear
        local ready=not boss and (rt.state=="bossReady" or session.farming==true)
        local done
        if ready or boss then done=session.plan.bossRoom and C.count(layer) or session.plan.waveCount
        elseif tonumber(g.cleared)+1==layer then done=tonumber(g.room) or 0
        else done=tonumber(g.stage)==layer and tonumber(g.replayRoom) or 0 end
        local combat=not ready and not boss and rt.state=="combat"
        if self.layer==layer and self.done==done and self.combat==combat and self.boss==boss and self.ready==ready then return end
        self.layer,self.done,self.combat,self.boss,self.ready=layer,done,combat,boss,ready
        paint(self,layer,done,combat,boss,ready)
    end
    return p
end
return M
