-- 主线、试炼和战斗会话切换。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local GD = require("gamedata")
local Battle = require("battle")
local Audio = require("audio")
local SPEED_RULES = GD.cfg.speedRules
local GEO = require("gameui_layout")
local W = GEO.W

return function(M, ctx)
    -- 旧存档仍可触发自动合成。保留数据结算，不依赖背包控件。
    function M.FlushAutoSynthesis()
        local run=GD.session.run
        if not run or not run.autoSynthDirty then return end
        GD.TryAutoSynthesize(run,"skill",ctx.synthRng)
        GD.TryAutoSynthesize(run,"gem",ctx.synthRng)
        run.autoSynthDirty=nil
        ctx.settings.applyConfiguredAutoBuild(run)
        GD.RequestCombatSave(run)
        if GD.session.mode=="trial" then GD.SaveTrial() end
        if ctx.battle then ctx.battle:applyPassives();ctx.battle:syncUnlockedSkillStates() end
        M.RefreshEquip();M.RefreshAttr();M.RefreshTop()
    end

    function M.NewBattle(keepPanels)
        -- 同一主线战败重试时保留当前窗口和未提交的设置。
        if not keepPanels then
            if M.AutoUI then M.AutoUI.close() end
            if M.RealmUI then M.RealmUI.close() end
            if M.WingUI then M.WingUI.close() end
            if M.ProfileUI then M.ProfileUI.close() end
        end
        ctx.view.autoClaimCode,ctx.view.autoClaimTime=nil,0
        M.ClearMonsterWarmup()
        if M.EquipmentUI then M.EquipmentUI.ClearRecommendations() end
        M.SkillEffects.Clear(ctx.view.skillEffects)
        M.ResetImpactFeedback()
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        arenaTestActive = false
        arenaFinishDelay = nil
        arenaCountdown = nil
    ]====]
        if GD.session.mode == "main" and SPEED_RULES[ctx.speed.speedSel].requiresAd and not ctx.speed.gmSpeedOverride
            and (GD.main.speed3End or 0) <= os.time() then
            ctx.speed.gameSetSpeed(ctx.speed.gameNormalSpeedIndex())
        else
            M.ApplyModeSpeed()
        end
        GD.TryAutoSynthesize(GD.session.run, "skill", ctx.synthRng)
        GD.TryAutoSynthesize(GD.session.run, "gem", ctx.synthRng)
        ctx.settings.applyConfiguredAutoBuild(GD.session.run)
        -- 单一共享结算内核 battle.lua；数值 provider 按表现模式注入：
        --   即时制 → M.Realtime.DATA（玩法表物理副本，回合制改平衡不污染它）；
        --   回合制 → nil（内核缺省回落 gamedata 原表）。
        -- BindBattleEvents / 渲染 / HUD 只认 battle 变量，两模式同一内核、行为同构。
        local useRt = M.realtimeMode() and GD.session.mode == "main"
        ctx.battle = Battle.new(GD.session.run, useRt and M.Realtime.DATA or nil)
        ctx.battle:applyPassives()
        M.BindBattleEvents()
        -- 战斗表现模式分叉：即时制下用 rt 引擎接管推进，回合制下 rt=nil、battle:Update 驱动。
        if useRt then
            M.rt = M.Realtime.new(ctx.battle)
            if M.EquipmentUI and M.UsesHeroGear() then
                local model=require("hero_gear_view").state()
                if model then M.EquipmentUI.QueueRecommendations(model.pending) end
                -- 切换到独立首领房时，普通房的怪物已从逻辑列表移除。
                M.rt.events.onLayerBegin=function()
                    if ctx.view.monWidgets and #ctx.view.monWidgets>0 then ctx.actors.rebuildMonsters() end
                end
                M.rt.events.onBossReady=function(layer)
                    -- 能弹出装备时先处理波末队列。浮层下队列要等关窗，不能反过来卡住首领或回刷。
                    if ctx.dialogs.newPlayerGuideOverlay or ctx.dialogs.offlineRewardOverlay then return end
                    local covered=M.MainPageCovered()
                    local section=GD.main.heroResources
                    local auto=require("hero_auto")
                    if covered and not auto.enabled(section.gear) then return end
                    local compare=require("hero_compare")
                    if not covered and not M.BattlePanelOpen() and ((compare.pending() and not compare.active())
                        or require("hero_reward_ui").isOpen(ctx.view.root)) then return end
                    if auto.mayChallenge(section.gear,layer) then
                        if auto.canPay(section) then M.rt:challengeBoss(true) end
                    else
                        M.rt:farmBeforeBoss()
                    end
                end
            end
            M.rt.events.onStageClear = function(layer)
                local campaign=require("hero_campaign")
                local message
                if GD.session.mode=="main" then
                    message="通关 "..campaign.label(layer)
                    if layer<campaign.last then message=message.."，前往 "..campaign.label(layer+1).."…" end
                else
                    message="第"..layer.."层通关，前往第"..(layer+1).."层…"
                end
                ctx.common.gameToast(message, { duration = 1.6 })
            end
            M.rt:Begin()
            if M.UsesHeroGear() and ctx.battle.heroGear and not ctx.battle.run.riftPanel then
                require("hero_battle_key").bind(M.rt,GD.main.heroResources)
            end
        else
            M.rt = nil
        end
        return ctx.battle
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    end

    -- GM 本地测试使用当前构筑的两份独立快照，不修改主线运行态。
    function M.StartArenaTest()
        if not CloudSave.IsLocalPreview() or not CloudSave.IsGM() or not GD.session.run then return end
        if arenaTestActive and battle and battle.state == "fighting" then
            M.ShowWarning("还在竞技场挑战中", nil, nil, true)
            return
        end
        local snapshot = ArenaSnapshot.capture(GD.session.run, GD)
        local left, leftError = ArenaSnapshot.toRun(snapshot, GD)
        local right, rightError = ArenaSnapshot.toRun(snapshot, GD)
        if not left or not right then
            M.ShowWarning(leftError or rightError or "竞技场构筑无效", nil, nil, true)
            return
        end
        left.layer, right.layer = GD.session.run.layer, GD.session.run.layer
        local ok, duel = pcall(ArenaDuel.new, left, right)
        if not ok then
            print("[arena] 初始化失败: " .. tostring(duel))
            M.ShowWarning("竞技场启动失败，请查看日志", nil, nil, true)
            return
        end
        arenaTestActive = true
        arenaFinishDelay = nil
        arenaCountdown = 3
        battle = duel
        refreshAutoStatsHud()
        local opponent = duel.monsters[1]
        opponent.__arenaPlayer = true
        duel.events.onAttack = function(index)
            playAct(index == 1 and duel.player or opponent, "attack")
        end
        duel.events.onCast = function(index)
            playAct(index == 1 and duel.player or opponent, "skill")
        end
        duel.events.onSkill = function(index, _, skill)
            local who = index == 1 and "我方" or "对手"
            if R.logLabel then R.logLabel:SetText(who .. "释放 " .. skill.name) end
        end
        duel.events.onHurt = function(index, damage)
            local unit = index == 1 and duel.player or opponent
            playAct(unit, "hurt")
            local x = index == 1 and HERO_X or (opponent._lay and opponent._lay.x or 800)
            local y = index == 1 and GEO.heroY or (opponent._lay and opponent._lay.y or 100)
            M.SpawnFloat(x, y - 30, "-" .. GD.fmtNum(damage), {255, 90, 90, 255}, false, false, nil, true)
            if index == 2 and opponent._w then
                local hp = math.max(0, opponent.hp / math.max(1, opponent.maxHp))
                opponent._w.props.hpFill:SetStyle({width = math.floor(hp * opponent._w.props.hpW)})
            end
        end
        duel.events.onHeal = function(index)
            if index == 2 and opponent._w then
                opponent._w.props.hpFill:SetStyle({width = math.floor(opponent.hp / math.max(1, opponent.maxHp) * opponent._w.props.hpW)})
            end
        end
        duel.events.onDodge = function(index)
            local x = index == 1 and HERO_X or (opponent._lay and opponent._lay.x or 800)
            local y = index == 1 and GEO.heroY or (opponent._lay and opponent._lay.y or 100)
            M.SpawnFloat(x, y - 30, "闪避", {210, 230, 255, 255}, false, false, nil, true)
        end
        duel.events.onFinish = function(winner)
            M.ShowTips(winner == 1 and "竞技场挑战胜利" or "竞技场挑战失败", nil, nil, true, 4)
            if R.logLabel then R.logLabel:SetText(winner == 1 and "竞技场：我方获胜" or "竞技场：对手获胜") end
            arenaFinishDelay = 1.5
        end
        M.InitScene(); rebuildMonsters(); M.RefreshAll(); M.RefreshSkillCd()
        R.arenaCountdownPanel = UI.Panel { position = "absolute", left = 300,
            top = math.max(8, math.floor(GEO.sceneH / 2 - 250)), width = 480, height = 96,
            zIndex = 50,
            justifyContent = "center", alignItems = "center", pointerEvents = "none" }
        R.arenaCountdownLabel = UI.Label { text = "竞技场挑战  3", fontSize = 40,
            fontColor = {255, 155, 32, 255}, textStroke = {width = 3, color = {0, 0, 0, 255}},
            fontWeight = "bold", pointerEvents = "none" }
        R.arenaCountdownPanel:AddChild(R.arenaCountdownLabel)
        R.scene:AddChild(R.arenaCountdownPanel)
        local userId = CloudSave.GetUserId()
        if userId and GetUserNickname then
            pcall(function()
                GetUserNickname({ userIds = {userId}, onSuccess = function(names)
                    if battle ~= duel or not arenaTestActive then return end
                    local name = names and names[1] and names[1].nickname
                    if type(name) ~= "string" or name == "" then return end
                    if R.arenaMyName then R.arenaMyName:SetText(name) end
                    if opponent._nameLabel then opponent._nameLabel:SetText(name .. "（镜像）") end
                end, onError = function() end })
            end)
        end
    end

    function M.StartArenaChallenge(entry)
        M.ShowWarning("竞技场服务尚未接入，暂不能挑战。", nil, nil, true)
    end

    function M.StopArenaTest(silent)
        if not arenaTestActive then return end
        arenaTestActive = false
        arenaFinishDelay = nil
        arenaCountdown = nil
        if GD.session.mode ~= "main" then
            GD.session.mode = "main"
            GD.session.run = GD.BuildMainRun()
        end
        M.NewBattle(); M.InitScene(); rebuildMonsters(); M.RefreshAll()
        refreshAutoStatsHud()
        if not silent then M.ShowTips("已退出竞技场", nil, nil, true) end
    ]====]
    end

    -- 仅供本地专用入口调用：真实战斗画面、两侧待机、按钮单次播放，完全不推进战斗。
    function M.PlaySkillEffectDemoHit(target,key)
        if not M.skillEffectDemo or not ctx.battle or not target or target.alive==false then return end
        ctx.feedback.playAct(target,"hurt") -- 复用受击动画/Spine双色白闪，播完自动回idle。
        Audio.PlaySfx("attack_basic")
        print("[SKILL_VFX_DEMO] hit "..tostring(key))
    end

    function M.ShowSkillEffectDemo()
        assert(ctx.common.showGmSettings(),"技能特效演示仅供本地预览")
        assert(ctx.battle and ctx.battle.monsters and ctx.battle.monsters[1],"演示需要已初始化的战斗")
        M.skillEffectDemo=true
        ctx.battle.monsters={ctx.battle.monsters[1]}
        ctx.battle.monsters[1].slot=1
        ctx.battle.action,ctx.battle.pendingCast,ctx.battle.castQueue=nil,nil,{}
        ctx.battle.player.adv=0
        ctx.actors.rebuildMonsters()
        if ctx.view.page_attr then ctx.view.page_attr:SetVisible(false) end
        if ctx.view.heroPage then ctx.view.heroPage:SetVisible(false) end
        local panel=UI.Panel{id="skill_effect_demo_panel",position="absolute",left=24,top=GEO.pageTop,
            width=W-48,height=ctx.height-GEO.pageTop-48,zIndex=150,backgroundColor={20,31,45,248},borderRadius=20}
        ctx.view.stage:AddChild(panel)
        panel:AddChild(UI.Label{text="技能特效预览",position="absolute",left=24,top=22,width=W-96,height=56,
            fontSize=38,fontColor=ctx.common.colors.gold,textAlign="center",pointerEvents="none"})
        panel:AddChild(UI.Label{text="两侧待机 · 点击单次播放 · 不产生伤害或存档",position="absolute",left=24,top=86,
            width=W-96,height=42,fontSize=24,fontColor=ctx.common.colors.white,textAlign="center",pointerEvents="none"})
        local choices={{1,"烈阳斩"},{2,"焚天诀"},{3,"血爆"},{8,"陨星坠"},{12,"剑刃风暴"},
            {13,"巨力破"},{14,"神罚"},{16,"断魂斩"},{7,"回春咒"},{4,"玄冰盾"}}
        M.skillEffectDemoButtons={}
        for i,choice in ipairs(choices) do
            local family,name=choice[1],choice[2]
            local col,row=(i-1)%3,math.floor((i-1)/3)
            local button=UI.Button{id="skill_effect_demo_"..family,text=name,position="absolute",
                left=24+col*328,top=154+row*110,width=310,height=88,fontSize=30,
                backgroundColor={50,74,102,255},textColor=ctx.common.colors.white,borderRadius=14,
                onClick=function()
                    M.SkillEffects.Reset(ctx.view.skillEffects)
                    if family==4 then
                        ctx.battle.player.shield=ctx.battle.player.maxHp
                    else
                        M.SkillEffects.Demo(ctx.view.skillEffects,family,ctx.battle.player,ctx.battle.monsters[1],M.PlaySkillEffectDemoHit)
                    end
                    M.ShowSkillShout(name,{255,220,120,255})
                    print("[SKILL_VFX_DEMO] play "..family.." "..name)
                end}
            ctx.common.bindPressFeedback(button,button)
            M.skillEffectDemoButtons[family]=button
            panel:AddChild(button)
        end
        panel:AddChild(UI.Button{id="skill_effect_demo_shield",text="护盾对位：开 / 关",position="absolute",left=24,top=614,
            width=476,height=76,fontSize=28,onClick=function()
                ctx.battle.player.shield=(ctx.battle.player.shield or 0)>0 and 0 or ctx.battle.player.maxHp
            end})
        panel:AddChild(UI.Button{id="skill_effect_demo_clear",text="清除特效",position="absolute",left=524,top=614,
            width=476,height=76,fontSize=28,onClick=function()M.SkillEffects.Clear(ctx.view.skillEffects);ctx.battle.player.shield=0 end})
        panel:AddChild(UI.Label{text="尺寸：陨星3倍 · 风暴2倍 · 其余攻击1.5倍\n播放1.5倍速 · 回春1.2倍 · 玄冰盾1倍",position="absolute",
            left=24,top=714,width=W-96,height=94,fontSize=25,fontColor={180,201,220,255},textAlign="center",pointerEvents="none"})
        return ctx.view.skillEffects
    end
end
