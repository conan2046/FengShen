-- 神将使用同一页持戟序列帧。战斗时钟决定帧号，暂停和倍速均随实际出手。
local UI=require("urhox-libs/UI")
local GEO=require("gameui_layout")
local M={}

local function create(scene,index)
    local node=UI.Sprite{
        id="battle_general_"..index,src="image/skill/arts/general.sprite.json",
        position="absolute",width=195,height=198,objectFit="contain",
        autoPlay=false,loop=false,pointerEvents="none",zIndex=1,
    }
    scene:AddChild(node)
    return node
end

-- 原 ANI 每帧 3/30 秒，第五帧挥戟接触。首次接敌从接触帧播放，
-- 之后按出手间隔压缩收势和下一次抬手，不延迟实际伤害。
local function pose(unit,t)
    local target=unit.target
    local left=target and target.rt and target.rt.wx<unit.wx or false
    local frame=1
    if unit.swingAt then
        local span=math.min(1,unit.next-unit.swingAt)
        local elapsed=t-unit.swingAt
        if span>0 and elapsed<span*.6 then
            left=unit.swingLeft
            frame=math.min(10,5+math.floor(elapsed*10/span))
        elseif span>0 and target and target.alive and t<unit.next and unit.next-t<span*.4 then
            frame=math.max(1,5-math.ceil((unit.next-t)*10/span))
        end
    end
    return left,(left and "l" or "r")..frame
end

local function draw(node,rt,unit,index,t)
    local left,key=pose(unit,t)
    if node.generalFrame~=key then
        node:SetFlipX(left)
        node:GotoAndStop(key)
        node.generalFrame=key
    end
    local x=unit.wx-rt:screenOrigin()
    local y=GEO.groundFront-60
    local target=unit.target
    if target and target.rt and target.rt.laneRel then
        -- 在接敌过程中逐渐对齐目标所在车道。神将不跟随主角起跳或受击位移。
        local gap=math.abs(target.rt.wx-unit.wx)
        local blend=math.max(0,math.min(1,(300-gap)/185))
        local contact=target.rt.laneRel+(left and 1 or -1)*math.max(95,gap)
        x=x+(contact-x)*blend
        y=y+((target.rt.laneGroundOffset or 0)+60)*blend
    end
    y=y-(index-1)*85+5*math.sin(t*4+index)
    -- 帧画布 130×132，持戟者身体中心在 x=34。翻转时补偿画布两边的不等留白。
    node:SetStyle{left=GEO.HERO_X+GEO.HERO_W/2+x-(left and 144 or 51),
        top=math.max(-10,y-159)}
end

function M.sync(view,rt,units)
    if not units and not view.artAllies then return end
    local nodes=view.artAllies or {}
    view.artAllies=nodes
    local t=rt and rt.core.time or 0
    -- 普通召请最多两位，器灵还可额外召请一位。
    for i=1,3 do
        local unit=units and units[i]
        local node=nodes[i]
        if unit and unit.alive and t<unit.untilTime then
            if not node then node=create(view.scene,i);nodes[i]=node end
            draw(node,rt,unit,i,t)
            node:SetVisible(true)
        elseif node then node:SetVisible(false) end
    end
end
return M
