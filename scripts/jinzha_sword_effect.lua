-- 金吒飞剑表现与临时编辑器：只创建视觉，不参与伤害或战斗随机数。
local M = {}
local Trajectory = require('sword_trajectory')
function M.SkillTint(familyId)
    if familyId==1 then return {255,165,85,255} end
    if familyId==5 or familyId==4 then return {140,225,255,255} end
    return nil
end
M.tune = {count=20, angle=40, duration=0.85, spacing=0, scale=1.4}
local seed = 1949
local function random()
    seed = (seed * 48271) % 2147483647
    return seed / 2147483647
end

function M.NewCombat(ui,scene)
    -- 开战前请求拖尾图集，避免第一批技能剑出现时才触发资源下载。
    local SpriteSheet=require('urhox-libs/Sprite/SpriteSheet')
    local ImageCache=require('urhox-libs/UI/Core/ImageCache')
    for _,path in ipairs({'image/skill/pixelfx/fengshen-fire-trail.sprite.json','image/skill/pixelfx/fengshen-ice-trail.sprite.json'}) do
        local sheet=SpriteSheet.Load(path)
        local page=sheet and sheet:GetPageForFrame(1)
        if page then ImageCache.Get(page) end
    end
    return {ui=ui,scene=scene,active={},tune=M.tune}
end

function M.New(ui, scene, stage, layout, preview, onOpen, onClose)
    local s=M.NewCombat(ui,scene)
    s.onOpen,s.onClose=onOpen,onClose
    local panel=ui.Panel{id='jinzha_effect_panel',position='absolute',left=0,top=layout.top,
        width=layout.width,height=layout.height,zIndex=150,backgroundColor={20,30,45,250},borderRadius=10}
    s.panel=panel
    local title=ui.Label{text='金吒飞剑效果编辑器',position='absolute',left=10,top=8,width=layout.width-20,height=45,
        fontSize=29,fontColor={255,255,255,255},textAlign='center',pointerEvents='none'}
    panel:AddChild(title)
    local function row(name,key,y,step,lo,hi,fmt)
        local label=ui.Label{position='absolute',left=40,top=y,width=layout.width-400,height=55,fontSize=26,
            fontColor={255,255,255,255},pointerEvents='none'}
        local function refresh() label:SetText(name..'  '..string.format(fmt,s.tune[key])) end
        panel:AddChild(label)
        for i,kind in ipairs({'minus','plus'}) do
            local direction=i==1 and -1 or 1
            local b=ui.Panel{id='jinzha_'..key..'_'..kind,
                position='absolute',left=layout.width-(3-i)*170,top=y,width=140,height=50,
                onClick=function() s.tune[key]=math.max(lo,math.min(hi,s.tune[key]+direction*step));refresh() end}
            require("hero_dialog").symbol(b,kind,70/1.5,25/1.5,30)
            panel:AddChild(b)
        end
        refresh()
    end
    row('数量','count',65,1,1,20,'%d 把')
    row('随机角度','angle',125,5,0,85,'±%d°')
    row('飞行时间','duration',185,0.1,0.2,2,'%.2f 秒')
    row('发射间隔','spacing',245,0.02,0,0.4,'%.2f 秒')
    row('剑的大小','scale',305,0.1,0.3,3,'%.1f 倍')
    panel:AddChild(ui.Button{id='jinzha_preview',text='播放预览',position='absolute',left=40,top=380,
        width=440,height=65,fontSize=27,onClick=function() if preview then preview() end end})
    panel:AddChild(ui.Button{id='jinzha_close',text='关闭调试',position='absolute',left=layout.width-480,top=380,
        width=440,height=65,fontSize=27,onClick=function() M.Close(s) end})
    stage:AddChild(panel); panel:SetVisible(false)
    s.openButton=ui.Button{id='jinzha_open',text='飞剑特效',position='absolute',left=10,top=2,
        width=155,height=48,fontSize=21,zIndex=99,onClick=function()
            if not s.open then s.open=true; if s.onOpen then s.onOpen() end end
            panel:SetVisible(true)
        end}
    scene:AddChild(s.openButton)
    s.openButton:SetVisible(false)
    return s
end

function M.SetDebugVisible(s, visible)
    if not s then return end
    if not visible then M.Close(s) end
    if s.openButton then s.openButton:SetVisible(visible == true) end
end

