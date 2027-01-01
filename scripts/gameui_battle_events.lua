-- 战斗事件绑定、掉落与结算反馈。由 gameui 统一装配。
local GD = require("gamedata")
local Audio = require("audio")
local CloudSave = require("cloudsave")
local Motion = require("hero_motion_view")
local PetMotion = require("hero_pet_motion")

return function(M, ctx)
    local api = {}
    ctx.battle_events = api

    api.retryCountdown = nil

    local function finishWaveEffects(wave,airborne)
        local tail={time=ctx.battle.time,wave=wave,swords=airborne}
        M.rt.waveEnd=tail
        local hero=ctx.view.heroSpine
        if hero and hero._skillWindup then hero._skillWindup.tail=tail end
    end

    function M.BindBattleEvents()
        local lastHitFrame
        ctx.battle.events.onAttackImpact = function(who, target, critical, action)
            M.PauseImpact(who, target, critical, action)
        end
        ctx.battle.events.onWave = function()
            M.ApplyGmHitStopForWave() -- 只在新波次读取已确认的值，当前波不受编辑影响。
            ctx.autoWaveDamage = 0
            ctx.actors.rebuildMonsters(); M.RefreshTop()
        end
        -- 房内增援只增加新怪物，不重建场景或重置整房伤害统计。
        ctx.battle.events.onReinforce = ctx.actors.appendMonsters
        ctx.battle.events.onMonsterHurt = function(m, dmg, sourceName, critical)
            if m._w and m._w:IsVisible() then
                -- 先送入混音再切受击动作，不等击杀和反击结算。同帧群攻只响一次。
                local frame = time:GetFrameNumber()
                if lastHitFrame ~= frame then
                    lastHitFrame = frame
                    Audio.PlaySfx("attack_basic")
                end
                -- 致命伤紧接着就会切到死亡轨道，跳过会被覆盖的受击和待机动画。
                if not M.ContinuousMonsterDeath(m) then ctx.feedback.playAct(m, "hurt") end
                M.StartRealtimeHitFeedback(m, critical)
                m._w.props.hpFill:SetStyle({ width = math.max(0, math.floor((m.hp / m.maxHp) * m._w.props.hpW)) })
                M.SpawnCombatFloat(m, dmg, critical and "critical" or "damage")
            end
        end
        ctx.battle.events.onDamage = function(m, dmg, sourceName, fromPlayer)
            if fromPlayer then
                ctx.autoWaveDamage = ctx.autoWaveDamage + math.max(0, dmg or 0)
            end
        end
        ctx.battle.events.onSkillPoint = function(_,_,firstUnlock)
            if firstUnlock and ctx.battle then
                ctx.battle:applyPassives()
                ctx.battle:syncUnlockedSkillStates()
                M.RefreshEquip()
            end
        end
        ctx.battle.events.onKill = function(m)
            if not ctx.view.activity then
                GD.RecordMainRankEvent("kills")
                ctx.settings.applyConfiguredAutoBuild(ctx.battle.run)
                local stats = GD.main.autoPushStats or { deaths = 0, kills = 0 }
                GD.main.autoPushStats = stats
                stats.kills = (stats.kills or 0) + 1
                GD.RequestCombatSave(ctx.battle.run)
                ctx.settings.refreshAutoStatsHud()
            end
            -- 击杀反馈：尸体淡出隐藏（不再残留挡画面）
            -- 属性点奖励已加到 run.free 并即时刷新面板数字，不额外做绿色飘字（易与治疗/伤害混淆）
            if m._w and m._w:IsVisible() then
                m._w.props.hpFill:SetStyle({ width = 0 })
                -- 死亡：播 die 动画（不循环），按动画真实时长播完再淡出隐藏
                local die = GD.cfg.monsters.spine.animMonster.die
                local dieDur = 0.9
                if m._spine and die then
                    -- 多段攻击的前一次命中可能还在顿帧，不能让它冻结死亡动画。
                    if M.ContinuousMonsterDeath(m) and ctx.view.hitStops and ctx.view.hitStops[m._spine] then
                        ctx.view.hitStops[m._spine] = nil
                        ctx.speed.gameSpineSpeedOn(m._spine)
                    end
                    pcall(function() m._spine:SetAnimation(die, false) end)
                    local d = nil
                    pcall(function() d = m._spine:GetAnimationDuration(0) end)
                    if d and d > 0 then dieDur = d end
                end
                -- 前 60% 保持完全显示（die 动画本体），后 40% 淡出；由逻辑时钟驱动，与 Spine 倍速同步。
                m._deathVisual = { elapsed = 0, duration = dieDur, hold = 0.6 }
            end
            -- 每杀一只怪立即刷新属性点显示（剩余点数 + 顶部汇总）
            if ctx.view.activity then return end
            M.RefreshAttr()
            M.RefreshTop()
        end
        ctx.battle.events.onWaveClear = function(wave,airborne)
            if M.rt and airborne and ctx.battle.heroGear then
                finishWaveEffects(wave,airborne)
            end
            local rounds = math.max(1, math.floor(tonumber(ctx.battle.waveRound) or 0))
            ctx.autoWaveDamagePerRound = math.floor(ctx.autoWaveDamage / rounds)
            local stats = GD.main.autoPushStats or { deaths = 0, kills = 0 }
            GD.main.autoPushStats = stats
            stats.lastWaveDamagePerRound = ctx.autoWaveDamagePerRound
            GD.RequestCombatSave(ctx.battle.run)
            if GD.session.mode == "main" then GD.UploadCounterRank("kills") end
            if GD.main.cloudSaveMode == "wave" then
                if M.rt and M.frameRefreshPending then M.frameRefreshPending.combatSync = GD.main
                else CloudSave.Push("auto") end
            end
            ctx.settings.refreshAutoStatsHud()
        end
        ctx.battle.events.onUnitAttackStart = function(who,skillId,windup)
            if M.rt and who.__isPlayer and skillId==1130 then
                ctx.feedback.playAct(who,"skill",windup)
                return
            end
            if who.__isPlayer then
                ctx.view.jinzhaPendingTarget = (M.rt and M.rt:frontMonster()) or (ctx.battle.action and ctx.battle.action.target)
            end
            ctx.feedback.playAct(who, "attack")
            -- 即时制：出手瞬间给攻击者一段短前冲（sin 半波），让双方各自独立 CD
            -- 的并行出手在画面上「同时看得见」，而不是只靠骨骼动画区分。
            if M.rt then
                ctx.view.rtLunge = ctx.view.rtLunge or {}
                ctx.view.rtLunge[who] = 0
            end
        end
        ctx.battle.events.onComboAttackStart = function(who, action)
            ctx.feedback.showCombatIcon(who, "combotext", action)
        end
        ctx.battle.events.onAttackAnimationEnd = function(who, action)
            ctx.feedback.clearCombatIconsForAction(action)
            if not action.struck then
                if who and who.__isPlayer and ctx.battle.state == "dead" then return end
                local spine = ctx.feedback.unitSpine(who)
                if spine then spine:SetAnimation(ctx.feedback.locomotionAnimation(who), true) end
            end
        end
        ctx.battle.events.onCounter = function(counterer, target)
            if counterer then ctx.feedback.playAct(counterer, "attack") end
        end
        ctx.battle.events.onCritical = function(who, target, dmg, action)
            ctx.feedback.showCombatIcon(who, "crittext", action)
        end
        -- 闪避表现：目标快速后移并归位（Spine 无 dodge 轨道，纯位移驱动；t 在 Update 推进）
        ctx.battle.events.onUnitDodge = function(target)
            if target and target ~= ctx.battle.player and not (target._w and target._w:IsVisible()) then return end
            ctx.feedback.showCombatIcon(target, "dodgetext", nil, true)
            ctx.view.dodges = ctx.view.dodges or {}
            ctx.view.dodges[target] = 0
        end
        ctx.battle.events.onPlayerHurt = function(dmg, sourceName, critical)
            Audio.PlaySfx("player_hit")
            ctx.feedback.playAct({ __isPlayer = true }, "hurt")
            M.StartRealtimeHitFeedback(ctx.battle.player, critical)
            M.SpawnCombatFloat(ctx.battle.player, dmg, critical and "hurtCritical" or "hurt")
        end
        ctx.battle.events.onPlayerHeal = function(h)
            M.SpawnCombatFloat(ctx.battle.player, h, "heal")
        end
        ctx.battle.events.onShield = function(s)
            M.SpawnCombatFloat(ctx.battle.player, s, "shield")
        end
        ctx.battle.events.onSkillCast = function(slot, sk)
            local q = GD.qById[GD.skillsById[sk.id].quality]
            M.ShowSkillShout(sk.name, q.rgba)
        end
        -- 施法演出：播主角 skill 动画（playAct 回填动画时长，命中帧结算伤害）
        ctx.battle.events.onUnitCastStart = function(who)
            if not M.rt then M.ResetImpactFeedback() end
            local pc=ctx.battle.pendingCast
            if M.rt and who.__isPlayer then
                -- 即时制技能与普攻共用 Atk，技能飞剑在该动作末端接续。
                local duration=ctx.feedback.playAct(who,"attack")
                Audio.PlaySfx("skill_cast")
                if pc then
                    pc.dur=duration or M.rt.rules.swordAttack.windup
                    if pc.sk.familyId==1 or pc.sk.familyId==5 then pc.releasePct=1 end
                end
            else
                ctx.feedback.playAct(who,"skill")
            end
            if pc and not (M.rt and (pc.sk.familyId==1 or pc.sk.familyId==5)) then M.SkillEffects.Cast(ctx.view.skillEffects,pc.sk,pc,who,
                ctx.battle:pickTargets(pc.sk.target,pc.ctx),ctx.battle.g.battleHitFramePct) end
        end
        ctx.battle.events.onSkillImpact=function(sk,target)
            M.SkillEffects.Impact(ctx.view.skillEffects,sk,target)
            if M.rt then M.PauseImpact(ctx.battle.player,target,false) end
        end
        ctx.battle.events.onRuneImpact=function(family,target)
            if family==12 or family==2 then
                M.SkillEffects.CombatEffect(ctx.view.skillEffects,ctx.battle,M.SkillEffects.families[family],target)
            else
                M.SkillEffects.Impact(ctx.view.skillEffects,{familyId=family},target)
            end
        end
        ctx.battle.events.onHeroMotion=function(cast,target)
            Motion.start(ctx.view,M.rt,cast,M.SkillEffectPose(cast.s.id==1050 and target or ctx.battle.player))
        end
        ctx.battle.events.onCombatEffect=function(id,target,index,minor)
            M.SkillEffects.CombatEffect(ctx.view.skillEffects,ctx.battle,id,target,index,minor)
        end
        ctx.battle.events.onSkillHeal=function(sk,player) M.SkillEffects.Heal(ctx.view.skillEffects,sk,player) end
        ctx.battle.events.onUnitCastCancelled = function(who, sk, reason)
            -- 仅清理仍在预播的视觉；已取消施法不补命中特效。
            if ctx.view.skillEffects then
                for i=#ctx.view.skillEffects.active,1,-1 do
                    local e=ctx.view.skillEffects.active[i]
                    if e and e.cast and e.cast.sk==sk then M.SkillEffects.Cancel(ctx.view.skillEffects,e.cast) end
                end
            end
            if who and who.__isPlayer and ctx.battle.state == "dead" then return end
            local spine = ctx.feedback.unitSpine(who)
            if spine then spine:SetAnimation(ctx.feedback.locomotionAnimation(who), true) end
        end
        ctx.battle.events.onDrop = function(itemId)
            ctx.settings.applyConfiguredAutoBuild(ctx.battle.run)
            M.SaveCheck()
            local it = GD.cfg.items[itemId]
            local name = it and it.name or ("#" .. tostring(itemId))
            local skillId = it and it.type == GD.cfg.types.item.skill_book and GD.cfg.skills.byId[it.parameter]
            if skillId and GD.skillsById[skillId] then
                ctx.common.gameToast("获得技能书", { duration = 2.5, skillId = skillId })
            else
                ctx.common.gameToast(GD.TXT("drop_ok", name), { duration = 2.5 })
            end
        end
        local function dropOrigin(monster)
            if not M.CanShowDrops() then return end
            local from=monster and monster._w and monster._w:GetAbsoluteLayoutForHitTest()
            if from and from.w>0 and from.h>0 then
                return {x=from.x+from.w/2,y=from.y+from.h/2}
            end
        end
        ctx.battle.events.onGemDropFailed = function(reason)
            ctx.common.gameToast(reason, { duration = 2, variant = 'warning' })
        end
        ctx.battle.events.onEquipmentDrop = function(result,monster,beforeEquipment,afterEquipment)
            if result.grants then
                result.autoClose=ctx.battle.heroGear and require("hero_auto").enabled(GD.main.heroResources.gear)
                -- 首通奖励已入账。让玩家先完成当前窗口的操作，回到征战只展示回执。
                if ctx.battle.heroGear and (not M.CanShowDrops() or M.EquipmentUI.ComparingDrop()) then
                    local pending=ctx.view.pendingBattleRewards or {}
                    ctx.view.pendingBattleRewards=pending
                    pending[#pending+1]=result
                else
                    ctx.common.showHeroRewards(true,result)
                end
            end
            if result.autoEquipped then M.RefreshHeroHome() end
            if result.error then ctx.common.gameToast(result.error, {duration=2,variant='warning'}) end
            if result.items and #result.items > 0 then
                local origin=dropOrigin(monster)
                local hero=M.UsesHeroGear()
                -- 主线掉落先待选。自动穿戴成功时才使用怪物坐标，手选从比较卡飞向装备格。
                local defer=hero and require("hero_auto").enabled(GD.main.heroResources.gear)
                if hero and M.rt and ctx.pageShown=="battle" and not ctx.view.activity and M.CanShowDrops() then
                    -- 整房奖励没有对应的怪物节点，落在金吒前方。
                    require("hero_loot_fx").drop(ctx.view,M.rt,result.items,origin or {x=ctx.width*.62},defer)
                end
                if origin and not hero then
                    local equipment=GD.main and GD.main.equipmentState
                    for _,item in ipairs(result.items) do
                        local visual=M.EquipmentFlightVisual(item)
                        if equipment and equipment.equipped[item.slot]==item.id then
                            ctx.view.pendingEquipmentFlights=ctx.view.pendingEquipmentFlights or {}
                            ctx.view.pendingEquipmentFlights[#ctx.view.pendingEquipmentFlights+1]={
                                x=origin.x,y=origin.y,slot=item.slot,visual=visual,frames=0}
                        end
                    end
                end
                if M.EquipmentUI then
                    M.EquipmentUI.QueueRecommendations(result.items,defer and origin or nil)
                end
            end
        end
        ctx.battle.events.onActivePet = function(kind,pet,other,hit)
            if kind=='begin' then M.RefreshPetMascot(pet,true);return end
            PetMotion.event(ctx.view.petMascot,kind,pet,other,hit,M.SkillEffectPose)
            if pet and ctx.view.petHpFill then ctx.view.petHpFill:SetStyle({width=110*math.max(0,pet.hp)/pet.maxHp}) end
            if pet and ctx.view.petHpLabel then ctx.view.petHpLabel:SetText(pet.alive and '' or '复活中') end
            if kind=='enemy_attack' and hit and ctx.view.petMascot then
                local bounds=ctx.view.petMascot:GetAbsoluteLayout()
                M.SpawnFloat(bounds.x+bounds.w/2,bounds.y,hit.dodged and '闪避' or ('-'..GD.fmtNum(hit.dmg)),
                    hit.dodged and {210,230,255,255} or {255,90,90,255},false,false,nil,true)
            elseif kind=='skill' and pet and ctx.view.petMascot then
                local labels={turtle='玄甲护盾',deer='回春',falcon='疾风双击',fox='灵狐追击',
                    beast='裂甲',rhino='巨角恢复',mouse='削弱'}
                local bounds=ctx.view.petMascot:GetAbsoluteLayout()
                local label=pet.active and pet.active.name or labels[pet.id]
                if bounds and label then
                    M.SpawnFloat(bounds.x+bounds.w/2,bounds.y,label,{255,224,135,255},false,false,nil,true)
                end
            end
        end
        ctx.battle.events.onBossSkill = function(monster)
            M.SkillEffects.CombatEffect(ctx.view.skillEffects,ctx.battle,"mark",ctx.battle.player)
            M.SkillEffects.CombatEffect(ctx.view.skillEffects,ctx.battle,"slam",ctx.battle.player)
            if monster and monster._w then
                local bounds=monster._w:GetAbsoluteLayout()
                M.SpawnFloat(bounds.x+bounds.w/2,bounds.y,'猛击',{255,190,90,255},true,false,nil,true)
            end
        end
        ctx.battle.events.onLayerClear = function(newLayer)
            GD.TryAutoSynthesize(ctx.battle.run, "skill", ctx.synthRng)
            GD.TryAutoSynthesize(ctx.battle.run, "gem", ctx.synthRng)
            M.FlushAutoSynthesis()
            M.SaveCheck()
            if GD.session.mode == "main" then GD.UploadCounterRank("kills"); GD.UploadCounterRank("deaths") end
            ctx.settings.applyConfiguredAutoBuild(ctx.battle.run) -- 新解锁技能槽时，用已有技能立即补齐流派槽位。
            M.RefreshEquip()
            M.RefreshTop()
            M.RefreshPetMascot()
            if ctx.view.camp and newLayer==M.Pets.config.unlockLayer then
                ctx.view.camp.setUnlocked("pet",M.CampPetUnlocked())
            end
            if GD.main.cloudSaveMode == "layer" then
                if M.rt and M.frameRefreshPending then M.frameRefreshPending.combatSync=GD.main
                else CloudSave.Push("auto") end
            end
            if not M.rt then
                local body=GD.session.mode=="main" and ("已进入 "..require("hero_campaign").label(newLayer)) or GD.TXT("clear_body", newLayer)
                M.ShowTips(GD.TXT("clear_title") .. "  " .. body)
            end
        end
        ctx.battle.events.onPlayerDead = function(wave)
            if M.rt then
                finishWaveEffects(wave,M.rt:takeFlyingSwords())
            end
            M.SkillEffects.FinishCasts(ctx.view.skillEffects)
            -- 先结束碰撞停顿，播放完整死亡动作；监听器会记录动画完成。
            M.ResetImpactFeedback()
            local deathSpine, deathAnimation, deathDuration
            if ctx.view.heroSpine and ctx.view.heroSpine:IsLoaded() then
                local candidate = GD.cfg.monsters.spine.animPlayer.die or GD.cfg.monsters.spine.animMonster.die
                for _, name in ipairs(ctx.view.heroSpine:GetAnimationNames() or {}) do
                    if name == candidate then deathAnimation = name; break end
                end
                if deathAnimation then
                    deathSpine = ctx.view.heroSpine
                    deathSpine._whiteFlashIndependent = false
                    deathSpine._whiteFlashRemaining = nil
                    deathSpine._hitFlashStrength = 0
                    deathSpine:RestoreFlashColors()
                    if deathSpine._currentAnimation then deathSpine:SetMix(deathSpine._currentAnimation, deathAnimation, 0) end
                    deathSpine:SetAnimation(deathAnimation, false)
                    deathDuration = deathSpine:GetAnimationDuration(0)
                    print(string.format('[death-feedback] start animation=%s duration=%.3f', deathAnimation, deathDuration or 0))
                end
            end
            if not deathSpine then print('[death-feedback] missing player death animation; use retry delay') end
            local stats = GD.main.autoPushStats or { deaths = 0, kills = 0 }
            GD.main.autoPushStats = stats
            stats.deaths = (stats.deaths or 0) + 1
            GD.RecordMainRankEvent("deaths")
            local run = GD.session.run
            GD.SaveNow()
            if GD.session.mode == "main" then GD.UploadCounterRank("deaths"); GD.UploadCounterRank("kills") end
            ctx.settings.refreshAutoStatsHud()
            local location=require("hero_campaign").label(run.layer,GD.session.mode)
            local message = string.format("%s 第%d波战败，即将重新挑战",location,wave)
            if ctx.battle.heroGear and ctx.battle.heroGear.willRecover then
                message="连续战败，回刷一波后重新挑战"
            elseif ctx.battle.heroGear and ctx.battle.heroGear.automatic then
                M.RefreshHeroHome()
                message="首领挑战失败，本关请手动挑战"
                if not require("hero_auto").enabled(GD.main.heroResources.gear) then message=message.."，自动模式已停止" end
            end
            M.ShowTips(message, nil, nil, true, 2, nil, nil, true)
            api.retryCountdown = { left = tonumber(GD.cfg.global.deathRetryDelaySec) or 3,
                battle = ctx.battle, run = run, deathSpine = deathSpine,
                deathAnimation = deathAnimation, deathDuration = deathDuration }
        end
        if ctx.view.activity then return end
        M.SkillPerf.Install(ctx.battle,function(skill)
            local key=skill and M.SkillEffects.families[skill.familyId]
            local clip=key and M.SkillEffects.clips[key]
            local image=clip and clip.src:gsub('%.sprite%.json$','.png')
            local images=require('urhox-libs/UI/Core/ImageCache')
            local w,h=images.GetSize(image)
            local stats=images.GetStats()
            local cached=image~=nil and images.IsLoaded(image)==true
            return string.format('cached=%s ready=%s size=%sx%s images=%d pool=%d created=%d active=%d',
                tostring(cached),tostring(cached and w>16 and h>16),tostring(w),tostring(h),stats.loaded,
                ctx.view.skillEffects and ctx.view.skillEffects.count or 0,ctx.view.skillEffects and ctx.view.skillEffects.seq or 0,
                ctx.view.skillEffects and #ctx.view.skillEffects.active or 0)
        end)
        M.SkillPerf.Wrap(M,'RefreshAttrImmediate','attr')
        M.SkillPerf.Wrap(M,'RefreshTopImmediate','top')
    end
end
