-- 坐骑与水面投影共享帧序；绘制数据归各自的战场持有。
local UI = require("urhox-libs/UI")
local Images = require("urhox-libs/UI/Core/ImageCache")
local Positions = require("ride_positions")
local base = require("flying_sword_debug").Reset({})
local Ride = { defaultId = 11 }

-- 战场、仙乘阁和物品图标共享同一页，最后一个使用者退出时释放纹理。
local users = {}
local function retain(sprite,path)
    users[path]=(users[path] or 0)+1
    local destroy=sprite.Destroy
    function sprite:Destroy()
        if not destroy then return end
        destroy(self)
        destroy=nil
        users[path]=users[path]-1
        if users[path]==0 then
            users[path]=nil
            Images.Release(path)
            if cache and cache.ReleaseResource then cache:ReleaseResource("Texture2D",path,false) end
        end
    end
end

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
    local sheet=sprite:GetSheet()
    local path,aw,ah
    if sheet then path,aw,ah=sheet:GetPageForFrame(1) end
    if path then retain(sprite,path) end
    return {id=id,sprite=sprite, config=p, names=names, frame=1, elapsed=0,
        imagePath=path,atlasW=aw,atlasH=ah}
end

function Ride.advance(ride,dt)
    ride.elapsed=ride.elapsed+dt
    local frame=1+math.floor(ride.elapsed*ride.config.fps)%#ride.names
    if ride.frame~=frame then
        ride.sprite:GotoAndStop(ride.names[frame])
        ride.frame=frame
    end
end

function Ride.icon(id,size)
    local r=Ride.new(id,"ride_item_"..id)
    r.sprite:SetStyle{position="relative",width=size,height=size,zIndex=0}
    return r.sprite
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
    Ride.advance(ride,dt)
    ride.center=left+w*.5+p.dx
    -- 战斗漂浮范围为静止基线 -145 到 +45，跳跃高于上限时保持最淡。
    ride.lift=math.max(0,math.min(1,(restFeet+45-feet)/190))
end

local function drawFrame(nvg,image,x,y,w,h,ride,row,opacity)
    if opacity<.001 then return end
    -- 图集底部四行，每档投影 4×2 帧，按坐骑当前帧取相应区域。
    local i=ride.frame-1
    local aw,ah=ride.atlasW*w/ride.config.maskW,ride.atlasH*h/ride.config.maskH
    local u,v=(i%4)*w,ah-(4-row*2-i//4)*h
    local paint=nvgImagePattern(nvg,x-u,y-v,aw,ah,0,image,opacity)
    nvgBeginPath(nvg)
    nvgRect(nvg,x,y,w,h)
    nvgFillPaint(nvg,paint)
    nvgFill(nvg)
end

function Ride.drawShadow(nvg,ride,x0,waterY)
    if not ride or not ride.imagePath or not ride.center or ride.config.opacity<=0 then return end
    local image=Images.Get(ride.imagePath)
    if not image or image<=0 then return end
    local p,t=ride.config,ride.lift
    local w,h=p.maskW*1.5*ride.scale,p.maskH*1.5*ride.scale
    local x,y=x0+ride.center-w*.5,waterY+p.dy-h*.5
    local alpha=p.opacity*(1-.55*t)
    drawFrame(nvg,image,x,y,w,h,ride,0,alpha*(1-t))
    drawFrame(nvg,image,x,y,w,h,ride,1,alpha*t)
end

return Ride
