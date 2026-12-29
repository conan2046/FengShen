-- 普通神将使用持戟虚影，传奇神将复用本作战斗骨架。
local UI=require("urhox-libs/UI")
local GEO=require("gameui_layout")
local bounds=require("spine_bounds")
local reach=require("hero_skill_config").actions[1010].radius
local M={}

-- 按金吒站姿的脚底到头顶校准，排除云、阴影与武器。hit 为原动画中接触的秒数。
-- 兽甲斗士的 Atk 为踢腿，开道用挥臂的 Skill。
local forms={
    [11]={src="sprites/013_13/hero_2102.json",height=122,attack="Skill",duration=1.83,hit=.84},
    [12]={src="sprites/024_24/hero_3103.json",height=136,attack="Atk",duration=1.5,hit=.5},
    [13]={src="sprites/025_25/hero_3104.json",height=142,attack="Atk",duration=1.37,hit=.5},
}
local projection={duration=1,hit=.4}

local function create(scene,index,form,createActor)
    local node
    if form.src then
        node=createActor("boss",1,1,1,form.src)
        local b=bounds[form.src]
        node.bodyWidth=form.height*b.w/b.h
        node:SetStyle{position="absolute",width=node.bodyWidth,height=form.height,zIndex=1}
        -- sync 按战斗时间推进，暂停、倍速和挂起的战场都不额外消费 UI 帧时间。
        node.advance=node.Update
        function node:Update() end
    else
        node=UI.Sprite{
            src="image/skill/arts/general.sprite.json",
            position="absolute",width=267,height=270,objectFit="contain",
            autoPlay=false,loop=false,pointerEvents="none",zIndex=1,
        }
    end
    node.props.id="battle_general_"..index
    node.form=form
    scene:AddChild(node)
    return node
end

-- 首击从接触姿势开始。后续在两次出手之间放完收势和下次抬手。
local function pose(unit,t,form)
    local target=unit.target
    local left=target and target.rt and target.rt.wx<unit.wx or false
    local moving=target and target.alive and target.rt and math.abs(target.rt.wx-unit.wx)>reach
    if unit.swingAt and unit.next>unit.swingAt then
        local rate=math.max(1,form.duration/(unit.next-unit.swingAt))
        local elapsed=(t-unit.swingAt)*rate
        if elapsed>=0 and elapsed<form.duration-form.hit then
            return unit.swingLeft,form.hit+elapsed
        end
        local untilHit=(unit.next-t)*rate
        if target and target.alive and not moving and untilHit>0 and untilHit<form.hit then
            return left,form.hit-untilHit
        end
    end
    return left,nil,moving
end

local function animate(node,t,left,phase,moving)
    local form=node.form
    if not form.src then
        local key=(left and "l" or "r")..(phase and math.min(10,1+math.floor(phase*10)) or 1)
        if node.props.flipX~=left then node:SetFlipX(left) end
        if node.generalFrame~=key then
            node:GotoAndStop(key)
            node.generalFrame=key
        end
        return
    end
    node.props.flipX=left
    if not node:IsLoaded() then return end
    local action=phase and form.attack or moving and "Move" or "Idle"
    local clock=phase or t
    local dt=clock-(node.generalTime or clock)
    if node.generalAction~=action or dt<0 then
        node:SetAnimation(action,phase==nil)
        node.generalAction=action
        dt=phase or 0
    end
    node.generalTime=clock
    node:advance(dt)
end

local function anchor(rt,unit,index,left)
    local x=unit.wx-rt:screenOrigin()
    local y=GEO.groundFront-60
    local target=unit.target
    if target and target.rt and target.rt.laneRel then
        -- 落地帧直接对齐目标车道，击退后仍按实际距离追击。
        local gap=math.abs(target.rt.wx-unit.wx)
        local blend=math.max(0,math.min(1,(300-gap)/(300-reach)))
        local contact=target.rt.laneRel+(left and 1 or -1)*math.max(95,gap)
        x=x+(contact-x)*blend
        y=y+((target.rt.laneGroundOffset or 0)+60)*blend
    end
    -- 同侧助战者沿对角线错位，给横扫和敌方血条留空间。
    if index>1 then
        x=x+(left and 60 or -60)
        y=y+(index==2 and -94 or 94)
    end
    return GEO.HERO_X+GEO.HERO_W/2+x,y
end

-- 最后一击照常播到收势末帧。波间不循环待机、不预演下一次抬手。
local function present(rt,unit)
    if not rt or not unit or not unit.alive or not unit.target then return false end
    local tail=rt.waveEnd
    if tail then
        if not unit.swingAt or unit.next<=unit.swingAt then return false end
        local form=forms[unit.role] or projection
        local rate=math.max(1,form.duration/(unit.next-unit.swingAt))
        return (tail.time-unit.swingAt)*rate<form.duration-form.hit
    end
    return rt.state=="combat" and unit.target.alive and rt.core.time<unit.untilTime
end

function M.effectPose(rt,unit)
    if not present(rt,unit) then return end
    local left=pose(unit,rt.waveEnd and rt.waveEnd.time or rt.core.time,forms[unit.role] or projection)
    local x,y=anchor(rt,unit,unit.generalSlot,left)
    return {x=x,feet=y,h=126}
end

local function draw(node,rt,unit,index,t)
    local left,phase,moving=pose(unit,t,node.form)
    animate(node,t,left,phase,moving)
    local x,y=anchor(rt,unit,index,left)
    if node.form.src then
        local root=bounds[node.form.src].rootFrac
        node:SetStyle{left=x-node.bodyWidth*(left and 1-root or root),
            top=math.max(-10,y-node.form.height)}
        return
    end
    y=y+5*math.sin(t*4+index)
    -- 帧画布 178×180，持戟者身体中心在 x=46。翻转时补偿画布两边的不等留白。
    node:SetStyle{left=x-(left and 198 or 69),
        top=math.max(-10,y-217)}
end

function M.sync(view,rt,units,createActor)
    if not units and not view.artAllies then return end
    local nodes=view.artAllies or {}
    view.artAllies=nodes
    local t=rt and (rt.waveEnd and rt.waveEnd.time or rt.core.time) or 0
    -- 普通召请最多两位，器灵还可额外召请一位。
    for i=1,3 do
        local unit=units and units[i]
        local node=nodes[i]
        if present(rt,unit) then
            local form=forms[unit.role] or projection
            if node and node.form~=form then node:Destroy();node=nil end
            if not node then node=create(view.scene,i,form,createActor);nodes[i]=node end
            draw(node,rt,unit,i,t)
            node:SetVisible(true)
        elseif node then
            node:SetVisible(false)
            node.generalAction,node.generalTime=nil,nil
        end
    end
end
return M
