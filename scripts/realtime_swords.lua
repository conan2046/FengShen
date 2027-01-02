-- 即时制飞剑逻辑：世界坐标独立于 UI；锁定目标死亡后保留当前切线继续飞行。
local M = {}
local Trajectory = require('sword_trajectory')

local function crossing(x0,y0,x1,y1,cx,cy,r)
    local dx,dy=x1-x0,y1-y0
    local a=dx*dx+dy*dy
    if a<1e-9 then return nil end
    local ox,oy=x0-cx,y0-cy
    local b=2*(ox*dx+oy*dy)
    local c=ox*ox+oy*oy-r*r
    if c<=0 then return 0 end
    local disc=b*b-4*a*c
    if disc<0 then return nil end
    local t=(-b-math.sqrt(disc))/(2*a)
    if t>=0 and t<=1 then return t end
end

-- 目标失效时保持上一帧实际速度；尚无运动采样时使用曲线的瞬时切线。
local function currentVelocity(p)
    if p.lastVx and p.lastVy then return p.lastVx,p.lastVy end
    local t=math.min(1,math.max(0,p.time/p.duration))
    return 2*((1-t)*(p.cx-p.x0)+t*(p.tx-p.cx))/p.duration,
        2*((1-t)*(p.cy-p.y0)+t*(p.ty-p.cy))/p.duration
end

function M.New(rt, cfg)
    return {rt=rt,cfg=cfg,active={},windups={},casts={},serial=0}
end

