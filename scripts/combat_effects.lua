-- 战斗帧图与事件路由。只读实际技能、命中与存活状态，不使用战斗随机数。
local M = {}
local arts = {
    [1010]="arc", [1020]="spin", [1030]="arc", [1040]="seal", [1050]="spin",
    [1060]="arc", [1070]="arc", [1080]="slam", [1090]="guard", [1100]="slam",
    [1110]="rally", [1120]="restore", [1130]="summon", [1140]="ascend", [1150]="storm",
}

function M.register(clips)
    -- 720 宽实显帧，按可见高度和帧图原比例缩放。脚底特效用图内落点对齐。
    local function add(key,sheet,w,h,pivot,seconds,layer,scale,n)
        n=n or 8
        local legacy=sheet:find("/",1,true)
        local prefix=legacy and "effect" or key
        local keys={}
        for i=1,n do keys[i]=prefix.."_0"..i end
        clips[key]={src="image/skill/"..(legacy and sheet or "arts/"..sheet)..".sprite.json",
            w=w,h=h,keys=keys,n=n,step=seconds/n,layer=layer,scale=scale,pivot=pivot}
    end
    add("arc", "blade", 140, 108, 0.5, 0.24, 2, 1.18)
    add("spin", "blade", 154, 126, 0.5, 0.3, 2, 1.4)
    add("storm", "storm/skill_43_h", 142, 93, 0.5, 0.31, 2, 1.24)
    add("wound", "blade", 49, 45, 0.47, 0.26, 2, 0.55)
    add("seal", "earth", 158, 136, 0.77, 0.4, 2, 1.42)
    add("slam", "earth", 142, 99, 0.76, 0.39, -1, 1.65)
    add("dizzy", "sign", 38, 30, 0.5, 0.88, 3, 0.38)
    add("guard", "ward", 96, 97, 0.5, 0.55, 2, 1.34)
    add("rally", "command", 130, 79, 0.68, 0.65, -1, 1.8)
    add("restore", "command", 122, 128, 0.74, 0.68, -1, 1.7)
    add("summon", "call", 158, 165, 0.76, 0.72, -1, 1.95)
    add("cleave", "general_forms", 137, 74, 0.5, 0.33, 2, 1.4)
    add("thunderbolt", "general_forms", 96, 168, 0.85, 0.35, 2, 1.1, 7)
    add("pagoda", "general_forms", 124, 152, 0.74, 0.81, -1, 1.95, 9)
    add("ascend", "call", 78, 166, 0.86, 0.6, -1, 1)
    add("flame", "flame/skill_304_sf1_hit", 146, 161, 0.62, 0.35556, 2, 1.28)
    add("frost", "elements", 126, 89, 0.74, 0.38, 2, 1.14)
    add("cyclone", "elements", 97, 122, 0.77, 0.45, 2, 0.95)
    add("mark", "sign", 99, 62, 0.55, 0.43, 2, 1.28)
    add("charge", "sign", 73, 62, 0.73, 0.84, 2, 0.68)
    add("exposed", "break", 108, 94, 0.72, 0.98, -1, 1.04)
    add("regen", "ward", 63, 71, 0.76, 0.55, 2, 0.85)
    add("plague", "curse", 127, 106, 0.74, 0.5, 2, 1.56)
    add("shock", "curse", 134, 79, 0.69, 0.36, 2, 1.66)
    add("reflect", "ward", 92, 94, 0.5, 0.42, 2, 0.87)
    add("gravity", "curse", 97, 82, 0.78, 0.52, 2, 1.22)
    add("phase", "break", 122, 88, 0.63, 0.62, 2, 1.4)
    add("shatter", "break", 115, 119, 0.47, 0.36, 2, 1.05)
end

function M.warm(state,id,enqueue)
    enqueue(state,arts[id])
    if id==1030 or id==1060 then enqueue(state,"wound") end
    if id==1100 then enqueue(state,"dizzy") end
end

local function prepare(state,core,enqueue)
    local st=core.heroGear and core.heroGear.main and core.heroGear.main.heroResources
    for _,id in pairs(st and st.skills and st.skills.active or {}) do M.warm(state,tonumber(id),enqueue) end
    enqueue(state,"wind_hit")
    if core.waveType=="boss" then
        enqueue(state,"mark")
        enqueue(state,"slam")
        if core.invasion then
            for _,key in ipairs({"phase","charge","exposed","shatter","guard","reflect"}) do enqueue(state,key) end
        end
        if core.towerFx then
            for _,key in ipairs({"charge","exposed","regen","shatter","guard"}) do enqueue(state,key) end
        end
    end
    if core.abyss then
        enqueue(state,"charge")
        enqueue(state,"gravity")
        enqueue(state,"phase")
    end
    for _,m in ipairs(core.monsters or {}) do
        local has=m.riftAffix and m.riftAffix.has
        if has then
            if has[70001] then enqueue(state,"plague") end
            if has[70002] then enqueue(state,"shock") end
            if has[70065] or has[70054] then enqueue(state,"guard");enqueue(state,"shatter") end
            if has[70072] or has[70061] then enqueue(state,"reflect") end
        end
    end
