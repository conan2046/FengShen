-- 技能点飞入表现；奖励已在战斗结算时发放，这里只负责视觉。
local M = {}
local duration, iconSize, tailCount = 1.5, 100, 6

function M.New() return {items={}} end

local function position(f,t)
    t=math.max(0,math.min(1,t))
    local u=1-t
    return u*u*f.sx+2*u*t*f.cx+t*t*f.tx,
        u*u*f.sy+2*u*t*f.cy+t*t*f.ty
end

local function remove(state,index,arrived)
    local f=state.items[index]
    f.icon:Destroy()
    for _,dot in ipairs(f.tail) do dot:Destroy() end
    table.remove(state.items,index)
    if arrived and f.onArrive then f.onArrive() end
end

function M.Clear(state)
    if not state then return end
    for i=#state.items,1,-1 do remove(state,i,false) end
end

function M.Play(state,ui,root,sx,sy,tx,ty,onArrive,visual)
    if not state or not root or not sx or not sy or not tx or not ty then return false end
    -- 过量并发时完成最旧的视觉，确保其数量回调不会被丢弃。
    if #state.items>=8 then remove(state,1,true) end
    local layout=root:GetAbsoluteLayout()
    if not layout then return false end
    sx,sy,tx,ty=sx-layout.x,sy-layout.y,tx-layout.x,ty-layout.y
    local f={sx=sx,sy=sy,tx=tx,ty=ty,cx=tx+math.min(110,math.abs(tx-sx)*0.2),
        cy=math.min(sy,ty)-190,elapsed=0,tail={},onArrive=onArrive,gear=visual and visual.icon~=nil}
    for i=1,tailCount do
        local size=math.max(7,20-i*2)
        local dot=ui.Panel {position='absolute',left=sx-size/2,top=sy-size/2,
            width=size,height=size,borderRadius=size/2,backgroundColor={255,198,74,255},
            opacity=0,pointerEvents='none',zIndex=298}
        root:AddChild(dot); f.tail[i]=dot
    end
    f.icon=ui.Panel {position='absolute',left=sx-iconSize/2,top=sy-iconSize/2,
        width=iconSize,height=iconSize,backgroundImage=visual and visual.frame or 'image/skill_tree/skill_point.png',
        backgroundFit='contain',pointerEvents='none',zIndex=299}
    if visual and visual.icon then
        f.icon:AddChild(ui.Panel {position='absolute',left=7,top=7,width=86,height=86,
            backgroundImage=visual.icon,backgroundFit='contain',pointerEvents='none'})
    end
    root:AddChild(f.icon)
    state.items[#state.items+1]=f
    return true
end

function M.Update(state,dt)
    if not state then return end
    for i=#state.items,1,-1 do
        local f=state.items[i]
        f.elapsed=f.elapsed+math.max(0,dt)
        local t=math.min(1,f.elapsed/(f.gear and .55 or duration))
        local x,y=position(f,t)
        local shrink=math.max(0,(t-2/3)*3)
        -- 装备落格后轻弹一次，保持落点不动，随原飞行队列一起清理。
        local settle=f.gear and math.max(0,math.min(1,(f.elapsed-.55)/.32)) or 0
        local scale=f.gear and 1-.16*shrink+.32*math.sin(math.pi*settle) or 1-0.65*shrink
        -- UI 先平移再缩放，位移也会被缩放；补偿后图标中心才沿预定轨迹移动。
        f.icon:SetStyle {translateX=(x-f.sx)/scale,translateY=(y-f.sy)/scale,scale=scale,opacity=1-settle*settle}
        for j,dot in ipairs(f.tail) do
            local previous=t-j*0.055
            if previous>0 then
                local px,py=position(f,previous)
                dot:SetStyle {translateX=px-f.sx,translateY=py-f.sy,
                    opacity=math.max(0,(1-j/(tailCount+1))*(1-t*0.35))*(1-settle)}
            else dot:SetStyle {opacity=0} end
        end
        if t>=1 and (not f.gear or settle>=1) then remove(state,i,true) end
    end
end

return M
