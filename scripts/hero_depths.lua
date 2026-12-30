-- 归墟胜场、无尽周榜和贪婪日次数随 gear 一起提交。读页面不重置原档。
local R=require("hero_resources")
local Q=require("hero_rift")
local A=require("hero_abyss")
local config=require("hero_depths_config")
local rule=config.rule[1]
local M={config=config,rule=rule}
local tasks={}
for _,row in ipairs(config.tasks) do tasks[tostring(row.id)]=row end
local fights=setmetatable({},{__mode="k"})
local board,boardKey
function M.rank(v)
    local key="abyss_s"..v.season.."_w"..v.week
    if key~=boardKey then
        board=require("hero_best_rank")(key,key.."_wave","归墟无尽本周最高",function(p)return p.best end)
        boardKey=key
    end
    return board
end
local function integer(n)
    return type(n)=="number" and n>=0 and math.tointeger(n)
end
function M.validate(p)
    assert(integer(p.season) and integer(p.day) and p.week==(p.day+3)//7 and integer(p.wins)
        and integer(p.best) and integer(p.used) and p.used<=rule.weekly
        and integer(p.greedy) and p.greedy<=rule.daily,"深渊挑战进度无效")
    assert((p.wins<rule.unlock and not p.chapter and p.used==0 and p.best==0)
        or (p.wins>=rule.unlock and config.chapters[p.chapter]),"无尽章节异常")
    assert(p.best==0 or p.used>0,"无尽成绩异常")
    for key,n in pairs(p.claims) do
        local row=tasks[key]
        assert(row and n==1 and p.best>=row.wave,"无尽周奖记录异常")
    end
end
local function period(st,day)
    local n=Q.dayNumber(day)
    local week=(n+3)//7
    local old=st.gear.depths
    if old and old.season==Q.rule.id then
        assert(n>=old.day,"深渊日期回退")
        if week==old.week then
            local p={season=old.season,day=n,week=week,chapter=old.chapter,wins=old.wins,
                best=old.best,used=old.used,greedy=n==old.day and old.greedy or 0,claims={}}
            for id,v in pairs(old.claims) do p.claims[id]=v end
            return p
        end
    end
    return {season=Q.rule.id,day=n,week=week,wins=0,best=0,used=0,greedy=0,claims={}}
end
function M.victory(st,day,row)
    local p=period(st,day)
    p.wins=p.wins+1
    if p.wins==rule.unlock then p.chapter=row.chapter end
    st.gear.depths=p
end
function M.view(st,day)
    local p=period(st,day)
    p.left=rule.weekly-p.used
    p.available=rule.daily-p.greedy
    p.balance=R.balance(st,rule.key)
    for _,row in ipairs(config.tasks) do
        if p.best>=row.wave and not p.claims[tostring(row.id)] then p.ready=true end
    end
    if not p.chapter then p.lock="本周归墟胜利 "..p.wins.."/"..rule.unlock.." 次，重战也计入"
    elseif p.left==0 then p.lock="本周无尽挑战次数已用完" end
    return p
end
local function check(st,day,op)
    local open,hint=Q.seasonOpen(st,day)
    assert(open,hint)
    assert(not st.gear.rift.active,"请先结束未完成的器灵秘境")
    local v=M.view(st,day)
    if op=="greed" then
        assert(v.available>0,"今日挑战次数已用完")
        assert(v.balance>=rule.cost,"贪念密钥不足")
    else
        assert(op=="endless","深渊请求无效")
        assert(not v.lock,v.lock)
    end
    return v
end
function M.request(st,day,op)
    local v=check(st,day,op)
    return {action="depths",op=op,date=v.day,day=day,sequence=st.sequence.gear+1}
end

