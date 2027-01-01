-- 主线和独立战斗共用的帧图播放器。只读取实体位置/施法进度，不结算伤害。
local M = {}
local Combat=require("combat_effects")
M.attackScale = 1.5 -- 用户本轮试调：飞行弹和攻击命中特效统一放大。
M.attackPlaybackRate = 1.5 -- 只加快攻击表现，施法前导仍与真实命中时刻对齐。
M.healScale = 1.2 -- 与护盾共用定位中心，尺寸独立。

-- 原始 ANI 画布、锚点和时序；血爆缺 ANI，七帧采用明确标注的试用重建。
M.clips = {
    slash_f = {src="image/skill/slash/skill_1_f.sprite.json", w=448,h=173,ox=24,oy=80,n=3,step=1/6,flight=true},
    slash = {src="image/skill/slash/skill_1_h.sprite.json", w=330,h=330,ox=165,oy=165,n=6,step=1/6,size=1.15},
    -- 旋风飞剑命中即出现短促光点；复用已有图集，不增加战斗判定。
    wind_hit = {src="image/skill/slash/skill_1_h.sprite.json", w=330,h=330,ox=165,oy=165,n=3,step=1/12,size=.7},
    blood = {src="image/skill/blood/skill_49_c.sprite.json", w=235,h=160,ox=117.5,oy=80,n=7,step=.1,size=1.1},
    meteor = {src="image/skill/meteor/skill_Z_skill5_hit.sprite.json", w=354,h=637,ox=177,oy=513,n=12,step=2/30,size=1.8,displayScale=3,ground=true,contact=6,groundFromFrame=6},
    titan = {src="image/skill/titan/skill_202_sf2_hit.sprite.json", w=221,h=217,ox=110,oy=158,n=6,step=4/30,size=1.25,ground=true,contact=2},
    god = {src="image/skill/god/skill_201_sf1_hit.sprite.json", w=345,h=596,ox=161,oy=524,n=7,step=.1,size=1.8,ground=true,contact=3},
    execution = {src="image/skill/execution/skill_401_sf1_hit.sprite.json", w=313,h=255,ox=158,oy=129,n=5,step=.1,size=1.15},
    heal = {src="image/skill/heal/skill_cure_commen.sprite.json", w=212,h=335,ox=104,oy=236,n=6,step=.1,size=1.08,heal=true},
}
Combat.register(M.clips)
M.families = {[1]="slash",[2]="flame",[3]="blood",[5]="wind_hit",[7]="heal",[8]="meteor",
    [12]="storm",[13]="titan",[14]="god",[16]="execution"}

function M.New(ui, scene, pose)
    return {ui=ui,scene=scene,pose=pose,active={},pool={},seq=0,count=0,limit=36}
end

