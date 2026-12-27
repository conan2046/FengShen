-- 战斗测试、方案与模拟结果。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local GD = require("gamedata")
local Battle = require("battle")
local BalanceSim = require("balance_sim")
local A = GD.cfg.assets

return function(M, ctx)
    local api = {}
    ctx.simulation = api

    local battleTestResumeBattle = nil
    local battleTestNextUid = nil
    local battleTestNextGemUid = nil
    api.battleTestLayer = 1
    local battleTestScenario = "preset:1"
    local battleTestCustomRun = nil
    local battleTestLog = {}
    local copyTestRun

    api.balanceJob = nil
    local balanceBatchIndex = 1
    local balanceBudgetIndex = 1
    local balanceRunSerial = 0

    local SIM_BUILD_LABELS = {
        boss_break = "破王构筑",
        sustain_kill = "击杀续航",
        attack_cycle = "攻击循环",
        starter_safe = "稳定生存",
        hp_tank = "生命坦克",
        crit_burst = "暴击爆发",
        speed_chain = "速度连击",
    }
    local SIM_PROFILE_LABELS = {
        starter = "初期档",
        mid = "中期档",
        late = "后期档",
    }
    local SIM_PROFILE_POINTS = {
        starter = "生命20 / 攻击20 / 防御5 / 速度5",
        mid = "生命45 / 攻击70 / 防御20 / 速度15",
        late = "生命80 / 攻击150 / 防御35 / 速度35 / 暴击10",
    }

    local function simSkillNames(build)
        local names = {}
        for sid in string.gmatch(build or "", "[^+]+") do
            local sk = GD.skillsById[sid]
            names[#names + 1] = sk and sk.name or sid
        end
        return table.concat(names, "、")
    end

    function M.simAllocText(alloc)
        if not alloc then return "未记录" end
        return string.format("生命%d / 攻击%d / 防御%d / 速度%d / 暴击%d",
            alloc.hp or 0, alloc.atk or 0, alloc.def or 0, alloc.spd or 0, alloc.crit or 0)
    end

    function M.showBalanceResults(buildResults, batchIndex, pointBudget)
        local rows = {}
        table.sort(buildResults, function(a, b)
            if a.layers ~= b.layers then return a.layers > b.layers end
            if a.wave ~= b.wave then return a.wave > b.wave end
            return a.seconds < b.seconds
        end)
        for i = 1, math.min(10, #buildResults) do
            local m = buildResults[i]
            local status = m.status == "达成属性点" and "属性点达成" or "保险上限"
            rows[#rows + 1] = {
                summary = string.format("%d. %s / %s    已清%d层 · 第%d波 · 属性点%d/%d · %s",
                    i, SIM_BUILD_LABELS[m.buildName] or m.buildName,
                    SIM_PROFILE_LABELS[m.profile] or m.profile,
                    m.layers, m.wave, m.earnedPoints or 0, pointBudget or m.attributeBudget or 0, status),
                points = "加点比例：" .. (SIM_PROFILE_POINTS[m.profile] or "未配置") .. " · 最终分配：" .. M.simAllocText(m.alloc) .. " · 死亡重试：" .. (m.retries or 0) .. "次",
                skills = "技能配置：" .. simSkillNames(m.build),
                activeSkills = m.unlockedSlots > 0 and ("实际生效：" .. simSkillNames(m.activeBuild))
                    or ("实际生效：无（当前仅解锁0/" .. GD.skillSlotCount() .. "个技能槽）"),
                unlockedSlots = m.unlockedSlots,
            }
        end
        local reached = 0
        for _, m in ipairs(buildResults) do if m.status == "达成属性点" then reached = reached + 1 end end
        print(string.format("[战斗诊断] 批次结算 批次=%d/7 属性点=%d 结果数=%d 达成=%d 未达成=%d",
            batchIndex or 1, pointBudget or 0, #buildResults, reached, #buildResults - reached))
        for _, m in ipairs(buildResults) do
            print(string.format("[战斗诊断] 批次结果 批次=%d/7 属性点=%d 构筑=%s 档位=%s 层=%d 波=%d 已获点=%d 状态=%s 重试=%d 技能槽=%d/%d",
                batchIndex or 1, pointBudget or 0, m.buildName or "未知", m.profile or "未知",
                m.layers or 0, m.wave or 0, m.earnedPoints or 0, m.status or "未知",
                m.retries or 0, m.unlockedSlots or 0, GD.skillSlotCount()))
        end
        M.ShowBalanceReport(string.format("战斗模拟器（属性点%d · 第%d/7批）", pointBudget or 0, batchIndex or 1), rows,
            string.format("共%d组：属性点达成%d · 未达成%d", #buildResults, reached, #buildResults - reached))
    end

    function M.OnSysBtn()
        if ctx.battleTestActive then return end
        -- 每批只测试一套技能构筑的三个加点档位，避免远程预览一次运行过长。
        if api.balanceJob then return end
        local batch = balanceBatchIndex
        local budgets = BalanceSim.AttributePointBudgets()
        local pointBudget = budgets[balanceBudgetIndex] or budgets[1]
        balanceBatchIndex = (balanceBatchIndex % 7) + 1
        if balanceBatchIndex == 1 then balanceBudgetIndex = (balanceBudgetIndex % #budgets) + 1 end
        local startIndex = (batch - 1) * 3 + 1
        balanceRunSerial = balanceRunSerial + 1
        api.balanceJob = { index = startIndex, endIndex = startIndex + 2, total = 3, results = {}, batch = batch, pointBudget = pointBudget, serial = balanceRunSerial }
        print(string.format("[战斗诊断] 模拟器开始 流水号=%d 属性点=%d 第%d/7批 索引=%d-%d 共3组",
            balanceRunSerial, pointBudget, batch, startIndex, startIndex + 2))
        M.ShowTips(string.format("战斗模拟器正在计算属性点%d，第%d/7批，请稍候", pointBudget, batch), nil, nil, true)
    end

    -- ============================================================================
    -- 单场战斗测试：独立战斗副本，不写入正式存档；支持63组方案与自定义构筑。
    -- ============================================================================
    function api.buildBattleTestPage()
        local page = ctx.common.makePageFrame()
        local head = UI.Row { height = 56, alignItems = "center", justifyContent = "space-between" }
        local back = UI.Panel { width = 150, height = 54, backgroundImage = A.ui_dropdown_bg,
            backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
        back:AddChild(UI.Label { text = "返回设置", fontSize = 20, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        back.props.onClick = function() M.ShowPage("auto_push_settings") end
        head:AddChild(back)
        head:AddChild(UI.Label { text = "单场战斗测试", fontSize = 27, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        page:AddChild(head)
        page:AddChild(UI.Label { text = "选择构筑与层数，点击开始后播放本场战斗过程。测试不会修改正式存档。",
            height = 42, fontSize = 17, fontColor = { 92, 76, 53, 255 }, whiteSpace = "normal", maxLines = 2 })

        local scenarioRow = UI.Row { height = 56, alignItems = "center", gap = 10 }
        scenarioRow:AddChild(UI.Label { text = "测试构筑", fontSize = 20, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        local scenarioButton = UI.Panel { flexGrow = 1, height = 52, backgroundColor = { 255, 255, 255, 245 },
            borderRadius = 9, borderWidth = 1, borderColor = { 180, 165, 140, 255 },
            justifyContent = "center", paddingLeft = 12, paddingRight = 12 }
        ctx.view.battleTestScenarioLabel = UI.Label { text = "", width = "100%", fontSize = 18,
            fontColor = ctx.common.colors.ink, fontWeight = "bold", whiteSpace = "nowrap", overflow = "hidden" }
        scenarioButton:AddChild(ctx.view.battleTestScenarioLabel)
        scenarioButton.props.onClick = function() M.ShowPage("battle_test_scenarios") end
        scenarioRow:AddChild(scenarioButton)
        page:AddChild(scenarioRow)

        local layerRow = UI.Row { height = 54, alignItems = "center", justifyContent = "center", gap = 9 }
        layerRow:AddChild(UI.Label { text = "选择层数", fontSize = 21, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        local layerValue = UI.TextField { value = "1", placeholder = "输入层数", width = 124, height = 46,
            maxLength = 8, fontSize = 21, textColor = ctx.common.colors.ink, backgroundColor = { 255, 255, 255, 245 },
            borderRadius = 8, borderWidth = 1, borderColor = { 180, 165, 140, 255 },
            onSubmit = function(self, value)
                if ctx.battleTestActive then return end
                local parsed = tonumber(value)
                if not parsed or parsed < 1 or parsed % 1 ~= 0 then
                    ctx.view.battleTestStatus:SetText("请输入正整数层数")
                    self:SetValue(tostring(api.battleTestLayer))
                    return
                end
                api.battleTestLayer = parsed
                self:SetValue(tostring(api.battleTestLayer))
                M.RefreshBattleTest()
            end }
        ctx.settings.centerInputText(layerValue)
        ctx.view.battleTestLayerValue = layerValue
        local layerUnit = UI.Label { text = "层", fontSize = 20, fontColor = ctx.common.colors.ink }
        local function applyLayerDelta(delta)
            if ctx.battleTestActive then return end
            api.battleTestLayer = math.max(1, api.battleTestLayer + delta)
            M.RefreshBattleTest()
        end
        local function layerButton(delta)
            local button = UI.Panel { width = 48, height = 46 }
            require("hero_dialog").symbol(button,delta<0 and "minus" or "plus",16,23/1.5,28)
            button.props.onClick = function() applyLayerDelta(delta) end
            return button
        end
        local applyLayer = UI.Panel { width = 66, height = 46, borderRadius = 9, backgroundColor = ctx.common.rgba(ctx.common.colors.navy),
            justifyContent = "center", alignItems = "center" }
        applyLayer:AddChild(UI.Label { text = "确定", fontSize = 18, fontColor = ctx.common.colors.white, fontWeight = "bold" })
        applyLayer.props.onClick = function() layerValue.props.onSubmit(layerValue, layerValue:GetValue()) end
        layerRow:AddChild(layerButton(-1)); layerRow:AddChild(layerValue); layerRow:AddChild(layerUnit)
        layerRow:AddChild(applyLayer); layerRow:AddChild(layerButton(1))
        page:AddChild(layerRow)

        local attrPanel = UI.Panel { height = 158, flexDirection = "column", gap = 5, padding = 7,
            backgroundColor = { 255, 248, 230, 245 }, borderRadius = 9 }
        attrPanel:AddChild(UI.Label { text = "属性点数据", height = 22, fontSize = 17, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        ctx.view.battleTestAttrLabels = {}
        for first = 1, #GD.attrList, 4 do
            local row = UI.Row { height = 36, gap = 5, alignItems = "center" }
            for i = first, math.min(first + 3, #GD.attrList) do
                local attr = GD.attrList[i]
                local cell = UI.Panel { flexGrow = 1, flexBasis = 0, height = 34,
                    paddingLeft = 6, backgroundColor = { 255, 255, 255, 230 }, borderRadius = 6,
                    justifyContent = "center" }
                local value = UI.Label { text = "", width = "100%", fontSize = 14,
                    fontColor = ctx.common.colors.ink, whiteSpace = "nowrap", overflow = "hidden" }
                ctx.view.battleTestAttrLabels[attr.id] = value
                cell:AddChild(value); row:AddChild(cell)
            end
            attrPanel:AddChild(row)
        end
        page:AddChild(attrPanel)

        local actionRow = UI.Row { height = 54, alignItems = "center", gap = 10 }
        local start = UI.Panel { flexGrow = 1, height = 52, backgroundColor = ctx.common.rgba(ctx.common.colors.blue), borderRadius = 12,
            justifyContent = "center", alignItems = "center" }
        start:AddChild(UI.Label { text = "开始战斗", fontSize = 23, fontColor = ctx.common.colors.white, fontWeight = "bold" })
        start.props.onClick = function() M.StartBattleTest() end
        actionRow:AddChild(start)
        local stop = UI.Panel { width = 126, height = 52, backgroundColor = ctx.common.rgba(ctx.common.colors.navy), borderRadius = 12,
            justifyContent = "center", alignItems = "center" }
        stop:AddChild(UI.Label { text = "结束测试", fontSize = 20, fontColor = ctx.common.colors.white, fontWeight = "bold" })
        stop.props.onClick = function() M.StopBattleTest(); M.ShowPage("auto_push_settings") end
        actionRow:AddChild(stop)
        page:AddChild(actionRow)
        if ctx.common.showGmSettings() then
            local feedbackTest = UI.Panel { height = 48, backgroundColor = ctx.common.rgba(ctx.common.colors.gold), borderRadius = 10,
                justifyContent = "center", alignItems = "center" }
            feedbackTest:AddChild(UI.Label { text = "100层 · 圣品暴击流（7技能）", fontSize = 21,
                fontColor = ctx.common.colors.ink, fontWeight = "bold" })
            feedbackTest.props.onClick = function() M.StartCriticalFeedbackTest() end
            page:AddChild(feedbackTest)
        end
        ctx.view.battleTestStatus = UI.Label { text = "等待开始", height = 28, fontSize = 16,
            fontColor = { 92, 76, 53, 255 }, whiteSpace = "nowrap" }
        page:AddChild(ctx.view.battleTestStatus)
        local logFrame = UI.Panel { flexGrow = 1, flexBasis = 0, backgroundColor = { 22, 31, 39, 245 },
            borderRadius = 10, padding = 9, flexDirection = "column" }
        local logScroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
        ctx.view.battleTestLogScroll = logScroll
        ctx.view.battleTestLogLabel = UI.Label { text = "战斗详情将在这里逐条显示。", fontSize = 15,
            fontColor = { 230, 235, 238, 255 }, whiteSpace = "normal", lineHeight = 1.3 }
        logScroll:AddChild(ctx.view.battleTestLogLabel); logFrame:AddChild(logScroll); page:AddChild(logFrame)
        return page
    end

    function api.buildBattleTestScenarioPage()
        local page = ctx.common.makePageFrame()
        local head = UI.Row { height = 56, alignItems = "center", justifyContent = "space-between" }
        head:AddChild(UI.Label { text = "选择战斗构筑", fontSize = 27, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        local back = UI.Panel { width = 150, height = 52, backgroundImage = A.ui_dropdown_bg,
            backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
        back:AddChild(UI.Label { text = "返回", fontSize = 22, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        back.props.onClick = function() M.ShowPage("battle_test") end
        head:AddChild(back); page:AddChild(head)
        page:AddChild(UI.Label { text = "可选63组测试方案、当前配装或自定义模式。", height = 34,
            fontSize = 18, fontColor = { 92, 76, 53, 255 } })
        local scroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
        local list = UI.Panel { flexDirection = "column", gap = 5, paddingBottom = 10 }
        local function addOption(value, label)
            local button = UI.Panel { height = 56, backgroundColor = battleTestScenario == value and ctx.common.rgba(ctx.common.colors.blue) or { 255, 255, 255, 245 },
                borderRadius = 8, borderWidth = 1, borderColor = { 190, 178, 155, 255 },
                justifyContent = "center", paddingLeft = 15, paddingRight = 12 }
            button:AddChild(UI.Label { text = label, width = "100%", fontSize = 19,
                fontColor = battleTestScenario == value and ctx.common.colors.white or ctx.common.colors.ink, fontWeight = "bold", whiteSpace = "nowrap" })
            button.props.onClick = function()
                battleTestScenario = value
                if value == "custom" then
                    if not battleTestCustomRun then battleTestCustomRun = copyTestRun(GD.session.run) end
                    M.ShowPage("battle_test_custom")
                else M.ShowPage("battle_test") end
            end
            list:AddChild(button)
        end
        addOption("custom", "自定义模式　·　编辑属性与技能")
        addOption("current", "沿用当前配装")
        for i = 1, BalanceSim.TestScenarioCount() do
            local scenario = BalanceSim.GetTestScenarioInfo(i)
            addOption("preset:" .. i, string.format("%02d　%s %s　·　%d点",
                i, SIM_BUILD_LABELS[scenario.buildName] or scenario.buildName,
                SIM_PROFILE_LABELS[scenario.profile] or scenario.profile, scenario.pointBudget))
        end
        scroll:AddChild(list); page:AddChild(scroll)
        return page
    end

    function api.buildBattleTestCustomPage()
        local page = ctx.common.makePageFrame()
        local head = UI.Row { height = 54, alignItems = "center", justifyContent = "space-between" }
        head:AddChild(UI.Label { text = "自定义战斗构筑", fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        local done = UI.Panel { width = 150, height = 50, backgroundColor = ctx.common.rgba(ctx.common.colors.blue), borderRadius = 11,
            justifyContent = "center", alignItems = "center" }
        done:AddChild(UI.Label { text = "完成设置", fontSize = 20, fontColor = ctx.common.colors.white, fontWeight = "bold" })
        done.props.onClick = function() M.ShowPage("battle_test") end
        head:AddChild(done); page:AddChild(head)
        page:AddChild(UI.Label { text = "仅影响本场测试，不修改正式存档。", height = 30, fontSize = 17, fontColor = { 92, 76, 53, 255 } })
        local scroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
        local content = UI.Panel { flexDirection = "column", gap = 4, paddingBottom = 10 }
        content:AddChild(UI.Label { text = "属性分配（每次10点）", height = 30, fontSize = 18, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        ctx.view.battleTestCustomAttrLabels = {}
        local function attrButton(id, delta)
            local button = UI.Panel { width = 60, height = 40, paddingLeft = 32, justifyContent = "center", alignItems = "center",
                onClick = function() M.ChangeBattleTestAttr(id, delta) end }
            require("hero_dialog").symbol(button,delta<0 and "minus" or "plus",11,20/1.5,21)
            button:AddChild(UI.Label { text = tostring(math.abs(delta)), fontSize = 17, fontColor = ctx.common.colors.ink, pointerEvents = "none" })
            return button
        end
        local function editButton(text, callback)
            local button = UI.Panel { width = 60, height = 40, backgroundColor = ctx.common.rgba(ctx.common.colors.blue), borderRadius = 8,
                justifyContent = "center", alignItems = "center" }
            button:AddChild(UI.Label { text = text, fontSize = 19, fontColor = ctx.common.colors.white, fontWeight = "bold" })
            button.props.onClick = callback
            return button
        end
        for _, attr in ipairs(GD.attrList) do
            local row = UI.Row { height = 44, alignItems = "center", gap = 8 }
            row:AddChild(UI.Label { text = attr.name, width = 190, fontSize = 17, fontColor = ctx.common.colors.ink })
            row:AddChild(attrButton(attr.id, -10))
            local value = UI.Label { text = "0", width = 100, textAlign = "center", fontSize = 18, fontColor = ctx.common.colors.ink }
            ctx.view.battleTestCustomAttrLabels[attr.id] = value
            row:AddChild(value); row:AddChild(attrButton(attr.id, 10))
            content:AddChild(row)
        end
        content:AddChild(UI.Label { text = "技能槽（点击左右切换）", height = 32, fontSize = 18, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        ctx.view.battleTestCustomSkillLabels = {}
        for slot = 1, GD.skillSlotCount() do
            local row = UI.Row { height = 48, alignItems = "center", gap = 8 }
            row:AddChild(UI.Label { text = "技能槽 " .. slot, width = 120, fontSize = 17, fontColor = ctx.common.colors.ink })
            row:AddChild(editButton("<", function() M.CycleBattleTestSkill(slot, -1) end))
            local value = UI.Label { text = "空槽", flexGrow = 1, fontSize = 17, fontColor = ctx.common.colors.ink, whiteSpace = "nowrap", overflow = "hidden" }
            ctx.view.battleTestCustomSkillLabels[slot] = value
            row:AddChild(value); row:AddChild(editButton(">", function() M.CycleBattleTestSkill(slot, 1) end))
            content:AddChild(row)
        end
        scroll:AddChild(content); page:AddChild(scroll)
        return page
    end

    copyTestRun = function(source)
        local alloc, equip, bag, locked, dex, gemBag, gemSlots = {}, {}, {}, {}, {}, {}, {}
        for key, value in pairs(source.alloc or {}) do alloc[key] = value end
        for i, value in ipairs(source.equip or {}) do equip[i] = value end
        for i, entry in ipairs(source.bag or {}) do
            local copy = {}
            for key, value in pairs(entry) do copy[key] = value end
            bag[i] = copy
        end
        for key, value in pairs(source.locked or {}) do locked[key] = value end
        for key, value in pairs(source.dex or {}) do dex[key] = value end
        for i, entry in ipairs(source.gemBag or {}) do
            gemBag[i] = {uid=entry.uid,gemId=entry.gemId,level=entry.level,locked=entry.locked}
        end
        for slot, sockets in pairs(source.gemSlots or {}) do
            gemSlots[slot] = {}
            for i, entry in ipairs(sockets) do
                gemSlots[slot][i] = type(entry)=='table'
                    and {uid=entry.uid,gemId=entry.gemId,level=entry.level,locked=entry.locked} or entry
            end
        end
        return { mode = "main_sim", layer = api.battleTestLayer, bestLayer = api.battleTestLayer,
            bestWave = 0, startWave = 1, free = source.free or 0, alloc = alloc, bag = bag,
            equip = equip, locked = locked, dex = dex, gemBag = gemBag, gemSlots = gemSlots, kills = 0 }
    end

    api.appendBattleTestLog = function(message)
        if not ctx.battleTestActive or not ctx.view.battleTestLogLabel then return end
        battleTestLog[#battleTestLog + 1] = string.format("第%d回合·第%d波　%s",
            ctx.battle and ctx.battle.round or 0, ctx.battle and ctx.battle.wave or 0, message)
        if #battleTestLog > 600 then table.remove(battleTestLog, 1) end
        ctx.view.battleTestLogLabel:SetText(table.concat(battleTestLog, "\n"))
        if ctx.view.battleTestLogScroll then ctx.view.battleTestLogScroll:ScrollToBottom() end
        M.RefreshTop()
    end

    function M.RefreshBattleTest()
        if not ctx.view.battleTestLayerValue then return end
        api.battleTestLayer = math.max(1, api.battleTestLayer)
        ctx.view.battleTestLayerValue:SetValue(tostring(api.battleTestLayer))
        local source, label
        if battleTestScenario == "current" then
            source = GD.session.run
            label = "沿用当前配装"
        elseif battleTestScenario == "custom" then
            source = battleTestCustomRun or GD.session.run
            label = "自定义模式"
        else
            local index = tonumber(battleTestScenario:match("^preset:(%d+)$")) or 1
            source = BalanceSim.GetTestScenario(index)
            label = string.format("%02d　%s %s　·　%d点", index,
                SIM_BUILD_LABELS[source.buildName] or source.buildName,
                SIM_PROFILE_LABELS[source.profile] or source.profile, source.pointBudget)
        end
        ctx.view.battleTestScenarioLabel:SetText(label)
        for _, attr in ipairs(GD.attrList) do
            local value = ctx.view.battleTestAttrLabels and ctx.view.battleTestAttrLabels[attr.id]
            if value then value:SetText(attr.name .. " " .. GD.fmtNum(source.alloc[attr.id] or 0)) end
        end
    end

    function M.RefreshBattleTestCustom()
        if not battleTestCustomRun then battleTestCustomRun = copyTestRun(GD.session.run) end
        for _, attr in ipairs(GD.attrList) do
            local value = ctx.view.battleTestCustomAttrLabels and ctx.view.battleTestCustomAttrLabels[attr.id]
            if value then value:SetText(GD.fmtNum(battleTestCustomRun.alloc[attr.id] or 0)) end
        end
        for slot, value in ipairs(ctx.view.battleTestCustomSkillLabels or {}) do
            local skill = GD.skillsById[battleTestCustomRun.equip[slot]]
            value:SetText(skill and skill.name or "空槽")
        end
    end

    function M.ChangeBattleTestAttr(attrId, delta)
        if not battleTestCustomRun then return end
        battleTestCustomRun.alloc[attrId] = math.max(0, (battleTestCustomRun.alloc[attrId] or 0) + delta)
        M.RefreshBattleTestCustom()
    end

    function M.CycleBattleTestSkill(slot, delta)
        if not battleTestCustomRun then return end
        ---@type string[]
        local options, skills = { "" }, {}
        for _, skill in ipairs(GD.cfg.skills.list) do skills[#skills + 1] = skill end
        table.sort(skills, function(a, b) return a.id < b.id end)
        for _, skill in ipairs(skills) do options[#options + 1] = skill.id end
        local currentIndex = 1
        for i, skillId in ipairs(options) do if skillId == (battleTestCustomRun.equip[slot] or "") then currentIndex = i break end end
        for step = 1, #options do
            local nextIndex = ((currentIndex - 1 + delta * step) % #options) + 1
            local candidate, occupied = options[nextIndex], false
            if candidate ~= "" then
                for other = 1, GD.skillSlotCount() do
                    if other ~= slot and battleTestCustomRun.equip[other] == candidate then occupied = true break end
                end
            end
            if not occupied then battleTestCustomRun.equip[slot] = candidate; break end
        end
        M.RefreshBattleTestCustom()
    end

    function M.StartBattleTest()
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        if arenaTestActive then M.ShowWarning("还在竞技场挑战中", nil, nil, true); return end
    ]====]
        if not GD.session.run then return end
        local source
        if battleTestScenario == "current" then source = GD.session.run
        elseif battleTestScenario == "custom" then source = battleTestCustomRun or GD.session.run
        else source = BalanceSim.GetTestScenario(tonumber(battleTestScenario:match("(%d+)$")) or 1) end
        if not ctx.battleTestActive then
            battleTestResumeBattle = ctx.battle
            battleTestNextUid = GD.nextUid
            battleTestNextGemUid = GD.nextGemUid
        end
        ctx.battleTestActive = true
        ctx.settings.refreshAutoStatsHud()
        if ctx.view.battleTestLayerValue then ctx.view.battleTestLayerValue:SetDisabled(true) end
        battleTestLog = {}
        ctx.battle = Battle.new(copyTestRun(source))
        ctx.battle:applyPassives()
        M.BindBattleEvents()
        M.InitScene(); ctx.actors.rebuildMonsters(); M.RefreshAll(); M.RefreshSkillCd()
        ctx.view.battleTestStatus:SetText("第" .. api.battleTestLayer .. "层战斗进行中")
        api.appendBattleTestLog("战斗开始，随机种子=" .. tostring(ctx.battle.seed))
    end

    function M.StartCriticalFeedbackTest()
        if not ctx.common.showGmSettings() then return end
        api.battleTestLayer = 100
        battleTestCustomRun = require("combat_feedback_test").Build(GD)
        battleTestScenario = "custom"
        M.RefreshBattleTest()
        M.StartBattleTest()
    end

    function M.StopBattleTest()
        if not ctx.battleTestActive then return end
        ctx.battleTestActive = false
        if ctx.view.battleTestLayerValue then ctx.view.battleTestLayerValue:SetDisabled(false) end
        if battleTestNextUid then GD.nextUid = battleTestNextUid end
        if battleTestNextGemUid then GD.nextGemUid = battleTestNextGemUid end
        battleTestNextUid = nil
        battleTestNextGemUid = nil
        ctx.battle = battleTestResumeBattle
        battleTestResumeBattle = nil
        M.BindBattleEvents(); M.InitScene(); ctx.actors.rebuildMonsters(); M.RefreshAll()
        ctx.settings.refreshAutoStatsHud()
    end
end
