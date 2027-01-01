-- 720 宽逻辑尺寸。普通房、回刷和独立首领房共用主线房间进度。
local UI=require("urhox-libs/UI")
local Transition=require("urhox-libs/UI/Core/Transition")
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
-- 图集按 720 宽实跑像素打包。帧的宽高直接决定显示尺寸，独立于点击区域。
local art={enemy={32,30},elite={32,30},swords={33,33}}
local function sprite(p,i,x,y,id)
    local a=art[i]
    return put(p,UI.Panel{id=id,backgroundImage="image/fengshen_ui/campaign_"..i..".png",
        backgroundFit="contain",pointerEvents="none"},x,y,a[1],a[2])
end
local rowY=62
M.homeTop=88
M.homeRowY=M.homeTop+rowY
local function stone(p,x,variant,lit,done)
    local edge=lit and 0x71371c or 0x564736
    local face=done and 0x99d8bb or lit and 0xffcd78 or 0xcac1ac
    local shade=done and 0x519e8c or lit and 0xde8036 or 0x968f82
    ornament(p,x,rowY,50,46,function(line,box)
        local k=variant%5
        local base={2,12,8,12,8,7,15,3+k,35,4,41,8,41,13,48,13,48,33,42,33,42,39,33,43,14,42,8,38,8,33,2,33}
        line(base,shade,edge,2)
        line({3,13,9,13,9,8,15,4+k,35,5,40,9,40,14,47,14,47,29,40,29,40,35,33,39,15,38,9,35,9,29,3,29},face)
        line({11,14,11,10,16,6+k,33,7},nil,lit and 0xfff0b7 or 0xf0e3ce,2)
    end)
    if done then put(p,require("ui_atlas_images").checkmark(),x+1,rowY-1,28,24) end
end
-- 触区顶部在进度条内 y=3，绘制和提示位置与石格共用中心线。
local gateY=rowY-3
local function gateBody(p,ready,boss)
    local t=0
    local ink=0x502b1a
    local node=ornament(p,23,gateY,46,48,function(path,box,c)
        local gold=ready and 0xffb33f or 0xe6bc7b
        local red=ready and 0xd8582d or 0x976245
        box(7,14,32,30,2,0x432119,ink,2)
        if ready or boss then
            local sway=ready and math.sin(t*5) or 0
            local tip=22+sway+(ready and 12*math.max(0,1-t/.32) or 0)
            nvgBeginPath(c)
            nvgMoveTo(c,23,44)
            nvgBezierTo(c,12,44,14,34,18,29)
            nvgLineTo(c,19,34)
            nvgBezierTo(c,24,31,24,tip+4,22+sway,tip)
            nvgBezierTo(c,31,27,35,44,23,44)
            nvgFillColor(c,nvgRGBA(255,111,26,255))
            nvgFill(c)
            path({19,43,19,38,21,39,24,tip+8,27,39,26,43},0xffed89)
        else
            box(13,18,20,25,0,0xb76036)
            path({23,19,23,43},nil,ink,2)
            box(19,27,8,9,2,gold,ink,1.5)
        end
        for _,x in ipairs({7,33}) do
            box(x,15,6,28,1,red,ink,2)
            box(x+1,20,2,18,1,gold)
            box(x-2,39,10,6,2,0xffe4a7,ink,2)
        end
        box(12,43,22,4,1,0xe8b775,ink,2)
        box(6,13,34,6,2,red,ink,2)
        -- 单层飞檐，两端上挑。用完整色块保留小尺寸下的轮廓。
        nvgBeginPath(c)
        nvgMoveTo(c,2,6)
        nvgBezierTo(c,9,13,14,3,23,3)
        nvgBezierTo(c,32,3,37,13,44,6)
        nvgBezierTo(c,44,12,41,15,36,15)
        nvgLineTo(c,10,15)
        nvgBezierTo(c,5,15,2,12,2,6)
        nvgClosePath(c)
        nvgFillColor(c,nvgRGBA(gold>>16,(gold>>8)&255,gold&255,255))
        nvgFill(c)
        nvgStrokeColor(c,nvgRGBA(80,43,26,255))
        nvgStrokeWidth(c,2)
        nvgStroke(c)
        path({7,11,13,11,21,7},nil,0xffeaad,2)
        path({17,11,23,5,29,11,23,17},0xfff1be,ink,2)
    end,ready and "hero_gate_open" or "hero_gate")
    if ready then
        function node:Update(dt) t=t+dt end
    end