function M.Begin(s, override, payload)
    local core=s.rt.core
    local snapshot={}
    for key,value in pairs(override or s.cfg) do snapshot[key]=value end
    local v={time=snapshot.windup,launched=0,triggered=false,stats=core:playerStats(),cfg=snapshot,assigned={},payload=payload}
    s.windups[#s.windups+1]=v
    return v
end

local function launch(s,volley,index,target,sideAngle)
    local rt,core,cfg=s.rt,s.rt.core,volley.cfg
    -- 普攻与技能共用发射位置和角色悬浮偏移。
    local x0=rt.distance+(rt.rules.heroHoverOffsetX and rt.rules.heroHoverOffsetX(core.time) or 0)
    local y0=-58+(rt.rules.heroHoverOffset and rt.rules.heroHoverOffset(core.time) or 0)
    local fan=0
    local spreadX,spreadY=0,0
    if cfg.launchFan then
        -- 剑从武器位置出发，再逐渐展开；不能在角色周围凭空出现。
        local row=(index-1)%5-2
        local column=math.floor((index-1)/5)
        local columnCount=math.ceil(cfg.count/5)
        local columnOffset=column-(columnCount-1)*.5
        spreadX=columnOffset*150
        spreadY=row*84+columnOffset*14
        fan=math.max(-1,math.min(1,row*.5+columnOffset*.045))
    end
    local tx,ty=target.rt.laneWorldX or (target.rt.wx+rt.rules.visualCenterOffset),target.rt.laneTargetY or -40
    local dx,dy=tx-x0,ty-y0
    local len=math.max(1,math.sqrt(dx*dx+dy*dy))
    local cx,cy
    local angle=sideAngle or Trajectory.Angle(index,cfg.count,core.rng:float(),cfg.angle)
    if cfg.line then
        -- 剑尖到队首时转为水平，贯穿同路，不能从相邻队列抄近路。
        cx,cy=x0+dx*.45,ty
    elseif sideAngle then
        -- 侧剑按车道顺序展开，避免近处或同一首领身上的多根弧线被裁到相同角度。
        cx=x0+dx*.5
        cy=y0+math.tan(sideAngle)*dx*.5
    elseif cfg.launchFan then
        -- 技能扇形直接指定初始角度，避免通用弧线被角度上限压成同一条线。
        local forward=math.max(1,(tx-x0)*.5)
        cx=x0+math.max(1,forward+spreadX)
        cy=y0+math.tan(math.rad(-7+fan*25))*forward+spreadY
    else
        local bend=Trajectory.Bend(angle,len)
        cx,cy=Trajectory.ControlPoint(x0,y0,tx,ty,bend)
    end
    -- 按各自曲线进入碰撞半径的时间补偿，让远近和不同弧度尽量同时命中。
    local impactAt=Trajectory.ImpactFraction(x0,y0,cx,cy,tx,ty,cfg.hitRadius*(target.rt.bodyScale or 1))
    local flightDuration=cfg.duration/math.max(0.25,impactAt)
    s.serial=s.serial+1
    s.active[#s.active+1]={id=s.serial,index=index,volley=volley,target=target,side=sideAngle~=nil,
        x=x0,y=y0,x0=x0,y0=y0,cx=cx,hitTargets={},hitCount=0,row=cfg.line and target.rt.crowdRow,
        cy=cy,tx=tx,ty=ty,time=0,angle=0,duration=flightDuration}
    return s.active[#s.active]
end

local function byLane(a,b)
    local ay,by=a.rt.laneTargetY or -40,b.rt.laneTargetY or -40
    if ay~=by then return ay<by end
    return (a.rt.laneWorldX or a.rt.wx)<(b.rt.laneWorldX or b.rt.wx)
end

-- 基础剑数沿用各招原表现，不取伤害段数。目标多于基础剑数时补足到每敌一剑。
local minimumSwords={[1040]=3,[1050]=3,[1060]=3,[1070]=3,[1080]=3,[1100]=3,[1150]=5}

local function spawn(s,volley,index)
    local rt,core,cfg=s.rt,s.rt.core,volley.cfg
    ---@type any[]
    local choices={}
    for _,m in ipairs(core.monsters or {}) do
        if m.alive and m.rt and not (m.rt.openingLine and m.rt.entering)
            and (m.rt.laneWorldX or (m.rt.wx+rt.rules.visualCenterOffset))-rt.distance<=cfg.range then
            choices[#choices+1]=m
        end
    end
    if #choices==0 then return end
    ---@type any[]
    local unassigned={}
    for _,m in ipairs(choices) do
        if not volley.assigned[m] then unassigned[#unassigned+1]=m end
    end
    -- 本轮先覆盖所有存活敌人；数量不足时再开启下一轮分配。
    if #unassigned==0 then
        volley.assigned={}
        unassigned=choices
    end
    local target=unassigned[core.rng:range(1,#unassigned)] --[[@as any]]
    if cfg.line then
        for _,m in ipairs(choices) do
            if m.rt.crowdRow==target.rt.crowdRow and (m.rt.laneWorldX or m.rt.wx)<(target.rt.laneWorldX or target.rt.wx) then
                target=m
            end
        end
    end
    local others
    local skillId=volley.art and volley.art.s.id or volley.visualSkill
    if skillId then
        -- 擂台回放已经结算，只对单个对手重放原招的基础剑数。
        others=volley.art and require("hero_skill_battle").swordTargets(core,volley.art,target) or {target}
        if #others==0 then
            core.rng:float() -- 保留原主剑的角度抽样，不改变随后战斗随机序列。
            s.casts[#s.casts+1]={art=volley.art,target=target,left=cfg.duration}
            return
        end
        local n=#others
        for i=n+1,minimumSwords[skillId] or 1 do
            others[i]=others[(i-1)%n+1]
        end
        target=table.remove(others,1)
        table.sort(others,byLane)
    end
    volley.assigned[target]=true
    local primary=launch(s,volley,index,target)
    if not others or #others==0 then return end
    volley.primary=target
    -- 保留主剑原有弹道，避开最接近其出射角的扇形位置，同一目标的多剑也能分辨。
    local step=72/#others
    local angle=math.deg(math.atan(primary.cy-primary.y0,primary.cx-primary.x0))
    local reserved=math.max(0,math.min(#others,math.floor((angle+52)/step+.5)))
    for i,m in ipairs(others) do
        local slot=i<=reserved and i-1 or i
        launch(s,volley,i+1,m,math.rad(-52+step*slot))
    end
end

local function flyOut(p,dt)
    if not p.continue then
        p.continue=true
        p.vx,p.vy=currentVelocity(p)
        if p.volley.cfg.line then p.vx,p.vy=p.volley.cfg.line.speed,0 end
        p.follow=0
    end
    p.follow=p.follow+dt
    p.x,p.y=p.x+p.vx*dt,p.y+p.vy*dt
end

local function outOfRange(p,cfg)
    return p.follow>=cfg.followSeconds or p.x-p.x0>cfg.range
end

-- 已清场的飞剑只沿原切线飞出，和下一波的飞剑、碰撞列表完全分开。
function M.FinishFlights(active,dt)
    for i=#active,1,-1 do
        local p=active[i]
        flyOut(p,dt)
        if outOfRange(p,p.volley.cfg) then table.remove(active,i) end
    end
end

function M.Update(s,dt,onHit)
    local core,rt=s.rt.core,s.rt
    for i=#s.windups,1,-1 do
        local v=s.windups[i]; v.time=v.time-dt
        local cfg=v.cfg
        while v.launched<cfg.count and v.time<=-v.launched*cfg.spacing do
            v.launched=v.launched+1;spawn(s,v,v.launched)
        end
        if v.launched>=cfg.count then table.remove(s.windups,i) end
    end
    -- 没有攻击目标的施法也在飞剑阶段生效，不能提前到本帧的神将行动之前。
    for i=#s.casts,1,-1 do
        local c=s.casts[i]
        c.left=c.left-dt
        if c.left<=1e-8 then
            table.remove(s.casts,i)
            if core.player and core.player.hp>0 and c.art.wave==core.wave then
                local target=c.target
                if not target.alive or not target.rt then
                    for _,m in ipairs(core.monsters) do
                        if m.alive and m.rt then target=m;break end
                    end
                end
                require("hero_skill_battle").impact(core,c.art,target)
            end
        end
    end
    for i=#s.active,1,-1 do
        local p=s.active[i]
        local cfg=p.volley.cfg
        local oldx,oldy=p.x,p.y
        if p.target and p.target.alive and p.target.rt and not p.continue then
            p.tx=p.target.rt.laneWorldX or (p.target.rt.wx+rt.rules.visualCenterOffset)
            p.ty=p.target.rt.laneTargetY or -40
            local t=math.min(1,(p.time+dt)/p.duration);local u=1-t
            p.x=u*u*p.x0+2*u*t*p.cx+t*t*p.tx
            p.y=u*u*p.y0+2*u*t*p.cy+t*t*p.ty
        else
            flyOut(p,dt)
        end
        p.time=p.time+dt
        local dx,dy=p.x-oldx,p.y-oldy
        if dt>0 and dx*dx+dy*dy>1e-8 then p.lastVx,p.lastVy=dx/dt,dy/dt end
        if dx*dx+dy*dy>1e-8 then p.angle=math.deg(math.atan(dy,dx)) end
        local hit,best
        if cfg.pierce==nil and not p.continue then
            -- 普通锁定剑只需检测自己的目标，整轮的碰撞检测次数与剑数成正比。
            best=crossing(oldx,oldy,p.x,p.y,p.tx,p.ty,cfg.hitRadius*(p.target.rt.bodyScale or 1))
            if best and not p.target.rt.entering then hit=p.target end
        else
            for _,m in ipairs(core.monsters or {}) do
                if m.alive and m.rt and not m.rt.entering and not p.hitTargets[m]
                    and (not cfg.line or m.rt.crowdRow==p.row) then
                    local mx=m.rt.laneWorldX or (m.rt.wx+rt.rules.visualCenterOffset)
                    local t=crossing(oldx,oldy,p.x,p.y,mx,m.rt.laneTargetY or -40,cfg.hitRadius*(m.rt.bodyScale or 1))
                    if t and (not best or t<best) then hit,best=m,t end
                end
            end
        end
        if hit then
            p.hitTargets[hit]=true
            p.hitCount=p.hitCount+1
            onHit(p,hit)
            if cfg.pierce~=nil and p.hitCount<=cfg.pierce then
                p.x=oldx+dx*best;p.y=oldy+dy*best
                p.vx,p.vy=currentVelocity(p)
                if cfg.line then
                    p.y=hit.rt.laneTargetY
                    p.vx,p.vy=cfg.line.speed,0
                end
                p.continue=true;p.follow=p.follow or 0
            else
                table.remove(s.active,i)
            end
        elseif (p.continue and outOfRange(p,cfg))
            or (not p.continue and p.time>=p.duration) then table.remove(s.active,i) end
    end
end
return M
