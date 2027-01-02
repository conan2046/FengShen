-- 征战中键。以 720 宽绘制，按钮继续使用 tab_battle 的点击与按压反馈。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local ornament=require("hero_realm_skin").ornament
local control=require("hero_battle_key")
local M={}
local ink=0x572f19
local tau=math.pi*2
local function circle(c,x,y,r,color)
    nvgBeginPath(c);nvgCircle(c,x,y,r)
    nvgFillColor(c,nvgRGBA(color>>16,(color>>8)&255,color&255,255));nvgFill(c)
end

-- 手动攻击使用金吒佩剑和剑气，待机和自动共用底栏双剑。
local function blade(c,path)
    nvgSave(c);nvgTranslate(c,-2,-9);nvgRotate(c,-.678)
    path({-34,12,-9,15,12,15,35,9,18,18,2,20,-14,18},0xfffbce,0x216685,1.4)
    path({-23,-13,-5,-18,12,-17,39,-5,15,-12,0,-14},0xffefd0,0x226a8a,1.3)
    path({-17,-7,31,-6,49,0,31,6,-17,7},0xfff9d9,ink,2.6)
    path({-15,0,43,0,28,4,-15,5},0x57cddd)
    path({-15,-5,30,-4,41,-1,-15,-1},0xbcf6fa)
    path({-34,-4,-11,-4,-11,4,-34,4},0xffb13f,ink,2)
    path({-31,-3,-28,3},nil,0xb45823,2)
    path({-24,-3,-21,3},nil,0xb45823,2)
    path({-13,-5,-11,-12,-14,-15,-19,-17,-22,-13,-18,-10,-24,0,-18,10,
        -22,13,-19,17,-14,15,-11,12,-13,5,-6,0},0xb7d098,ink,2.4)
    path({-20,0,-15,-5,-10,0,-15,5},0xffcb57,ink,1.6)
    path({-33,-6,-40,-5,-42,0,-40,5,-33,6},0xc9e2a5,ink,2)
    nvgRestore(c)
end
local function face(v,path,box,c)
    nvgTranslate(c,64,60)
    local pulse=v.idle and math.sin(v.t*4) or 0
    local scale=1+pulse*.045
    nvgScale(c,scale,scale)
    circle(c,0,1,52,ink);circle(c,0,-2,49,0xffce66)
    circle(c,0,-3,46,0xfff1ac);circle(c,0,-2,44,ink)
    circle(c,0,-2,42,v.short and 0x778393 or v.idle and 0xffc558 or v.auto and 0x38b99c or 0x43b7df)
    if v.idle then
        for _=1,12 do
            path({0,0,-4,-40,4,-40},0xffe28c)
            nvgRotate(c,tau/12)
        end
        for i=1,2 do
            local x=i==1 and -46 or 46
            local y=i==1 and -21 or -5
            local h=9+pulse*3
            path({x,y-h,x+2,y-2,x+7,y,x+2,y+2,x,y+h,x-2,y+2,x-7,y,x-2,y-2},0xfffdea,0xf4aa36,1)
        end
    elseif not v.auto then
        blade(c,path)
    end
end
local function put(root,node,x,y,w,h)
    node:SetStyle{position="absolute",left=x*1.5,top=y*1.5,width=w*1.5,height=h*1.5,pointerEvents="none"}
    root:AddChild(node)
    return node
end
local function label(root,id,y,size)
    return put(root,UI.Label{id=id,fontSize=size/Theme.FontSize(1)*1.5,fontWeight="bold",
        textAlign="center",verticalAlign="middle",whiteSpace="nowrap",fontColor="#FFF6C9",
        textStroke={width=1.6,color="#432B1E"}},0,y,128,32)
end

