-- 确认框、玩法说明、新手引导、离线奖励和兑换。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")
local CloudSave = require("cloudsave")
local OfflineReward = require("offline_reward")
local RankCounters = require("rank_counters")

return function(M, ctx)
    local api = {}
    ctx.dialogs = api

    api.offlineRewardOverlay = nil
    local offlineRewardAmountLabel = nil
    api.newPlayerGuideOverlay = nil

    function M.ShowModal(title, body, action)
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
        local card = UI.Panel { width = 640, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 32,
            alignItems = "center", gap = 18, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
        card:AddChild(UI.Label { text = title, fontSize = 36, fontColor = { 60, 45, 20, 255 }, fontWeight = "bold" })
        card:AddChild(UI.Label { text = body, fontSize = 22, fontColor = { 60, 50, 40, 255 }, textAlign = "center", whiteSpace = "normal", maxLines = 8, lineHeight = 1.5 })
        local label = GD.TXT("btn_confirm")
        local btn = UI.Panel { width = 320, height = 66, justifyContent = "center", alignItems = "center", marginTop = 6 }
        local btnLabel = UI.Label { text = label, fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
        btn:AddChild(btnLabel)
        require("hero_scroll_skin").paint(btn, false, false, btnLabel)
        btn.props.onClick = function() overlay:Destroy() end
        ctx.common.bindPressFeedback(btn)
        card:AddChild(btn)
        overlay:AddChild(card)
        ctx.view.root:AddChild(overlay)
    end

    function M.ShowAttrDescription(attr, layout)
        if not ctx.view.root or not attr or not attr.desc or not layout then return end
        M.CloseSkillTip()
        local width, margin = math.min(900, ctx.width - 24), 12
        local desc, lines = ctx.skill_tips.buildSkillDescFlow(attr.desc, width - 32)
        local height = 32 + lines * math.ceil(Theme.FontSize(22) * 1.4)
        local x = math.max(margin, math.min(layout.x, ctx.width - width - margin))
        local y = layout.y - height - 8
        if y < margin then y = math.min(layout.y + layout.h + 8, ctx.height - height - margin) end
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height, zIndex = 300 }
        local card = UI.Panel { position = "absolute", left = x, top = y, width = width, height = height,
            backgroundColor = { 0, 0, 0, 210 }, borderRadius = 12, padding = 16 }
        card:AddChild(desc)
        overlay.props.onClick = function() M.CloseSkillTip() end
        card.props.onClick = function() end
        overlay:AddChild(card)
        ctx.skill_tips.activeSkillTip = overlay
        ctx.view.root:AddChild(overlay)
    end

    function M.ShowBalanceReport(title, rows, summary)
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 175 }, justifyContent = "center", alignItems = "center", zIndex = 210 }
        local card = UI.Panel { width = 960, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 24,
            alignItems = "center", gap = 10, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
        card:AddChild(UI.Label { text = title, fontSize = 29, fontColor = { 60, 45, 20, 255 }, fontWeight = "bold" })
        card:AddChild(UI.Label { text = summary, width = 900, fontSize = 17, fontColor = { 80, 65, 45, 255 },
            textAlign = "center", fontWeight = "bold" })
        local resultBox = UI.Panel { width = 900, flexDirection = "column", gap = 6, alignItems = "stretch" }
        for _, row in ipairs(rows) do
            local rowBox = UI.Panel { width = 900, flexDirection = "column", gap = 1, alignItems = "stretch" }
            rowBox:AddChild(UI.Label { text = row.summary, width = 900, fontSize = 16,
                fontColor = { 60, 50, 40, 255 }, whiteSpace = "nowrap" })
            rowBox:AddChild(UI.Label { text = row.points, width = 900, fontSize = 13,
                fontColor = { 105, 85, 60, 255 }, whiteSpace = "normal", maxLines = 1 })
            rowBox:AddChild(UI.Label { text = row.skills, width = 900, fontSize = 13,
                fontColor = { 105, 85, 60, 255 }, whiteSpace = "normal", maxLines = 2 })
            rowBox:AddChild(UI.Label { text = row.activeSkills, width = 900, fontSize = 13,
                fontColor = { 125, 95, 55, 255 }, whiteSpace = "normal", maxLines = 2 })
            resultBox:AddChild(rowBox)
        end
        card:AddChild(resultBox)
        card:AddChild(UI.Label { text = "按已清层数、波数、耗时排序；达标表示达到目标层", width = 900,
            fontSize = 14, fontColor = { 100, 85, 65, 255 }, textAlign = "center" })
        local btn = UI.Panel { width = 280, height = 58,
            justifyContent = "center", alignItems = "center" }
        local btnLabel = UI.Label { text = "关闭", fontSize = 23, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
        btn:AddChild(btnLabel)
        require("hero_scroll_skin").paint(btn, true, false, btnLabel)
        btn.props.onClick = function() overlay:Destroy() end
        card:AddChild(btn)
        overlay:AddChild(card)
        ctx.view.root:AddChild(overlay)
    end

    -- 通用双按钮选择弹窗（极限玩法说明等场景；body 支持换行）
    function M.ShowChoice(title, body, confirmLabel, onConfirm, options)
        options = options or {}
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
        local card = UI.Panel { width = 640, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 32,
            alignItems = "center", gap = 18, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
        card:AddChild(UI.Label { text = title, fontSize = 36, fontColor = { 60, 45, 20, 255 }, fontWeight = "bold" })
        card:AddChild(UI.Label { text = body, width = "100%", fontSize = 22, fontColor = { 60, 50, 40, 255 }, textAlign = "center", whiteSpace = "normal", maxLines = 10, lineHeight = 1.5 })
        local btnRow = UI.Row { gap = 20, marginTop = 6 }
        local function mkBtn(label, cb, secondary)
            local btn = UI.Panel { width = 270, height = 66, justifyContent = "center", alignItems = "center" }
            local btnLabel = UI.Label { text = label, fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
            btn:AddChild(btnLabel)
            require("hero_scroll_skin").paint(btn, secondary, false, btnLabel)
            btn.props.onClick = cb
            ctx.common.bindPressFeedback(btn)
            return btn
        end
        local resolved = false
        btnRow:AddChild(mkBtn(options.cancelLabel or "取消", function()
            if resolved then return end
            resolved = true; overlay:Destroy()
            if options.onCancel then options.onCancel() end
        end, true))
        btnRow:AddChild(mkBtn(confirmLabel or GD.TXT("btn_enter"), function()
            if resolved then return end
            resolved = true; overlay:Destroy(); onConfirm()
        end))
        card:AddChild(btnRow)
        overlay:AddChild(card)
        ctx.view.root:AddChild(overlay)
    end

    function M.ShowGameplayTips(parent, options)
        options = options or {}
        if options.trialIntro and ctx.view.trialIntroOverlay then return end
        local guideRoot = parent or ctx.view.root
        local unlock = assert(GD.cfg.modes.trial.unlockLayer, "trial 模式缺少 unlockLayer")
        local D = require("hero_dialog")
        local skin = require("hero_scroll_skin")
        local Help = require("hero_help_ui")
        local w, h = math.min(642, (ctx.width - 48) / 1.5), math.min(910, (ctx.height - 120) / 1.5)
        local bodyWidth, top = math.min(560, w - 76), options.trialIntro and 92 or 166
        local overlay = UI.Panel { id = options.trialIntro and "trial_intro_popup" or "gameplay_tips_popup", position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
        local card = UI.Panel { width = w * 1.5, height = h * 1.5 }
        skin.art(card, "hz_bg_01", w/2, h/2, w, h)
        D.put(card, D.label(options.trialIntro and "极限挑战规则" or "游戏指南", 34, "#FFFFFF", "#204E85"),
            w/2, 34, w-150, 60)
        local tabButtons = {}
        local pages = options.trialIntro and {} or { { "gameplay", "玩法" }, { "builds", "流派" }, { "attributes", "属性" } }
        for i, page in ipairs(pages) do
            local id, title = page[1], page[2]
            local step = bodyWidth / #pages
            local tab = D.put(card, UI.Panel { id = "guide_tab_" .. id },
                (w-bodyWidth)/2 + step * (i-0.5), 114, step-5, 52)
            local label = D.put(tab, D.label(title, 24), (step-5)/2, 26, step-12, 45)
            tabButtons[id] = {node=tab, label=label}
        end
        local view = h - top - 108
        local scroll = D.put(card, UI.ScrollView { id = "gameplay_tips_scroll",
            scrollY = true, showScrollbar = false, scrollbarInteractive = false }, w/2, top+view/2, bodyWidth, view)
        ctx.common.enableMousePanScroll(scroll)
        ctx.common.enableScrollInertia(scroll)
        local content
        local function showPage(id)
            if content then content:Destroy() end
            for tabId, button in pairs(tabButtons) do
                skin.paint(button.node, tabId ~= id, false, button.label)
            end
            local sections = {}
            local function add(text, heading, tone)
                if heading then
                    sections[#sections+1] = {text}
                    return
                end
                if #sections == 0 then sections[1] = {false} end
                local section = sections[#sections]
                -- 多段技能描述有时自带句号，再拼接分隔符会出现连续标点。
                text = text:gsub("。；", "；")
                section[#section+1] = tone == "warning" and "注意：" .. text or text
            end
            -- 首次挑战与游戏说明复用同一份规则、数值和段落样式。
            local function addTrialRules()
                if not options.trialIntro then add("极限挑战", true) end
                local trial = GD.cfg.modes.trial
                local balance = GD.cfg.trialBalance
                add(string.format("主线达到 %s 后解锁。每轮新挑战从第1层开始，初始获得%d属性点，使用独立的属性、技能和宝石背包。", require("hero_campaign").label(unlock), trial.trialBasePoints), false, "rule")
                add(string.format("战斗与倍速：每层%d波，默认免费%s倍速。极限倍速可独立切换，返回主线时恢复主线自己的倍速。",
                    GD.cfg.layers.trial.base[1].waveCount, ctx.speed.speedMultiplierText(GD.speedByCode[trial.defaultSpeedCode])), false, "rule")
                if not options.trialIntro then
                    add(string.format("怪物强度：生命、攻击和防御以最新主线为基准，额外倍率从第%d层的%g倍逐层提高，到第%d层达到%g倍并封顶。之后主线基础成长仍继续生效。",
                        balance.firstLayer, balance.firstMultiplier, balance.capLayer, balance.maxMultiplier), false, "rule")
                end
                add("切换与后台：进入极限时，主线暂停推进。切回主线后，本轮极限继续后台战斗；再次进入可接回最新层数、波次和血量。后台死亡后停止，不自动开启新一轮。", false, "rule")
                add("失败与重开：死亡后，本轮属性、技能和宝石背包重置；新一轮从第1层重新开始。历史最佳纪录和已结算给主线的奖励保留。")
                add("榜单纪录：每通关一层刷新最佳纪录时保存并上传榜单，死亡时补记同层波次，无需等整轮结束才更新成绩。")
                add("退出游戏：关闭游戏不会继续战斗，也不按失败结算；本轮进度不保留。")
            end
            if id == "trial" then
                addTrialRules()
            elseif id == "gameplay" then
                add("主线成长", true)
                if M.EquipmentEnabled() and M.realtimeMode() then
                    add('击败怪物获得装备，在征战页点击装备格可查看、穿戴或分解待选装备。')
                else add("击杀怪物获得属性点，在属性页自由分配。") end
                add("挑战当前层的波次，失败后可重新挑战并继续成长。")
                add("神通与宝石", true, "feature")
                add("在神通页查看和装配神通。宝石功能开放后，前往洞府的宝石页进行镶嵌和合成。")
                add("离线收益", true, "reward")
                if M.EquipmentEnabled() and M.realtimeMode() then
                    add('即时制不产生离线属性点，之前未领取的回合制收益仍会保留。',false,'reward')
                else
                    add(string.format("离线前 %d 分钟无收益，之后每分钟获得 1 点。", OfflineReward.graceSeconds / 60), false, "reward")
                    add("离线收益最多累积 " .. tostring(OfflineReward.maxPoints) .. " 点属性点。", false, "reward")
                end
                add("排行榜", true)
                add("主线达到 "..require("hero_campaign").label(RankCounters.unlockLayer).." 后可查看排行榜。")
                add("主线榜包含关卡榜、死亡榜和杀怪榜。死亡与击杀按主线累计次数从高到低排列。")
                addTrialRules()
            elseif id == "builds" then
                add("流派构建", true)
                add("不同流派各有所长，可根据喜欢的战斗风格选择。")
                add(M.EquipmentEnabled() and M.realtimeMode()
                    and '即时制流派用于选择技能，不自动分配属性点；日常自动构筑只补齐空槽。'
                    or '切换流派会重新分配全部属性点，可选择保留当前技能或按新流派替换；日常自动构筑只补齐空槽。')
                local descriptions = {
                    starter_safe = "兼顾生存与输出，依靠护盾、回复和反伤稳步推进。",
                    attack_cycle = "以快速普攻衔接连击和技能，持续压制敌人。",
                    crit_burst = "以暴击带动高伤害技能，追求短时间内的爆发输出。",
                    sustain_kill = "通过吸血、回复和击杀效果维持续航，擅长连续作战。",
                    hp_tank = "以高生命和防御承受伤害，配合反伤与回复展开持久战。",
                    speed_chain = "追求更快的行动节奏，以密集连击和闪避兼顾攻防。",
                    boss_break = "通过破甲削弱敌人防御，配合暴击与重击攻坚首领。",
                }
                for _, build in ipairs(GD.autoBuilds) do
                    add(build.name, true)
                    add(descriptions[build.id] or "暂无说明。")
                    if not (M.EquipmentEnabled() and M.realtimeMode()) then
                        add("自动加点：" .. GD.AutoBuildAllocationText(GD.session.run or {layer=1}, build.id))
                    end
                end
            elseif id == "attributes" then
                for _, attr in ipairs(GD.attrList) do
                    add(attr.name, true)
                    add(attr.desc or "暂无说明。")
                end
            end
            local body, _, visible = Help.content(bodyWidth, sections, "gameplay_tips_content", view)
            content = body
            scroll:SetStyle({height = visible * 1.5})
            scroll:AddChild(content)
            scroll:ScrollToTop()
        end
        for id, button in pairs(tabButtons) do
            local pageId = id
            button.node.props.onClick = function() showPage(pageId) end
            ctx.common.bindPressFeedback(button.node)
        end
        showPage(options.trialIntro and "trial" or "gameplay")
        local close = D.put(card, UI.Panel { id = options.trialIntro and "trial_intro_confirm" or "gameplay_tips_confirm",
            justifyContent = "center", alignItems = "center" }, w/2, h-60, options.trialIntro and 282 or 182, 60)
        local btnLabel = D.label(options.trialIntro and "知道了，开始挑战" or "知道了", 26)
        close:AddChild(btnLabel)
        skin.paint(close, false, false, btnLabel)
        local resolved = false
        close.props.onClick = function()
            if resolved then return end
            resolved = true
            if options.trialIntro then ctx.view.trialIntroOverlay = nil end
            overlay:Destroy()
            if options.onConfirm then options.onConfirm() end
        end
        ctx.common.bindPressFeedback(close)
        overlay:AddChild(card)
        guideRoot:AddChild(overlay)
        if options.trialIntro then ctx.view.trialIntroOverlay = overlay end
    end

    function M.ShowNewPlayerGuide()
        if not ctx.view.root or not GD.main or GD.main.newPlayerGuideDone then return false end
        if api.newPlayerGuideOverlay then return true end
        local guide = GD.NewPlayerGuideConfig()
        local overlay = UI.Panel { id = "new_player_guide", position = "absolute", left = 0, top = 0,
            width = ctx.width, height = ctx.height, backgroundColor = { 0, 0, 0, 185 },
            justifyContent = "center", alignItems = "center", zIndex = 2200 }
        api.newPlayerGuideOverlay = overlay
        local width = math.min(780, ctx.width - 48)
        local card = UI.Panel { width = width, backgroundColor = { 243, 233, 210, 255 },
            borderRadius = 22, padding = 32, alignItems = "center", gap = 20,
            borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
        card:AddChild(UI.Label { text = guide.title, fontSize = 36, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        local heroHeight = math.min(324, math.floor(ctx.height * 0.2))
        if ctx.actors.spineUsable(GD.cfg.monsters.spine.player) then
            card:AddChild(UI.Spine { src=GD.cfg.monsters.spine.player, animation=GD.cfg.monsters.spine.animPlayer.idle,
                loop=true, objectFit="contain", pma=false, width=math.floor(heroHeight * 2 / 3), height=heroHeight })
        end
        card:AddChild(UI.Label { text = guide.body, width = width - 88, fontSize = 27,
            fontColor = ctx.common.colors.ink, textAlign = "center", whiteSpace = "normal", maxLines = 3, lineHeight = 1.4 })
        card:AddChild(UI.Label { text = guide.rewardNote, width = width - 88, fontSize = 25,
            fontColor = { 92, 76, 53, 255 }, textAlign = "center", whiteSpace = "normal", maxLines = 2 })
        local errorLabel = UI.Label { text = "", fontSize = 25,
            fontColor = { 180, 55, 45, 255 }, textAlign = "center" }
        local choosing = false
        local function choose(useRecommended)
            if choosing or api.newPlayerGuideOverlay ~= overlay then return end
            choosing = true
            if not GD.CompleteNewPlayerGuide(useRecommended) then
                choosing = false
                errorLabel:SetText("保存失败，请重试选择。")
                return
            end
            api.newPlayerGuideOverlay = nil
            overlay:Destroy()
            ctx.settings.applyConfiguredAutoBuild(GD.session.run)
            M.RefreshAll()
            M.ShowTips(guide.battleTips, nil, nil, true, 6)
            CloudSave.Push("auto")
            M.ShowOfflineReward()
        end
        for _, option in ipairs({ { guide.manualText, false }, { guide.recommendedText, true } }) do
            local recommended = option[2]
            local button = UI.Panel { id = recommended and "new_player_recommended" or "new_player_manual",
                width = width - 88, height = 78,
                justifyContent = "center", alignItems = "center" }
            local btnLabel = UI.Label { text = option[1], fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
            button:AddChild(btnLabel)
            require("hero_scroll_skin").paint(button, not recommended, false, btnLabel)
            button.props.onClick = function() choose(recommended) end
            ctx.common.bindPressFeedback(button)
            card:AddChild(button)
        end
        card:AddChild(errorLabel)
        overlay:AddChild(card)
        ctx.view.root:AddChild(overlay)
        return true
    end

    function M.ShowOfflineReward()
        if M.EquipmentEnabled() and M.realtimeMode() then return false end
        local points = GD.main and tonumber(GD.main.pendingOfflinePoints) or 0
        if points <= 0 or not ctx.view.root then return false end
        if api.offlineRewardOverlay then
            if offlineRewardAmountLabel then offlineRewardAmountLabel:SetText("离线期间获得 " .. tostring(points) .. " 点属性点") end
            return true
        end
        local overlay = UI.Panel { id = "offline_reward_popup", position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 180 }, justifyContent = "center", alignItems = "center", zIndex = 2000 }
        api.offlineRewardOverlay = overlay
        local card = UI.Panel { width = math.min(700, ctx.width - 48), backgroundColor = { 243, 233, 210, 255 },
            borderRadius = 22, padding = 32, alignItems = "center", gap = 22,
            borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
        card:AddChild(UI.Label { text = "离线收益", fontSize = 36, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        offlineRewardAmountLabel = UI.Label { text = "离线期间获得 " .. tostring(points) .. " 点属性点", fontSize = 25,
            fontColor = ctx.common.colors.ink, whiteSpace = "normal", textAlign = "center" }
        card:AddChild(offlineRewardAmountLabel)
        card:AddChild(UI.Label { text = "离线超过 3 分钟后，每分钟 1 点，最多 600 点", fontSize = 25,
            fontColor = { 92, 76, 53, 255 }, textAlign = "center" })
        local button = UI.Panel { id = "offline_reward_claim", width = 280, height = 66, justifyContent = "center", alignItems = "center" }
        local btnLabel = UI.Label { text = "领取", fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
        button:AddChild(btnLabel)
        require("hero_scroll_skin").paint(button, false, false, btnLabel)
        local errorLabel = UI.Label { text = "", fontSize = 25, fontColor = { 180, 55, 45, 255 }, textAlign = "center" }
        local claiming = false
        button.props.onClick = function()
            if claiming then return end
            claiming = true
            local ok = GD.ClaimOfflineReward()
            if not ok then
                claiming = false
                errorLabel:SetText("保存失败，请重试领取。")
                return
            end
            api.offlineRewardOverlay = nil
            offlineRewardAmountLabel = nil
            overlay:Destroy()
            ctx.settings.applyConfiguredAutoBuild(GD.session.run)
            GD.SaveNow()
            M.RefreshAttr(); M.RefreshTop()
            CloudSave.Push("auto")
        end
        ctx.common.bindPressFeedback(button)
        card:AddChild(button); card:AddChild(errorLabel); overlay:AddChild(card); ctx.view.root:AddChild(overlay)
        return true
    end
end
