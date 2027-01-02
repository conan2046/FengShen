-- 即时主线共用的装备与房间结算。试炼、模拟战斗不进入这里。
local GD=require("gamedata")
local save=require("hero_resource_save")
local gear=require("hero_gear")
local campaign=require("hero_campaign")
local auto=require("hero_auto")
local M={}
local lastSection,lastPanel,epoch,lastPets,lastFormation,lastEquipped
local context,previews
local function nowMs()
    local now=math.floor(time:GetElapsedTime()*1000)
    epoch=epoch or os.time()*1000-now
    return epoch+now
end
local function clock()
    local at=nowMs()
    return at,os.date("!%Y-%m-%d",at//1000+28800)
end

-- 新号与缺少装备段的历史档共用同一份职业配置。已有物品和交易序号原样保留。
function M.fresh(job,role,existing)
    local seed=2166136261
    for _,code in utf8.codes(tostring(role)) do
        if code>0xffff then
            code=code-0x10000
            seed=((seed~(0xd800+(code>>10)))*16777619)&0xffffffff
            code=0xdc00+(code&0x3ff)
        end
        seed=((seed~code)*16777619)&0xffffffff
    end
    local _,day=clock()
    local R=require("hero_resources")
    local state=existing and save.read(existing) or R.fromProfession(job,day)
    if not state.actor then
        -- 早期资源段只有物品，没有角色。只补角色，不再发放初始物品。
        state.actor=require("hero_origin").create(job)
        state.version=2
    end
    assert(state.actor.profession==job,"主线职业不匹配")
    state=R.gear(state,1,{action="init",seed=seed==0 and 1 or seed})
    return save.stage({},state).heroResources
end

function M.active(run)
    return GD.session and GD.session.mode=="main" and GD.session.run==run and run and run.mode=="main"
        and GD.main and GD.main.heroResources and GD.main.heroResources.gear~=nil
end

local function cached(section,pets)
    return lastSection==section and lastPets==pets
        and (not pets or lastFormation==pets.formation and lastEquipped==pets.equipped)
end

-- 只复用对应快照的面板，成功穿戴时才切换到已算出的候选属性。
local function retainPanel(previous,equippedPanel)
    local current=GD.main.heroResources
    if cached(previous,GD.main.pets) and previous.actor.level==current.actor.level
        and previous.actor.title==current.actor.title and previous.gear.world==current.gear.world then
        lastSection=current
        if equippedPanel then lastPanel=equippedPanel end
    end
end

function M.basePanel(core)
    if core and core.run and core.run.riftPanel then return core.run.riftPanel end
    local section=GD.main.heroResources
    local pets=GD.main.pets
    if not cached(section,pets) then
        local inputs={}
        lastPanel=gear.panel(save.read(GD.main),nil,nil,nil,pets,nil,inputs)
        context,previews=inputs,nil
        lastPets,lastFormation,lastEquipped=pets,pets and pets.formation,pets and pets.equipped
        lastSection=section
    end
    return lastPanel
end

function M.panel(core)
    local base=M.basePanel(core)
    local h=core and core.heroGear and core.heroGear.horse
    if h and h.base==base then base=h.panel end
    if core and core.riftGuard then base=require("hero_rift_guard").panel(core,base) end
    if core and core.arena and core.opponent then
        return require("hero_skill_battle").affected(core.player,core.opponent,base)
    end
    return base
end

function M.now()
    return nowMs()
end

function M.day()
    local _,day=clock()
    return day
end

function M.change(req)
    req.now,req.day=clock()
    return GD.ChangeHeroResources("gear",tonumber(GD.main.heroResources.sequence.gear)+1,req)
end

-- 与弹窗和动画解耦，自动和手动穿戴都在持久化成功后同步战斗。
function M.equipmentChanged(core,action)
    if action=="dismantle" or not (core and core.player) then return end
    core.evolvedSkills={}
    core:applyPassives()
end

local function prepareCandidate(worn,item)
    local panel=gear.previewPanel(context,lastPanel,worn,item)
    return {panel=panel,power=require("hero_power").calculate(panel)}
end

-- 一帧只准备当前批次的一件，不推进随机数、队列、计时或穿戴。
function M.prepareDrop(pendingId)
    local st=GD.main
    local section=st and st.heroResources
    local g=section and section.gear
    if not (g and g.pending and g.pending[1] and auto.enabled(g) and cached(section,st.pets)) then return false end
    local i=1
    local id=pendingId and pendingId(i)
    if not pendingId then id=tonumber(g.pending[1].id) end
    if not id then return false end
    if not previews or previews.first~=id then previews={first=id} end
    while id and previews[id]~=nil do
        i=i+1
        id=pendingId and pendingId(i)
    end
    if not id then return false end
    for _,item in ipairs(g.pending) do
        if tonumber(item.id)==id then
            -- 预计算失败不重试占帧，交给正式事务校验。
            local ok,result=pcall(prepareCandidate,g.worn,item)
            previews[id]=ok and result or false
            return true
        end
    end
    return false
end

local function candidate(draft,item)
    local ready=previews and previews[item.id]
    if ready then return ready.panel,ready.power end
    if ready==false then return nil end
    -- 刚清波就要结算，不能为了预计算推迟被动生效。
    local ok,panel=pcall(gear.previewPanel,context,lastPanel,draft.gear.worn,item)
    if ok then return panel end
    -- 返回 nil 时由 gear.compare 走完整面板路径。
end

function M.resolveDrops(ids,core)
    local previous=GD.main.heroResources
    local before=cached(previous,GD.main.pets) and require("hero_power").calculate(lastPanel) or nil
    local now,day=clock()
    local ok,result=GD.CommitHeroDrops(ids,now,day,before,before and candidate or nil)
    if ok then
        previews=nil
        retainPanel(previous,result.equippedPanel)
        result.equippedPanel=nil
        if result.equipped then M.equipmentChanged(core,result.equipped) end
    end
    return ok,result
end

local function publish(core,result,monster)
    if result.items then
        for _,item in ipairs(result.items) do
            local spec=gear.item(item.configId)
            item.slot,item.quality=spec.slot,spec.quality
        end
    end
    core:emit("onEquipmentDrop",result,monster)
end

-- 失败时保留本帧输入，下一次 Update 先处理失败批次，不推进到下一层。
function M.flush(core,flights)
    local session=core.heroGear
    if not session then return true end
    if not M.active(core.run) or session.main~=GD.main then return false end
    local queue=session.queue
    if #queue==0 then return true end
    -- 一剑连续命中可能横跨数帧，等同路穿透结束再一次结算经验、逐怪抽装。
    -- 后续施法、切房、死亡和显式存档冲刷不延迟，失败仍重试原请求。
    local line=session.pendingLine
    if line and flights and #queue==1 and core.state~="dead" and core.player.hp>0 then
        for _,p in ipairs(flights) do
            if p==line then
                for _,m in ipairs(core.monsters) do
                    if m.alive and m.rt.crowdRow==line.row and not line.hitTargets[m] then return true end
                end
            end
        end
    end
    session.pendingLine=nil
    for _,req in ipairs(queue) do
        -- 重试保留原来的结算时点，跨日、升级倒计时和施法冷却不随重试漂移。
        if not req.now then
            req.now,req.day=clock()
            if req.action=="kill" then req.delegate=GD.main.equipmentState.autoDelegate end
        end
    end
    local previous=GD.main.heroResources
    local ok,receipts=GD.CommitCombatResources(queue,session.run)
    if not ok then
        if not session.failed then publish(core,{error=receipts}) end
        session.failed=true
        return false
    end
    -- 先提交整批再发通知，避免回调重入时重放已扣费或已发奖的请求。
    session.queue,session.failed={},nil
    local keep=true
    for i,req in ipairs(queue) do
        local result=receipts[i]
        if req.action~="cast" and req.action~="kill" and req.action~="room" and req.action~="start" then keep=false end
        if req.action=="start" then session.run=result.run end
        if req.action=="boss" then session.settled=true end
    end
    if keep then retainPanel(previous) end
    for i,req in ipairs(queue) do
        local result=receipts[i]
        if result.autoDismantled or result.items and #result.items>0 or result.grants and #result.grants>0 then
            publish(core,result,req.source)
        end
    end
    return true
end

-- 只在同一主线会话中累计。退游、换关、关闭自动或在卡点取得击杀后不再回刷。
function M.onDefeat(core)
    if not M.active(core.run) then return end
    local h=core.heroGear
    local g=GD.main.heroResources.gear
    local prev=GD.session.stalledRoom
    GD.session.stalledRoom=nil
    if h.plan.bossRoom or h.farming or not auto.enabled(g) or h.killWave==core.wave
        or core.wave<1 or core.run.layer~=tonumber(g.cleared)+1 then return end
    local stage=core.run.layer
    local wave=h.recovery or core.wave
    if not prev or prev.main~=GD.main or prev.stage~=stage or prev.wave~=wave then
        prev={main=GD.main,stage=stage,wave=wave,failures=0}
    end
    prev.failures=prev.failures+1
    if prev.failures>=3 then
        -- 先打上一波。卡在第一波或回刷仍无击杀时，退到上一关第一波。
        if h.recovery or wave==1 then
            if core.layer<=1 then return end
            prev.back=core.layer-1
        end
        prev.pending=true
    end
    GD.session.stalledRoom=prev
    return prev.pending
end

-- 超时优先补输出，倒下优先保命。只提示当前等级可装且未装的招式。
local function bossSkillTip(st,active,timeout)
    local skills=require("hero_skill").byId
    local level=tonumber(st.actor.level)
    local function available(id)
        local skill=skills[id]
        if skill and level>=skill.level and tonumber(active[tostring(skill.slot)])~=id then
            return skill.name
        end
    end
    local ultimate=not tonumber(active["5"]) and available(1150)
    if ultimate then return "去神通装上"..ultimate end
    if timeout then
        -- 截脉式与振军令一起换上可能失去护盾和回天剑舞，避免连续推荐这套组合。
        local skill=tonumber(active["2"])~=1060 and tonumber(active["4"])~=1110
            and (available(1110) or available(1060))
        return skill and "可试"..skill.."增伤" or "调整神通提升输出"
    end
    if tonumber(active["2"])==1060 and tonumber(active["4"])==1110 then
        return "可试回天剑舞和玄罡罩"
    end
    local shield=available(1090)
    if shield then return "可试"..shield.."护身" end
end

function M.defeatTip(core,st)
    local h,g=core.heroGear,st.gear
    if h.willRecover then return "本波未击杀敌人，先回刷一波再挑战" end
    local active=st.skills and st.skills.active or {}
    local missing=tonumber(st.actor.level)>=require("hero_skill_config").level
        and (not tonumber(active["1"]) or not tonumber(active["2"]))
    if not h.plan.bossRoom then
        if h.killWave~=core.wave then
            if missing then return "本波未击杀敌人，去神通补齐招式" end
            return core.layer>1 and "本波未击杀敌人，可回前一关刷装备" or "本波未击杀敌人，穿上新装备再试"
        end
        return
    end
    local boss=core.monsters and core.monsters[1]
    local left=boss and boss.maxHp>0 and math.ceil(100*math.max(0,boss.hp)/boss.maxHp)
    local timeout=h.combatRoom and h.combatRoom.timedOut
    local reason=timeout and "挑战超时" or left and "首领剩余"..left.."%血量" or "首领挑战失败"
    local tip=missing and "去神通补齐招式" or bossSkillTip(st,active,timeout)
        or not auto.enabled(g) and "点自动可原地刷装"
        or not auto.canPay(st) and "领取封神石后再刷装备"
        or left and left<=15 and "再换一件装备试试" or "原地刷装后再挑战"
    if h.automatic then
        if not auto.enabled(g) then return "自动模式已停止，调整后手动挑战首领" end
        reason=timeout and "超时，需手动再战" or "本关需手动挑战"
    end
    return reason.."，"..tip
end

function M.start(core,boss)
    local g=GD.main.heroResources.gear
    -- 建立主线会话时预读当前世界的掉落分片，避免首次击杀在命中帧解析大表。
    -- 只走只读配置缓存，不试抽、不推进随机数或奖励队列。
    if not boss then
        local groups=require("hero_gear_config").worlds[tonumber(g.world)].groups
        local drops=require("hero_drops")
        for _,ids in pairs(groups) do
            for _,id in ipairs(ids) do drops.group(id) end
        end
        require("hero_campaign_drops")
    end
    local cleared=tonumber(g.cleared)
    -- 仅兼容旧档已发奖、还未进入下一关的记录，开始该关时清除 jumpTo。
    local stage=campaign.current(tonumber(g.jumpTo) or core.layer,cleared)
    core.layer,core.run.layer=stage,stage
    if g.jumpTo then core.run.bestLayer=math.max(core.run.bestLayer,stage) end
    local completed=campaign.progress({cleared=cleared,stage=tonumber(g.stage),
        room=tonumber(g.room),replayRoom=tonumber(g.replayRoom)},stage)
    local retry=GD.session.stalledRoom
    local recovery
    if retry then
        if boss or retry.main~=GD.main or retry.stage~=stage or retry.wave~=completed+1 or not auto.enabled(g) then
            GD.session.stalledRoom=nil
        elseif retry.pending and auto.canPay(GD.main.heroResources) then
            retry.pending=nil
            recovery=retry.wave
            -- 只切换实际交战的关卡，run.layer 和存档中的主线进度保持不变。
            stage=retry.back or stage
            core.layer=stage
            completed=retry.back and 0 or completed-1
        end
    end
    local plan=campaign.plan(core.data,stage,boss,core.seed>0 and core.seed or 1)
    core.heroGear={main=GD.main,plan=plan,recovery=recovery,queue={{action="start",stage=stage,bossRoom=plan.bossRoom}}}
    return boss and 0 or completed
end

-- 飞剑齐射按一次普攻发起，追加连击和同一轮的多把剑不重复计费。
function M.cast(core)
    if core.run.riftPanel then return end
    local now,day=clock()
    local g=GD.main.heroResources.gear
    table.insert(core.heroGear.queue,{action="cast",now=now,day=day,cost=auto.enabled(g) and tonumber(g.auto.cost) or 1})
end

function M.kill(core,mon)
    local session=core.heroGear
    if mon.equipmentRewarded or mon.taskRecorded or mon.alive~=false then return end
    if session.plan.bossRoom then
        if mon.tier=="boss" and mon==core.monsters[1] then
            mon.taskRecorded=true
            session.boss=true
        end
        return
    end
    if core.waveType=="boss" then return end
    session.killWave=core.wave
    local uuid=core.wave.."/"..assert(mon.slot,"怪物位置缺失")
    local queue=session.queue
    local batch=queue[#queue]
    if not batch or batch.action~="kill" or session.pendingLine and session.pendingLine~=mon.lineHit then
        batch={action="kill",monsters={},crowdWave=session.crowd and core.wave}
        table.insert(queue,batch)
        session.pendingLine=mon.lineHit
    end
    if mon._crowdExtra then
        mon.taskRecorded=true
        batch.extraKills=batch.extraKills or {}
        table.insert(batch.extraKills,uuid)
        return
    end
    mon.equipmentRewarded=true
    batch.source=batch.source or mon
    local room=session.combatRoom
    if room and room.sourceFormation then
        table.insert(batch.monsters,{uuid=uuid,roleId=assert(room.roles[mon.slot])})
    else
        local kind=assert(({normal=1,strong=2,elite=3})[mon.tier],"未映射的主线怪物")
        table.insert(batch.monsters,{uuid=uuid,kind=kind})
    end
end

function M.finishRoom(core)
    local session=core.heroGear
    if core.state=="dead" or core.player.hp<=0 then return false end
    if session.plan.bossRoom then
        if not session.boss then return false end
        table.insert(session.queue,{action="boss",stage=core.layer,bossRoom=session.plan.bossRoom})
        session.boss=nil
    elseif not session.farming and not session.recovery then
        table.insert(session.queue,{action="room",stage=core.layer,room=core.wave})
    end
    return true
end

return M
