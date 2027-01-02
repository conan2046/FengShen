-- 当日轮值、历史和次数均为独立存档。天魔只共用原版的分层血量与角色属性表。
local cfg=require("hero_crusade_config")
local tiers=require("hero_invasion_config").tiers
local Layer=require("hero_layer_boss")
local Tasks=require("hero_main_task")
local M={cfg=cfg}
local fights=setmetatable({},{__mode="k"})
local bosses={}
for _,b in ipairs(cfg.bosses) do bosses[b.id]=b end
function M.unlocked(st) return Tasks.claimed(st,cfg.task) end
function M.lockHint(st) return Tasks.stageHint(st,cfg.task) end
local function valid(n) return math.type(n)=="integer" and n>=0 end
function M.validate(p)
    assert(valid(p.day) and valid(p.used) and p.used<=cfg.free and bosses[p.boss],"首领讨伐日记录异常")
    assert(valid(p.damage) and (p.used>0)==(p.damage>0),"首领讨伐当日成绩异常")
    assert(p.first==1 and p.used>0 and p.records[tostring(p.boss)]>=p.damage,"首领讨伐首战记录异常")
    for key,n in pairs(p.records) do
        local id=tonumber(key)
        local t=tiers[id]
        assert(bosses[id] and key==tostring(id) and valid(n) and n>=t[1].hp and n<=t[#t].hp,"首领讨伐历史成绩异常")
    end
end
function M.view(st,day)
    local date=require("hero_rift").dayNumber(day)
    local g=st.gear
    local first=tonumber(g.rift.first)
    local old=g.crusade
    assert(date>=first and (not old or old.day<=date),"首领讨伐日期回退")
    local index=(date-first)%#cfg.bosses+1
    local b=cfg.bosses[index]
    local p=old
    if not p or p.day<date then
        p={day=date,boss=b.id,used=0,damage=0,records=old and old.records or {},first=old and old.first}
    end
    assert(p.boss==b.id,"轮值首领有变化")
    return {date=date,boss=b.id,choice=b,index=index,used=p.used,left=cfg.free-p.used,p=p,
        damage=p.damage,boxes=Layer.bars(tiers[b.id],p.damage),history=p.records[tostring(b.id)] or 0}
end
function M.menu(st,day)
    if not M.unlocked(st) then return {locked=true,label=select(2,M.lockHint(st))} end
    local v=M.view(st,day)
    return {label="挑战次数 "..v.left.."/"..cfg.free,red=v.left>0,empty=v.left==0}
end
function M.request(v,op)
    return {action="crusade",op=op,boss=v.boss,date=v.date,used=v.used}
end

-- 每日首领沿用常规普攻，不挂天魔的层词缀和破招。技能按战斗时钟分段结算。
local function attach(activity,b)
    local art=require("hero_skill_battle")
    local damage=require("hero_damage")
    local gear=require("hero_gear_battle")
    local nextAt,index=4,1
    function activity.setup(view)
        local core=view.core
        core.crusade={core=core,k={regularFx=b.fx,ultimateFx=b.fx},skill=b.skill}
        view.report.casts=0
    end
    function activity.tick(view)
        local core=view.core
        if core.time<nextAt then return end
        local m,s=core.monsters[1],core.crusade
        if not m.alive then return end
        if index==1 then
            core:emit("onUnitAttackStart",m)
            view.report.casts=view.report.casts+1
        end
        s.fxAt,s.fxKey=core.time*1000,b.fx
        local a,def=art.enemy(m,core),gear.panel(core)
        if core.heroGear.art then def=art.defensePanel(core,def) end
        local dot=b.id==1002 and index>1
        local hit={level=1,kind=dot and "HurtDot" or "HurtSkill",element=b.element,scale={b.hits[index]},
            hitType="dodge",critType="critDef",trueHit=true,resolved=true,critical=false}
        local function roll(lo,hi)
            local r=core.rng:float()
            if lo then return lo+math.floor(r*(hi-lo+1)) end
            return r
        end
        if dot or damage.hit(a,def,hit,roll) then
            local h=(dot and damage.dot or damage.direct)(a,def,hit,roll)
            hit.blocked=h.blocked
            local n=art.receive(core,m,h.totalHurt*(1-(m.attackDown or 0)),hit)
            core:applyDamage(core.player,n,b.skill,false,m,false,hit)
            core:emit("onAttackImpact",m,core.player,false)
        else
            core:emit("onUnitDodge",core.player)
            art.onDodge(core)
        end
        local gap=b.id==1002 and 1 or .3
        if index==#b.hits then nextAt,index=nextAt+8-(index-1)*gap,1
        else nextAt,index=nextAt+gap,index+1 end
    end
end
function M.fight(st,v,play,pets)
    assert(M.unlocked(st) and v.left>0,"尚未开放或次数不足")
    local damage,report=Layer.run(st,v.choice,cfg.seconds,play,pets,attach)
    local token={}
    fights[token]={date=v.date,boss=v.boss,used=v.used,damage=damage}
    return token,report
end
function M.apply(st,req,change)
    assert(M.unlocked(st),"首领讨伐尚未开放")
    local v=M.view(st,req.day)
    assert(v.date==req.date and v.boss==req.boss and v.used==req.used,"挑战已过期，请重新进入")
    assert(v.left>0,"今日次数已用完")
    local damage=v.damage
    if req.op=="fight" then
        local f=assert(fights[req.result],"缺少战斗结果")
        assert(f.date==v.date and f.boss==v.boss and f.used==v.used,"战斗结果已过期")
        damage=f.damage
    else
        assert(req.op=="sweep" and v.boxes>0,"今日需先挑战并击破一层")
    end
    local t=tiers[v.boss]
    local n=Layer.bars(t,damage)
    if n==0 then return st,{boxes=0,damage=damage,grants={}} end
    local draft,r=require("hero_resources").reward(st,st.sequence.reward+1,{mode="random",day=req.day,
        ids={t[n].drop},stream="crusade",seed=st.random.gear,
        accepts=function(id)return id==103 or id==105 or id==106 or id==107 end})
    local p=v.p
    r.first=not p.first
    local essence
    for _,g in ipairs(r.grants) do if g.itemId==107 then essence=g end end
    if not essence then
        essence={itemId=107,kind="item",count=0}
        r.grants[#r.grants+1]=essence
    end
    local extra=math.max(math.min(n,cfg.cap)*cfg.essence,(r.first and cfg.first or 0)-essence.count)
    change(draft,107,extra)
    essence.count=essence.count+extra
    p.first,p.used,p.damage=1,v.used+1,math.max(damage,v.damage)
    p.records[tostring(v.boss)]=math.max(v.history,damage)
    draft.gear.crusade=p
    -- 兼容已发布的七日目标和降临计数键，旧档不清零。
    require("hero_seven").record(draft,"invasion",1)
    require("hero_arrival").record(draft,"invasion",1)
    if draft.progress then
        local progress=require("hero_progress")
        progress.event(draft,{type=6,itemId=107,count=extra})
        progress.event(draft,{type=10,adventureId=cfg.entry,levelId=v.boss,count=1})
    end
    r.boxes,r.damage=n,damage
    return draft,r
end
return M
