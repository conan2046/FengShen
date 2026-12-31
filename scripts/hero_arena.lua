-- 本地隔离服务。外部提供独立账本、服务器日历和持久化回调，禁止在客户端直接写正式榜。
local cfg=require("hero_arena_config")
local rule=cfg.rule
local Bots=require("hero_arena_bots")
local Duel=require("hero_arena_duel")
local Tasks=require("hero_main_task")
local R=require("hero_resources")
local Random=require("hero_random")
local Drops=require("hero_drops")
local Period=require("hero_arena_period")
local Gear=require("hero_gear")
local Skill=require("hero_skill")
local titles=require("hero_realm_config").titles
local M={rule=rule}
local function copy(t)
    if type(t)~="table" then return t end
    local result={}
    for k,v in pairs(t) do result[k]=copy(v) end
    return result
end
function M.unlocked(st)
    return Tasks.claimed(st,rule.unlockTask)
end
function M.quick(st,days)
    return days~=nil and days>=rule.quickDays and Tasks.claimed(st,rule.quickTask)
end
local function attempts(st,cal,record)
    return record.triple and M.quick(st,cal.days) and rule.multiple or 1
end
local function winBonus(st,count,stream)
    local chance=require("hero_library").privilege(st,16)
    if chance<=0 then return end
    local extra=0
    for _=1,count do
        if stream:nextInt(10000)<chance then extra=extra+1 end
    end
    return {itemId=108,count=extra}
end
local function rewardGroups(id,count)
    local ids={}
    for i=1,count do ids[i]=id end
    return ids
end
-- 旧档只能从尚未滚出战报的主动胜场恢复。此后按对手编号独立保留，不随换榜或刷新清零。
local function recoverWins(logs)
    local wins,seen={},{}
    for _,row in ipairs(logs) do
        if row.id and not seen[row.id] and row.uid and row.defending==false and row.won then
            seen[row.id]=true
            wins[row.uid]=(wins[row.uid] or 0)+(row.count or 1)
        end
    end
    return wins
end
function M.lockHint(st) return Tasks.stageHint(st,rule.unlockTask) end
function M.menu(st,record,day)
    if not M.unlocked(st) then return {locked=true,label=select(2,M.lockHint(st))} end
    local n=R.balance(st,rule.ticket)
    return {label="挑战虎符 "..n,empty=n==0,
        red=n>=rule.limit or Period.hasReward(record,day and Period.clock{day=day})}
end

-- 只保留公开防守快照，不持有来源角色存档。
-- 只存对外展示的当前阵位。字典键避免稀疏数组在保存后错位。
local function publicSlots(st,battle)
    local slots={pets={},spirits={},mount={},marks={}}
    local team=battle.panel.formation
    for k,v in pairs(team and team.slots or {}) do
        local growth=st.companions and st.companions.growth
        local g=growth and growth[v.uid]
        local species=require("hero_pet_roster").byId[v.species]
        slots.pets[tostring(k)]={id=species.item,level=v.level,star=g and g.star or 0}
    end
    if st.powers then
        local spirit=require("hero_spirit")
        for k,v in pairs(spirit.index(st)) do
            slots.spirits[tostring(k)]={id=v.id,level=v.level,forge=v.forge and v.forge.level,
                enhance=spirit.level(st,k)}
        end
    end
    if st.gear.mount then
        local v=require("hero_mount").view(st)
        if v.riding>0 then
            slots.mount["1"]={id=v.riding,level=v.level,star=v.stars[v.riding] or 0}
        end
        for k,item in pairs(v.slots) do slots.mount[tostring(k+1)]={id=item.id,star=item.star} end
    end
    local r=st.gear.rift
    if r and r.markSlots then
        for k,uid in pairs(r.markSlots) do
            local item=require("hero_rift_marks").find(r,uid)
            if item then slots.marks[tostring(tonumber(k)+1)]={id=item.id,level=item.level} end
        end
    end
    return slots
