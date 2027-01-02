-- 征战灵宠表现。状态只挂在当前战场节点上，不写回战斗对象。
local GEO=require("gameui_layout")
local M={}
local flying={[6004]=true,[6013]=true,[6016]=true,[6019]=true,[6023]=true,
    [6026]=true,[6027]=true,[6030]=true,[6033]=true}
local REAR_X=96
local HERO_X=GEO.HERO_X+GEO.HERO_W/2
local ROOM=HERO_X-REAR_X-132
local function clamp(x) return math.max(0,math.min(1,x)) end
local function ease(x) x=clamp(x);return x*x*(3-2*x) end

-- 只压缩金吒退到出生点左侧的显示距离。保留后排及两条血条之间的间隔。
function M.heroX(x)
    local back=HERO_X-x
    if back<=0 then return x end
    return HERO_X-ROOM*back/(ROOM+back)
end

-- 跟进时移动整队的站位基准，御剑漂移与受击后退仍只作用于主角。
function M.projectFormation(node,rt)
    local s=node.petMotion
    if not s then return M.heroX end
    s.shift=rt and math.min(rt.followOffset or 0,math.max(0,rt:playerScreenOffset())) or 0
    s.x=REAR_X+s.shift
    return s.projectHero
end

-- 复用征战法弹和命中特效的裁切与锚点，不为每次施法创建控件。
local clips={}
local function loadClip(key)
    if clips[key] then return clips[key] end
    local cfg=require("skill_effects").clips[key]
    local sheet=require("urhox-libs/Sprite/SpriteSheet").Load(cfg.src)
    if not sheet then return end
    local path,w,h=sheet:GetPageForFrame(1)
    if not path then return end
    local frames={path=path,w=w,h=h,ox=cfg.ox,oy=cfg.oy}
    for i=1,cfg.n do
        local frame=sheet:GetFrameByKey(string.format("effect_%02d",i))
        if not frame then return end
        frames[i]=frame
    end
    clips[key]=frames
    return frames
end