-- 首领被击败才通过该波。每波重新计时，保留金吒的生命、神通冷却和参战灵宠。
local function endless(st,v,seed,play,pets)
    local ch=config.chapters[v.chapter]
    local curve=config.curves[ch.curve].steps
    local rng=require("hero_random")(seed)
    local spec={roles=config.roles,pets=pets,seconds=ch.seconds,scale={},attrs=ch.attrs,perWave=true,crowd=true,
        bossGoal=true,bossName="寒戟龙将",bossSrc="sprites/034_34/hero_3305.json",
        guardName="归墟守卫",abyssTags=A.cfg.tags}
    local wave=math.max(1,v.best+1-rule.back)
    local rate=0
    for i=1,math.min(wave-1,#curve) do rate=rate+curve[i] end
    rate=rate+math.max(0,wave-1-#curve)*curve[#curve]
    function spec.run(fight,r)
        r.cleared=0
        while true do
            r.wave=wave
            rate=rate+curve[math.min(wave,#curve)]
            for k=1,3 do spec.scale[k]=tonumber(ch.scale[k])*(rate/10000) end
            local group=A.schedule(ch,rng,config.variants)[1]
            if not fight(wave,{name="无尽挑战"},group.ids,function()return 0 end) then break end
            r.cleared=wave
            wave=wave+1
        end
    end
    local _,_,_,report=require("hero_rift_rooms").run(st,ch,seed,nil,play,nil,nil,spec)
    return report.cleared,rng.state,report
end

-- 按累计血量推进宝箱阶段。后段数值超出 Lua 整数范围，伤害累积采用浮点，掉落次数仍为整数。
local function greed(st,seed,play,pets)
    local tiers=config.bars
    local limit=tonumber(tiers[#tiers].hp)
    local total,n=0.0,0
    local role=config.roles[426]
    local spec={pets=pets,roles=config.roles,scale={10000,10000,10000},seconds=rule.seconds,
        bossSrc="sprites/046_46/hero_9301.json",bossName="贪念宝箱"}
    local atk,def
    local function update(m)
        local t=tiers[n+1]
        if not t then m.hp=0;return end
        local a=m.heroPanel.values
        a[4]=math.max(1,math.floor(atk*1.0*tonumber(t.attack)/10000+.5))
        a[5]=math.floor(def*1.0*tonumber(t.defense)/10000+.5)
        a[6]=tonumber(t.hp)-(n>0 and tonumber(tiers[n].hp) or 0)
        m.atk,m.def,m.maxHp,m.hp=a[4],a[5],a[6],tonumber(t.hp)-total
    end
    function spec.initMonster(m)
        atk,def=m.atk,m.def
        update(m)
    end
    function spec.hurt(m,amount,r,core)
        if amount<=0 then return end
        total=math.min(limit,total+amount)
        local before=n
        while tiers[n+1] and total>=tonumber(tiers[n+1].hp) do n=n+1 end
        if n~=before then
            update(m)
            if tiers[n+1] then core:emit("onCombatEffect","phase",m) end
        end
        r.damage,r.boxes=total,n
    end
    function spec.run(fight,r)
        r.damage,r.boxes,r.total=0,0,#tiers
        return fight(1,{name=spec.bossName},{role.id},function()return 0 end)
    end
    local _,_,_,report=require("hero_rift_rooms").run(st,role,seed,nil,play,nil,nil,spec)
    return n,seed,report
end
function M.fight(st,req,play,pets)
    local v=check(st,req.day,req.op)
    local seed=st.random[req.op] or st.random.gear
    local count,nextSeed,report
    if req.op=="endless" then count,nextSeed,report=endless(st,v,seed,play,pets)
    else count,nextSeed,report=greed(st,seed,play,pets) end
    local token={}
    fights[token]={op=req.op,date=v.day,season=v.season,seq=st.sequence.gear+1,seed=seed,nextSeed=nextSeed,count=count}
    return token,report
end

local function loot(st,req,n)
    local rng=require("hero_random")(st.random.greed)
    local groups={}
    for i=1,n do
        local draw=rng:nextInt(100)
        for _,choice in ipairs(config.bars[i].rewards) do
            draw=draw-choice[3]
            if draw<0 then
                for _,id in ipairs(choice[2]) do groups[#groups+1]=id end
                break
            end
        end
    end
    st.random.greed=rng.state
    local draft,rec=R.reward(st,st.sequence.reward+1,{day=req.day,mode="abyss",ids=groups,
        season=Q.rule.id,stream="greed",power={createdAt=req.now},accepts=function()return true end})
    if #rec.powerIds>0 then require("hero_spirit").checkBag(draft) end
    return draft,rec
end

function M.apply(st,req,change)
    local p=period(st,req.day)
    if req.op=="claim" then
        local open,hint=Q.seasonOpen(st,req.day)
        assert(open,hint)
        local row=assert(config.tasks[req.index],"周任务不存在")
        local id=tostring(row.id)
        assert(req.week==p.week and p.best>=row.wave and not p.claims[id],"本周未达成或已领取")
        p.claims[id]=1
        st.gear.depths=p
        return R.reward(st,st.sequence.reward+1,{day=req.day,mode="fixed",season=Q.rule.id,
            ids=row.rewards,accepts=function(_,item)return item.type~=9 and item.type~=5 end})
    end
    check(st,req.day,req.op)
    local f=fights[req.result]
    assert(f and f.op==req.op and f.seq==st.sequence.gear and f.date==req.date and f.season==p.season
        and f.seq==req.sequence and f.seed==(st.random[f.op] or st.random.gear),"战斗结果过期或已结算")
    local rec={grants={}}
    if f.op=="endless" then
        assert((f.date+3)//7==p.week,"本周已结束，本次未计次")
        p.used=p.used+1
        p.best=math.max(p.best,f.count)
        rec.wave,rec.best=f.count,p.best
        st.random.endless=f.nextSeed
    else
        assert(f.date==p.day,"日期已变化，本次未扣密钥")
        change(st,rule.key,-rule.cost)
        p.greedy=p.greedy+1
        st.random.greed=f.nextSeed
        if f.count>0 then st,rec=loot(st,req,f.count) end
        rec.boxes=f.count
    end
    st.gear.depths=p
    return st,rec
end
return M