function M.attach(bar,tab,marker,syncAutoSpin)
    local b=tab.btn
    local v={t=0,cd=0}
    local root=put(b,UI.Panel{id="hero_battle_key",visible=false},(104/1.5)-64,-41,128,143)
    ornament(root,64,60,128,120,function(...) face(v,...) end)
    local swords=put(root,UI.Panel{id="battle_key_swords",backgroundImage="image/fengshen_ui/nav_battle_normal.png",
        backgroundFit="contain"},23,17,82,72)
    -- 同一层扇形冷却覆盖手动佩剑或自动双剑，只有上方自动开关旋转。
    ornament(root,64,58,84,84,function(_,_,c)
        if v.cd<=0 then return end
        nvgBeginPath(c);nvgMoveTo(c,42,42)
        nvgArc(c,42,42,42,-math.pi/2,tau*v.cd-math.pi/2,NVG_CW)
        nvgClosePath(c);nvgFillColor(c,nvgRGBA(12,35,69,150));nvgFill(c)
    end,"battle_key_cooldown")
    ornament(root,64,100,128,80,function(_,box)
        local w=v.wide and 116 or 78
        local color=v.short and 0x536176 or v.auto and 0x075d56 or v.idle and 0xab411e or 0x174a7a
        box(64-w/2,18,w,30,14,color,ink,2.5)
        box(66-w/2,20,w-4,26,12,nil,0xffe68f,1.4)
        box(12,49,104,30,15,0x19395b,0xbfe3fe,1.6)
    end)
    local title=label(root,"battle_key_title",77,21)
    local resource=require("hero_resources")
    local stone=resource.item(require("hero_resources_config").rules.energyItemId)
    put(root,require("hero_icon")("rewards",stone.icon,44),17,109,29,29)
    local count=label(root,"battle_key_stones",108,19)
    count:SetStyle{left=69,width=94}
    local hand=put(root,UI.Panel{id="battle_key_hint",backgroundImage="image/ui_bg/guide_g_ys_03.png",
        backgroundFit="contain",rotate=123},-38,-3,56,76)
    -- 底栏为绝对布局，只扩展圆钮向上突出的部分，避免吃掉任务和自动入口。
    local hit=bar.HitTest
    local function raised(x,y)
        if not v.visible then return false end
        local r=root:GetAbsoluteLayoutForHitTest()
        return (x-r.x-r.w*.5)^2+(y-r.y-r.w*60/128)^2<=(r.w*54/128)^2
    end
    function bar:HitTest(x,y) return hit(self,x,y) or raised(x,y) end
    local original=b.HitTest
    function b:HitTest(x,y) return original(self,x,y) or raised(x,y) end
    return function(rt,st,show,hints,dt)
        if v.visible~=show then
            v.visible=show
            root:SetVisible(show);tab.ic:SetVisible(not show);tab.label:SetVisible(not show)
            marker:SetVisible(not show)
        end
        if not show then return end
        local key=control.sync(rt,st)
        v.idle,v.auto,v.short=key.idle,key.auto,key.short
        if syncAutoSpin then syncAutoSpin(v.auto,v.short) end
        v.t=(v.t+dt)%120
        v.cd=0
        if not v.idle and rt.state=="combat" then
            v.cd=math.min(1,math.max(0,rt.playerAtkTimer)/(key.duration or 1))
            local windup=rt.swords.windups[1]
            if windup and windup.cfg.windup>0 then
                v.cd=math.max(v.cd,windup.time/windup.cfg.windup)
            end
        end
        local crossed=v.idle or v.auto
        if v.crossed~=crossed then swords:SetVisible(crossed);v.crossed=crossed end
        local name=v.short and "补充" or v.idle and "出战" or v.auto and "自动战斗"
            or rt.state=="bossReady" and "挑战首领" or "攻击"
        if name~=v.name then
            v.name,v.wide=name,#name>6
            title:SetText(name)
        end
        local n=control.balance(st)
        if n~=v.n then
            local value=control.format(n)
            local font=Theme.FontFace(nil,"bold")
            local size=19
            while size>13 and UI.MeasureTextWidth(value,size*1.5,font)>count.props.width-3 do size=size-1 end
            count:SetStyle{fontSize=size*1.5/Theme.FontSize(1)}
            count:SetText(value)
            v.n=n
        end
        local guide=hints and not v.short and (v.idle or key.ready) or false
        if v.guide~=guide then v.guide=guide;hand:SetVisible(guide) end
        if guide then
            local wave=math.sin(v.t*6)
            hand:SetStyle{translateX=wave*6,translateY=wave*4}
        end
    end
end
return M