local function effect(vg,key,x,y,t,k,dir,angle)
    if t<0 or t>=1 then return end
    local frames=loadClip(key)
    if not frames then return end
    local image=require("urhox-libs/UI/Core/ImageCache").Get(frames.path)
    if not image or image<=0 then return end
    local frame=frames[1+math.floor(t*#frames)]
    local f=frame.frame
    local dx,dy=frame.offset.x-frames.ox,frame.offset.y-frames.oy
    nvgSave(vg);nvgTranslate(vg,x,y)
    if angle then nvgRotate(vg,angle) end
    nvgScale(vg,k*dir,k)
    nvgBeginPath(vg);nvgRect(vg,dx,dy,f.w,f.h)
    nvgFillPaint(vg,nvgImagePattern(vg,dx-f.x,dy-f.y,frames.w,frames.h,0,image,1))
    nvgFill(vg);nvgRestore(vg)
end

local function cast(vg,x,y,tx,ty,t,hit,dir)
    if t<0 then return end
    if t<.37 then
        local u=t/.37
        local dx,dy=tx-x,ty-y
        local arc=math.min(138,math.abs(dx)*.24)
        local angle=math.atan(dy-4*arc*(1-2*u),dx)
        -- 原图弹头朝左。沿切线翻转，光尾在离开施法点后逐渐展开。
        effect(vg,"slash_f",x+dx*u,y+dy*u-4*arc*u*(1-u),u*.66,
            .30*(.46+.54*ease(u/.32)),-1,angle)
    elseif hit then
        effect(vg,"slash",tx,ty,(t-.37)/.34,.4,dir)
    end
end

local function draw(node,vg)
    local s=node.petMotion
    local l=node:GetAbsoluteLayout()
    if not l or l.w<=0 or s.alpha<=0 then return end
    local x,y=l.x+l.w/2,l.y+l.h/2
    local dy=s.h*.29
    nvgSave(vg)
    nvgBeginPath(vg);nvgEllipse(vg,x,y+s.h/2+s.lift-s.bob,math.min(52,s.w*.37),8)
    nvgFillColor(vg,nvgRGBA(23,55,59,math.floor((s.air and 53 or 85)*s.alpha)));nvgFill(vg)
    nvgTranslate(vg,x,y+dy);nvgScale(vg,s.dir,1);nvgRotate(vg,s.angle)
    node:RenderBackgroundImage(vg,s.art,s.rect,"contain",nil,0,nil,s.alpha)
    nvgRestore(vg)
    if s.hurt then effect(vg,"slash",x+26*s.dir,y,s.hurt/.23,.30,s.dir) end
    local a=s.action
    if not a then return end
    local v=a.time/a.duration
    if not a.target then
        effect(vg,"heal",x,y+s.h*.37,v,.63,1)
        return
    end
    local tx,ty=x+a.x-s.x,y+a.y-s.y
    local start=x+s.w*.34*s.dir
    if v<.32 then effect(vg,"slash",start,y,v/.32,.19,s.dir) end
    cast(vg,start,y,tx,ty,v-.10,a.one,s.dir)
    if a.pair then cast(vg,start,y-12,tx,ty-12,v-.28,a.two,s.dir) end
end

local function place(node,s)
    local left,top=math.floor(s.x-75+.5),math.floor(s.y-67.5+.5)
    if left~=node.props.left or top~=node.props.top then node:SetStyle{left=left,top=top} end
end

function M.attach(node,def,pet)
    local id=def.item
    local k=math.min(150/def.w,135/def.h)
    local w,h=def.w*k,def.h*k
    local lift=flying[id] and 40 or 0
    local dead=pet and not pet.alive
    local s={id=def.id,uid=pet and pet.uid,air=flying[id],
        art=def.art,w=w,h=h,lift=lift,rect={x=-w/2,y=-h*.79,w=w,h=h},
        idle=0,x=REAR_X,y=GEO.groundFront-40-lift-h/2,bob=0,dir=1,angle=0,
        alpha=dead and 0 or 1,down=dead and 1 or nil}
    node.petMotion=s
    s.projectHero=function(x) return M.heroX(x-s.shift)+s.shift end
    node.Render=draw
    place(node,s)
end

local function matches(s,p)
    return p and s.id==p.id and (not s.uid or s.uid==p.uid)
end

function M.event(node,kind,p,other,hit,pose)
    local s=node and node.petMotion
    if not s or not matches(s,p) then return end
    if kind=="down" then
        s.action,s.hurt,s.revive,s.down=nil,nil,nil,0
    elseif kind=="revive" then
        s.action,s.hurt,s.down,s.revive=nil,nil,nil,0
    elseif p.alive and not s.down then
        if kind=="hurt" and (not hit or (hit.dmg or 0)>0) then
            s.hurt=0
        elseif kind=="attack" then
            -- 毒伤和天兵的独立攻击不重播主宠动作。范围攻击只追主目标。
            if p.spec and hit and (hit.kind=="HurtDot" or hit.kind=="HurtAttack") then return end
            local connected=hit and not hit.dodged and (hit.dmg or 0)>0
            local a=s.action
            if a and a.fresh then
                if other==a.target and p.attack and p.attack.hits==2 then
                    a.pair,a.two=true,connected
                end
                return
            end
            local at=other and pose(other)
            if not at then return end
            local gap=p.def and p.def.attackIntervalSecBp or 6000
            s.action={time=0,duration=math.max(.16,math.min(.52,gap/10000)),
                fresh=true,target=other,x=at.x,y=at.feet-at.h*.5,one=connected}
        elseif kind=="skill" and not (s.action and s.action.fresh) then
            -- 治疗、护盾等无攻击段的技能只在原地施放。
            s.action={time=0,duration=.42,fresh=true}
        end
    end
end

function M.update(view,dt,pet,pose)
    local node=view.petMascot
    local s=node and node.petMotion
    if not s then return end
    if matches(s,pet) and view.petHpFill then
        local hp=110*math.max(0,pet.hp)/pet.maxHp
        if hp~=view.petHpFill.props.width then view.petHpFill:SetStyle{width=hp} end
    end
    s.idle=s.idle+dt
    s.bob=s.air and 7.2*math.sin(s.idle*5) or 0
    s.angle=(s.air and .017 or .014)*math.sin(s.idle*(s.air and 5 or 4.5))
    s.dir=1
    if s.down then
        s.down=s.down+dt
        local fall=ease(s.down/.36)
        s.bob,s.angle=s.lift*fall,.46*fall
        s.alpha=1-ease((s.down-.115)/.375)
    else
        if s.revive then
            s.revive=s.revive+dt
            s.alpha=ease(s.revive/.27)
            if s.alpha>=1 then s.revive=nil end
        end
        local a=s.action
        if a then
            a.fresh=false
            a.time=a.time+dt
            local v=a.time/a.duration
            local target=a.target and pose(a.target)
            if target then a.x,a.y=target.x,target.feet-target.h*.5 end
            s.dir=a.x and a.x<s.x and -1 or 1
            local gather=ease(v/.13)-ease((v-.13)/.16)
            local release=ease((v-.13)/.16)-ease((v-.29)/.39)
            s.angle=s.angle-.08*gather+.056*release
            if v>=1 then s.action=nil end
        end
        if s.hurt then
            s.hurt=s.hurt+dt
            local knock=math.sin(math.pi*clamp(s.hurt/.38)^.63)
            s.angle=s.angle-.16*knock
            if s.hurt>=.38 then s.hurt=nil end
        end
    end
    s.y=GEO.groundFront-40-s.lift-s.h/2+s.bob
    place(node,s)
end
return M