function M.Close(s)
    if not s then return end
    if s.panel then s.panel:SetVisible(false) end
    if s.open then s.open=false; if s.onClose then s.onClose() end end
end

function M.Destroy(s)
    if not s then return end
    M.Close(s)
    if s.panel then s.panel:Destroy(); s.panel=nil end
    for _,w in pairs(s.combatWidgets or {}) do w:Destroy() end
    for _,w in pairs(s.combatTrails or {}) do w:Destroy() end
    for _,pool in pairs(s.swordPool or {}) do for _,w in ipairs(pool) do w:Destroy() end end
    for _,pool in pairs(s.trailPool or {}) do for _,w in ipairs(pool) do w:Destroy() end end
    for _,w in ipairs(s.shieldSwords or {}) do w:Destroy() end
    for _,w in ipairs(s.echoes or {}) do w:Destroy() end
    for _,w in ipairs(s.echoTrails or {}) do w:Destroy() end
end

local function makeCombatSword(s, family, scale)
    local size=55*scale
    local w=s.ui.Panel{position='absolute',width=size,height=size*33/193,
        backgroundImage='image/skill/jinzha/sword.png',backgroundFit='contain',
        pointerEvents='none',zIndex=3,imageTint=M.SkillTint(family) or {255,255,255,255}}
    s.scene:AddChild(w)
    return w
end

local function makeCombatTrail(s, family, scale)
    local tw=55*scale*1.35
    local th=tw*(family==1 and 40/200 or 64/176)
    local name=family==1 and 'fengshen-fire-trail' or 'fengshen-ice-trail'
    local w=s.ui.Sprite{src='image/skill/pixelfx/'..name..'.sprite.json',defaultAnimation='effect',
        autoPlay=true,loop=true,position='absolute',width=tw,height=th,
        objectFit='contain',pointerEvents='none',zIndex=2,
        blendMode=family==5 and 'lighter' or nil}
    s.scene:AddChild(w)
    return w
end

-- 飞剑是无子节点、不可点击的纯表现控件；逐帧移动只更新绘制坐标，
-- 不把 20 把剑及其拖尾的位置变化送进 Yoga 重新排布整棵界面。
local function moveCombatVisual(widget, sceneLayout, left, top, width, height, angle)
    local layout = widget.absoluteLayout
    if not layout then
        layout = {}
        widget.absoluteLayout = layout
    end
    layout.x, layout.y = sceneLayout.x + left, sceneLayout.y + top
    layout.w, layout.h = width, height
    widget.props.rotate = angle
end

