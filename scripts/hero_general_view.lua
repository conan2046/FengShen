-- 角色 10 使用持戟虚影，11–13 使用传奇神将动作。只跟随战斗时钟。
local UI=require("urhox-libs/UI")
local GEO=require("gameui_layout")
local reach=require("hero_skill_config").actions[1010].radius
local M={}

local function create(scene,index,legend)
    local node=UI.Sprite{
        id="battle_general_"..index,
        src=legend and "image/skill/arts/general_forms.sprite.json" or "image/skill/arts/general.sprite.json",
        position="absolute",width=legend and 240 or 195,height=legend and 192 or 198,objectFit="contain",
        autoPlay=false,loop=false,pointerEvents="none",zIndex=1,
    }
    node.legend=legend
    scene:AddChild(node)
    return node
end

-- 原 ANI 每帧 3/30 秒，第五帧挥戟接触。首次接敌从接触帧播放，
-- 之后按出手间隔压缩收势和下一次抬手，不延迟实际伤害。
local function pose(unit,t,legend)
    local target=unit.target
    local left=target and target.rt and target.rt.wx<unit.wx or false
    local count=legend and 8 or 10
    local frame
    if unit.swingAt then
        local span=math.min(count*.1,unit.next-unit.swingAt)
        local elapsed=t-unit.swingAt
        local step=span/count
        if step>0 and elapsed>=0 and elapsed<(count-4)*step then
            left=unit.swingLeft
            frame=math.min(count,5+math.floor(elapsed/step))
        elseif step>0 and target and target.alive and t<unit.next and unit.next-t<4*step then
            frame=math.max(1,5-math.ceil((unit.next-t)/step))
        end
    end
    if not legend then return left,(left and "l" or "r")..(frame or 1) end
    local moving=target and target.alive and target.rt and math.abs(target.rt.wx-unit.wx)>reach
    local action=frame and "gj" or moving and "pb" or "zd"
    return left,unit.role..action.."_0"..(frame or math.floor(t*10)%8+1)
end

local function draw(node,rt,unit,index,t)
    local left,key=pose(unit,t,node.legend)
    if node.props.flipX~=left then node:SetFlipX(left) end
    if node.generalFrame~=key then
        node:GotoAndStop(key)
        node.generalFrame=key
    end
    local x=unit.wx-rt:screenOrigin()
    local y=GEO.groundFront-60
    local target=unit.target
    if target and target.rt and target.rt.laneRel then
        -- 在接敌过程中逐渐对齐目标所在车道。神将不跟随主角起跳或受击位移。
        local gap=math.abs(target.rt.wx-unit.wx)
        local blend=math.max(0,math.min(1,(300-gap)/(300-reach)))
        local contact=target.rt.laneRel+(left and 1 or -1)*math.max(95,gap)
        x=x+(contact-x)*blend
        y=y+((target.rt.laneGroundOffset or 0)+60)*blend
    end
    y=y-(index-1)*105
    if node.legend then
        -- 三个角色帧均按原 ANI 的脚底对齐，镜像时沿画布中轴翻转。
        node:SetStyle{left=GEO.HERO_X+GEO.HERO_W/2+x-120,top=math.max(-10,y-147)}
        return
    end
    y=y+5*math.sin(t*4+index)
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
            local legend=(unit.role or 10)>10
            if node and node.legend~=legend then node:Destroy();node=nil end
            if not node then node=create(view.scene,i,legend);nodes[i]=node end
            draw(node,rt,unit,i,t)
            node:SetVisible(true)
        elseif node then node:SetVisible(false) end
    end
end
return M
