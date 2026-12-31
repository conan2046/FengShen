-- 秘境独立战斗，不切换 GD.main/session，不产生主线击杀、挂机消耗或宠物结算。
local Battle=require("battle")
local Data=require("battle_realtime_data")
local RT=require("battle_realtime")
local Swords=require("realtime_swords")
local A=require("hero_attributes")
local cfg=require("hero_rift_config")
local route=require("hero_rift_route")
local M={}
local function monster(id,i,row,boss,activity,balance)
    local role=(activity and activity.roles or cfg.monsters)[id]
    if activity then boss=role.kind==4 end
    local scale=boss and row.bossScale or row.mobScale
    local attrs={}
    for _,v in ipairs(boss and row.bossAttrs or row.mobAttrs) do
        attrs[#attrs+1]={type=v[1],up=v[2],arg=v[3]}
    end
    local panel=A.calculate(role.attrs,{equip=attrs})
    panel.roleId=id
    for k=4,6 do
        local multiplier=scale[k-3]
        if activity or balance then multiplier=tonumber(multiplier)+0.0 end -- 高层倍率超出整数范围
        panel.values[k]=math.max(k==5 and 0 or 1,math.floor(A.get(panel,k)*multiplier/10000+.5))
    end
    local hp=panel.values[6]
    local tier=boss and "boss" or activity and role.kind==2 and "elite" or "normal"
    return {tid=id,slot=i,tier=tier,activitySpine=activity and boss and activity.bossSrc or nil,
        name=activity and (boss and (activity.bossName or "金光仙") or activity.guardName) or (boss and "秘境首领" or "秘境妖兵"),
        heroPanel=panel,__isMonster=true,alive=true,hp=hp,maxHp=hp,atk=panel.values[4],def=panel.values[5],
        spd=A.get(panel,43),acc=A.get(panel,7),crit=A.get(panel,68),evasion=A.get(panel,8),effectHit=0,
        controlResist=0,lifesteal=0,combo=0,counter=0,hitFlash=0,adv=0}
end
local function restore(core,e,bp)
    if e.attr==6 then
        local p=core.player
        p.hp=math.min(p.maxHp,p.hp+math.floor(p.maxHp*bp/10000))
    elseif e.attr==94 then
        require("hero_skill_battle").restoreRiftEnergy(core,bp)
    end
end

-- 相同祭坛刷新时长，保持本局基础面板不变。泉的恢复走战斗灵韵上限。
local function activate(view,e)
    local core=view.core
    local values=core.run.riftPanel.values
    local old=view.effects[e.id]
    local base=old and old.base or A.get(core.run.riftPanel,e.attr)
    if e.amount>0 then
        values[e.attr]=base+(e.attr==5 and math.floor(base*e.amount/10000+.5) or e.amount)
    else restore(core,e,e.instant) end
    view.effects[e.id]={base=base,untilTime=core.time+e.ms/1000,nextTick=core.time+e.interval/1000}
end
local function tick(view)
    local core=view.core
    for id,v in pairs(view.effects) do
        local e=cfg.altars[id]
        if e.interval>0 and core.time+1e-8>=v.nextTick then
            restore(core,e,e.restore)
            v.nextTick=v.nextTick+e.interval/1000
        end
        if core.time+1e-8>=v.untilTime then
            if e.amount>0 then core.run.riftPanel.values[e.attr]=v.base end
            view.effects[id]=nil
        end
    end
end
function M.newField(st,panel,seed,pets)
    local run={riftPanel=panel or require("hero_gear").panel(st,nil,nil,nil,pets),mode="main",layer=1,bestLayer=1,bestWave=1,
        startWave=1,alloc={},bag={},equip={},locked={},dex={},free=0,kills=0,simSeed=seed}
    local data=setmetatable({WithCombatSaveBatch=function(_,fn)return fn()end,
        CandidateMonsterSkill=false,monstersById=false},{__index=Data})
    local core=Battle.new(run,data)
    function core:usesMainlineMonsterRules() return false end
    local rt=RT.new(core)
    local main=require("hero_resource_save").stage({},st)
    function rt:beginStage()
        core.heroGear={main=main,queue={}}
        self.activePet=require("hero_pet_battle").sync(core,nil)
        self._waveCount=1
    end
    function rt:finishWave()
        if self.riftPending then return end -- 清场提前补怪，不重置本房间的飞剑和冷却。
        self.state="cleared"
        self.swords=Swords.New(self,self.rules.swordAttack)
        self.skillSwordVolleys={}
        core.pendingWaveClear=nil
    end
    core:applyPassives()
    rt:Begin()
    return core,rt
end
function M.run(st,floor,seed,progress,play,hunt,bag,activity,legacy,pets,oldWaves,oldBoss,oldBalance)
    local row=activity and {mobTime=activity.seconds,mobScale=activity.scale,bossScale=activity.scale,
        mobAttrs=activity.attrs or {},bossAttrs=activity.attrs or {}} or assert(cfg.rooms[floor.id])
    local core,rt=M.newField(st,activity and activity.panel,seed,pets or activity and activity.pets)
    if not activity and not legacy then
        local rank=not oldBalance and require("hero_rift").energyRank(st)
        require("hero_rift_affix").install(core,floor,seed,rank)
    end
    local report={rooms={},kills=0,souls=0,drops={},revived=0,frames=0}
    local view={core=core,rt=rt,report=report,floor=floor,effects={},bag=bag}
    core.events.onMonsterHurt=function(m,damage)
        if activity and activity.hurt then activity.hurt(m,damage,report,core) end
        if damage>0 and not view.room.firstHit then view.room.firstHit=damage end
    end
    if activity and activity.setup then activity.setup(view) end
    local stop=row.mobTime
    local function fight(index,map,ids,confirm,target,waves,guardGroup)
        local boss=not map
        local guard=guardGroup and require("hero_rift_guard")
        if activity and activity.perWave then
            stop=core.time+activity.seconds
            report.bossKilled=false
        end
        if boss then stop=core.time+row.bossTime end
        local room=report.rooms[index]
        if not room then
            room={map=map and map.id or 0,stars=map and map.stars or 0,hpIn=core.player.hp,start=core.time,waves=0,kills=0}
            report.rooms[index]=room
        end
        view.index,view.room,view.map,view.stop,view.hunt=index,room,map,stop,target
        if target then room.target=target.id end
        core.wave=core.wave+1
        core.waveType=(boss or activity and (activity.bossGoal or activity.roles[ids[1]].kind==4)) and "boss" or "normal"
        core.monsters={}
        local roles=activity and activity.roles or cfg.monsters
        local crowd=waves or activity and activity.crowd
        local extraAlive=0
        local function add(id,extra)
            local i=#core.monsters+1
            local m=monster(id,i,row,boss and (not guard or roles[id].kind==4),activity,core.riftBalance)
            core.monsters[i]=m
            m._crowdExtra=extra
            if waves and core.riftBalance and extra then extraAlive=extraAlive+1 end
            if activity and activity.reinforce then
                m.batch=room.waves
                if m.tier=="boss" then core.waveType="boss" end
            end
            if core.abyss then core.riftAffixes.reinforce(core,m)
            elseif core.riftAffixes then core.riftAffixes.spawn(core,m,cfg.monsters[id].kind) end
            if guard then guard.bind(core,m,roles[id].kind) end
            if activity and activity.initMonster then activity.initMonster(m) end
        end
        local nextAt=room.start
        local function populate(batch)
            room.waves=room.waves+1
            local mobs={}
            for _,id in ipairs(batch) do
                add(id)
                if crowd and roles[id].kind==1 then mobs[#mobs+1]=id end
            end
            if #mobs>0 then
                for n=#mobs+1,rt.rules.roomCrowd.size do add(mobs[(n-1)%#mobs+1],true) end
            end
            rt.riftPending=waves and room.waves<#waves
                or activity and activity.reinforce and room.waves<report.total
            if waves and rt.riftPending then
                -- GroupAndTime + clearAuto=1：清场只提前出怪，后续仍按原始累计时间触发。
                nextAt=nextAt+map.waveMs[math.min(room.waves+1,#map.waveMs)]/1000
            end
        end
        rt.riftFormation=(guard or crowd and (waves or #ids>1 or activity and activity.reinforce)) and rt.rules.roomCrowd
        rt.reinforceOffset=nil
        if guard then
            core.riftGuard={buffs={},zones={},summon=function(gid)
                local first=#core.monsters+1
                for _,mid in ipairs(guardGroup(gid)) do add(mid) end
                rt:spawnCurrentWave(first)
            end}
        end
        populate(ids)
        if activity and activity.abyssTags and not core.abyss then
            require("hero_abyss_affix").install(core,floor,seed,activity.abyssTags)
        end
        local dead=0
        function core:afterKill(m)
            assert(not m.alive and not m.riftCounted)
            m.riftCounted=true
            if guard and m.tier=="boss" then room.bossKilled=true end
            if activity and m.tier=="boss" then
                if activity.bossGoal then report.bossKilled=true
                elseif activity.reinforce then core.waveType="normal" end
            end
            dead=dead+1
            if waves and core.riftBalance and m._crowdExtra then extraAlive=extraAlive-1 end
            if not target and not m._crowdExtra then
                report.souls=confirm(m.tid)
                report.drops[#report.drops+1]=m.tid
                if waves and report.souls>=floor.souls then rt.riftPending=false end
            end
            room.kills=room.kills+1
            report.kills=report.kills+1
            self:emit("onKill",m,0)
        end
        rt.state="combat"
        rt._waveCount=core.wave
        rt:spawnCurrentWave()
        local elapsed=0
        while rt.state=="combat" and core.player.hp>0 and not report.bossKilled and not room.bossKilled and core.time<stop-1e-8 do
            if play then play("frame",view) end
            if activity and activity.tick then activity.tick(view) end
            if core.player.hp<=0 or report.bossKilled or room.bossKilled then break end
            rt:updateStep(math.min(1/30,stop-core.time))
            if core.riftAffixes and not room.bossKilled then core.riftAffixes.tick(core) end
            report.frames=report.frames+1
            if rt.riftPending and not report.bossKilled and core.player.hp>0 and core.time<stop-1e-8 then
                local more
                if waves then
                    -- 补位怪不拦下一批，留下的仍可被群攻清掉。房间结束仍要全灭。
                    if core.time+1e-8>=nextAt or dead+extraAlive==#core.monsters then more=waves[room.waves+1] end
                else
                    more=activity.reinforce(core.time,core,room.waves)
                end
                if more then
                    local first=#core.monsters+1
                    -- 叠波时增援从相邻车道快跑入场，正常清场后沿用主线入场速度。
                    rt.reinforceOffset=dead<#core.monsters and room.waves%2 or nil
                    populate(more)
                    rt:spawnCurrentWave(first)
                    if activity then view.index=room.waves end
                end
            end
            if not activity and core.player.hp<=0 and play and report.revived<cfg.season[1].revives and core.time<stop-1e-8 then
                if play("dead",view)==1 then
                    report.revived=report.revived+1
                    core.player.hp=core.player.maxHp
                    if core.riftBalance then core.riftAffixes.protect(core) end
                    core.state,rt.state="fighting","combat"
                end
            end
            if core.player.hp>0 then tick(view) end
            elapsed=elapsed+1
            if progress and elapsed%30==0 then progress(index,boss,core.player.hp,report.souls) end
        end
        room.hpOut,room.finish,room.souls=core.player.hp,core.time,report.souls
        local cleared=dead==#core.monsters and not rt.riftPending
        if guard then
            cleared=room.bossKilled
            guard.finish(core,rt)
        end
        if activity and activity.bossGoal then cleared=report.bossKilled end
        if core.player.hp<=0 or not cleared then
            report.reason=core.player.hp<=0 and "战败" or "超时"
            return false
        end
        if progress then progress(index,boss,core.player.hp,report.souls) end
        return true
    end
    local function choose(i,left,right)
        view.left,view.right=left,right
        return play("door",view)
    end
    local function cleared(i,map)
        local room=report.rooms[i]
        if not room then return end
        if map.kind==11 and play("altar",view)==1 then
            room.altar=map.effect
            if map.effect>0 then activate(view,assert(cfg.altars[map.effect])) end
        elseif map.kind==12 then
            room.expired=core.time-room.start>map.seconds+1e-8
            if not room.expired and play("chest",view)==1 then
                room.chest=map.machine
                report.drops[#report.drops+1]=-map.machine
            end
        end
    end
    if activity then return activity.run(fight,report),nil,nil,report end
    local kills,doors,souls=route(floor,seed,fight,play and choose,play and cleared,oldWaves or legacy,oldBoss)
    if kills and hunt then
        local target=hunt()
        if target then
            local group=assert(cfg.enemies[target.monster]).pool
            local id=group[1][2][1][2][1]
            assert(#group==1 and cfg.monsters[id].kind==4,"猎物首领配置无效")
            if not fight(#report.rooms+1,nil,{id},nil,target) then return nil,doors,souls,report end
            report.hunted=id
        end
    end
    return kills,doors,souls,report
end
return M