local function release(state, index)
    local e = table.remove(state.active,index)
    if e.liveTick then state.held[e.target][e.key]=nil end
    e.widget:SetVisible(false)
    e.widget:Stop()
    state.pool[e.key] = state.pool[e.key] or {}
    state.pool[e.key][#state.pool[e.key]+1] = e.widget
end

function M.Clear(state)
    if not state then return end
    if state.motions or state.invasionFx then require("hero_motion_view").reset(state,true) end
    for _,e in ipairs(state.active) do e.widget:Destroy() end
    for _,list in pairs(state.pool) do for _,w in ipairs(list) do w:Destroy() end end
    state.active,state.pool,state.count = {},{},0
    state.warmQueue,state.warmPending,state.queued = nil,nil,nil
    state.held,state.nextBurst,state.sparks=nil,nil,0
end

-- 换波只回收活动效果；场景仍在时保留控件，避免下一波命中帧集中重建。
function M.Reset(state)
    if not state then return end
    if state.motions or state.invasionFx then require("hero_motion_view").reset(state) end
    for i=#state.active,1,-1 do release(state,i) end
    state.held,state.nextBurst,state.sparks=nil,nil,0
end

--- 预热排队：把已装配特效的图集解码与控件创建分摊到后续帧（每帧一项），
--- 避免首次命中时在渲染帧同步解码 60-230KB 大图集造成明显卡顿，
--- 也避免在进场那一帧集中解码引发同量级的一次性尖峰。
--- 全体技能（target=all，如神罚）会在同一帧为每只怪各 spawn 一个控件，
--- 池需按怪位上限预建；其余家族也预建 2 只，覆盖前后两波未回收的空档。
M.warmCounts = { god = 6, slash = 2, wind_hit = 8, flame = 2, blood = 2, meteor = 2, storm = 2, titan = 2, execution = 2, heal = 2 }

local function enqueue(state,key)
    if not state or not key then return end
    state.queued=state.queued or {}
    if state.queued[key] then return end
    state.queued[key]=true
    state.warmQueue=state.warmQueue or {}
    table.insert(state.warmQueue,{key=key,left=M.warmCounts[key] or 1})
end

function M.WarmFamily(state,family,flight)
    if flight and family==1 then enqueue(state,"slash_f") end
    enqueue(state,M.families[family])
end

-- 与 hero_skill_battle 的 onRuneImpact 对应。枚举已装符文的候选动作，不抽取随机数。
function M.WarmHero(state,st)
    if not state or not st.skills then return end
    local rune=require("hero_rune")
    for _,sid in pairs(st.skills.active or {}) do
        local id=tonumber(sid)
        Combat.warm(state,id,enqueue)
        local v=rune.equipped(st,id)
        if id==1130 and v and rune.info(st,v)==4 then
            -- 只预热已装备的传奇神将法术，角色沿用战斗骨架。
            enqueue(state,v==1133 and "pagoda" or v==1132 and "thunderbolt" or "cleave")
        end
        if v==1052 then enqueue(state,"cyclone") end
        if id==1150 or (id==1060 and v) then enqueue(state,"storm") end
        local routes=v and rune.cfg.routes[v*10+rune.info(st,v)]
        for _,route in ipairs(routes and routes.routes or {}) do
            local action=rune.cfg.actions[route[2]]
            for _,hit in ipairs(action and action.strikes or {}) do
                local spec=rune.cfg.damage[hit[2]]
                if spec and spec.element==4 then enqueue(state,"flame") end
                if spec and spec.element==5 then enqueue(state,"frost") end
                if spec and spec.element==6 then enqueue(state,"god") end
            end
        end
    end
end

--- 每帧消化一项预热（解码纹理 + 预建控件），并回收已绘制够帧数的预热控件（隐藏入池）。
function M.WarmTick(state,dt,paused)
    if not state then return end
    local pending = state.warmPending
    if pending then
        for i = #pending, 1, -1 do
            local p = pending[i]
            local widget = p.widget
            if not widget.__warmPending then
                -- 预热期被 spawn 取用（已在用或已入池），不再由倒计时处理
                table.remove(pending, i)
            elseif p.frames <= 0 then
                widget.__warmPending = nil
                widget:SetVisible(false)
                table.remove(pending, i)
            else
                p.frames = p.frames - 1
            end
        end
    end
    if paused or not state.warmQueue or #state.warmQueue == 0 then return end
    local job = state.warmQueue[1]
    local key, clip = job.key, M.clips[job.key]
    -- 同时只预取一张。下载完成后才创建控件，避免把占位纹理当作已预热。
    if not job.started then
        job.started=true
        job.elapsed=0
        local sheet=require("urhox-libs/Sprite/SpriteSheet").Load(clip.src)
        job.page=sheet and sheet:GetPageForFrame(1)
        if job.page and cache and cache.DownloadResource then
            cache:DownloadResource(job.page,function(ok) job.ready=ok end)
        else
            job.ready=job.page~=nil
        end
    end
    if not job.ready then
        job.elapsed=job.elapsed+(dt or 0)
        if job.ready==false or job.elapsed>=8 then
            table.remove(state.warmQueue,1)
            state.queued[key]=nil
        end
        return
    end
    if not job.decoded then
        local ImageCache = require("urhox-libs/UI/Core/ImageCache")
        if ImageCache.Get(job.page)<=0 then ImageCache.Release(job.page) end
        job.decoded=true
    end
    job.left=job.left-1
    if job.left==0 then table.remove(state.warmQueue,1) end
    if state.count >= state.limit then return end
    state.seq = state.seq + 1; state.count = state.count + 1
    local widget = state.ui.Sprite {
        id = "skill_effect_" .. state.seq, src = clip.src,
        autoPlay = false, loop = false,
        position = "absolute", width = 1, height = 1,
        objectFit = "contain", pointerEvents = "none", zIndex = 2,
        flipX = key == "slash_f", flipY = false,
    }
    -- 预缴 GPU 上传：nvgCreateImage 只做 CPU 解码，WebGL 真正上传发生在首次绘制。
    -- 隐藏控件永不首绘，会把上传欠账留到施法显示帧。让 1x1 控件在场景内（0,0）先绘制
    -- 几帧强制上传纹理，再收回隐藏；1px 无填充率代价，且在裁剪区内不会被剔除。
    widget:GotoAndStop(clip.keys and clip.keys[1] or "effect_01")
    widget.__frame = 1
    widget.__warmPending = true
    widget:SetStyle({ left = 0, top = 0 })
    widget:SetVisible(true)
    state.pool[key] = state.pool[key] or {}
    state.pool[key][#state.pool[key] + 1] = widget
    state.scene:AddChild(widget)
    state.warmPending = state.warmPending or {}
    state.warmPending[#state.warmPending + 1] = { widget = widget, frames = 3 }
end

local function place(state,e)
    local pose = state.pose(e.target)
    if not pose then return false end
    local cfg = M.clips[e.key]
    local x,y,w,h
    if cfg.keys then
        w=math.min(cfg.w*1.5,math.max(cfg.w*.88,pose.h*cfg.scale))
        h=w*cfg.h/cfg.w
        x=pose.x-w*.5
        if e.sweep then
            -- 剑刃从迎击面掠过身体，末段随剑尖穿出。伤害仍只取真实命中。
            x=x+e.sweep*w*((e.frame or 1)-3)*.08
        end
        if e.key=="dizzy" then
            y=math.max(2,(pose.hpTop or pose.feet-pose.h-28)-h-7)
        elseif e.key=="pagoda" then
            -- 玲珑塔标记主角获得护盾，召请阵另随神将落位。
            y=math.max(2,(pose.hpTop or pose.feet-pose.h-28)-h*.45-7)
        else
            local center=cfg.pivot==.5 or e.key=="wound"
            y=pose.feet-pose.h*(center and .48 or .09)-h*cfg.pivot
        end
    elseif cfg.heal and pose.shield then
        -- 回春与护盾共用定位中心，分别按自己的尺寸显示。
        local s = pose.heal or pose.shield
        h = s.h; w = h*cfg.w/cfg.h
        x,y = s.x+s.w/2-w/2,s.y
    elseif cfg.flight then
        local from = state.pose(e.source)
        if not from then return false end
        local t = math.min(1,e.elapsed/e.duration)
        local sx,sy = from.x,from.feet-from.h*.48
        local tx,ty = pose.x,pose.feet-pose.h*.48
        h = math.min(100,pose.h*.55)*M.attackScale; w = h*cfg.w/cfg.h
        x,y = sx+(tx-sx)*t-w/2,sy+(ty-sy)*t-h/2
    else
        local anchorY = pose.feet-pose.h*(cfg.ground and .12 or .48)
        local scale = pose.h*(cfg.size or 1)/cfg.h
        -- 保留原始锚点；高特效缩小以留出顶部技能名区域，不把落点整体挪走。
        scale = math.min(scale,math.max(40,anchorY-80)/math.max(1,cfg.oy))
        scale = scale*(cfg.displayScale or M.attackScale)
        if e.maxHeight then scale=math.min(scale,e.maxHeight/cfg.h) end
        -- 落地帧使用同一画布/缩放，只把原始落点放到目标脚底。
        if cfg.groundFromFrame and (e.frame or 1)>=cfg.groundFromFrame then anchorY=pose.feet end
        w,h = cfg.w*scale,cfg.h*scale
        x,y = pose.x-cfg.ox*scale,anchorY-cfg.oy*scale
    end
    -- Update 与 Follow 都会跟随目标；坐标/尺寸不变时不重复触发全局 Yoga 布局。
    if e.x~=x or e.y~=y or e.w~=w or e.h~=h then
        e.widget:SetStyle({left=x,top=y,width=w,height=h})
        e.x,e.y,e.w,e.h=x,y,w,h
    end
    return true
end

local function frame(e,index)
    local cfg=M.clips[e.key]
    index = math.max(1,math.min(cfg.n,index))
    local layer=cfg.layer or (cfg.groundFromFrame and index>=cfg.groundFromFrame and -1 or 2)
    if e.layer~=layer then
        e.widget:SetStyle({zIndex=layer}) -- 角色为0层；地面先画，飞行/普通命中后画。
        e.layer=layer
    end
    -- 停帧状态记在 widget 上：池复用的控件若已停在目标帧，跳过 GotoAndStop
    -- （每次施帧一次字符串拼键+图集查找，web 的无 JIT Lua 放大明显）。
    if e.widget.__frame ~= index then
        e.widget:GotoAndStop(cfg.keys and cfg.keys[index] or string.format("effect_%02d",index))
        e.widget.__frame = index
    end
    e.frame = index
end

local function spawn(state,key,target,source,hidden,maxHeight)
    if not state or not M.clips[key] or not state.pose(target) then return end
    if #state.active >= state.limit then
        local i=1
        while state.active[i] and state.active[i].liveTick do i=i+1 end
        if not state.active[i] then return end
        release(state,i)
    end
    local list = state.pool[key]
    local widget = list and table.remove(list, 1)
    if widget then
        widget.__warmPending = nil   -- 预热中被接管：倒计时不再回收这只控件
    end
    if not widget then
        print(string.format("[skill-vfx] pool miss key=%s poolSize=%d count=%d", key, list and #list or 0, state.count))
        -- 控制缓存总量；只淘汰本管理器自己的空闲控件。
        if state.count >= state.limit then
            for _,pool in pairs(state.pool) do
                if #pool>0 then table.remove(pool):Destroy();state.count=state.count-1;break end
            end
        end
        state.seq=state.seq+1;state.count=state.count+1
        widget=state.ui.Sprite{id="skill_effect_"..state.seq,src=M.clips[key].src,
            autoPlay=false,loop=false,position="absolute",width=1,height=1,
            objectFit="contain",pointerEvents="none",zIndex=2,flipX=key=="slash_f",flipY=false,visible=false}
        state.scene:AddChild(widget)
    end
    local e={widget=widget,key=key,target=target,source=source,elapsed=0,shown=not hidden,maxHeight=maxHeight}
    state.active[#state.active+1]=e
    if hidden then widget:SetVisible(false) end
    frame(e,1)
    if not M.clips[key].flight then place(state,e) end
    widget:SetVisible(not hidden) -- 帧、尺寸就绪后再显示；排队前导可延迟显现。
    return e
end

function M.CombatEffect(state,core,id,target,index,minor)
    return Combat.play(state,core,id,target,index,minor,spawn)
end
function M.SyncCombat(state,core)
    Combat.sync(state,core,spawn,release,enqueue)
end

-- 只给真实排队施法预播前导。即时追加技能在真实命中时从接触帧播放。
function M.Cast(state,skill,cast,player,targets,hitPct)
    local key=skill and M.families[skill.familyId]
    if not key or not cast then return end
    if key=="slash" and targets[1] then
        local e=spawn(state,"slash_f",targets[1],player)
        if e then e.cast=cast;e.duration=math.max(.01,cast.dur*(hitPct or .45));place(state,e) end
    elseif (M.clips[key].contact or 1)>1 then
        local cfg=M.clips[key]
        -- 其他家族沿用最新远端的原速倒排；这两种技能与命中后的1.5倍速保持一致。
        local preRate=(key=="god" or key=="titan") and math.max(.01,M.attackPlaybackRate) or 1
        local hitAt=math.max(.01,cast.dur*(hitPct or .45))
        -- 只占用素材本身的前导时长，避免把首帧拉长到整个角色施法前导。
        -- 很短的施法仍压缩前导以赶上真实命中，不延后伤害或提前接触帧。
        local preDuration=math.min(hitAt,((cfg.contact or 1)-1)*cfg.step/preRate)
        for _,target in ipairs(targets) do
            local e=spawn(state,key,target,nil,true)
            if e then
                e.cast=cast;e.pre=true;e.skillId=skill.id;e.hitPct=hitPct or .45
                e.preStart=hitAt-preDuration;e.preDuration=preDuration
                e.shown=(cast.t or 0)>=e.preStart
                e.widget:SetVisible(e.shown)
            end
        end
    end
end

function M.Impact(state,skill,target)
    local key=skill and M.families[skill.familyId]
    if not key or key=="heal" or not state then return end
    if key == 'wind_hit' then
        local count, oldest = 0, nil
        for i, active in ipairs(state.active) do
            if active.key == key then count=count+1;oldest=oldest or i end
        end
        -- 最高品质可在同一帧命中大量敌人；限制并复用光点，不限制伤害或受击反馈。
        if count >= 8 then release(state,oldest) end
    end
    local found
    for i=#state.active,1,-1 do
        local e=state.active[i]
        if e.key=="slash_f" and key=="slash" then release(state,i)
        elseif e.pre and e.skillId==skill.id and e.target==target then
            found=e;e.pre=false;e.cast=nil
        end
    end
    local e=found or spawn(state,key,target)
    if e then
        -- 旋风飞剑碰撞直接显示较亮的第二帧；其他技能沿用各自的接触帧。
        local impactFrame = key == "wind_hit" and 2 or (M.clips[key].contact or 1)
        e.elapsed=(impactFrame-1)*M.clips[key].step
        frame(e,impactFrame)
        if not e.shown then e.widget:SetVisible(true);e.shown=true end
    end
end

function M.Heal(state,skill,player)
    if skill and skill.familyId==7 then spawn(state,"heal",player) end
end

function M.Cancel(state,cast)
    if not state then return end
    for i=#state.active,1,-1 do if state.active[i].cast==cast then release(state,i) end end
end

-- 死亡后施法计时停止。已显示的效果从当前帧独立播完，不触发命中回调。
function M.FinishCasts(state)
    if not state then return end
    for i=#state.active,1,-1 do
        local e=state.active[i]
        if e.cast then
            if not e.shown then
                release(state,i)
            else
                e.elapsed=e.pre and (e.frame-1)*M.clips[e.key].step or e.cast.t
                e.pre,e.cast=false,nil
            end
        end
    end
end

-- 演示按钮：完整播放素材，不调用任何战斗结算或改写单位属性。
function M.Demo(state,family,player,target,onImpact)
    local key=M.families[family]
    if not key then return end
    if key=="slash" then
        local e=spawn(state,"slash_f",target,player)
        if e then e.duration=.5/M.attackPlaybackRate;e.demoImpact=true;e.demoHit=onImpact end
    else
        local e=spawn(state,key,key=="heal" and player or target)
        if e and key~="heal" then
            e.demoHit=onImpact
            if (M.clips[key].contact or 1)==1 and e.demoHit then
                e.demoHit=nil
                onImpact(target,key)
            end
        end
    end
end

function M.Update(state,dt,speed)
    if not state then return end
    dt=math.max(0,dt or 0)*math.max(0,speed or 1)
    for i=#state.active,1,-1 do
        local e=state.active[i]
        local cfg=M.clips[e.key]
        local rate=(cfg.heal or cfg.keys) and 1 or M.attackPlaybackRate
        e.elapsed=e.elapsed+dt*((cfg.flight or e.pre) and 1 or rate)
        local expired=false
        if e.liveTick then
            e.elapsed=e.elapsed%(cfg.n*cfg.step)
            frame(e,1+math.floor(e.elapsed/cfg.step))
        elseif e.pre then
            if e.cast.struck then expired=true
            else
                local preTime=e.cast.t-(e.preStart or 0)
                if not e.preStart or preTime>=0 then
                    if not e.shown then e.widget:SetVisible(true);e.shown=true end
                    local duration=e.preDuration or e.cast.dur*e.hitPct
                    local progress=math.min(.999,preTime/math.max(.01,duration))
                    frame(e,1+math.floor(progress*((cfg.contact or 1)-1)))
                end
            end
        elseif cfg.flight then
            if e.cast then e.elapsed=e.cast.t end
            expired=e.elapsed>=e.duration or e.target.alive==false
            frame(e,1+math.floor(e.elapsed*rate/cfg.step)%cfg.n)
        else
            expired=e.elapsed>=cfg.n*cfg.step
            frame(e,1+math.floor(e.elapsed/cfg.step))
        end
        if not place(state,e) then expired=true end
        if e.demoHit and not cfg.flight and e.elapsed>=((cfg.contact or 1)-1)*cfg.step then
            local notify=e.demoHit
            e.demoHit=nil
            notify(e.target,e.key)
        end
        if expired then
            local impact=e.demoImpact and e.target.alive~=false
            local target,notify=e.target,e.demoHit
            release(state,i)
            if impact then
                spawn(state,"slash",target)
                if notify then notify(target,"slash") end
            end
        end
    end
end

function M.Follow(state)
    if state then for _,e in ipairs(state.active) do place(state,e) end end
end

return M
