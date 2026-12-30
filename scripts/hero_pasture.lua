-- 牧场进度与扫荡额度。只在 gear 候选档上写入，战斗期间不持有待发布的主档。
local cfg=require("hero_pasture_config")
local rule=cfg.rules[1001]
local R=require("hero_resources")
local M={cfg=cfg,rule=rule,bossSrc="sprites/045_45/hero_9207.json"}
local function dayKey(day) return assert(tonumber((day:gsub("-","")))) end
local unlockTask=1061
function M.unlocked(st) return require("hero_main_task").claimed(st,unlockTask) end
function M.lockHint(st) return require("hero_main_task").stageHint(st,unlockTask) end

function M.validate(p)
    if not p then return end
    for _,k in ipairs({"passed","day","used","ads","bonusUsed"}) do
        assert(math.tointeger(p[k]) and p[k]>=0,"牧场进度无效")
    end
    assert(p.passed<=#cfg.levels and p.used<=rule.sweepLimit and p.bonusUsed<=p.ads and p.ads<=rule.adLimit,"牧场次数异常")
end

function M.view(st,day)
    local p=st.gear.pasture
    local today=dayKey(day)
    if not p or p.day<today then p={day=today,used=0,ads=0,bonusUsed=0,passed=p and p.passed or 0} end
    local level=cfg.levels[p.passed+1]
    local passed=cfg.levels[p.passed]
    local price=rule.prices[math.min(#rule.prices,p.used+1)]
    local bonus=p.ads-p.bonusUsed
    local limit=rule.sweepLimit+p.ads
    local cost=bonus>0 and 0 or price[2]
    local available=limit-p.used-p.bonusUsed
    return {p=p,day=today,level=level or passed,complete=not level,passed=passed,limit=limit,
        remaining=available,adLeft=rule.adLimit-p.ads,bonus=bonus,cost=cost,currency=price[1],
        red=passed and ((available>0 and cost==0) or (level and st.actor.level>=level.level
            and tonumber(require("hero_power").calculate(require("hero_gear").panel(st)))*.8>=tonumber(passed.fight))) or false}
end

function M.request(v,op)
    return {action="pasture",op=op,passed=v.p.passed,used=v.p.used,ads=v.p.ads,bonusUsed=v.p.bonusUsed,
        date=v.day,cost=v.cost}
end

local function challenge(st,v)
    if not M.unlocked(st) then error(M.lockHint(st),0) end
    assert(not v.complete,"牧场已全部通关")
    assert(st.actor.level>=v.level.level,v.level.level.."级可挑战")
end

local function groups(id,rng,candidates)
    if #candidates==0 then
        for k,g in pairs(cfg.groups) do
            if g.group==id then candidates[#candidates+1]=k end
        end
        table.sort(candidates)
    end
    local total=0
    for _,k in ipairs(candidates) do total=total+cfg.groups[k].weight end
    local roll=rng:nextInt(total)
    for i,k in ipairs(candidates) do
        local g=cfg.groups[k]
        roll=roll-g.weight
        if roll<0 then
            table.remove(candidates,i)
            local ids={}
            for _,spawn in ipairs(g.spawns) do
                local count,pool=spawn[3],spawn[4]
                for _=1,count[1]+rng:nextInt(count[2]-count[1]+1) do
                    ids[#ids+1]=pool[1+3*rng:nextInt(#pool//3)]
                end
            end
            return ids
        end
    end
    error("牧场怪群缺失")
end

-- 牧场有一个清组即补的怪群，定时增援与它共用无放回怪池，但不触发清组回调。
function M.runWaves(st,row,seed,play,name,pets)
    local rng=require("hero_random")(seed)
    local waves=row.waves
    local activity={pets=pets,crowd=true,roles=cfg.roles,seconds=row.seconds,scale=row.scale,bossSrc=M.bossSrc,
        guardName=name and "归墟守卫" or "牧场守卫"}
    function activity.run(fight,report)
        local pool,intervals={},waves[4]
        local automatic,spent,cursor=1,0,1
        report.total,report.wave=waves[6],1
        function activity.reinforce(time,core,created)
            local function nextGroup(id,choices)
                report.wave=created+1
                return groups(id,rng,choices)
            end
            -- 触发计数包含首领组。首领只出一次，清完全部组才结算。
            if created==waves[5] then return nextGroup(waves[7],{}) end
            local alive=false
            for _,m in ipairs(core.monsters) do
                if m.batch==automatic and m.alive then alive=true;break end
            end
            if not alive then
                automatic=created+1
                return nextGroup(waves[3],pool)
            end
            -- 对应 GEnginePool.ruleTimeWeight，遍历剩余项，走完后循环末项。
            for i=math.min(cursor,#intervals),#intervals do
                if time*1000+1e-5>=spent+intervals[i] then
                    spent,cursor=spent+intervals[i],cursor+1
                    return nextGroup(waves[3],pool)
                end
            end
        end
        return fight(1,{name=name or "牧场"},groups(waves[3],rng,pool),function()return 0 end)
    end
    local won,_,_,report=require("hero_rift_rooms").run(st,row,seed,nil,play,nil,nil,activity)
    return won,report
end

local victory={}
function M.fight(st,v,play,pets)
    challenge(st,v)
    local won,report=M.runWaves(st,v.level,st.random.gear,play,nil,pets)
    if not won then return nil,report end
    return {token=victory,level=v.level.id},report
end

function M.sweepBonus(st)
    return {itemId=103,count=require("hero_library").privilege(st,15)}
end

function M.apply(st,req)
    if not M.unlocked(st) then error(M.lockHint(st),0) end
    local v=M.view(st,req.day)
    local p=v.p
    assert(p.passed==req.passed,"牧场进度已变化")
    local ids,costs,level
    if req.op=="challenge" then
        challenge(st,v)
        assert(req.result and req.result.token==victory and req.result.level==v.level.id,"未通过牧场挑战")
        level=v.level
        ids=level.passDrops
        p.passed=level.id
    else
        assert(v.passed,"首次通关后可扫荡")
        assert(req.date==v.day and v.day==p.day and req.ads==p.ads and req.used==p.used
            and req.bonusUsed==p.bonusUsed and req.cost==v.cost,"次数或日期已变化，请重新操作")
        if req.op=="video" then
            assert(req.videoCompleted==true and v.adLeft>0,"未完整观看或已达今日上限")
            p.ads=p.ads+1
            st.gear.pasture=p
            return st,{added=1}
        end
        assert(req.op=="sweep" and v.remaining>0,"今日扫荡次数不足")
        if v.cost>0 then
            assert(R.balance(st,v.currency)>=v.cost,"金锭不足")
            costs={{itemId=v.currency,count=v.cost}}
        end
        if v.bonus>0 then p.bonusUsed=p.bonusUsed+1 else p.used=p.used+1 end
        level=v.passed
        ids=level.sweepDrops
    end
    st.gear.pasture=p
    local nextState,receipt=R.reward(st,st.sequence.reward+1,{mode="fixed",day=req.day,ids=ids,costs=costs,
        bonusItem=req.op=="sweep" and M.sweepBonus(st) or nil,
        accepts=function(id)return id==103 or id==100 end})
    if nextState.relic then require("hero_relic").credit(nextState,4) end
    if nextState.progress then
        require("hero_progress").event(nextState,{type=10,adventureId=rule.id,levelId=level.id,count=1})
    end
    require("hero_arrival").record(nextState,"pasture",1)
    return nextState,receipt
end
return M
