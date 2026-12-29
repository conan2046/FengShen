-- 战斗事件绑定、掉落与结算反馈。由 gameui 统一装配。
local GD = require("gamedata")
local Audio = require("audio")
local CloudSave = require("cloudsave")

return function(M, ctx)
    local api = {}
    ctx.battle_events = api

    api.retryCountdown = nil

    function M.BindBattleEvents()
        ctx.battle.events.onAttackImpact = function(who, target, critical, action)
            -- 主角受击已有 player_hit，避免同一次碰撞叠两条相近的声音。
            if not target.__isPlayer then Audio.PlaySfx("attack_basic") end
            M.PauseImpact(who, target, critical, action)
        end
        ctx.battle.events.onWave = function(w, tier, mons)
            M.ApplyGmHitStopForWave() -- 只在新波次读取已确认的值，当前波不受编辑影响。
            if not ctx.battleTestActive then
                ctx.autoWaveDamage = 0
            end
            ctx.actors.rebuildMonsters(); M.RefreshTop()
            if ctx.battleTestActive then
                local names = {}
                for _, mon in ipairs(mons or {}) do names[#names + 1] = string.format("%s 生命%s 攻击%s 防御%s",
                    mon.name, GD.fmtNum(mon.maxHp), GD.fmtNum(mon.atk), GD.fmtNum(mon.def)) end
                ctx.simulation.appendBattleTestLog(string.format("第%d波开始（%s）：%s", w, GD.waveTypeLabel(tier), table.concat(names, "；")))
            end
        end
        -- 房内增援只增加新怪物，不重建场景或重置整房伤害统计。
        ctx.battle.events.onReinforce = ctx.actors.appendMonsters
        ctx.battle.events.onMonsterHurt = function(m, dmg, sourceName, critical)
            if ctx.battleTestActive then
                ctx.simulation.appendBattleTestLog(string.format("%s 对 %s 造成 %s 点伤害，剩余生命 %s/%s",
                    sourceName or "我方", m.name, GD.fmtNum(dmg), GD.fmtNum(math.max(0, m.hp)), GD.fmtNum(m.maxHp)))
            end
            if m._w and m._w:IsVisible() then
                -- 致命伤紧接着就会切到死亡轨道，跳过会被覆盖的受击和待机动画。
                if not M.ContinuousMonsterDeath(m) then ctx.feedback.playAct(m, "hurt") end
                M.StartRealtimeHitFeedback(m, critical)
                m._w.props.hpFill:SetStyle({ width = math.max(0, math.floor((m.hp / m.maxHp) * m._w.props.hpW)) })
                M.SpawnCombatFloat(m, dmg, critical and "critical" or "damage")
            end
        end
        ctx.battle.events.onDamage = function(m, dmg, sourceName, fromPlayer)
            if not ctx.battleTestActive and fromPlayer then
                ctx.autoWaveDamage = ctx.autoWaveDamage + math.max(0, dmg or 0)
            end
        end
        ctx.battle.events.onSkillPoint = function(count,monster,firstUnlock)
            local from=monster and monster._w and monster._w:GetAbsoluteLayoutForHitTest()
            local switchToSkills=firstUnlock and not M.UsesHeroGear()
            local animate=(switchToSkills or ctx.pageShown=='skill_tree') and from and from.w>0 and from.h>0
            if animate then M.SkillTreeUI.BeginPendingPoints(count) end
            if firstUnlock then
                local tab=ctx.view.tabBtns and ctx.view.tabBtns.skill
                if tab then
                    if tab.ic then tab.ic:SetStyle{opacity=1,imageTint={255,255,255,255}} end
                end
                M.RefreshEquip()
                if ctx.battle then ctx.battle:applyPassives(); ctx.battle:syncUnlockedSkillStates() end
                -- 新主线留在征战页，避免解锁技能树后挡住首通奖励及后续掉落。
                if switchToSkills then M.ShowPage('skill_tree') else M.RefreshSkillRedDot() end
            else
                M.SkillTreeUI.RefreshPoints()
                if ctx.pageShown=='skill_tree' and not ctx.inventory.dragCtx:IsDragging() then M.SkillTreeUI.Refresh() end
            end
            if animate then
                ctx.view.pendingSkillPointFlights=ctx.view.pendingSkillPointFlights or {}
                ctx.view.pendingSkillPointFlights[#ctx.view.pendingSkillPointFlights+1]={
                    x=from.x+from.w/2,y=from.y+from.h/2,count=count,elapsed=0,layoutFrames=0}
            end
            if not ctx.battleTestActive then ctx.common.gameToast('获得技能点 ×'..tostring(count),{duration=2}) end
        end
        ctx.battle.events.onKill = function(m)
            if not ctx.battleTestActive and not ctx.view.activity then
                GD.RecordMainRankEvent("kills")
                ctx.settings.applyConfiguredAutoBuild(ctx.battle.run)
                local stats = GD.main.autoPushStats or { deaths = 0, kills = 0 }
                GD.main.autoPushStats = stats
                stats.kills = (stats.kills or 0) + 1
                GD.RequestCombatSave(ctx.battle.run)
                if GD.main.cloudSaveMode == "kill" then
                    if M.rt and M.frameRefreshPending then M.frameRefreshPending.combatSync = GD.main
                    else CloudSave.Push("auto") end
                end
                ctx.settings.refreshAutoStatsHud()
            end
            ctx.simulation.appendBattleTestLog("击败 " .. m.name)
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
        ctx.battle.events.onMonsterAtlasDrop = function()
            if ctx.pageShown=='monster_atlas' then M.MonsterAtlasUI.Refresh(false) end
        end
        ctx.battle.events.onWaveClear = function(w)
            if not ctx.battleTestActive then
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
            ctx.simulation.appendBattleTestLog("清理完第" .. w .. "波")
        end
        ctx.battle.events.onUnitAttackStart = function(who)
            if who.__isPlayer then
                ctx.view.jinzhaPendingTarget = (M.rt and M.rt:frontMonster()) or (ctx.battle.action and ctx.battle.action.target)
            end
            if ctx.battleTestActive then
                local target = ctx.battle.action and ctx.battle.action.target
                ctx.simulation.appendBattleTestLog((who.__isPlayer and "玩家" or who.name) .. " 对 " ..
                    (target and (target.__isPlayer and "玩家" or target.name) or "目标") .. " 发动普攻")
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
            if ctx.battleTestActive then ctx.simulation.appendBattleTestLog((counterer.__isPlayer and "玩家" or counterer.name) ..
                " 反击 " .. (target and (target.__isPlayer and "玩家" or target.name) or "攻击者")) end
            if counterer then ctx.feedback.playAct(counterer, "attack") end
        end
        ctx.battle.events.onCombo = function(who)
            local message = (who and who.__isPlayer and "玩家" or "单位") .. "触发连击（追加普攻）"
            ctx.simulation.appendBattleTestLog(message)
            if not ctx.battleTestActive and ctx.view.logLabel then ctx.view.logLabel:SetText(message) end
        end
        ctx.battle.events.onCritical = function(who, target, dmg, action)
            ctx.feedback.showCombatIcon(who, "crittext", action)
            local attacker = who and (who.__isPlayer and "玩家" or who.name) or "单位"
            local victim = target and (target.__isPlayer and "玩家" or target.name) or "目标"
            ctx.simulation.appendBattleTestLog(string.format("%s 暴击命中 %s，造成 %s 点伤害", attacker, victim, GD.fmtNum(dmg)))
        end
        -- 闪避表现：目标快速后移并归位（Spine 无 dodge 轨道，纯位移驱动；t 在 Update 推进）
        ctx.battle.events.onUnitDodge = function(target)
            ctx.simulation.appendBattleTestLog((target and (target.__isPlayer and "玩家" or target.name) or "目标") .. "触发闪避")
            if target and target ~= ctx.battle.player and not (target._w and target._w:IsVisible()) then return end
            ctx.feedback.showCombatIcon(target, "dodgetext", nil, true)
            ctx.view.dodges = ctx.view.dodges or {}
            ctx.view.dodges[target] = 0
        end
        ctx.battle.events.onPlayerHurt = function(dmg, sourceName, critical)
            ctx.simulation.appendBattleTestLog(string.format("%s 对玩家造成 %s 点伤害，剩余生命 %s/%s",
                sourceName or "敌方", GD.fmtNum(dmg), GD.fmtNum(math.max(0, ctx.battle.player.hp)), GD.fmtNum(ctx.battle.player.maxHp)))
            ctx.feedback.playAct({ __isPlayer = true }, "hurt")
            M.StartRealtimeHitFeedback(ctx.battle.player, critical)
            M.SpawnCombatFloat(ctx.battle.player, dmg, critical and "hurtCritical" or "hurt")
        end
        ctx.battle.events.onPlayerHeal = function(h)
            ctx.simulation.appendBattleTestLog("玩家恢复 " .. GD.fmtNum(h) .. " 点生命")
            M.SpawnCombatFloat(ctx.battle.player, h, "heal")
        end
        ctx.battle.events.onShield = function(s)
            ctx.simulation.appendBattleTestLog("玩家获得护盾 " .. GD.fmtNum(s))
            M.SpawnCombatFloat(ctx.battle.player, s, "shield")
        end
        ctx.battle.events.onSkillCast = function(slot, sk)
            ctx.simulation.appendBattleTestLog("玩家释放技能槽" .. slot .. "：" .. sk.name)
            if ctx.battleTestActive then
                local damaging = false
                for _, effect in ipairs(sk.effects or {}) do
                    if effect.type == "direct_damage" or effect.type == "lifesteal_damage" then damaging = true; break end
                end
                if not damaging then ctx.simulation.appendBattleTestLog(sk.name .. "为辅助技能，本次施法不直接造成伤害") end
            end
            local q = GD.qById[GD.skillsById[sk.id].quality]
            M.ShowSkillShout(sk.name, q.rgba)
        end
        ctx.battle.events.onControlApplied = function(control, target, duration)
            local names = { stun = "眩晕", silence = "沉默", bleed = "流血" }
            ctx.simulation.appendBattleTestLog((target and target.name or "目标") .. "受到" .. (names[control] or tostring(control)) ..
                "效果，持续" .. tostring(duration or 1))
        end
        ctx.battle.events.onAccuracyDown = function(target, value, duration)
            ctx.simulation.appendBattleTestLog((target and target.name or "目标") .. "命中下降" .. GD.fmtNum(value) ..
                "，持续" .. tostring(duration or 1))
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
        ctx.battle.events.onCombatEffect=function(id,target,index,minor)
            M.SkillEffects.CombatEffect(ctx.view.skillEffects,ctx.battle,id,target,index,minor)
        end
        ctx.battle.events.onSkillHeal=function(sk,player) M.SkillEffects.Heal(ctx.view.skillEffects,sk,player) end
        ctx.battle.events.onSkillCastSkipped = function(sk, reason)
            if reason == "target_dead" then ctx.simulation.appendBattleTestLog(sk.name .. "：原目标已死亡，跳过对空施法") end
        end
        ctx.battle.events.onUnitCastCancelled = function(who, sk, reason)
            -- 仅清理仍在预播的视觉；已取消施法不补命中特效。
            if ctx.view.skillEffects then
                for i=#ctx.view.skillEffects.active,1,-1 do
                    local e=ctx.view.skillEffects.active[i]
                    if e and e.cast and e.cast.sk==sk then M.SkillEffects.Cancel(ctx.view.skillEffects,e.cast) end
                end
            end
            if sk then ctx.simulation.appendBattleTestLog(sk.name .. (reason == "target_dead" and "：原目标已死亡，取消施法" or "：本波已结束，取消施法")) end
            if who and who.__isPlayer and ctx.battle.state == "dead" then return end
            local spine = ctx.feedback.unitSpine(who)
            if spine then spine:SetAnimation(ctx.feedback.locomotionAnimation(who), true) end
        end
        ctx.battle.events.onDrop = function(itemId)
            if not ctx.battleTestActive then
                ctx.settings.applyConfiguredAutoBuild(ctx.battle.run)
                M.SaveCheck()
            end
            M.RefreshSkillRedDot()
            if ctx.pageShown == "skill" then M.RefreshBag() end
            local it = GD.cfg.items[itemId]
            local name = it and it.name or ("#" .. tostring(itemId))
            if ctx.battleTestActive then ctx.simulation.appendBattleTestLog("获得掉落：" .. name) end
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
        ctx.battle.events.onGemDrop = function(gemId, monster)
            if ctx.battleTestActive then return end
            M.RefreshSkillRedDot()
            if ctx.pageShown == "gem" then M.RefreshGemBag() end
            local gem = GD.gemsById[gemId]
            if gem then
                local quality=GD.qById[gem.quality] or GD.qById.q1
                M.FlyDropToBag(dropOrigin(monster),{frame=quality.frame,icon=gem.icon})
            end
        end
        ctx.battle.events.onGemDropFailed = function(reason)
            if not ctx.battleTestActive then ctx.common.gameToast(reason, { duration = 2, variant = 'warning' }) end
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
            if ctx.pageShown=='bag' and M.EquipmentUI then M.EquipmentUI.RefreshBag() end
            if result.error then ctx.common.gameToast(result.error, {duration=2,variant='warning'}) end
            if result.items and #result.items > 0 then
                local origin=dropOrigin(monster)
                local hero=M.UsesHeroGear()
                -- 主线掉落先待选。自动穿戴成功时才使用怪物坐标，手选从比较卡飞向装备格。
                local defer=hero and require("hero_auto").enabled(GD.main.heroResources.gear)
                if origin and not hero then
                    local equipment=GD.main and GD.main.equipmentState
                    for _,item in ipairs(result.items) do
                        local visual=M.EquipmentFlightVisual(item)
                        if equipment and equipment.equipped[item.slot]==item.id and not ctx.battleTestActive then
                            ctx.view.pendingEquipmentFlights=ctx.view.pendingEquipmentFlights or {}
                            ctx.view.pendingEquipmentFlights[#ctx.view.pendingEquipmentFlights+1]={
                                x=origin.x,y=origin.y,slot=item.slot,visual=visual,frames=0}
                        else
                            M.FlyDropToBag(origin,visual)
                        end
                    end
                end
                if not ctx.battleTestActive and M.EquipmentUI then
                    M.EquipmentUI.QueueRecommendations(result.items,defer and origin or nil)
                end
            end
        end
        ctx.battle.events.onPetEssence = function()
            if not ctx.battleTestActive and ctx.pageShown=='pet' then M.PetUI.Refresh() end
        end
        ctx.battle.events.onActivePet = function(kind,pet,other,hit)
            if kind=='begin' then M.RefreshPetMascot(pet,true);return end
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
            if ctx.battleTestActive then
                ctx.battle.state = "testFinished"
                ctx.view.battleTestStatus:SetText("已通过第" .. ctx.simulation.battleTestLayer .. "层")
                ctx.simulation.appendBattleTestLog("本场战斗胜利")
                return
            end
            GD.TryAutoSynthesize(ctx.battle.run, "skill", ctx.synthRng)
            GD.TryAutoSynthesize(ctx.battle.run, "gem", ctx.synthRng)
            M.FlushAutoSynthesis()
            if ctx.view.refreshSynthBox then ctx.view.refreshSynthBox() end
            if ctx.view.refreshGemSynthBox then ctx.view.refreshGemSynthBox() end
            M.SaveCheck()
            if GD.session.mode == "main" then GD.UploadCounterRank("kills"); GD.UploadCounterRank("deaths") end
            ctx.settings.applyConfiguredAutoBuild(ctx.battle.run) -- 新解锁技能槽时，用已有技能立即补齐流派槽位。
            M.RefreshEquip()   -- bestLayer 提升后，新解锁的技能槽需从锁链图恢复为可用状态
            M.RefreshSkillGemAccess()
            M.RefreshSkillRedDot()
            M.RefreshTop()     -- 到达解锁层时立即显示图鉴入口。
            if newLayer==M.Pets.config.unlockLayer and GD.session.mode=='main' then M.RefreshEvolutionTabs() end
            M.RefreshPetMascot()
            M.RefreshPetRedDot()
            if ctx.pageShown=='pet' then M.PetUI.Refresh() end
            if GD.main.cloudSaveMode == "layer" then
                if M.rt and M.frameRefreshPending then M.frameRefreshPending.combatSync=GD.main
                else CloudSave.Push("auto") end
            end
            if not M.rt then
                M.ShowTips(GD.TXT("clear_title") .. "  " .. GD.TXT("clear_body", newLayer))
            end
        end
        ctx.battle.events.onPlayerDead = function(wave)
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
            if ctx.battleTestActive then
                ctx.view.battleTestStatus:SetText("战斗失败：第" .. wave .. "波")
                ctx.simulation.appendBattleTestLog("玩家倒下，本场战斗结束")
                return
            end
            local stats = GD.main.autoPushStats or { deaths = 0, kills = 0 }
            GD.main.autoPushStats = stats
            stats.deaths = (stats.deaths or 0) + 1
            GD.RecordMainRankEvent("deaths")
            local run = GD.session.run
            GD.SaveNow()
            if GD.session.mode == "main" then GD.UploadCounterRank("deaths"); GD.UploadCounterRank("kills") end
            ctx.settings.refreshAutoStatsHud()
            local message = string.format("第%d层第%d波战败，即将重新挑战", run.layer, wave)
            if ctx.battle.heroGear and ctx.battle.heroGear.automatic then
                M.RefreshHeroHome()
                message="首领挑战失败，本关请手动挑战"
                if not require("hero_auto").enabled(GD.main.heroResources.gear) then message=message.."，自动模式已停止" end
            end
            M.ShowTips(message, nil, nil, true, 2, nil, nil, true)
            api.retryCountdown = { left = tonumber(GD.cfg.global.deathRetryDelaySec) or 3,
                battle = ctx.battle, run = run, deathSpine = deathSpine,
                deathAnimation = deathAnimation, deathDuration = deathDuration }
        end
        ctx.battle.events.onLog = function(s)
            if ctx.battleTestActive then
                if s:find("seed=", 1, true) then ctx.simulation.appendBattleTestLog(s) end
            elseif ctx.view.logLabel then ctx.view.logLabel:SetText(s) end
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