end

-- 每个动作段只给首个实际命中目标大剑光，其余目标保留轻量剑星。
local gap={arc=.10,spin=.23,flame=.23,storm=.20,seal=.14,slam=.15,cyclone=.38,
    regen=.45,plague=.24,shock=.24,phase=.35,gravity=.26,reflect=.22,wound=.26}
local function burst(state,key,target,now,angle,spawn)
    local nextAt=state.nextBurst
    if now<(nextAt[key] or -1) then return end
    local e=spawn(state,key,target)
    if not e then return end
    nextAt[key]=now+(gap[key] or .12)
    e.widget.props.rotate=angle or 0
    return e
end

function M.play(state,core,id,target,index,minor,spawn)
    if not state or not target then return end
    local key=id=="cleave_left" and "cleave" or arts[id] or id
    if type(key)~="string" then return end
    local t=core.time or 0
    if not state.nextBurst then state.nextBurst={} end
    local motion=state.motions and state.motions[id]
    local sparkHeight
    if motion and motion.cast then
        -- 动作骨架已包含主光效，避免按首领身高放大命中剑星而遮住金吒。
        if id==1080 and target.__isPlayer then return true end
        minor,sparkHeight=true,motion.height*.65
    end
    if minor or id==1050 and index and index%2==0 then
        -- 不让多段割草撑满公共池，单个渲染周期最多追加六处。
        if (state.sparks or 0)>=6 or #state.active>=24 then return end
        state.sparks=(state.sparks or 0)+1
        if spawn(state,"wind_hit",target,nil,false,sparkHeight) then return true end
        return
    end
    local angle=id==1030 and -38 or id==1060 and 32 or id==1070 and -16
        or id==1020 and -42 or id==1050 and index and index%4==3 and 55 or 0
    local e=burst(state,key,target,t,angle,spawn)
    if e and key=="cleave" then e.widget:SetFlipX(id=="cleave_left") end
    if e and key=="arc" then e.sweep=target.__isPlayer and -1 or 1 end
    if id==1030 or id==1060 then
        if target.heroWound then burst(state,"wound",target,t,0,spawn) end
    elseif id==1100 then
        burst(state,"arc",target,t,-15,spawn)
    end
    return e
end

-- 长效只保留一份。死亡、免控、打断、消耗完毕、换波时都按真实状态撤下。
local function hold(state,key,target,spawn)
    if not target or target.alive==false then return end
    local held=state.held
    local slots=held[target]
    if not slots then slots={};held[target]=slots end
    local e=slots[key]
    if not e then
        if #state.active>=state.limit then return end
        e=spawn(state,key,target)
        if not e then return end
        e.widget.props.rotate=0
        slots[key]=e
    end
    e.liveTick=state.liveTick
end

function M.sync(state,core,spawn,release,enqueue)
    if not state or not core then return end
    if not state.held then
        state.held={}
        prepare(state,core,enqueue)
    end
    state.sparks=0
    state.liveTick=(state.liveTick or 0)+1
    local t,p=core.time or 0,core.player
    local s=core.invasion
    if s then
        local boss=core.monsters[1]
        if s.cast and s.cast.ultimate and not s.cast.resolved then hold(state,"charge",boss,spawn) end
        if t*1000<s.exposed then hold(state,"exposed",boss,spawn) end
        if t*1000<s.shield or t*1000<s.water then hold(state,"guard",boss,spawn) end
        if t*1000<s.phantom then hold(state,"reflect",boss,spawn) end
        if t*1000<s.freeze then hold(state,"frost",p,spawn) end
    end
    local tower=core.towerFx
    if tower then
        local boss=core.monsters[1]
        if tower.shields>0 then hold(state,"guard",boss,spawn) end
        if t<(tower.casting or 0) then hold(state,"charge",boss,spawn) end
        if t<(tower.exposed or 0) then hold(state,"exposed",boss,spawn) end
    end
    local abyss=core.abyss
    if abyss and abyss.started and not abyss.done then
        if abyss.trial==70202 then hold(state,"mark",abyss.target,spawn)
        elseif abyss.trial==70201 then hold(state,"charge",abyss.boss,spawn)
        elseif abyss.trial==70203 then hold(state,"gravity",p,spawn)
        elseif abyss.trial==70200 and (abyss.absorb or 0)>0 then hold(state,"reflect",p,spawn) end
    end
    if t<(core.abyssStun or 0) then hold(state,"dizzy",p,spawn) end
    local stars=0
    for _,m in ipairs(core.monsters or {}) do
        if m.alive then
            if stars<6 and t<(m.heroStun or 0) then hold(state,"dizzy",m,spawn);stars=stars+1 end
            local a=m.riftAffix
            if a then
                if (a.shields or 0)>0 or a.arena and (a.layers[70054] or 0)>0 then hold(state,"guard",m,spawn) end
                if t<(a.exposed or 0) then hold(state,"exposed",m,spawn) end
            end
        end
    end
    for i=#state.active,1,-1 do
        local e=state.active[i]
        if e.liveTick and e.liveTick~=state.liveTick then release(state,i) end
    end
end
return M
