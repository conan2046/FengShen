-- 即时神通的动作特效。按战斗时钟采样，在同一场景复用骨骼。
local UI=require("urhox-libs/UI")
local actions=require("hero_skill_config").actions
local M={}

local clips={
    [1050]={{"xaunfengzhan_down",-1},{"xaunfengzhan_up",1}},
    [1070]={{"charge_front",-1}},
    [1080]={{"jumpkick_cast_01",-1},{"jumpkick_cast_02",-1}},
}

local function create(scene,cfg,loop)
    local name="efx_skill_"..cfg[1]
    local node=UI.Spine{src="sprites/skill_motion/"..name..".skel",pma=false,defaultMix=0,
        position="absolute",width=100,height=100,pointerEvents="none",visible=false,zIndex=cfg[2]}
    if not node:IsLoaded() then node:Destroy();return end
    node.clip=loop and name or "animation"
    node.looping=loop
    node.advance=node.Update
    function node:Update() end
    -- Cocos 的特效骨架没有包围盒。根骨原点就是挂点，不能用首帧矩形居中。
    function node:Render(nvg)
        local l=self:GetAbsoluteLayout()
        if l.w<=0 then return end
        local inst=self.spineInstance_
        local scale=l.w*.01*self.motionScale
        inst:SetPosition(l.x+l.w*.5,l.y+l.h*.5)
        inst:SetScale(scale,-scale)
        nvgSpineRender(nvg,inst)
    end
    scene:AddChild(node)
    return node
end

local function stop(fx)
    for _,node in ipairs(fx.nodes) do node:SetVisible(false) end
    fx.cast=nil
end

function M.reset(state,destroy)
    if state.invasionFx then
        for _,node in pairs(state.invasionFx.nodes) do
            if destroy then node:Destroy() else node:SetVisible(false) end
        end
        if destroy then state.invasionFx=nil end
    end
    if not state.motions then return end
    for _,fx in pairs(state.motions) do
        stop(fx)
        if destroy then for _,node in ipairs(fx.nodes) do node:Destroy() end end
    end
    if destroy then state.motions=nil end
end

function M.start(view,rt,cast,pose)
    local state,id=view.skillEffects,cast.s.id
    if not state or not rt or not pose or not view.heroFit then return end
    state.motions=state.motions or {}
    local fx=state.motions[id]
    if not fx then
        fx={nodes={}}
        for i,cfg in ipairs(clips[id]) do
            local node=create(view.scene,cfg,id==1050)
            if not node then
                for _,old in ipairs(fx.nodes) do old:Destroy() end
                return -- 加载失败保留通用命中特效
            end
            fx.nodes[i]=node
        end
        state.motions[id]=fx
    end
    fx.cast,fx.start=cast,rt.core.time
    fx.height=view.heroFit.targetH*(view.heroFit.artScale or 1)
    fx.x,fx.y=pose.x+rt:screenOrigin(),pose.feet
    if id==1050 then fx.y=fx.y-pose.h*.3 end
    fx.landX,fx.landY=nil,nil
    for _,node in ipairs(fx.nodes) do
        node:SetVisible(false)
        node:SetAnimation(node.clip,id==1050)
        node.clock=0
    end
end

local function draw(node,clock,x,y,scale)
    if clock<0 or not node.looping and clock>=node:GetAnimationDuration() then
        node:SetVisible(false)
        return
    end
    node.motionScale=scale
    node:SetStyle{left=x-50,top=y-50}
    node:advance(clock-node.clock)
    node.clock=clock
    node:SetVisible(true)
end

local function render(fx,id,rt,x,y,height)
    local core,cast=rt.core,fx.cast
    local now=rt.waveEnd and rt.waveEnd.time or core.time
    local t=(now-fx.start)*(cast.speed or 1)
    if t<0 or core.wave~=cast.wave or (core.player.hp<=0 and not rt.waveEnd) or not core.heroGear
        or core.heroGear.art~=cast.owner or cast.binding and cast.binding.removed then return stop(fx) end
    local a,b=fx.nodes[1],fx.nodes[2]
    local action=actions[id]
    -- 以金吒 115 逻辑像素高的站姿为基准。冲锋和剑舞约两身长，震波约两身半。
    local scale=height/115
    if id==1050 then
        if t>=action.duration/1000 then return stop(fx) end
        -- 剑舞判定留在首次命中处。上下两层以相同相位环绕这一位置。
        local cx=fx.x-rt:screenOrigin()
        draw(a,t,cx,fx.y,.60*scale)
        draw(b,t,cx,fx.y,.60*scale)
    elseif id==1070 then
        local progress=t*1000/action.travel
        if progress>=1 or not cast.owner.motion then return stop(fx) end
        draw(a,progress*a:GetAnimationDuration(),x,y-height*.12,.52*scale)
    else
        -- 封神位移从首次碰撞就开始，起跳烟尘留在原地，落地前 50 毫秒接俯冲。
        local landing=action.travel/1000
        local fall=t-landing+.05
        if fall>=b:GetAnimationDuration() then return stop(fx) end
        local origin=rt:screenOrigin()
        if t>=landing and not fx.landX then fx.landX,fx.landY=x+origin,y end
        draw(a,t,fx.x-origin,fx.y,.54*scale)
        -- 原落地骨骼的冲击中心偏在根骨右侧，回移至脚下。
        draw(b,fall,(fx.landX and fx.landX-origin or x)-height*.22,fx.landY or y,.46*scale)
    end
end

-- 只预取当前首领的两段 Cocos 受击骨架，命中按逻辑时钟重播，持有到退出战场。
local function invasion(view,s,x,y,h)
    local state=view.skillEffects
    local fx=state.invasionFx
    if not fx then
        fx={nodes={},warm=s.k.ultimateFx==s.k.regularFx and {s.k.regularFx} or {s.k.ultimateFx,s.k.regularFx}}
        state.invasionFx=fx
    end
    local key=table.remove(fx.warm)
    if key then fx.nodes[key]=create(view.scene,{key,3},false) end
    if not s.fxAt then return end
    if fx.at~=s.fxAt then
        if fx.node then fx.node:SetVisible(false) end
        fx.at,fx.node=s.fxAt,fx.nodes[s.fxKey]
        if fx.node then
            fx.node:SetAnimation("animation",false)
            fx.node.clock=0
        else
            require("skill_effects").CombatEffect(state,s.core,"shock",s.core.player)
        end
    end
    if fx.node then
        local scale=s.fxKey==s.k.ultimateFx and .56 or .42
        draw(fx.node,math.max(0,s.core.time-s.fxAt/1000),x,y-h*.44,scale*h/115)
    end
end

function M.sync(view,rt,x,y,height)
    local state=view.skillEffects
    local boss=rt and (rt.core.invasion or rt.core.crusade)
    if state and boss then invasion(view,boss,x,y,height) end
    if not rt or not state or not state.motions then return end
    for id,fx in pairs(state.motions) do
        if fx.cast then render(fx,id,rt,x,y,height) end
    end
end
return M