-- 每帧准备一组，复用时保留原有剑身、拖尾和逐帧轨迹。
local function warmCombat(s)
    s.swordPool=s.swordPool or {}; s.trailPool=s.trailPool or {}
    s.warmIndex=(s.warmIndex or 0)+1
    local index=s.warmIndex
    local family,scale
    if index<=20 then family,scale=5,2.0
    elseif index<=25 then family,scale=1,1.8
    elseif index==26 then family,scale=0,1.4
    else return end
    local key=tostring(family)..':'..tostring(scale)
    local swords=s.swordPool[key] or {};s.swordPool[key]=swords
    local sword=makeCombatSword(s,family,scale);sword:SetVisible(false);swords[#swords+1]=sword
    if family~=0 then
        local trails=s.trailPool[key] or {};s.trailPool[key]=trails
        local trail=makeCombatTrail(s,family,scale);trail:SetVisible(false);trails[#trails+1]=trail
    end
end

-- 剑影只跟随真实弹体展开、收束，不另建弹道，不参与目标分配或命中。
local cold={[1020]=true,[1050]=true,[1080]=true,[1090]=true,[1120]=true,[1150]=true}
local fan={[1040]=2,[1050]=2,[1060]=2,[1070]=2,[1080]=2,[1100]=2,[1130]=4,[1140]=4,[1150]=4}
local function spread(s,p,id,layout,x,y,angle,size,used)
    local count=fan[id] or 0
    if count==0 or used>=8 then return used end
    local t=math.min(1,p.time/math.max(.01,p.volley.cfg.duration))
    local open=math.sin(t*math.pi)
    if open<.08 then return used end
    local a=math.rad(angle)
    local dx,dy=math.cos(a),math.sin(a)
    for i=1,math.min(count,8-used) do
        used=used+1
        local w=s.echoes[used]
        if not w then
            w=makeCombatSword(s,0,1.8)
            s.echoes[used]=w
            -- 两翼用暖色剑气勾出方向，浅色战斗背景下仍能看清剑尖。
            s.echoTrails[used]=makeCombatTrail(s,1,1.8)
        end
        local rank=(i+1)//2
        local sign=i%2==0 and 1 or -1
        local lateral=sign*rank*open*46
        local back=rank*open*size*.5
        local width=size*(1-.08*rank)
        local height=width*33/193
        local cx,cy=x-dx*back-dy*lateral,y-dy*back+dx*lateral
        local dir=angle+sign*rank*14*(1-2*t)
        moveCombatVisual(w,layout,cx-width/2,cy-height/2,width,height,dir)
        local trail=s.echoTrails[used]
        local rad=math.rad(dir)
        local tw=width*1.36
        moveCombatVisual(trail,layout,cx-tw/2-width*.87*math.cos(rad),
            cy-tw*.1-width*.87*math.sin(rad),tw,tw*.2,dir)
        if used>s.echoCount then
            w:SetVisible(true)
            trail:SetVisible(true);trail:Play('effect',{loop=true})
        end
    end
    return used
end

function M.SyncCombat(s,rt,heroX,groundY)
    if not s or not rt or not rt.swords then return end
    warmCombat(s)
    s.combatWidgets=s.combatWidgets or {}
    s.combatTrails=s.combatTrails or {}
    s.echoes=s.echoes or {}
    s.echoTrails=s.echoTrails or {}
    s.echoCount=s.echoCount or 0
    local used=0
    local seen={}
    local sceneLayout = #rt.swords.active > 0 and s.scene:GetAbsoluteLayout()
    local origin = #rt.swords.active > 0 and rt:screenOrigin() or 0
    for _,p in ipairs(rt.swords.active) do
        seen[p.id]=true
        local w=s.combatWidgets[p.id]
        local art=p.volley.art
        local id=art and art.s.id or p.volley.visualSkill
        local family=p.volley.cfg.familyId or (id and (cold[id] and 5 or 1))
        local scale=id and (family==5 and 2.0 or 1.8) or p.volley.cfg.scale
        local size=55*scale
        local height=size*33/193
        if not w then
            local key=tostring(family or 0)..':'..tostring(scale)
            local pool=s.swordPool[key]
            w=(pool and table.remove(pool)) or makeCombatSword(s,family,p.volley.cfg.scale)
            w._combatPoolKey=key;w:SetVisible(true);s.combatWidgets[p.id]=w
        end
        local x,angle=p.x-origin,p.angle
        if p.volley.mirrorX then x,angle=p.volley.mirrorX-x,180-angle end
        moveCombatVisual(w,sceneLayout,heroX+x-size/2,groundY+p.y-height/2,size,height,angle)
        if id then used=spread(s,p,id,sceneLayout,heroX+x,groundY+p.y,angle,size,used) end
        if family then
            local trail=s.combatTrails[p.id]
            local tw=size*1.35
            local th=tw*(family==1 and 40/200 or 64/176)
            if not trail then
                local key=w._combatPoolKey
                local pool=s.trailPool[key]
                trail=(pool and table.remove(pool)) or makeCombatTrail(s,family,p.volley.cfg.scale)
                trail._combatPoolKey=key;trail:SetVisible(true);trail:Play('effect',{loop=true});s.combatTrails[p.id]=trail
            end
            local radians=math.rad(angle)
            -- 图集原点位于接近右端的位置；尾端贴近剑柄，不覆盖剑身。
            local trailOrigin=family==1 and 184/200 or 146/176
            local offset=tw*(trailOrigin-.5)+size*.32
            moveCombatVisual(trail,sceneLayout,heroX+x-tw/2-offset*math.cos(radians),
                groundY+p.y-th/2-offset*math.sin(radians),tw,th,angle)
        end
    end
    for i=used+1,s.echoCount do
        s.echoes[i]:SetVisible(false)
        s.echoTrails[i]:Stop();s.echoTrails[i]:SetVisible(false)
    end
    s.echoCount=used
    for id,w in pairs(s.combatWidgets) do
        if not seen[id] then
            w:SetVisible(false);local pool=s.swordPool[w._combatPoolKey] or {}
            s.swordPool[w._combatPoolKey]=pool;pool[#pool+1]=w;s.combatWidgets[id]=nil
        end
    end
    for id,w in pairs(s.combatTrails) do
        if not seen[id] then
            w:SetVisible(false);local pool=s.trailPool[w._combatPoolKey] or {}
            s.trailPool[w._combatPoolKey]=pool;pool[#pool+1]=w;s.combatTrails[id]=nil
        end
    end
    local player=rt.core.player
    local ice=player and player.iceShield
    local shield=ice and ice.sourceSkill or (player and player.shieldSourceSkill)
    local amount=ice and ice.amount or (player and player.shield or 0)
    local show=shield and shield.familyId==4 and amount>0 and (player.hp or 0)>0
    s.shieldSwords=s.shieldSwords or {}
    local q=show and (tonumber(tostring(shield.quality):match('q(%d+)')) or 1) or 0
    local art=rt.core.heroGear and rt.core.heroGear.art
    local guard=art and (art.guard or 0)>rt.core.time and (art.barrier or 0)>0 and player and player.hp>0
    local n=show and math.min(10,2+q) or guard and 3 or 0
    for i=1,10 do
        local sword=s.shieldSwords[i]
        if i<=n then
            if not sword then
                sword=s.ui.Panel{position='absolute',width=78,height=14,
                    backgroundImage='image/skill/jinzha/sword.png',backgroundFit='contain',
                    imageTint={130,220,255,255},pointerEvents='none',zIndex=3}
                s.scene:AddChild(sword);s.shieldSwords[i]=sword
            end
            local a=(rt.core.time or 0)*1.5+(i-1)*math.pi*2/n
            local hover=guard and rt.rules.heroHoverOffset(rt.core.time) or 0
            local dx=guard and rt.rules.heroHoverOffsetX(rt.core.time) or 0
            local width=guard and 78 or 48
            moveCombatVisual(sword,s.scene:GetAbsoluteLayout(),heroX+dx+math.cos(a)*95-width/2,
                groundY+(guard and -65 or -105)+hover+math.sin(a)*35-6,width,width*33/193,math.deg(a)+90)
            sword:SetVisible(true)
        elseif sword then sword:SetVisible(false) end
    end
end

function M.Fire(s, from, target, area)
    if not s or not from or not target then return end
    local cfg=s.tune
    for i=1,cfg.count do
        if #s.active>=96 then break end
        local a=Trajectory.Angle(i,cfg.count,random(),cfg.angle)
        -- 落点覆盖战斗区右侧，飞剑扩散只改变画面，不改变实际伤害范围。
        local tx=area and (area.left+random()*math.max(0,area.right-area.left)) or target.x
        local ty=area and (area.top+random()*math.max(0,area.bottom-area.top)) or target.y
        local dx,dy=tx-from.x,ty-from.y
        local dist=math.max(1,math.sqrt(dx*dx+dy*dy))
        local bend=Trajectory.Bend(a,dist)
        local cx,cy=Trajectory.ControlPoint(from.x,from.y,tx,ty,bend)
        local size=55*cfg.scale
        local w=s.ui.Panel{position='absolute',left=from.x,top=from.y,width=size,height=size*33/193,
            backgroundImage='image/skill/jinzha/sword.png',backgroundFit='contain',pointerEvents='none',zIndex=3}
        s.scene:AddChild(w)
        w:SetVisible(false)
        s.active[#s.active+1]={widget=w,x0=from.x,y0=from.y,x2=tx,y2=ty,
            x1=cx,y1=cy,
            time=-(i-1)*cfg.spacing,duration=cfg.duration,w=size,h=size*33/193}
    end
end

function M.Update(s,dt)
    if not s then return end
    for i=#s.active,1,-1 do
        local p=s.active[i]; p.time=p.time+dt
        if p.time>=p.duration then p.widget:Destroy();table.remove(s.active,i)
        elseif p.time>=0 then
            local t=p.time/p.duration;local u=1-t
            local x=u*u*p.x0+2*u*t*p.x1+t*t*p.x2
            local y=u*u*p.y0+2*u*t*p.y1+t*t*p.y2
            local dx=u*(p.x1-p.x0)+t*(p.x2-p.x1)
            local dy=u*(p.y1-p.y0)+t*(p.y2-p.y1)
            p.widget:SetVisible(true)
            p.widget:SetStyle({left=x-p.w/2,top=y-p.h/2,rotate=math.deg(math.atan(dy,dx))})
        end
    end
end
return M
