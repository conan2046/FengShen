-- 坐骑与水面投影共享帧序；绘制数据归各自的战场持有。
local UI = require("urhox-libs/UI")
local Images = require("urhox-libs/UI/Core/ImageCache")
local Positions = require("ride_positions")
local base = require("flying_sword_debug").Reset({})
local Ride = { defaultId = 11 }

function Ride.new(id,widgetId)
    local p = assert(Positions[id], "缺少坐骑站点")
    local stem = id == 11 and "flying_sword" or ("R_"..id.."_qczd")
    local names = {}
    for i=1,8 do names[i] = string.format(id == 11 and "sword_%02d" or "ride_%02d",i) end
    local sprite = UI.Sprite {
        id=widgetId or "hero_flying_sword", src="image/ride/"..stem..".sprite.json",
        autoPlay=false, loop=true, position="absolute", width=p.w, height=p.h,
        objectFit="contain", pointerEvents="none", zIndex=-1,
    }
    sprite:GotoAndStop(names[1])
    return {sprite=sprite, config=p, names=names, frame=1, elapsed=0,
        mask="image/ride/shadow_"..id..".png"}
end

function Ride.sync(ride,cx,feet,restFeet,tune,dt)
    local p=ride.config
    local scale=tune.scale/base.scale
    -- 保持原飞剑调试面板的中心缩放与位移，默认值直接使用校准站点。
    local w,h=p.w*scale,p.h*scale
    local left=cx-p.x+(tune.x-base.x)*.5+(p.w-w)*.5
    local top=feet-p.y+(tune.y-base.y)*.5-(scale-1)*(p.y+base.y*.5)
    if ride.left~=left or ride.top~=top or ride.scale~=scale then
        ride.sprite:SetStyle{left=left,top=top,width=w,height=h}
        ride.left,ride.top,ride.scale=left,top,scale
    end
    ride.elapsed=ride.elapsed+dt
    local frame=1+math.floor(ride.elapsed*p.fps)%#ride.names
    if ride.frame~=frame then
        ride.sprite:GotoAndStop(ride.names[frame])
        ride.frame=frame
    end
    ride.center=left+w*.5+p.dx
    -- 战斗漂浮范围为静止基线 -145 到 +45，跳跃高于上限时保持最淡。
    ride.lift=math.max(0,math.min(1,(restFeet+45-feet)/190))
end

local function drawFrame(nvg,image,x,y,w,h,frame,row,opacity)
    if opacity<.001 then return end
    local paint=nvgImagePattern(nvg,x-(frame-1)*w,y-row*h,8*w,2*h,0,image,opacity)
    nvgBeginPath(nvg)
    nvgRect(nvg,x,y,w,h)
    nvgFillPaint(nvg,paint)
    nvgFill(nvg)
end

function Ride.drawShadow(nvg,ride,x0,waterY)
    if not ride or not ride.center or ride.config.opacity<=0 then return end
    local image=Images.Get(ride.mask)
    if not image or image<=0 then return end
    local p,t=ride.config,ride.lift
    local w,h=p.maskW*1.5*ride.scale,p.maskH*1.5*ride.scale
    local x,y=x0+ride.center-w*.5,waterY+p.dy-h*.5
    local alpha=p.opacity*(1-.55*t)
    drawFrame(nvg,image,x,y,w,h,ride.frame,0,alpha*(1-t))
    drawFrame(nvg,image,x,y,w,h,ride.frame,1,alpha*t)
end

return Ride
