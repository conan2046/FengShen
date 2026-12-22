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
        local btn = UI.Panel { width = 320, height = 66, backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill", justifyContent = "center", alignItems = "center", marginTop = 6 }
        local btnLabel = UI.Label { text = label, fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
        btn:AddChild(btnLabel)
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
        local btn = UI.Panel { width = 280, height = 58, backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill",
            justifyContent = "center", alignItems = "center" }
        btn:AddChild(UI.Label { text = "关闭", fontSize = 23, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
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
        local function mkBtn(label, cb)
            local btn = UI.Panel { width = 270, height = 66, backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
            btn:AddChild(UI.Label { text = label, fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
            btn.props.onClick = cb
            ctx.common.bindPressFeedback(btn)
            return btn
        end
        local resolved = false
        btnRow:AddChild(mkBtn(options.cancelLabel or "取消", function()
            if resolved then return end
            resolved = true; overlay:Destroy()
            if options.onCancel then options.onCancel() end
        end))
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
        local cardWidth = math.min(930, ctx.width - 48)
        -- 沿用技能详情的数值流式排版；浅色纸底使用更深的强调色，保证可读。
        local tones = {
            body = {ink = {76, 64, 47, 255}, fill = {249, 243, 228, 255}, edge = {219, 208, 184, 255}},
            rule = {ink = {36, 82, 117, 255}, fill = {231, 237, 238, 255}, edge = {188, 205, 210, 255}},
            reward = {ink = {39, 102, 61, 255}, fill = {233, 241, 222, 255}, edge = {189, 208, 171, 255}},
            feature = {ink = {101, 65, 129, 255}, fill = {241, 232, 239, 255}, edge = {211, 192, 214, 255}},
            warning = {ink = {155, 52, 43, 255}, fill = {249, 231, 220, 255}, edge = {224, 184, 167, 255}},
        }
        local numberColor = {145, 82, 15, 255}
        local overlay = UI.Panel { id = options.trialIntro and "trial_intro_popup" or "gameplay_tips_popup", position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
        local card = UI.Panel { width = cardWidth, height = math.min(options.trialIntro and 1500 or 1200, ctx.height - 120),
            backgroundColor = { 243, 233, 210, 255 },
            borderRadius = 22, padding = 30, alignItems = "center", gap = 16,
            borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
        card:AddChild(UI.Label { text = options.trialIntro and "极限挑战规则" or "游戏指南", fontSize = 34, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        local legend = UI.Row { width = "100%", height = 25, gap = 20, justifyContent = "center", flexShrink = 0 }
        for _, item in ipairs({{"规则", tones.rule.ink}, {"数值", numberColor}, {"收益", tones.reward.ink}, {"注意", tones.warning.ink}}) do
            legend:AddChild(UI.Label { text = item[1], fontSize = 18, fontColor = item[2], fontWeight = "bold" })
        end
        if not options.trialIntro then card:AddChild(legend) end
        local tabs = UI.Row { width = "100%", height = 58, gap = 6 }
        local tabButtons = {}
        local pages = options.trialIntro and {} or { { "gameplay", "玩法" }, { "builds", "流派" }, { "attributes", "属性" },
            { "skills", "技能" }, { "gems", "宝石" } }
        for _, page in ipairs(pages) do
            local id, title = page[1], page[2]
            local tab = UI.Panel { id = "guide_tab_" .. id, flexGrow = 1, flexBasis = 0, height = 58,
                backgroundImage = "image/ui_btn_common.png", backgroundFit = "fill",
                justifyContent = "center", alignItems = "center" }
            tab:AddChild(UI.Label { text = title, fontSize = 22, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
            tabButtons[id] = tab
            tabs:AddChild(tab)
        end
        if not options.trialIntro then card:AddChild(tabs) end
        local scroll = UI.ScrollView { id = "gameplay_tips_scroll", width = "100%", flexGrow = 1, flexBasis = 0,
            scrollY = true, showScrollbar = false, scrollbarInteractive = false }
        ctx.common.enableMousePanScroll(scroll)
        ctx.common.enableScrollInertia(scroll)
        local content
        local function showPage(id)
            if content then content:Destroy() end
            content = UI.Panel { id = "gameplay_tips_content", width = "100%", gap = 12, paddingBottom = 12 }
            scroll:AddChild(content)
            for tabId, button in pairs(tabButtons) do
                button:SetStyle({ backgroundImage = tabId == id and "image/ui_btn_xuanzhong.png" or "image/ui_btn_common.png" })
            end
            local function add(text, heading, tone)
                local prefix, body = nil, text
                local split = not heading and string.find(text, "：", 1, true)
                if split and utf8.len(string.sub(text, 1, split - 1)) <= 12 then
                    prefix, body = string.sub(text, 1, split - 1), string.sub(text, split + #"：")
                end
                if not tone then
                    if prefix == "退出游戏" or prefix == "失败与重开" then tone = "warning"
                    elseif prefix == "转盘奖励" then tone = "reward"
                    elseif prefix == "触发方式" or prefix == "适用条件" then tone = "feature"
                    else tone = heading and "rule" or "body" end
                end
                local style = assert(tones[tone], "指南段落颜色不存在: " .. tostring(tone))
                if heading then
                    local row = UI.Row { width = "100%", padding = 12, gap = 12, alignItems = "center",
                        borderRadius = 8, backgroundColor = style.fill, flexShrink = 0 }
                    row:AddChild(UI.Panel { width = 5, height = 30, backgroundColor = style.ink, borderRadius = 2, flexShrink = 0 })
                    row:AddChild(UI.Label { text = text, fontSize = 26, fontColor = style.ink, fontWeight = "bold",
                        flexGrow = 1, flexBasis = 0, whiteSpace = "normal" })
                    content:AddChild(row)
                    return
                end
                local paragraph = UI.Panel { width = "100%", padding = 12, gap = 7, flexShrink = 0,
                    borderRadius = 8, borderWidth = 1, borderColor = style.edge, backgroundColor = style.fill }
                if prefix then
                    local header = UI.Row { gap = 8, alignItems = "center", flexShrink = 0 }
                    header:AddChild(UI.Panel { width = 4, height = 22, backgroundColor = style.ink, borderRadius = 2, flexShrink = 0 })
                    header:AddChild(UI.Label { text = prefix, fontSize = 21, fontColor = style.ink, fontWeight = "bold" })
                    paragraph:AddChild(header)
                end
                local flow = ctx.skill_tips.buildSkillDescFlow(body, math.max(120, cardWidth - 132), {
                    fontSize = 22, fontColor = tone == "warning" and style.ink or tones.body.ink,
                    numberColor = numberColor, segmentPadding = 3, breakOnSemicolon = false,
                })
                paragraph:AddChild(flow)
                content:AddChild(paragraph)
            end
            -- 首次挑战与游戏说明复用同一份规则、数值和段落样式。
            local function addTrialRules()
                if not options.trialIntro then add("极限挑战", true) end
                local trial = GD.cfg.modes.trial
                local balance = GD.cfg.trialBalance
                add(string.format("解锁与开局：主线达到第%d层后解锁。每轮新挑战从第1层开始，初始获得%d属性点，使用独立的属性、技能和宝石背包。", unlock, trial.trialBasePoints), false, "rule")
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
                    add('击杀怪物获得修为与装备材料；在装备页穿戴、强化和镶嵌，修为足够时突破。')
                else add("击杀怪物获得属性点，在属性页自由分配。") end
                add("挑战当前层的波次，失败后可重新挑战并继续成长。")
                add("技能与宝石", true, "feature")
                add("技能书可装备和合成；技能槽随主线层数逐步解锁。")
                add("主线达到第 " .. tostring(M.Evolution.config.unlockLayer) .. " 层后，将解锁「技能进化」功能。", false, "feature")
                add("宝石可镶嵌在技能槽，为对应技能提供额外效果。")
                add("自动合成", true)
                add("主线达到第 " .. tostring(GD.cfg.global.autoSynthUnlockLayer) .. " 层后，技能、宝石背包的「一键合成」改为「自动合成」，两个勾选开关独立生效并保存。", false, "rule")
                add("勾选后，每次获得对应资源都会检查合成，并连续合成至当前可达到的最高品质；开启时也会检查已有背包。材料数量和品质解锁条件沿用原合成规则。")
                add("自动合成只消耗背包中未锁定的物品，已装备技能和已镶嵌宝石不参与；取消勾选即可停止。30层前勾选只影响拖拽批量合成。", false, "warning")
                add("离线收益", true, "reward")
                if M.EquipmentEnabled() and M.realtimeMode() then
                    add('即时制不产生离线属性点，之前未领取的回合制收益仍会保留。',false,'reward')
                else
                    add(string.format("离线前 %d 分钟无收益，之后每分钟获得 1 点。", OfflineReward.graceSeconds / 60), false, "reward")
                    add("离线收益最多累积 " .. tostring(OfflineReward.maxPoints) .. " 点属性点。", false, "reward")
                end
                add("排行榜", true)
                add("主线达到第 " .. tostring(RankCounters.unlockLayer) .. " 层后可查看排行榜。")
                add("主线榜包含层数榜、死亡榜和杀怪榜；死亡与击杀按主线累计次数从高到低排列。")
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
                add("属性", true)
                for _, attr in ipairs(GD.attrList) do
                    add(attr.name, true)
                    add(attr.desc or "暂无说明。")
                end
            elseif id == "skills" then
                add("技能", true)
                add("以下展示各技能最低品质的配置说明，不同品质的具体数值以游戏内技能详情为准。")
                local families, order = {}, {}
                for _, skill in ipairs(GD.cfg.skills.list) do
                    local key = skill.familyId or skill.id
                    local current = families[key]
                    if not current then order[#order + 1] = key end
                    if not current or (GD.qOrder[skill.quality] or 0) < (GD.qOrder[current.quality] or 0) then families[key] = skill end
                end
                for _, key in ipairs(order) do
                    local skill = families[key]
                    local quality = GD.qById[skill.quality]
                    add(skill.name .. (quality and "（" .. quality.name .. "）" or ""), true)
                    add("触发方式：" .. GD.skillTriggerText(skill))
                    add(GD.skillDescription(skill))
                    add(GD.skillGemAdvice(skill))
                end
            elseif id == "gems" then
                add("宝石", true)
                add("点击上阵技能的空孔，选择适用的宝石并确认镶嵌。同槽类型不可重复。换技能后宝石留在原槽，不适用时会提示。")
                local settings = GD.cfg.gems.settings
                if settings then
                    add(string.format("第 2 孔第 %d 层解锁，第 3、4 孔分别在第 %d、%d 层解锁。",
                        settings.secondSocketLayer, settings.thirdSocketLayer, settings.fourthSocketLayer))
                end
                add("以下为各类型最低品质效果；实际数值以宝石详情为准。")
                local seen = {}
                for _, gem in ipairs(GD.cfg.gems.list) do
                    if not seen[gem.kind] then
                        seen[gem.kind] = true
                        add(gem.name, true)
                        add(ctx.skill_tips.gemEffectText(gem))
                        add("适用条件：" .. GD.gemRequirementText(gem))
                        add(GD.gemCompatibleSkillText(gem))
                    end
                end
            end
            scroll:ScrollToTop()
        end
        for id, button in pairs(tabButtons) do
            local pageId = id
            button.props.onClick = function() showPage(pageId) end
            ctx.common.bindPressFeedback(button)
        end
        showPage(options.trialIntro and "trial" or "gameplay")
        card:AddChild(scroll)
        local close = UI.Panel { id = options.trialIntro and "trial_intro_confirm" or nil,
            width = options.trialIntro and 360 or 260, height = 66, backgroundImage = "image/ui_btn_xuanzhong.png",
            backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
        close:AddChild(UI.Label { text = options.trialIntro and "知道了，开始挑战" or "知道了", fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        local resolved = false
        close.props.onClick = function()
            if resolved then return end
            resolved = true
            if options.trialIntro then ctx.view.trialIntroOverlay = nil end
            overlay:Destroy()
            if options.onConfirm then options.onConfirm() end
        end
        ctx.common.bindPressFeedback(close)
        card:AddChild(close); overlay:AddChild(card); guideRoot:AddChild(overlay)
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
        card:AddChild(UI.Label { text = guide.rewardNote, width = width - 88, fontSize = 20,
            fontColor = { 92, 76, 53, 255 }, textAlign = "center", whiteSpace = "normal", maxLines = 2 })
        local errorLabel = UI.Label { text = "", fontSize = 20,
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
                width = width - 88, height = 78, backgroundImage = "image/ui_btn_xuanzhong.png",
                -- RenderSlicedImage 按数组读取：上、右、下、左（命名字段不会生效）。
                backgroundFit = "sliced", backgroundSlice = { 20, 60, 20, 60 },
                justifyContent = "center", alignItems = "center" }
            button:AddChild(UI.Label { text = option[1], fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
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
        card:AddChild(UI.Label { text = "离线超过 3 分钟后，每分钟 1 点，最多 600 点", fontSize = 20,
            fontColor = { 92, 76, 53, 255 }, textAlign = "center" })
        local button = UI.Panel { id = "offline_reward_claim", width = 280, height = 66, backgroundImage = "image/ui_btn_xuanzhong.png",
            backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
        button:AddChild(UI.Label { text = "领取", fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        local errorLabel = UI.Label { text = "", fontSize = 20, fontColor = { 180, 55, 45, 255 }, textAlign = "center" }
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
            if ctx.battle and ctx.battle.state ~= "crazyTime" then ctx.battle:restoreCrazyTime() end
        end
        ctx.common.bindPressFeedback(button)
        card:AddChild(button); card:AddChild(errorLabel); overlay:AddChild(card); ctx.view.root:AddChild(overlay)
        return true
    end

    -- 两类物品使用同一品质兑换比例，仅处理主线背包中的未锁定实例。
    function M.ShowExchange()
        if M.EquipmentEnabled() and M.realtimeMode() then M.ShowWarning('即时制不使用属性点兑换',nil,nil,true);return end
        if not ctx.view.root or not GD.main or not GD.main.exchangeUnlocked then return end
        if GD.session.mode ~= "main" then M.ShowWarning("请返回主线后兑换", nil, nil, true); return end
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
        local card = UI.Panel { width = 820, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 26,
            alignItems = "center", gap = 8, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
        card:AddChild(UI.Label { text = "兑换属性点", fontSize = 32, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        card:AddChild(UI.Label { text = "仅消耗背包物品，已锁定技能不会被兑换", fontSize = 18, fontColor = ctx.common.colors.ink })
        for _, kind in ipairs({ "skill", "gem" }) do
            card:AddChild(UI.Label { text = kind == "skill" and "技能" or "宝石", fontSize = 23,
                fontColor = ctx.common.colors.ink, fontWeight = "bold", alignSelf = "flex-start" })
            for _, q in ipairs(GD.qList) do
                if GD.ExchangeQualityAllowed(q.id) then
                    local available = GD.ExchangeAvailable(kind, q.id)
                    local row = UI.Row { width = 750, height = 58, gap = 10, alignItems = "center" }
                    row:AddChild(UI.Label { text = string.format("%s %d 个 = %d 个属性点", q.name,
                        q.exchangeCount, q.exchangePoints), width = 390, fontSize = 21, fontColor = q.rgba })
                    local button = UI.Panel { width = 180, height = 52, backgroundImage = "image/ui_btn_xuanzhong.png",
                        backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
                    button:AddChild(UI.Label { text = "兑换", fontSize = 22, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
                    button.props.onClick = function()
                        if GD.ExchangeAvailable(kind, q.id) < q.exchangeCount then
                            M.ShowWarning("可兑换数量不足", nil, nil, true); return
                        end
                        M.ShowChoice("确认兑换", string.format("消耗 %d 个%s%s，获得 %d 属性点。",
                            q.exchangeCount, q.name, kind == "skill" and "技能" or "宝石", q.exchangePoints), "兑换", function()
                            local ok, result = GD.ExchangeReward(kind, q.id)
                            if not ok then M.ShowWarning(result, nil, nil, true); return end
                            overlay:Destroy()
                            M.RefreshAttr(); M.RefreshTop(); M.RefreshBag(); M.RefreshGemBag()
                            M.ShowTips("获得 " .. result .. " 属性点", nil, nil, true)
                            M.ShowExchange()
                        end)
                    end
                    ctx.common.bindPressFeedback(button)
                    row:AddChild(button)
                    row:AddChild(UI.Label { text = "可用 " .. available, width = 130, fontSize = 19, fontColor = ctx.common.colors.ink })
                    card:AddChild(row)
                end
            end
        end
        local close = UI.Panel { width = 220, height = 58, marginTop = 8, backgroundImage = "image/ui_btn_xuanzhong.png",
            backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
        close:AddChild(UI.Label { text = "关闭", fontSize = 23, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        close.props.onClick = function() overlay:Destroy() end
        ctx.common.bindPressFeedback(close)
        card:AddChild(close)
        overlay:AddChild(card)
        ctx.view.root:AddChild(overlay)
    end
end
