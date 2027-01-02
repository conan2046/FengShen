-- 每帧更新与同帧刷新合并。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local HeroHome = require("hero_home")
local BattleKey = require("hero_battle_key")
local GD = require("gamedata")
local ConfigPack = require("hero_config_pack")
local CloudSave = require("cloudsave")
local Fullscreen = require("hero_fullscreen")
local Audio = require("audio")

return function(M, ctx)
    local taskRefreshTimer = 0
    local web=GetPlatform and GetPlatform()=="Web"
    local pendingHome
    -- 仅收集战斗自动刷新。回调执行时读最新状态，队列不持有旧装备、奖励或存档快照。
    local queue,collecting
    local function inBattle()
        return web and M.rt and ctx.pageShown=="battle" and M.UsesHeroGear()
            and ctx.battle and ctx.battle.heroGear and not ctx.battle.run.riftPanel
    end
    function M.CollectingBattleView()
        return collecting and ctx.pageShown=="battle" and queue.main==GD.main and queue.battle==ctx.battle
    end
    function M.DeferBattleView(key,refresh)
        if not M.CollectingBattleView() then return false end
        if not queue.jobs[key] then queue[#queue+1]=key end
        queue.jobs[key]=refresh
        return true
    end
    local function indicator(key)
        ctx.view.homeIndicator(key,GD.main.heroResources)
    end
    local function collectChanges(now)
        local section,pets=GD.main.heroResources,GD.main.pets
        local changed=queue.section~=section or queue.pets~=pets
            or queue.formation~=(pets and pets.formation) or queue.equipped~=(pets and pets.equipped)
        if changed or queue.layer~=ctx.battle.layer then
            queue.section,queue.pets,queue.layer=section,pets,ctx.battle.layer
            queue.formation,queue.equipped=pets and pets.formation,pets and pets.equipped
            M.DeferBattleView("power",M.TrackCombatPower)
            if ctx.view.compactHome and ctx.view.syncHome then M.DeferBattleView("profile",ctx.view.syncHome) end
            if ctx.view.homeIndicator then
                M.DeferBattleView("world",indicator)
                M.DeferBattleView("realm",indicator)
                M.DeferBattleView("auto",indicator)
            end
            M.RefreshSkillRedDot()
        end
        if queue.second~=now then
            queue.second=now
            local day=GD.DayIndexUTC8()
            if queue.day and queue.day~=day then M.RefreshSkillRedDot() end
            queue.day=day
            -- 倒计时可以在没有任何资源写入时到点。
            if section.gear.endsAt and ctx.view.homeIndicator then M.DeferBattleView("world",indicator) end
            M.CheckJulingDot()
            M.CheckMailDot()
        end
    end
    local function refreshOne(dt,phase,start)
        if #queue==0 or not GD.CanRefreshBattleView(phase) then return false end
        if dt>0.033 or time:GetElapsedTime()-start>0.005 then
            queue.wait=queue.wait+dt
            -- 低帧设备仍要赶在刷怪前完成预热，避免到点集中创建剩余骨骼。
            if queue.wait<(queue.jobs.warm and 0.05 or 0.10) then return false end
        end
        queue.wait=0
        local key=table.remove(queue,1)
        local refresh=queue.jobs[key]
        queue.jobs[key]=nil
        -- 刷新任务可能触发红点更新，继续排到后续帧。
        collecting=true
        local ok,err=xpcall(refresh,debug.traceback,key)
        collecting=false
        if not ok then error(err,0) end
        return true
    end

    -- 征战浮层占用输入，战斗和自动挑战仍按已保存的设置推进。
    function M.BattlePanelOpen()
        local world=M.EquipmentUI and M.EquipmentUI.World
        local access=ctx.view.root and ctx.view.root.heroItemAccess
        return (world and world.active())
            or (access and access.energyPause)
            or (M.ActivityUI and M.ActivityUI.active())
            or (M.RealmUI and M.RealmUI.active())
            or (M.WingUI and M.WingUI.active())
            or (M.ProfileUI and M.ProfileUI.active())
            or (M.AutoUI and M.AutoUI.active())
            or (ctx.pageShown=="battle" and HeroHome.menuActive())
    end

    function M.MainPageCovered()
        return ctx.pageShown~="battle" or Fullscreen.hasCover(ctx.view.root)
    end

    local function battleInFront(covered,occupied)
        return not covered and not occupied and not require("page_loading").active(ctx.view.root)
            and not ctx.dialogs.newPlayerGuideOverlay and not ctx.dialogs.offlineRewardOverlay
            and not (M.RiftUI and M.RiftUI.active())
            and not require("hero_reward_ui").isOpen(ctx.view.root)
    end

    function M.CanShowDrops()
        return battleInFront(M.MainPageCovered(),M.BattlePanelOpen())
    end

    -- 手动和自动共用缺石提示。其他窗口占用时等返回征战再弹。
    local function syncEnergyPause(rt,paused,occupied)
        local root=ctx.view.root
        local wasPaused=rt.autoEnergyPaused
        rt.autoEnergyPaused=paused
        if not paused then
            if rt.energyPrompted then
                rt.energyPrompted=nil
                if root.heroItemAccess and root.heroItemAccess.energyPause then
                    require("hero_item_access_ui").close(root)
                end
            end
            return
        end
        -- 先刷新暂停标记，下一帧再查来源，避免读档首帧同时创建两套界面。
        if not wasPaused then
            print("[RT] auto paused: insufficient energy",ctx.battle.layer,ctx.battle.wave)
            return
        end
        if rt.energyPrompted or occupied or root.heroItemAccess or root.heroItemDetail
            or ctx.view.pendingBattleRewards or not M.CanShowDrops() then return end
        local id=require("hero_resources_config").rules.energyItemId
        local need=BattleKey.need(GD.main.heroResources)
        local overlay=require("hero_item_access_ui").show(id,need,{
            needColor="#C92318",footer="封神石不足，无法继续战斗！"})
        if overlay then
            overlay.energyPause=true
            rt.energyPrompted=true
        end
    end

    -- 只清理飞行节点和待播坐标，待比较的实例仍由 hero_compare 管理。
    function M.ClearDropFlights()
        require("hero_loot_fx").clear(ctx.view)
        M.SkillPointFly.Clear(ctx.view.equipmentFlights)
        ctx.view.manualEquipFlight=nil
        ctx.view.pendingEquipmentFlights={}
    end

    -- ============================================================================
    -- 每帧
    -- ============================================================================
    function M.UpdateImmediate(dt)
        local flights=ctx.view.equipmentFlights
        if (flights and #flights.items>0 or #(ctx.view.pendingEquipmentFlights or {})>0) and not M.CanShowDrops() then
            M.ClearDropFlights()
        else
            M.SkillPointFly.Update(flights,dt)
        end
        -- 仅在征战页等待装备格布局就绪。
        if #(ctx.view.pendingEquipmentFlights or {})>0 then
            local tab=ctx.view.tabBtns and ctx.view.tabBtns.battle and ctx.view.tabBtns.battle.btn
            for i=#ctx.view.pendingEquipmentFlights,1,-1 do
                local f=ctx.view.pendingEquipmentFlights[i]
                f.frames=f.frames+1
                local slot=(ctx.view.homeSlots[f.slot] and ctx.view.homeSlots[f.slot].btn) or tab
                local to=f.frames>1 and slot and slot:GetAbsoluteLayoutForHitTest()
                if to and to.w>0 and to.h>0 then
                    local started=M.SkillPointFly.Play(ctx.view.equipmentFlights,UI,ctx.view.root,f.x,f.y,to.x+to.w/2,to.y+to.h/2,f.onArrive,f.visual)
                    if not started and f.onArrive then f.onArrive() end
                    table.remove(ctx.view.pendingEquipmentFlights,i)
                elseif f.frames>60 then
                    if f.onArrive then f.onArrive() end
                    table.remove(ctx.view.pendingEquipmentFlights,i)
                end
            end
        end
        M.SkillEffects.WarmTick(ctx.view.skillEffects,dt,ctx.pageShown~="battle")
        M.UpdateHitStops(dt)
        M.UpdateMonsterDeaths(dt)
        M.SkillEffects.Update(ctx.view.skillEffects,dt,M.skillEffectDemo and 1 or ctx.gameSpeed)
        if M.skillEffectDemo then
            Audio.SetBattleVisible(not M.MainPageCovered())
            local pose=M.SkillEffectPose(ctx.battle and ctx.battle.player)
            if pose then M.ShieldEffect.Update(ctx.view.shieldEffect,ctx.battle.player,ctx.battle.round,
                pose.x,pose.feet,pose.h,1,ctx.view.heroHpTop) end
            ctx.feedback.updateCombatFeedback(dt)
            M.UpdateCombatIcons(dt)
            return
        end
        M.CheckAdWatchdog(dt) -- 引导/离线弹窗提前返回时，广告等待也必须能结束。
        local covered=M.MainPageCovered()
        local comparing=M.EquipmentUI and M.EquipmentUI.ComparingDrop()
        if M.ActivityUI then
            M.ActivityUI.tick(not covered and M.UsesHeroGear() and not ctx.dialogs.newPlayerGuideOverlay
                and not ctx.dialogs.offlineRewardOverlay and not (M.ProfileUI and M.ProfileUI.active()),
                M.DeferBattleView,comparing)
        end
        local occupied=M.BattlePanelOpen() or comparing
        Audio.SetBattleVisible(battleInFront(covered,occupied) and not (M.WarehouseUI and M.WarehouseUI.active()))
        -- 普通全屏页只挡住主线的交互。独立历练、仓库、引导和离线结算沿用原暂停规则。
        if (M.RiftUI and M.RiftUI.active()) or (M.WarehouseUI and M.WarehouseUI.active())
            or ctx.dialogs.newPlayerGuideOverlay or ctx.dialogs.offlineRewardOverlay
            or (occupied and (ctx.pageShown~="battle" or not M.UsesHeroGear())) then
            M.updateRealtimeGround(dt)
            return
        end
        -- 即时制不再运行极限试炼后台；暂停而不丢弃已有挑战状态。
        if not M.rt then
            local ended = M.TrialBackground.Update(dt)
            if ended then
                ctx.common.gameToast(string.format("后台极限挑战已结束，第%d层第%d波，纪录已保存。", ended.layer, ended.wave))
            end
        end
        M.FlushAutoSynthesis()
        taskRefreshTimer = taskRefreshTimer - dt
        if ctx.view.taskRows and taskRefreshTimer <= 0 then
            M.RefreshTasks(); taskRefreshTimer = 0.25
            local item = ctx.view.taskRows[1] and ctx.view.taskRows[1].item
            local g=M.UsesHeroGear() and GD.main.heroResources.gear
            if not occupied and not covered and item and item.complete and item.task.autoTask and require("hero_auto").enabled(g)
                and require("hero_auto").selected(g,"task")
                and not require("hero_reward_ui").isOpen(ctx.view.root) then
                if ctx.view.autoClaimCode~=item.task.code then ctx.view.autoClaimCode,ctx.view.autoClaimTime=item.task.code,0 end
                ctx.view.autoClaimTime=ctx.view.autoClaimTime+.25
                if ctx.view.autoClaimTime>=1 then
                    ctx.view.autoClaimTime=0
                    ctx.view.taskRows[1].activate(true)
                end
            else ctx.view.autoClaimCode=nil end
        end
        if ctx.battle_events.retryCountdown then
            local rc = ctx.battle_events.retryCountdown
            if ctx.battle ~= rc.battle or GD.session.run ~= rc.run then
                ctx.battle_events.retryCountdown = nil
            else
                rc.left = rc.left - dt
                local animationDone = not rc.deathSpine or rc.deathSpine._completedAnimation == rc.deathAnimation
                if not animationDone and rc.deathDuration and rc.deathDuration > 0
                    and rc.deathSpine._currentAnimation == rc.deathAnimation then
                    animationDone = rc.deathSpine:GetTrackTime(0) >= rc.deathDuration
                end
                if rc.left <= 0 and animationDone then
                    print('[death-feedback] animation complete; retrying')
                    ctx.battle_events.retryCountdown = nil
                    GD.RestartCurrentRun()
                    M.NewBattle(M.BattlePanelOpen()); M.InitScene(); ctx.actors.rebuildMonsters(); M.RefreshAll()
                end
            end
        end
        ctx.speed.gameTickSpeed(dt)   -- X3 到期检查（与战斗存在与否无关）
        if M.EquipmentEnabled() and M.rt and GD.main and GD.main.equipmentState and GD.main.equipmentState.meditating
            and GD.session.mode == 'main' then
            M.equipmentMeditationElapsed = (M.equipmentMeditationElapsed or 0) + dt
            if M.equipmentMeditationElapsed >= GD.Equipment.rules.meditationSeconds then
                M.equipmentMeditationElapsed = 0
                local ok, reason = GD.ChangeEquipment('meditationReward')
                if not ok and reason then ctx.common.gameToast(reason, {duration=2,variant='warning'}) end
            end
        else M.equipmentMeditationElapsed = 0 end
        ctx.attributes.attrHoldTick(dt)    -- 属性 +/- 按钮长按连发
        ctx.settings.updateFps(dt)
        ctx.feedback.updateCombatFeedback(dt)
        if not ctx.battle then M.ShieldEffect.Update(ctx.view.shieldEffect, nil); return end
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        if arenaTestActive and arenaCountdown then
            arenaCountdown = math.max(0, arenaCountdown - dt)
            if arenaCountdown > 0 then
                if R.arenaCountdownLabel then
                    R.arenaCountdownLabel:SetText("竞技场挑战  " .. tostring(math.ceil(arenaCountdown)))
                end
            else
                arenaCountdown = nil
                if R.arenaCountdownPanel then R.arenaCountdownPanel:Destroy() end
                R.arenaCountdownPanel, R.arenaCountdownLabel = nil, nil
            end
        else
            battle:Update(dt * GameSpeed)   -- 逻辑时钟按档位倍率推进
        end
        if arenaTestActive and arenaFinishDelay then
            arenaFinishDelay = arenaFinishDelay - dt
            if arenaFinishDelay <= 0 then M.StopArenaTest(true); return end
        end
    ]====]
        if GD.session.mode == "main" and GD.session.run == ctx.battle.run and ctx.battle.run.mode == "main"
            and GD.main and GD.main.monsterAtlas and require("monster_atlas").Unlocked(GD.main.bestLayer)
            and (ctx.battle.state == "fighting" or ctx.battle.state == "break" or ctx.battle.state == "layerClear") then
            require("monster_atlas").Tick(GD.main.monsterAtlas, dt) -- 实际运行时间，不受战斗倍速影响
        end
        if M.rt then
            local realtime = M.rt
            local previousDistance = realtime.distance or 0
            local st=M.UsesHeroGear() and GD.main.heroResources
            local controlled=st and ctx.battle.heroGear and realtime.command
            local paused=controlled and BattleKey.paused(realtime,st,
                not battleInFront(covered,occupied) or ctx.view.manualEquipFlight or ctx.view.root.heroUnlockNotice)
            local shortage=controlled and controlled.short
            -- 首领待战仍须处理自动挑战和回刷，不能跳过 onBossReady。
            if shortage and (paused or realtime.state=="bossReady") then
                require("hero_skill_battle").tickPausedCooldowns(ctx.battle,dt * ctx.gameSpeed)
            end
            if not paused then
                -- 一次即时制更新同时覆盖延时技能、持续伤害、飞剑和波末。只合并普通
                -- 战斗保存请求；资源事务依旧同步写入，失败回滚与重试沿用原有逻辑。
                GD.WithCombatSaveBatch(ctx.battle.run, realtime.Update, realtime, dt * ctx.gameSpeed)
            end
            if M.rt == realtime then
                local stopped=shortage and (paused or realtime.state=="bossReady") or false
                syncEnergyPause(realtime,stopped,occupied)
                -- 交战追赶、波间推进和过关冲刺都按实际位移驱动跑步；施法停步时保持静止。
                realtime._playerMoving = (realtime.distance or 0) > previousDistance + 0.001
            end
        else
            ctx.battle:Update(dt * ctx.gameSpeed)   -- 回合制逻辑时钟按档位倍率推进
        end
        M.RenderBattleScene(dt)
        M.RefreshTop()
    end

    M.LuaTween=require("LuaTween")
    -- 在线跨日不依赖活动侧栏、所在页面或打开绘卷。写盘失败稍后重试。
    local scrollCheck=0
    function M.Update(dt)
        -- 从更新入口切帧，避免把下一帧的自动穿戴保存计入上一帧的群杀。
        M.SkillPerf.Frame(dt)
        local frameStart=time:GetElapsedTime()
        local equipped=false
        M.LuaTween.Update(dt)
        ConfigPack.update()
        scrollCheck=scrollCheck-dt
        if scrollCheck<=0 and GD.offlineSessionActive and GD.session.mode=="main" then
            scrollCheck=1
            local st=GD.main.heroResources
            if st and st.gear and st.gear.rift then
                local clock=require("hero_gear_battle")
                local day=clock.day()
                if require("hero_scroll_tasks").pending(st,day) then
                    local ok=clock.change{action="scrolls",op="taskLogin"}
                    if not ok then scrollCheck=5 end
                end
            end
        end
        if not inBattle() then M.WarmNextMonsters() end
        local world=M.EquipmentUI and M.EquipmentUI.World
        if world and world.active() then world.tick() end
        if M.RealmUI and M.RealmUI.active() then M.RealmUI.tick() end
        local rewards=ctx.view.pendingBattleRewards
        if rewards and M.CanShowDrops() and not M.EquipmentUI.ComparingDrop() then
            ctx.view.pendingBattleRewards=nil
            for _,receipt in ipairs(rewards) do ctx.common.showHeroRewards(true,receipt) end
        end
        local landing=ctx.view.groundLoot and require("hero_loot_fx").update(ctx.view,M.rt,dt,
            M.rt and ctx.pageShown=="battle" and M.CanShowDrops() and not M.EquipmentUI.ComparingDrop())
        -- 多批房的增援不再产装备，首批清完就可处理已入账的掉落。
        local session=ctx.battle and ctx.battle.heroGear
        local midRoom=session and (session.farming or session.crowd and session.crowd.index>1)
            and #session.queue==0 and M.rt and M.rt.state=="combat"
        if M.EquipmentUI and M.rt and GD.session.mode=='main' and not ctx.view.root.heroUnlockNotice
            and not landing and not ctx.view.manualEquipFlight
            and (midRoom or M.rt.state=='advance' or M.rt.state=='stageClear' or M.rt.state=='bossReady')
            and M.CanShowDrops() then
            local hero=M.UsesHeroGear()
            M.EquipmentUI.TickRecommendations({root=ctx.view.root,sw=ctx.width,sh=ctx.height,confirm=M.ShowChoice,hero=hero,battle=ctx.battle,
                onOpen=function()
                    local tip=ctx.skill_tips.activeSkillTip
                    if hero and tip and tip.id=="hero_skill_tip" then M.CloseSkillTip() end
                    M.RefreshTasks()
                end,
                getState=function() return GD.main and GD.main.equipmentState end,
                change=function(...) return GD.ChangeEquipment(...) end,
                renderSlices=M.RenderPageSlices,
                setupScroll=function(scroll) ctx.common.enableMousePanScroll(scroll);ctx.common.enableScrollInertia(scroll) end,
                notify=function(message,kind) ctx.common.gameToast(message,{duration=2,variant=kind or 'warning'}) end,
                changed=function(action,item,origin,automatic)
                    if action~='dismantle' and ctx.battle and ctx.battle.player then
                        if not hero then require("hero_gear_battle").equipmentChanged(ctx.battle,action) end
                        if web and hero and automatic then
                            equipped=true
                            pendingHome=GD.main
                        else
                            M.RefreshHeroHome()
                        end
                        ctx.view.pendingEquipmentFlights=ctx.view.pendingEquipmentFlights or {}
                        local flight={
                            x=origin and origin.x or ctx.width/2+(action=='replaceDrop' and 350 or 115),
                            y=origin and origin.y or 805,slot=item.slot,frames=0,
                            visual=M.EquipmentFlightVisual(item)}
                        if hero and not automatic then
                            ctx.view.manualEquipFlight=flight
                            flight.onArrive=function()
                                if ctx.view.manualEquipFlight==flight then ctx.view.manualEquipFlight=nil end
                            end
                        end
                        ctx.view.pendingEquipmentFlights[#ctx.view.pendingEquipmentFlights+1]=flight
                    end
                    -- 同一批分解共用本帧常规刷新，不逐件重复刷新红点和顶栏。
                    if not automatic then M.RefreshTop() end
                end})
        end
        local buffNow = os.time()
        if not inBattle() and ctx.view.julingAt~=buffNow then
            ctx.view.julingAt=buffNow
            M.CheckJulingDot()
        end
        if ctx.view.adBuffLastUpdate ~= buffNow then
            ctx.view.adBuffLastUpdate = buffNow
            ctx.speed.syncAdHealth()
            M.RefreshAdBuffIcons()
        end
        if M.frameRefreshPending then return M.UpdateImmediate(dt) end
        if inBattle() then
            if not queue or queue.battle~=ctx.battle or queue.main~=GD.main or queue.root~=ctx.view.root then
                queue={battle=ctx.battle,main=GD.main,root=ctx.view.root,jobs={},wait=0}
            end
        else
            queue=nil
        end
        collecting=queue~=nil
        M.frameRefreshPending = {}
        local ok, err = xpcall(M.UpdateImmediate, debug.traceback, dt)
        local pending = M.frameRefreshPending
        M.frameRefreshPending = nil
        if not ok then collecting=false; error(err,0) end
        if queue and (not inBattle() or queue.battle~=ctx.battle or queue.main~=GD.main or queue.root~=ctx.view.root) then
            collecting=false
            queue=nil
        end
        -- 清波或换层时，等本帧掉落结算后再同步最终快照。
        if pending.combatSync and pending.combatSync == GD.main then CloudSave.RequestCombatSync() end
        -- 同帧只提交最终显示；奖励、配装、被动和技能状态已在原回调即时更新。
        if pending.equip and not M.DeferBattleView("equip",M.RefreshEquip) then M.RefreshEquip() end
        if pending.autoStats and not M.DeferBattleView("autoStats",ctx.settings.refreshAutoStatsHud) then ctx.settings.refreshAutoStatsHud() end
        if pending.attr and not M.DeferBattleView("attr",M.RefreshAttr) then M.RefreshAttr() end
        if pending.top then
            if queue then M.RefreshTopImmediate(true) else M.RefreshTop() end
        end
        if ctx.view.roomProgress then ctx.view.roomProgress:sync(M.rt) end
        if not queue and ctx.view.compactHome and ctx.view.syncHome then ctx.view.syncHome() end
        local guide=require("hero_guide")
        guide.update(M,ctx,dt)
        if ctx.view.syncBattleKey then
            local show=ctx.pageShown=="battle" and M.rt and M.rt.command and M.UsesHeroGear()
                and not HeroHome.menuActive() or false
            ctx.view.syncBattleKey(M.rt,GD.main and GD.main.heroResources,show,
                show and BattleKey.teaching(GD.main.heroResources) and not guide.active()
                and not M.EquipmentUI.ComparingDrop() and M.CanShowDrops(),dt)
        end

        -- 穿戴与被动已即时生效。连续自动穿戴结束后再用最新状态刷新装备格和战力横幅。
        local reserved=false
        if not equipped then
            if pendingHome then
                if pendingHome==GD.main then M.RefreshHeroHome() end
                pendingHome=nil
                reserved=not queue
            end
            if not queue then M.TrackCombatPower() end
        end
        if queue then
            collectChanges(buffNow)
            M.WarmNextMonsters()
        end
        collecting=false
        if M.powerBanner then M.CombatPowerBanner.Update(M.powerBanner,dt) end
        local phase=M.rt and M.rt.state
        if not reserved and phase=="combat" and ctx.battle and ctx.battle.heroGear
            and GD.session.mode=="main"
            and GD.CanPrepareDrop(dt,time:GetElapsedTime()-frameStart) then
            reserved=require("hero_gear_battle").prepareDrop(require("hero_compare").pendingId)
        end
        if queue and not equipped and not reserved then reserved=refreshOne(dt,phase,frameStart) end
        CloudSave.FinishFrame(dt,phase,time:GetElapsedTime()-frameStart,reserved)
    end
end
