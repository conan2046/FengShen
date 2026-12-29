-- 征战灵宠表现。状态只挂在当前战场节点上，不写回战斗对象。
local GEO=require("gameui_layout")
local M={}
local flying={[6004]=true,[6013]=true,[6016]=true,[6019]=true,[6023]=true,
    [6026]=true,[6027]=true,[6030]=true,[6033]=true}
local ranged={[6003]=true,[6004]=true,[6007]=true,[6008]=true,[6011]=true,[6012]=true,
    [6013]=true,[6014]=true,[6016]=true,[6019]=true,[6020]=true,[6024]=true,
    [6025]=true,[6026]=true,[6027]=true,[6030]=true,[6033]=true}
local heavy={[6001]=true,[6002]=true,[6005]=true,[6009]=true,[6010]=true,[6015]=true,
    [6017]=true,[6022]=true,[6029]=true,[6034]=true}
local function clamp(x) return math.max(0,math.min(1,x)) end
local function ease(x) x=clamp(x);return x*x*(3-2*x) end

-- 沿用征战命中特效的裁切和原画布锚点。先缓存帧表，不为每次出手创建节点。
local sparkFrames
local function sparks()
    if sparkFrames then return sparkFrames end
    local cfg=require("skill_effects").clips.slash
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
    sparkFrames=frames
    return frames
end

local function spark(vg,x,y,t,k,dir)
    if t<0 or t>=1 then return end
    local frames=sparks()
    if not frames then return end
    local image=require("urhox-libs/UI/Core/ImageCache").Get(frames.path)
    if not image or image<=0 then return end
    local frame=frames[1+math.floor(t*#frames)]
    local f=frame.frame
    local dx,dy=frame.offset.x-frames.ox,frame.offset.y-frames.oy
    nvgSave(vg);nvgTranslate(vg,x,y);nvgScale(vg,k*dir,k)
    nvgBeginPath(vg);nvgRect(vg,dx,dy,f.w,f.h)
    nvgFillPaint(vg,nvgImagePattern(vg,dx-f.x,dy-f.y,frames.w,frames.h,0,image,1))
    nvgFill(vg);nvgRestore(vg)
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
    if s.hurt then spark(vg,x+26*s.dir,y,s.hurt/.23,.30,s.dir) end
    local a=s.action
    if not a or not a.target then return end
    local tx,ty=x+a.x-s.x,y+a.y-s.y
    local v=a.time/a.duration
    if s.far and v>=.24 and v<.50 then
        local u=(v-.24)/.26
        local start=x+s.w*.38*s.dir
        spark(vg,start+(tx-start)*u,y+(ty-y)*u,0,.31,s.dir)
    end
    local first=s.far and .50 or .33
    if a.one then spark(vg,tx,ty,(v-first)/.43,.406,s.dir) end
    if a.two then spark(vg,tx+16*s.dir,ty-16,(v-.53)/.43,.406,s.dir) end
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
    local s={id=def.id,uid=pet and pet.uid,air=flying[id],far=ranged[id],heavy=heavy[id],
        art=def.art,w=w,h=h,lift=lift,rect={x=-w/2,y=-h*.79,w=w,h=h},
        idle=0,home=458,x=458,y=GEO.groundFront-80-lift-h/2,bob=0,dir=1,angle=0,
        alpha=dead and 0 or 1,down=dead and 1 or nil}
    node.petMotion=s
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
        s.fallX=s.x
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
                if other==a.target and p.attack and p.attack.hits==2 then a.two=connected end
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

function M.update(view,dt,pet,pose,heroX,crowd)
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
    -- 金吒追进怪群时跟到身后，退到左缘时回到身前。进出阈值错开，避免来回换位。
    s.behind=heroX>330 or (s.behind and heroX>255)
    local home=crowd and math.min(458,heroX+185) or 458
    if s.behind then home=math.max(116,math.min(330,heroX-185)) end
    local step=dt*1400
    s.home=s.home+math.min(step,math.max(-step,home-s.home))
    s.x,s.dir=s.home,1
    if s.down then
        s.down=s.down+dt
        local fall=ease(s.down/.36)
        s.x=s.home+((s.fallX or s.home)-s.home)*(1-fall)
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
            local dx=(a.x or s.home)-s.home
            s.dir=dx<0 and -1 or 1
            local reach=s.far and 18 or math.max(0,math.abs(dx)-(s.heavy and 84 or 72))
            if not a.target then reach=0 end
            local coil=ease(v/.16)-ease((v-.16)/.16)
            local push=ease((v-.16)/.17)-ease((v-.42)/.36)
            local second=a.two and math.sin(math.pi*clamp((v-.42)/.20)) or 0
            s.x=s.x+s.dir*(reach*push-(s.far and 8 or 16)*coil+12*second)
            s.angle=s.angle-.105*coil+push*(s.far and .052 or s.heavy and .08 or .12)-.11*second
            if v>=1 then s.action=nil end
        end
        if s.hurt then
            s.hurt=s.hurt+dt
            local knock=math.sin(math.pi*clamp(s.hurt/.38)^.63)
            s.x=s.x-26*s.dir*knock
            s.angle=s.angle-.16*knock
            if s.hurt>=.38 then s.hurt=nil end
        end
    end
    s.x=math.min(GEO.W-88,math.max(88,s.x))
    s.y=GEO.groundFront-80-s.lift-s.h/2+s.bob
    place(node,s)
end
return M
