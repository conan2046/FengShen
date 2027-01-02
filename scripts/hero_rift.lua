-- 首件引导与 S1 的记录、票据分开；所有写操作由 gear 事务提交。
local cfg=require("hero_rift_config")
local rule=cfg.season[1]
local random=require("hero_random")
local Drops=require("hero_drops")
local R=require("hero_resources")
local Marks=require("hero_rift_marks")
local M={cfg=cfg,rule=rule}
local function dayNumber(day)
    local y,m,d=day:match("^(%d+)%-(%d+)%-(%d+)$")
    y,m,d=tonumber(y),tonumber(m),tonumber(d)
    if m<3 then y,m=y-1,m+12 end
    return 365*y+y//4-y//100+y//400+(153*(m-3)+2)//5+d-719469
end
M.dayNumber=dayNumber
function M.start(st,day)
    local g=st.gear
    if not g.rift then
        g.rift={first=dayNumber(day),cleared=0,normal=0,used=0,extra=0,hunt=1,
            trophies=0,submitted=0,misses=0,encounters=0,claims={},pending={}}
    end
    return g.rift
end
local function has(t,v)
    for _,k in ipairs(t) do if k==v then return true end end
    return false
end
local function week(day) return (day+3)//7 end
local function template(n) return math.min(n,#cfg.vault//8) end
function M.slot(w,i) return cfg.vault[(w.template-1)*8+i] end
-- 旧档的整周授权保留至结算。新解锁只写入对应任务格。
function M.vaultUnlocked(w,i)
    local cell=w.cells[i]
    return cell and (M.slot(w,i).paid==0 or cell.adUnlocked or w.adUnlocked or w.monthly)
end
local box=cfg.keyBoxes[1]
function M.boxLevel(r)
    return cfg.floors[1000+math.max(1,r.cleared)].powerLevel
end
function M.boxCandidate(id)
    local row=cfg.spirits[id]
    return row and row.hidden==0 and row.suit>0 and row.quality==box.quality and row or nil
end
function M.boxOptions(slot)
    local options={}
    for id,row in pairs(cfg.spirits) do
        if (not slot or row.slot==slot) and M.boxCandidate(id) then options[#options+1]=row end
    end
    table.sort(options,function(a,b)return a.id<b.id end)
    return options
end
function M.vaultPreview(st,w,i)
    local row,cell=M.slot(w,i),w.cells[i]
    if not M.vaultUnlocked(w,i) or cell.reward then return end
    local job=st.actor.profession
    local _,_,_,owned=require("hero_spirit").index(st)
    local level=cell.level or M.boxLevel(st.gear.rift)
    local rows={}
    for _,p in ipairs(Drops.randomCandidates(row.group,job,rule.id)) do
        local id=p.power and require("hero_special").resolve(p.id,job) or p.id
        rows[#rows+1]={id=id,count=p.count,level=p.power and level or nil,
            owned=p.power and owned[id] or not p.power and R.balance(st,id)>0}
    end
    return rows
end
function M.target(row)
    local goal=row.goal
    return goal[1]==105 and goal[2] or goal[#goal]
end
function M.ready(w)
    local ready,total={},0
    for i,v in ipairs(w.cells) do
        if M.vaultUnlocked(w,i) then
            total=total+1
            if v.level then ready[#ready+1]=i end
        end
    end
    return ready,total
end
local function credit(r,results)
    local w=r.current
    if w.opened then return end
    for i,v in ipairs(w.cells) do
        local row=M.slot(w,i)
        if M.vaultUnlocked(w,i) and not v.level then
            local goal=row.goal
            local k,a,b=table.unpack(goal)
            local n=0
            if k==105 then n=r.cleared-v.progress
            elseif k==107 then n=results.ticket or 0
            elseif k==128 then n=results.kills and #results.kills or 0
            else
                local list=({[110]=results.kills,[130]=results.doors,[141]=results.powers,[143]=results.marks})[k]
                for _,x in ipairs(list or {}) do
                    if k==110 and x==a or k~=110 and has(k==143 and b or a,x) then n=n+1 end
                end
            end
            v.progress=math.min(M.target(row),v.progress+n)
            if v.progress==M.target(row) then v.level=cfg.floors[1000+math.max(1,r.cleared)].powerLevel end
        end
    end
end
local function calendar(st,day,now)
    local r=M.start(st,day)
    local today=dayNumber(day)
    assert(today>=(r.day or r.first),"设备日期异常")
    if today~=r.day then
        r.day,r.used,r.extra,r.encounters,r.normalUsed=today,0,0,0,0
    end
    local index=week(today)-week(r.first)+1
    local w=r.current
    if not w or index~=w.index then
        if w and not w.claimed and #M.ready(w)>0 then r.pending[#r.pending+1]=w end
        w={index=index,template=template(index),cells={}}
        for i=1,8 do w.cells[i]={progress=0} end
        r.current=w
        credit(r,{})
    end
    if not w.opened and st.privilegeCards then
        local perks=require("hero_rift_loot").perks(st,(now or os.time()*1000)//1000)
        if perks[28] then w.extra=1 end
    end
    return r
end
local unlockTask=1205
function M.unlocked(st) return require("hero_main_task").claimed(st,unlockTask) end
function M.lockHint(st) return require("hero_main_task").stageHint(st,unlockTask) end
-- 单机的蚀梦入口与普通秘境商店同时开放，不能用当前选中层或蚀梦层数代替。
M.seasonFloor=require("hero_forge_config").rule[1].floor
-- 未领取首件器灵时，区分还没参与和只差回征战领奖。
function M.entryTask(st)
    if not st or not st.gear then return "battle","请先在征战开启主线" end
    if not M.unlocked(st) then return "battle",(M.lockHint(st)) end
    if not require("hero_main_task").claimed(st,1206) then
        if (tonumber(st.gear.riftAttempts) or 0)>=cfg.tasks[1206].target then
            return "battle","请在征战领取器灵秘境主线任务奖励"
        end
        return "normal","请先参加器灵秘境，再回征战领取主线奖励"
    end
end
function M.seasonOpen(st,day,feature)
    local page,hint=M.entryTask(st)
    if page then return false,hint,page end
    local r=st.gear.rift
    if (tonumber(r and r.normal) or 0)<M.seasonFloor then
        return false,"器灵秘境普通模式通关第"..M.seasonFloor.."层后开启"..(feature or "蚀梦模式"),"normal","floor"
    end
    if r and r.first and dayNumber(day)-tonumber(r.first)>=rule.durationDays then
        return false,"本期秘境已结束"
    end
    return true
end
function M.seasonAge(st,day)
    return dayNumber(day)-M.start(st,day).first+1
end
function M.energy(st)
    local energy=Marks.energy(st.gear.rift or {})
    local slots=st.skills and st.skills.powerSlots or {}
    for _,p in ipairs(st.powers and st.powers.list or {}) do
        local spec=cfg.spirits[tonumber(p.id)]
        if spec and slots[tostring(p.type)]==p.uid then
            energy=energy+spec.power+require("hero_forge").energy(p)
        end
    end
    return energy
end
function M.energyRank(st)
    local energy=M.energy(st)
    for k=#cfg.energy,2,-1 do
        if cfg.energy[k].required<=energy then return k,energy end
    end
    return 1,energy
end
function M.view(st,day,normalMode,now)
    local r=calendar(st,day,now)
    local guide=not require("hero_main_task").claimed(st,1206)
    local open,seasonHint=M.seasonOpen(st,day)
    -- 旧档中已暂停的对局必须能按原模式恢复，否则玩家无法继续推进普通层。
    local resuming=r.active and cfg.floors[r.active.floor].season==1
    local normal=normalMode==true or (not open and not resuming)
    local base=normal and 0 or 1000
    local cleared=normal and r.normal or r.cleared
    local ticket=normal and rule.normalTicket or rule.ticket
    local age=r.day-r.first+1
    local nextFloor=cfg.floors[base+cleared+1]
    local rank,energy=M.energyRank(st)
    local reason
    if not M.unlocked(st) then reason=M.lockHint(st)
    elseif not normal and age>rule.durationDays then reason="本期秘境已结束"
    elseif not nextFloor then reason="秘境已全部通关"
    elseif nextFloor.condition>0 and nextFloor.condition>base+cleared then reason="请先通关前置层"
    elseif age<nextFloor.day then reason="第"..nextFloor.day.."天开放"
    elseif rank<nextFloor.rank then reason="需要秘境灵韵"..nextFloor.rank.."级" end
    local tiers=require("hero_rift_loot").perks(st,(now or os.time()*1000)//1000).ticketTiers or 0
    for _,level in ipairs(rule.levels) do if cleared>=level then tiers=tiers+1 end end
    return {r=r,normal=normal,guide=guide,seasonHint=seasonHint,rank=rank,energy=energy,base=base,cleared=cleared,age=age,reason=reason,
        nextFloor=nextFloor,week=r.pending[1] or r.current,ticket=ticket,amount=R.balance(st,ticket),
        tiers=math.min(tiers,#rule.costs),adAmount=normal and rule.normalAdAmount or rule.adAmount,
        extra=math.max(0,rule.adLimit-r.extra-(r.normalUsed or 0))}
end

function M.cards(target)
    local out={}
    for _,v in ipairs(Drops.group(target.silverPool).commonRandomFalling) do out[#out+1]=v[3] end
    return out
end
function M.cardAmount(target,index)
    return Drops.group(target.silverPool).commonRandomFalling[index][4]
end
function M.collected(st,t)
    local count=0
    local album=require("hero_scrolls")
    for _,id in ipairs(M.cards(t)) do if album.huntCollected(st,id) then count=count+1 end end
    return count
end
function M.huntOpen(r,t)
    return r.cleared>=t.floor and r.submitted>=t.gifts
end
function M.questCount(st,row)
    if row.kind==194 then return st.gear.rift.submitted end
    local n=0
    for _,t in ipairs(cfg.hunts) do if M.collected(st,t)==#M.cards(t) then n=n+1 end end
    return n
end
local function roll(st,req,groups,costs,level,season,stream)
    return R.reward(st,st.sequence.reward+1,{day=req.day,mode="random",ids=groups,
        stream=stream,seed=st.random.gear,costs=costs,season=season,
        power={level=level,createdAt=req.now},accepts=function()return true end})
end
local function hunt(st,r,groups)
    local target=cfg.hunts[r.hunt]
    if r.encounters>=rule.bossLimit or not M.huntOpen(r,target) then return end
    local rng=random(st.random.hunt or st.random.gear)
    r.pity=r.pity or (rule.guarantee[1]+rng:nextInt(rule.guarantee[2]-rule.guarantee[1]+1))
    r.misses=r.misses+1
    if r.misses>=r.pity or rng:nextInt(10000)<rule.bossChance then
        r.encounters,r.misses,r.pity=r.encounters+1,0,nil
        groups[#groups+1]=target.group
    end
    st.random.hunt=rng.state
    if #groups>0 then return target end
end
local Auto=require("hero_rift_auto")
local function challenge(st,req,v,change,pets)
    local r=v.r
    local floor=assert(cfg.floors[req.floor],"当前无可挑战楼层")
    local replay=floor.id==v.base+floor.level and floor.level<=v.cleared
        and (v.normal or v.r.active or req.autoPlan and req.autoPlan.level==1 and v.age<=rule.durationDays)
    assert(replay or not v.reason,v.reason)
    assert(replay or req.floor==v.nextFloor.id,"当前楼层已变化")
    local count=req.count or 1
    local allowed=false
    for i=1,v.tiers do if count==rule.costs[i] then allowed=true end end
    assert(allowed,"当前倍率未解锁")
    assert(v.amount>=count,"钥匙不足")
    local costs,groups={},{}
    local gifts,ids={},{}
    assert(not (req.gifts and req.gift),"赐福重复")
    local amounts=req.gifts or (req.gift and {[tostring(req.gift)]=1}) or {}
    for key,n in pairs(amounts) do
        local id=tonumber(key)
        assert(id and tostring(id)==key and cfg.gifts[id] and math.tointeger(n) and n>0,"无效赐福")
        ids[#ids+1]=id
    end
    table.sort(ids)
    for _,id in ipairs(ids) do
        local gift,n=cfg.gifts[id],amounts[tostring(id)]
        assert(gift.season==floor.season and floor.level>=gift.level,"赐福尚未解锁")
        assert(#gifts+n<=count and R.balance(st,id)>=n,"赐福数量不符")
        costs[#costs+1]={itemId=id,count=n}
        for _=1,n do gifts[#gifts+1]=gift.group end
    end
    if v.normal then
        st.gear.riftAttempts=(st.gear.riftAttempts or 0)+1
        require("hero_arrival").record(st,"rift",1)
        require("hero_encounter").record(st,"rift",1,req.day)
    end
    local stream=v.normal and "riftNormal" or "riftSeason"
    local events={powers={},marks={},ticket=count}
    local active=r.active
    r.active=nil
    local actor=active and active.actor or st
    if active then
        pets=require("hero_rift_journey").pets(active.party)
        for k,n in pairs(active.gifts or {}) do assert(amounts[k]==n,"已保存的赐福有变化") end
        for k,n in pairs(req.gifts or {}) do assert(active.gifts and active.gifts[k]==n,"已保存的赐福有变化") end
        assert(req.play and active.floor==floor.id and active.count==count and active.gift==req.gift
            and active.actor.gear.rift.hunt==r.hunt,"请先处理未完成的挑战")
    end
    local seed=actor.random[stream] or actor.random.gear
    local plan={day=req.day,mode="rift",ids=floor.groups,stream=stream,seed=seed,costs=costs,
        season=floor.season,floor=floor,tickets=count,hunt=groups,gifts=gifts,
        accepts=function()return true end,power={level=floor.powerLevel,createdAt=req.now}}
    local function bag(path)
        plan.path=path
        return R.riftPreview(actor,plan)
    end
    local encounter
    local function meet()
        encounter=R.restore(st)
        local trial=encounter.gear.rift
        trial.cleared=math.max(trial.cleared,floor.level)
        return hunt(encounter,trial,groups)
    end
    local report
    events.kills,events.doors,events.souls,report=require("hero_rift_rooms").run(
        actor,floor,seed,req.progress,req.play,not v.normal and meet,bag,nil,active and not active.affixVersion,pets,
        active and not active.waveVersion,active and not active.bossVersion,active and not active.balanceVersion)
    -- 每日任务要求挑战一次，普通与蚀梦都在战斗结算时记一次，倍率不影响次数。
    require("hero_progress").event(st,{type=150,count=1})
    if not events.kills then return st,{failed=true,report=report} end
    costs[#costs+1]={itemId=v.ticket,count=count}
    if v.normal then r.normal=math.max(floor.level,r.normal)
    else
        r.cleared=math.max(r.cleared,floor.level)
        local trial=encounter.gear.rift
        r.encounters,r.misses,r.pity=trial.encounters,trial.misses,trial.pity
        st.random.hunt=encounter.random.hunt
    end
    plan.path=report.drops
    plan.checkAfterSalvage=req.autoPlan and req.autoPlan.decompose==1 and req.autoPlan.qualities~=0
    local ns,receipt=R.reward(st,st.sequence.reward+1,plan)
    if v.normal then require("hero_arrival").record(ns,"keys",count) end
    if ns.relic then require("hero_relic").credit(ns,6) end
    receipt.kills,receipt.souls,receipt.doors=#events.kills,events.souls,#events.doors
    receipt.riftLevel=floor.powerLevel
    receipt.report=report
    r=ns.gear.rift
    ns.gear.riftCleared=ns.gear.riftCleared or {}
    ns.gear.riftCleared["3001"],ns.gear.riftCleared["3002"]=r.normal,r.cleared
    if not v.normal then
        for _,item in ipairs(receipt.grants) do
            local id=item.itemId
            if item.kind=="power" then
                for _=1,item.count do table.insert(events.powers,require("hero_special").power(id).quality) end
            elseif cfg.marks[id] then
                for _=1,item.count do table.insert(events.marks,cfg.marks[id].quality) end
            elseif id==cfg.hunts[r.hunt].trophy then
                r.trophies=r.trophies+item.count
                receipt.hunted=r.hunt
            end
        end
        -- 只在赛季战斗完成且钥匙已成功扣除后累计，周任务和选奖不重复记账。
        r.keyPoints=math.min(box.maxPoints,(r.keyPoints or 0)+count*box.points)
        credit(r,events)
    end
    if plan.checkAfterSalvage then
        Auto.salvage(ns,receipt,req.autoPlan,change)
        require("hero_spirit").checkBag(ns)
    end
    receipt.floor=floor.level
    if floor.level>=72 then
        require("hero_scrolls").onClear(ns,req.day,v.normal and 3001 or 3002,floor.level,count,change,receipt)
    end
    receipt.season=floor.season
    return ns,receipt
end

local function vault(st,req,v)
    local w=v.week
    assert(w.index==req.week and not w.claimed,"宝阁进度已更新")
    local ready,total=M.ready(w)
    if req.op=="open" then
        assert(not w.opened and #ready>0 and (w~=v.r.current or #ready==total),"本周需全部完成，或等周一结算")
        local seed=st.random.vault or st.random.gear
        for _,i in ipairs(ready) do
            local cell=w.cells[i]
            cell.seed=seed
            local list
            list,seed=Drops.randomized({M.slot(w,i).group},st.actor.profession,seed,rule.id)
            cell.reward=assert(list[1],"宝阁奖励为空").itemId
        end
        st.random.vault=seed
        w.opened=1
        return st,{opened=true}
    end
    local n=math.min(#ready,w.extra and 2 or 1)
    assert(w.opened and n>0 and has(ready,req.slot),"请选择已解锁奖励")
    if n==2 then
        assert(req.second~=req.slot and has(ready,req.second),"请选择两项不同奖励")
        w.second=req.second
    else assert(not req.second,"本次只能领取一项奖励") end
    w.claimed=req.slot
    if w~=v.r.current then table.remove(v.r.pending,1) end
    -- 每格分别锁定等级和种子。外层 gear 事务只提交一次。
    local result={grants={},powerIds={}}
    for _,i in ipairs({req.slot,req.second}) do
        local c=w.cells[i]
        st.random.vaultClaim=c.seed
        local receipt
        st,receipt=roll(st,req,{M.slot(w,i).group},{},c.level,rule.id,"vaultClaim")
        assert(receipt.grants[1].itemId==c.reward,"宝阁奖励配置变化")
        for _,g in ipairs(receipt.grants) do
            if g.kind=="power" then g.level=c.level;result.riftLevel=c.level end
            result.grants[#result.grants+1]=g
        end
        for _,uid in ipairs(receipt.powerIds or {}) do result.powerIds[#result.powerIds+1]=uid end
    end
    if #result.powerIds>0 then require("hero_spirit").checkBag(st) end
    return st,result
end

M.autoRemaining=Auto.remaining

function M.apply(st,req,change,pets)
    if not M.unlocked(st) then error(M.lockHint(st),0) end
    local v=M.view(st,req.day,req.normal,req.now)
    local r=v.r
    local op=req.op
    if op=="abandon" then r.active=nil;return st,{} end
    if op=="challenge" then
        local floor=cfg.floors[req.floor]
        if v.seasonHint and floor and floor.season==1 then
            assert(r.active and r.active.floor==req.floor and req.play and not req.autoPlan,v.seasonHint)
        end
        if req.autoPlan then
            local expected,msg=Auto.prepare(st,v,req.autoPlan,req.now)
            assert(expected,msg)
            assert(expected.floor==req.floor and expected.count==req.count,"自动挑战设置已变化")
        end
        return challenge(st,req,v,change,pets)
    end
    assert(not r.active,"请先完成或放弃本局")
    if op=="riftShop" or op=="ancientGift" then
        return st,require("hero_forge").shop(st,req,change)
    end
    if op=="autoPlan" then
        if req.normal==false then assert(not v.seasonHint,v.seasonHint) end
        return Auto.save(st,v,req)
    end
    if op~="ticket" and op~="unlockAuto" then assert(not v.seasonHint,v.seasonHint) end
    if op=="keyBox" then
        assert(v.age<=rule.durationDays,"本期秘境已结束")
        assert(req.serial==(r.keyClaims or 0),"宝箱状态已更新，请重新选择")
        assert(M.boxCandidate(req.item),"请选择本期可兑换的器灵")
        assert((r.keyPoints or 0)>=box.exchangeFee,"魔钥宝箱充能不足")
        local receipt=R.grantKeySpirit(st,req.item,M.boxLevel(r),req.now)
        r.keyPoints=r.keyPoints-box.exchangeFee
        r.keyClaims=(r.keyClaims or 0)+1
        return st,receipt
    end
    if op=="unlockVault" then
        local w=v.week
        assert(req.videoCompleted==true,"请先完整观看广告")
        assert(v.age<=rule.durationDays and w==r.current and w.index==req.week,"本周宝阁已更新，请重新打开")
        local i=req.slot
        assert(type(i)=="number" and w.cells[i] and M.slot(w,i).paid~=0,"请选择额外任务")
        assert(not w.opened and not w.claimed and not M.vaultUnlocked(w,i),"该任务已解锁或已结算")
        w.cells[i].adUnlocked=1
        credit(r,{})
        return st,{vaultWeek=w.index,vaultSlot=i}
    end
    if op=="unlockAuto" then
        assert(req.videoCompleted==true,"请先完整观看广告")
        assert(M.autoRemaining(r,req.now)==0,"自动挑战已激活")
        r.autoUntil=req.now+rule.autoHours*3600000
        return st,{autoUntil=r.autoUntil}
    end
    if op=="ticket" then
        assert(req.videoCompleted==true,"请先完整观看广告")
        assert(v.normal or v.age<=rule.durationDays,"本期秘境已结束")
        assert(v.extra>0 and req.used==r.extra and req.adDay==r.day and req.ticket==v.ticket,"今日免费钥匙已领完或状态已变化")
        change(st,v.ticket,v.adAmount)
        r.extra=r.extra+1
        return st,{grants={{itemId=v.ticket,count=v.adAmount}}}
    end
    if Marks.isOp(op) then
        local state,result=Marks.apply(st,req,change)
        if Marks.changesStats(op) and st.skills then st.sequence.skills=(st.sequence.skills or 0)+1 end
        return state,result
    end
    if op=="open" or op=="claim" then
        return vault(st,req,v)
    elseif op=="hunt" then
        local h=assert(cfg.hunts[req.target],"猎物不存在")
        assert(M.huntOpen(r,h),"猎物尚未解锁")
        r.hunt=h.id
        return st,{}
    elseif op=="exchange" then
        local h=assert(cfg.hunts[req.target],"请选择战利品")
        assert(req.key==rule.silver or req.key==rule.gold,"请选择金钥或银钥")
        assert(R.balance(st,h.trophy)>0 and R.balance(st,req.key)>0,"战利品或钥匙不足")
        r.submitted=r.submitted+1
        return roll(st,req,{req.key==rule.gold and h.goldPool or h.silverPool},
            {{itemId=h.trophy,count=1},{itemId=req.key,count=1}},1,rule.id,"trophy")
    elseif op=="quest" then
        local q=assert(cfg.quests[req.id],"绘章任务不存在")
        assert(not r.claims[tostring(q.id)] and M.questCount(st,q)>=q.target,"尚不能领取")
        r.claims[tostring(q.id)]=1
        return roll(st,req,{q.group},{},1,rule.id,"huntQuest")
    end
    error("未知秘境操作")
end
return M