end
local function spark(line,x,y,r)
    line({x,y-r,x+r*.25,y-r*.24,x+r*.8,y,x+r*.23,y+r*.25,x,y+r,x-r*.24,y+r*.25,x-r*.8,y,x-r*.25,y-r*.24},0xffffc8,0xe58019,1)
end
local function drawGate(p,ready,boss)
    if not ready then return gateBody(p,false,boss) end
    local t=0
    -- 原特效盒的光圈中心在 (31,47)，与门楼对齐，锚点不参与热区计算。
    local cx,cy=23.5,gateY+100.52/2-47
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
    gateBody(p,true,boss)
    ornament(p,cx,cy,63,100.52,function(line)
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
-- 以首个可见房间之前的距离为进度。战斗图标切换会重建节点，动画进度留在宿主。
local function roomStrip(p,x,w,first)
    local target=first*50
    if p.first and first>p.first then
        local slide=p.slide or {base=p.first,pool={}}
        Transition.Start(slide.pool,"translateX",p.first*50,target,.32,"easeInOutCubic")
        p.slide=slide
    end
    p.first=first
    local slide=p.slide
    local base=slide and slide.base or first
    local viewport=put(p,UI.Panel{id="hero_room_viewport",overflow="hidden",pointerEvents="none"},x+w/2,53,w,106)
    local width=w+(first-base)*50
    local strip=put(viewport,UI.Panel{id="hero_room_strip",pointerEvents="none"},width/2,53,width,106)
    if slide then
        local function position()
            local offset=Transition.GetValue(slide.pool,"translateX") or target
            strip:SetStyle{left=(base*50-offset)*1.5}
        end
        position()
        function strip:Update(dt)
            if p.slide~=slide then return end
            local running=Transition.Update(slide.pool,dt)
            position()
            if not running then p.slide=nil end
        end
    end
    return strip,base
end
local function paint(p,layer,done,combat,boss,ready,st)
    p:ClearChildren()
    p.bossStatus,p.lastHp,p.lastSec=nil,nil,nil
    local row,rooms=C.get(layer)
    local count=#rooms
    local visible=math.min(4,count)
    local first=math.min(count-visible,math.floor(done/3)*3)
    local w=visible*50
    local x=170-w/2-10
    label(p,"【普通】封神路 "..C.label(layer),157,22,241,21,"#FFCF61","#54270F","hero_room_title")
    ornament(p,160,62,w+50,20,function(_,box)
        box(0,3,w+50,14,6,0xb99b76,0x60391e,2)
        local offset=p.slide and Transition.GetValue(p.slide.pool,"translateX") or first*50
        box(1,4,math.min(w+48,48+50*done-offset),11,5,0xffbb60)
    end)
    put(p,require("hero_icon")("actions",3,69),x-25,62,47,56)
    local strip,base=roomStrip(p,x,w,first)
    for k=base+1,first+visible do
        local cx=(k-base-.5)*50
        stone(strip,cx,(row.chapter+row.sort+3*k)%5,k<=done+1,k<=done)
        if k>done then
            local r=rooms[k]
            if combat and k==done+1 then
                local blades=sprite(strip,"swords",cx,62,"hero_room_swords")
                local age=0
                function blades:Update(dt)
                    age=age+dt
                    self:SetStyle{top=68-3*math.sin(age*6)}
                end
            else
                local enemy=sprite(strip,r[1]==0 and r[2]>0 and "elite" or "enemy",cx,61)
                if k>done+1 then enemy:SetStyle{opacity=.66} end
            end
        end
    end
    local host=put(p,UI.Panel{pointerEvents="box-none"},170+w/2+15,53,53,86)
    local gate=put(host,UI.Panel{id="hero_boss_entry",pointerEvents=ready and "auto" or "none",
        onClick=ready and p.open or nil},30,43,46,100)
    local gateX=170+w/2+18.5
    drawGate(gate,ready,boss)
    if p.energyPaused then
        label(p,"封神石不足，自动暂停",128,rowY+37,222,18,"#FFF2C9","#87320E","hero_energy_pause")
    end
    if ready then
        label(p,"挑战首领",gateX,rowY+37,90,17,"#FFE990","#852607","hero_boss_caption")
        if not p.energyPaused and p.retryHint then
            label(p,p.retryHint,125,rowY+37,238,16,"#FFF2C9","#402013","hero_boss_retry_hint")
        elseif not p.energyPaused and layer==tonumber(st.gear.cleared)+1 and layer<=5 then
            local rewards=require("hero_drops").fixed(require("hero_gear").stage(layer).first,tonumber(st.actor.profession))
            local names={}
            for _,v in ipairs(rewards) do
                names[#names+1]=require("hero_resources").item(v.itemId).nameCN.."×"..v.count
            end
            label(p,"首通 "..table.concat(names," "),125,rowY+37,238,16,"#FFF2C9","#402013","hero_boss_reward")
        end
    elseif boss then
        p.bossStatus=label(p,"",164,rowY+37,260,19,"#FFF2C9","#822615","hero_boss_status")
    elseif not boss and done<count then
        label(p,math.floor(done/count*100+.5).."%",gateX,rowY+36,60,16,"#FFF2C9","#402013","hero_room_percent")
    end
end
local function bossStatus(p,core,session)
    local target=core.monsters and core.monsters[1]
    local room=session.combatRoom
    if not (p.bossStatus and room and target and target.tier=="boss" and target.maxHp>0) then return end
    local hp=math.ceil(100*math.max(0,target.hp)/target.maxHp)
    local sec=room.deadline and math.max(0,math.ceil(room.deadline-core.time))
    if p.lastHp==hp and p.lastSec==sec then return end
    p.lastHp,p.lastSec=hp,sec
    p.bossStatus:SetText("首领血量 "..hp.."%"..(sec and "    剩余 "..sec.."秒" or ""))
end
local function retryHint(g,layer)
    local auto=require("hero_auto")
    if not auto.enabled(g) or not auto.selected(g,"boss") then return end
    if tonumber(g.autoBlocked)==layer then return "换好装备，可手动再战" end
    if not auto.mayChallenge(g,layer) then return "自动次数用完，可手动挑战" end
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
                self.layer,self.first,self.slide=nil,nil,nil
            end
            return
        end
        if not self:IsVisible() then
            -- 旧 HUD 上的附属状态也按新高度向下让位。
            wave:SetVisible(false)
            wave:SetStyle{height=self.props.height-12}
            self:SetVisible(true)
        end
        local top=self.homeTop or math.max(0,wave.props.top-12)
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
        local paused=rt.autoEnergyPaused==true and not boss and (rt.state=="advance" or rt.state=="bossReady")
        local hint=ready and retryHint(g,layer) or nil
        if self.layer==layer and self.done==done and self.combat==combat and self.boss==boss and self.ready==ready
            and self.retryHint==hint
            and self.energyPaused==paused then
            if boss then bossStatus(self,core,session) end
            return
        end
        if self.layer~=layer or done<self.done or ready or boss then
            self.first,self.slide=nil,nil
        end
        self.layer,self.done,self.combat,self.boss,self.ready=layer,done,combat,boss,ready
        self.energyPaused,self.retryHint=paused,hint
        paint(self,layer,done,combat,boss,ready,session.main.heroResources)
        if boss then bossStatus(self,core,session) end
    end
    return p
end
return M