end
function M.defense(st,version,pets)
    local battle=Duel.capture(st,pets)
    local loadout={level=st.actor.level,gear={},active={},passive={},slots=publicSlots(st,battle)}
    local wing=require("hero_wing").view(st)
    if wing then loadout.wing={wear=wing.wear,stage=wing.row.stage,level=wing.row.level} end
    for slot,item in pairs(st.gear.worn) do
        loadout.gear[slot]={configId=item.configId,level=item.level,quality=Gear.item(item.configId).quality}
    end
    for i=1,5 do
        local s=Skill.cfg.active[(i-1)*3+1]
        loadout.active[i]=battle.bar[i] or (st.actor.level>=s.level and 0 or -1)
    end
    for i=1,4 do
        local id=st.skills and st.skills.passive and st.skills.passive[tostring(i)]
        loadout.passive[i]=id or (Skill.slot(st,i) and 0 or -1)
    end
    local frame=st.gear.profile and tonumber(st.gear.profile.frame)
    return {version=version,battle=Duel.pack(battle),title=st.actor.title,power=battle.power,loadout=loadout,
        frame=frame and frame>0 and frame or nil}
end
-- 只比较公开配装和战斗数据。消耗虎符或查看资料不应让在途回执失效。
local function same(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not same(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function currentDefense(st,previous,pets)
    local d=M.defense(st,previous and previous.version or 1,pets)
    if previous and not same(d,previous) then d.version=d.version+1 end
    return d
end
local function ranked(opt,record,defense)
    local rows={{uid=opt.uid,score=record.score,name=opt.name,face=opt.face,
        title=titles[defense.title],power=defense.power,frame=defense.frame}}
    for _,row in ipairs(opt.opponents or {}) do rows[#rows+1]=row end
    return Bots.board(rows)
end
local function profile(row,full)
    if not row.bot then
        return {uid=row.uid,score=row.score,name=row.name,face="012",title=row.title,power=row.power,level=row.level,
            frame=row.defense and row.defense.frame or row.frame}
    end
    local v=Bots.profile(row.bot)
    v.level=cfg.bots[row.bot].level
    if full then v.power=Duel.capture(Bots.build(row.bot)).power end
    return v
end

-- persist(next,expectedRevision) 需原子保存包含 resources 和 record 的整份候选值。
function M.localSession(opt)
    assert(type(opt.persist)=="function" and type(opt.uid)=="string" and type(opt.calendar)=="function")
    local st,record=opt.resources,opt.record
    if not M.unlocked(st) then return nil,(M.lockHint(st)) end
    if not record then
        record={owner=opt.uid,revision=0,seed=assert(opt.seed),score=rule.baseScore,losses=0,
            list=Bots.nearest(rule.baseScore),logs={},triple=false}
    end
    assert(record.owner==opt.uid and #record.list==5 and record.score>=0,"擂台档案与角色不匹配")
    local legacyWins=not record.rivalWins and recoverWins(record.logs)
    local function victories(uid)
        return (record.rivalWins or legacyWins)[uid] or 0
    end
    local function maySweep(uid)
        return victories(uid)>=rule.sweepWins and Tasks.claimed(st,rule.sweepTask)
    end
    local rows,index
    local defense=record.defense
    local function sync()
        if opt.currentResources then st=opt.currentResources() end
        local fresh=currentDefense(st,defense,opt.pets and opt.pets())
        local changed=not defense or fresh.version~=defense.version
        defense=fresh
        local cal=opt.calendar(st)
        local clock=Period.clock(cal)
        if not record.periods or record.periods.daily.key~=clock.day then
            local nextRecord=copy(record)
            Period.advance(nextRecord,clock)
            record=nextRecord
            changed=true
        end
        if not rows or changed then rows,index=ranked(opt,record,defense) end
        return cal,clock
    end
    sync()
    local api={}
    function api.view()
        local cal,clock=sync()
        local quick=M.quick(st,cal.days)
        local count=attempts(st,cal,record)
        local rank=index[opt.uid]
        local tickets=R.balance(st,rule.ticket)
        local v={rank=rank,score=record.score,revision=record.revision,tickets=tickets,
            challengeReady=tickets>0 and not cal.closed,
            cap=rule.limit+(cal.extraLimit or 0),cash=R.balance(st,rule.refreshItem),quick=quick,
            triple=quick and record.triple,top={},rivals={},power=defense.power,
            day=clock.date,unread=record.unread,hasReward=Period.hasReward(record),
            title=titles[st.actor.title],
            count=count,sweepOpen=Tasks.claimed(st,rule.sweepTask),
            wins=Drops.fixed(rewardGroups(Bots.band(rank).win,count),st.actor.profession)}
        for i=1,math.min(6,#rows) do v.top[i]=profile(rows[i]) end
        for i,ref in ipairs(record.list) do
            local row=rows[index[ref.uid]]
            if row then
                local p=profile(row,true)
                p.slot=ref.slot
                p.victories,p.canSweep=victories(row.uid),maySweep(row.uid)
                v.rivals[#v.rivals+1]=p
            end
        end
        table.sort(v.rivals,function(a,b)
            return a.score<b.score or a.score==b.score and a.slot<b.slot
        end)
        return v
    end
    local function revengeState(log,clock)
        if log.revenge then return "已复仇" end
        if not log.defending or log.won or log.skipped then return end
        if log.week~=clock.week then return "已过期" end
        return "复仇"
    end
    function api.logs()
        local _,clock=sync()
        local list=copy(record.logs)
        for _,v in ipairs(list) do
            v.opponent=v.opponent or (index[v.uid] and profile(rows[index[v.uid]])) or {name="未知对手"}
            v.action=revengeState(v,clock)
        end
        return list
    end
    function api.defense()
        sync()
        local d=copy(defense)
        d.face,d.name,d.self=opt.face,opt.name,true
        return d
    end
    function api.profile(uid)
        if uid==opt.uid then return api.defense() end
        sync()
        local row=rows[index[uid]]
        if not row then return nil,"对手资料已变化" end
        local d=row.bot and M.defense(Bots.build(row.bot),1) or copy(row.defense)
        if not d or not d.loadout then return nil,"防守资料尚未同步" end
        local header=profile(row)
        d.face,d.name,d.bot,d.frame=header.face,header.name,header.bot,header.frame
        return d
    end
    function api.ranking(start,count)
        sync()
        start,count=start or 0,count or 100
        assert(start>=0 and count>=0 and math.tointeger(start) and math.tointeger(count))
        local list={}
        for i=start+1,math.min(start+count,100,#rows) do list[#list+1]=profile(rows[i]) end
        return list,math.min(100,#rows)
    end
    function api.rewards(weekly)
        local _,clock=sync()
        return Period.preview(st,record,clock,weekly)
    end
    function api.clock(weekly)
        local clock=Period.clock(opt.calendar(st))
        return Period.countdown(clock,weekly),clock.date
    end

    local function transact(req,incoming)
        local cal,clock=sync()
        if req.revision~=record.revision then return nil,"名单已更新，请重新选择" end
        if req.day and req.day~=clock.date then return nil,"日期已更新，请重新选择" end
        local draft,resources=copy(record),st
        if not draft.rivalWins then draft.rivalWins=copy(legacyWins) end
        local result={}
        local rank=index[opt.uid]
        local stream=Random(draft.seed)
        local function log(target,slot,won,defending,skipped,count)
            table.insert(draft.logs,1,{id=record.revision+1,uid=target.uid,day=cal.day,
                seconds=clock.seconds,week=clock.week,opponent=profile(target,true),
                won=won,delta=draft.score-record.score,score=draft.score,slot=slot,
                defending=defending,skipped=skipped,count=count})
            if #draft.logs>rule.logLimit then table.remove(draft.logs) end
        end
        if incoming then
            -- 防守分差由可信宿主回执提供。仅接收当前防守版本的有序记录。
            local target=rows[index[incoming.uid]]
            if incoming.version~=defense.version or incoming.day~=clock.date
                or incoming.serial~=(draft.serial or 0)+1 or not target or target.uid==opt.uid
                or not Bots.band(rank).slots[incoming.slot] or type(incoming.won)~="boolean"
                or type(incoming.delta)~="number" or not math.tointeger(incoming.delta)
                or incoming.delta>9007199254740991-draft.score then return nil,"防守回执无效或已处理" end
            draft.serial=incoming.serial
            draft.score=math.max(0,draft.score+incoming.delta)
            draft.unread=true
            log(target,incoming.slot,incoming.won,true,incoming.skipped)
        elseif req.op=="read" then
            if not draft.unread then return result end
            draft.unread=false
        elseif req.op=="claim" then
            resources,result=Period.claim(st,draft,clock)
            if not resources then return nil,result end
        elseif req.op=="toggle" then
            if not M.quick(st,cal.days) then return nil,"三倍挑战尚未开放" end
            draft.triple=not draft.triple
        elseif req.op=="refresh" then
            local cash=R.balance(st,rule.refreshItem)
            if cash<rule.refreshCost then return nil,"灵晶不足" end
            -- 单独保存付费名单和刷新序号，战斗次数不改变下一次匹配的随机流。
            draft.rivalSeed=(draft.rivalSeed or 0)%0xffffffff+1
            draft.list=Bots.search(rows,rank,cal.week,draft.losses,Random(draft.rivalSeed))
            resources=R.restore(st)
            resources.items[tostring(rule.refreshItem)]=cash-rule.refreshCost
        elseif req.op=="fight" or req.op=="revenge" or req.op=="sweep" then
            if cal.closed then return nil,"擂台结算中，暂不可挑战" end
            local ref
            local revenge=req.op=="revenge"
            if revenge then
                for _,v in ipairs(draft.logs) do if v.id==req.logId then ref=v;break end end
                if not ref or revengeState(ref,clock)~="复仇" then return nil,"该战报不可复仇" end
                ref.revenge=true
            else
                for _,candidate in ipairs(record.list) do
                    if candidate.uid==req.uid then ref=candidate end
                end
            end
            local target=ref and rows[index[ref.uid]]
            if not target or ref.uid==opt.uid then return nil,"对手已变化，请刷新" end
            local sweep=req.op=="sweep"
            if sweep and not maySweep(target.uid) then return nil,"尚未达到扫荡条件" end
            local count=revenge and 1 or attempts(st,cal,record)
            if req.count and req.count~=count then return nil,"挑战消耗已变化，请重新选择" end
            if R.balance(st,rule.ticket)<count then return nil,"挑战虎符不足" end
            local opponent=target.bot and Duel.capture(Bots.build(target.bot))
                or target.defense and target.defense.battle or target.battle
            if not opponent then return nil,"防守阵容不可用，请刷新" end
            local seed=stream:nextInt(0xffffffff)+1
            local start=st
            -- 扫荡只省去演出，种子、敌方构筑、战斗事件和判胜均与手动挑战一致。
            local step=not sweep and req.play and Duel.field(st,seed,profile(target),req.play)
            local battle=Duel.run(defense.battle,opponent,seed,step)
            if step then
                step(battle.elapsed)
                local now=opt.calendar(st)
                if req.cancelled or now.closed or Period.clock(now).date~=clock.date
                    or start~=st or opt.currentResources and opt.currentResources()~=start
                    or opt.pets and currentDefense(st,defense,opt.pets()).version~=defense.version then
                    return nil,"对战资料已变更，请重新挑战"
                end
            end
            local band=Bots.band(rank)
            local score=band.slots[ref.slot]
            draft.score=math.max(0,record.score+count*(battle.won and score.gain or -score.loss))
            draft.losses=battle.won and 0 or record.losses+count
            resources,result=R.reward(st,st.sequence.reward+1,{day=cal.day,mode="fixed",
                bonusItem=battle.won and winBonus(st,count,stream) or nil,
                ids=rewardGroups(battle.won and band.win or band.lose,count),costs={{itemId=rule.ticket,count=count}},
                accepts=function(id) return id==rule.refreshItem or id==108 end})
            Tasks.record(resources.gear,27,count)
            resources.gear.arenaChallenges=(resources.gear.arenaChallenges or 0)+count
            require("hero_seven").record(resources,"arena",count)
            require("hero_arrival").record(resources,"arena",count)
            -- 主动挑战和复仇共用结算草稿，随奖励和战报一起保存。守擂不计。
            if battle.won then
                resources.gear.arenaWins=(resources.gear.arenaWins or 0)+count
                draft.rivalWins[target.uid]=victories(target.uid)+count
            end
            if resources.relic then require("hero_relic").credit(resources,8,count) end
            result.count,result.skipped=count,sweep
            result.battle=battle
            result.delta=draft.score-record.score
            draft.participated=true
            log(target,ref.slot,battle.won,false,sweep,count)
            draft.seed=stream.state
            if not draft.rivalSeed then draft.list=Bots.nearest(draft.score) end
        else return nil,"无效擂台操作" end
        draft.revision=record.revision+1
        draft.saved,draft.savedAt=nil,nil
        draft.defense=resources==st and defense or currentDefense(resources,defense,opt.pets and opt.pets())
        local newRows,newIndex=rows,index
        if result.battle or incoming then newRows,newIndex=ranked(opt,draft,draft.defense) end
        if result.battle or incoming then Period.finish(draft,newIndex[opt.uid],clock) end
        if not opt.persist({resources=resources,record=draft},record.revision) then
            return nil,"擂台保存失败，本次操作未生效"
        end
        st,record,rows,index,defense=resources,draft,newRows,newIndex,draft.defense
        return result
    end
    local busy=false
    local function execute(req,incoming)
        if busy then return nil,"操作处理中" end
        busy=req
        local ok,result,reason=pcall(transact,req,incoming)
        if busy==req then busy=false end
        if not ok then error(result) end
        return result,reason
    end
    function api.execute(req) return execute(req) end
    function api.cancelFight(req)
        if busy==req and req.play then req.cancelled=true;busy=false end
    end
    function api.receiveDefense(receipt)
        if type(receipt)~="table" then return nil,"缺少防守回执" end
        return execute({revision=record.revision},receipt)
    end
    return api
end

-- 使用主线同一时钟和东八区日界。按本周周四的年内序号计算守擂池周次。
local function calendar(st)
    local at=require("hero_gear_battle").now()//1000+28800
    local thursday=at+(3-(at//86400+3)%7)*86400
    local today=os.date("!%Y-%m-%d",at)
    local first=st.activity and tonumber(st.activity.start)
    return {day=today,seconds=at%86400,days=first and require("hero_weekly").dayIndex(today)-first+1,
        week=(tonumber(os.date("!%j",thursday))-1)//7+1}
end

-- 单人主档宿主。账本随角色存取，永不把本地分数上报为跨玩家榜单。
function M.mainSession(gd,name)
    local save=require("hero_resource_save")
    local main=gd.main
    local st=save.read(main)
    if not M.unlocked(st) then return nil,(M.lockHint(st)) end
    local section,record=main.heroResources,main.heroArena
    local function currentResources()
        -- 配装事务整体替换资源段；仅跟随同一角色、同一擂台账本的更新。
        local live=main.heroResources
        if gd.main==main and main.heroArena==record and live~=section then
            local latest=assert(save.read(main))
            -- 挑战和复仇在演出结束时核对开战对象。仅计时写入不改变对战资料。
            if save.onlyOnlineTime(section,live) then
                save.syncOnlineTime(st,latest)
            else
                st=latest
            end
            section=live
        end
        return st
    end
    local function persist(nextState,expected)
        if gd.main~=main or main.heroResources~=section or main.heroArena~=record
            or (record and record.revision or 0)~=expected then return false end
        -- 首次写入也可能只是守擂，先把旧档胜场固化，避免新战报挤掉旧记录。
        local imported=section.gear.arenaWins==nil and st.gear.arenaWins~=nil
            or section.gear.arenaChallenges==nil and st.gear.arenaChallenges~=nil
        local nextSection=section
        if nextState.resources~=st or imported then
            nextSection=save.stage(main,nextState.resources).heroResources
        end
        local savedAt,last=main.saveUpdatedAt,main.lastActivityAt
        main.heroResources,main.heroArena=nextSection,nextState.record
        local ok,written=pcall(gd.SaveNow)
        if not ok or not written then
            main.heroResources,main.heroArena=section,record
            main.saveUpdatedAt,main.lastActivityAt=savedAt,last
            return false
        end
        section,record,st=nextSection,nextState.record,nextState.resources
        return true
    end
    return M.localSession{uid="main",face="012",name=name or "新手封神助手",seed=st.random.gear,
        resources=st,record=record,calendar=calendar,persist=persist,currentResources=currentResources,
        pets=function()return main.pets end}
end
return M
