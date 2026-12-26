-- 系统设置、自动推图、帧率与网络统计。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")
local Audio = require("audio")
local CloudSave = require("cloudsave")
local SPEED_RULES = GD.cfg.speedRules
local GEO = require("gameui_layout")

return function(M, ctx)
    local api = {}
    ctx.settings = api

    -- 设置页「数据统计」的采样状态。字节累计的唯一真源是 GD.main.dailyTraffic，
    -- 这里只保存两次刷屏之间的速率读数。
    local telemetry = {
        sampleTimer = 0,
        inRate = 0, outRate = 0, connected = false,
    }

    -- 帧率悬浮显示：每 0.5 秒刷新一次数字（每帧刷会让读数抖动到没法看）
    api.fpsEnabled = false
    api.fpsTimer = 0

    function api.refreshAutoStatsHud()
        if M.frameRefreshPending then M.frameRefreshPending.autoStats = true; return end
        if not ctx.view.autoStatsLabel then return end
        if not ctx.common.showGmSettings() or not CloudSave.IsGM() then
            ctx.view.autoStatsLabel:SetText("")
            ctx.view.autoStatsLabel:SetVisible(false)
            return
        end
        local parts = {}
        local opts = GD.main.autoPushSettings
        local saved = GD.main.autoPushStats or { deaths = 0, kills = 0 }
        if opts.recordDeaths then parts[#parts + 1] = "死亡次数：" .. tostring(saved.deaths or 0) end
        if opts.recordKills then parts[#parts + 1] = "击杀数：" .. tostring(saved.kills or 0) end
        if opts.recordDps then parts[#parts + 1] = "回合DPS：" .. GD.fmtNum(ctx.autoWaveDamagePerRound) end
        ctx.view.autoStatsLabel:SetText(table.concat(parts, "　"))
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        R.autoStatsLabel:SetVisible(not battleTestActive and not arenaTestActive and #parts > 0)
    ]====]
        ctx.view.autoStatsLabel:SetVisible(not ctx.battleTestActive and #parts > 0)
    end

    local function resetAutoPushStats()
        GD.main.autoPushStats = { deaths = 0, kills = 0, lastWaveDamagePerRound = 0 }
        ctx.autoWaveDamage, ctx.autoWaveDamagePerRound = 0, 0
        GD.SaveNow()
        api.refreshAutoStatsHud()
    end

    function api.applyConfiguredAutoBuild(run, options)
        if ctx.battleTestActive or not run then return false end
        if GD.main and GD.main.newPlayerGuideDone == false then return false end
        local settings = GD.main and GD.main.autoBuildSettings
        if not settings or settings.userSelected ~= true then return false end
        local buildId = settings.selectedBuildId
        if not buildId or buildId == "" then return false end
        if M.EquipmentEnabled() and M.realtimeMode() and run.mode == 'main' then
            options = options or {}
            options.skipAttributes = true
        end
        local pointsChanged, skillsChanged = GD.ApplyAutoBuild(run, buildId, options)
        if not pointsChanged and not skillsChanged then return false end
        if ctx.battle and ctx.battle.run == run then
            ctx.battle:applyPassives()
            ctx.battle:syncUnlockedSkillStates()
        end
        GD.RequestCombatSave(run)
        if (pointsChanged or skillsChanged) and M.RefreshAttr then M.RefreshAttr() end
        if skillsChanged and M.RefreshEquip then M.RefreshEquip() end
        if skillsChanged and M.RefreshBag then M.RefreshBag() end
        if skillsChanged and ctx.pageShown == 'skill_tree' and M.SkillTreeUI then M.SkillTreeUI.Refresh() end
        if M.RefreshTop then M.RefreshTop() end
        return true
    end

    -- ============================================================================
    -- 系统设置：自动推图配置、声音开关和现有测试入口。
    -- 自动推进和指标采集由后续战斗循环接入，本页先保存相应配置。
    -- ============================================================================
    function api.centerInputText(field)
        local renderField = field.Render
        function field:Render(nvg)
            local layout = self:GetAbsoluteLayout()
            local props = self.props
            local oldPaddingLeft, oldPaddingRight = props.paddingLeft, props.paddingRight
            local displayText = props.value ~= "" and props.value or props.placeholder or ""
            if props.password and displayText ~= "" then
                displayText = string.rep("*", utf8.len(displayText) or #displayText)
            end
            nvgFontFace(nvg, Theme.FontFace(props.fontFamily, props.fontWeight))
            nvgFontSize(nvg, Theme.FontSize(props.fontSize))
            local textWidth = displayText ~= "" and nvgTextBounds(nvg, 0, 0, displayText) or 0
            local centeredPadding = math.max(0, (layout.w - textWidth) / 2)
            props.paddingLeft, props.paddingRight = centeredPadding, centeredPadding
            renderField(self, nvg)
            props.paddingLeft, props.paddingRight = oldPaddingLeft, oldPaddingRight
        end
    end

    function api.buildAutoPushSettingsPage()
        local textStyle = {
            titleSize = 22, sectionSize = 20, bodySize = 18, dropdownSize = 18,
            hintSize = 14, iconSize = 20,
            ink = ctx.common.colors.ink, muted = { 92, 76, 53, 255 },
            inverseHint = { 220, 228, 236, 255 },
        }
        local function setDropdownTextSize(dropdown, size)
            local renderDropdown = dropdown.Render
            function dropdown:Render(nvg)
                local fontSizes = Theme.GetFontSizes()
                local originalBodySize = fontSizes.body
                local originalQueue = self.props.queueOverlay
                local layout = self:GetAbsoluteLayout()
                local function drawCentered(draw)
                    local originalTextAlign = nvgTextAlign
                    local originalText = nvgText
                    local centerNextText = false
                    nvgTextAlign = function(context, alignment)
                        if alignment == NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE then
                            centerNextText = true
                            return originalTextAlign(context, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                        end
                        centerNextText = false
                        return originalTextAlign(context, alignment)
                    end
                    nvgText = function(context, x, y, ...)
                        if centerNextText then x = layout.x + layout.w / 2 end
                        centerNextText = false
                        return originalText(context, x, y, ...)
                    end
                    draw()
                    nvgTextAlign = originalTextAlign
                    nvgText = originalText
                end
                self.props.queueOverlay = function(drawOverlay)
                    local queue = originalQueue or UI.QueueOverlay
                    queue(function(overlayNvg)
                        local previousSize = fontSizes.body
                        fontSizes.body = size
                        drawCentered(function() drawOverlay(overlayNvg) end)
                        fontSizes.body = previousSize
                    end)
                end
                fontSizes.body = size
                drawCentered(function() renderDropdown(self, nvg) end)
                fontSizes.body = originalBodySize
                self.props.queueOverlay = originalQueue
            end
        end
        local uid = CloudSave.GetUserId()
        local uidText = uid ~= nil and tostring(uid) or nil
        local settings = GD.main.autoPushSettings
        local audioSettings = GD.main.audioSettings
        local pendingSyncMode = GD.main.cloudSaveMode or "wave"
        local gm = ctx.common.showGmSettings() and CloudSave.IsGM()
        local path = gm and "ui/settings-gm.ui.json" or "ui/settings-page.ui.json"
        local file = assert(cache:GetFile(path), "加载设置页 UI 失败: " .. path)
        local raw = file:ReadString()
        file:Close()
        local ok, document = pcall(cjson.decode, raw)
        assert(ok and type(document) == "table", "设置页 UI JSON 解析失败: " .. tostring(document))
        local function findNode(node, id)
            if node.id == id then return node end
            for _, child in ipairs(node.children or {}) do
                local found = findNode(child, id)
                if found then return found end
            end
        end
        local pageId = gm and "gm_settings_page" or "settings_page"
        local pageNode = assert(findNode(document, pageId), "设置页 UI 缺少 " .. pageId)
        if type(pageNode.bottom) == "number" then pageNode.bottom = pageNode.bottom + GEO.bottomInset end
        local uidNode = assert(findNode(pageNode, "user_id"), "设置页 UI 缺少 user_id")
        if type(uidNode.text) == "string" and uidNode.text:sub(1, 8) == "$user_id" then
            uidNode.text = "我的ID: " .. (uidText or "未获取到")
        end
        local versionNode = assert(findNode(pageNode, "game_version"), "设置页 UI 缺少 game_version")
        local getProjectVersion = _G["GetProjectVersion"]
        local version = getProjectVersion and getProjectVersion() or nil
        if (not version or version == "") and GetArguments then
            local args = GetArguments() or {}
            for i, arg in ipairs(args) do
                if arg == "-game_version" or arg == "--game_version" then
                    version = args[i + 1]
                    break
                end
            end
        end
        if not version or version == "" then
            local okVersion, project = pcall(function()
                local projectFile = cache:GetFile(".project/project.json")
                if not projectFile then return nil end
                local rawProject = projectFile:ReadString()
                projectFile:Close()
                return cjson.decode(rawProject)
            end)
            if okVersion and type(project) == "table" then version = project.version end
        end
        versionNode.text = "当前版本：" .. (version and version ~= "" and tostring(version) or "未获取到")
        local syncNode = assert(findNode(pageNode, "sync_mode"), "设置页 UI 缺少 sync_mode")
        syncNode.value = pendingSyncMode
        syncNode.onChange = function(_, value) pendingSyncMode = value end
        local buildNode = assert(findNode(pageNode, "build_dropdown"), "设置页 UI 缺少 build_dropdown")
        local allocationHintNode = assert(findNode(pageNode, "auto_build_hint"), "设置页 UI 缺少 auto_build_hint")
        allocationHintNode.height, allocationHintNode.maxLines = nil, nil
        allocationHintNode.whiteSpace, allocationHintNode.fontSize, allocationHintNode.lineHeight = "normal", 22, 1.3
        local buildSettings = GD.main.autoBuildSettings
        local options = { { value = "__none__", label = "关闭自动构筑" } }
        local buildNames = { __none__ = "关闭自动构筑" }
        for _, build in ipairs(GD.autoBuilds) do
            options[#options + 1] = { value = build.id, label = build.name }
            buildNames[build.id] = build.name
        end
        local current = buildSettings.userSelected == true and buildSettings.selectedBuildId or ""
        local pendingBuildId = current ~= "" and current or "__none__"
        buildNode.options, buildNode.value = options, pendingBuildId
        local allocationHint
        local function refreshAllocationHint()
            if allocationHint then
                if M.EquipmentEnabled() and M.realtimeMode() then
                    allocationHint:SetText('即时制流派只配置技能；属性通过装备和境界成长。')
                else
                    allocationHint:SetText("切换流派时重新分配属性点，并选择是否替换上阵技能。\n" .. GD.AutoBuildAllocationText(GD.session.run or {layer=1}, pendingBuildId))
                end
            end
        end
        buildNode.onChange = function(_, value) pendingBuildId = value; refreshAllocationHint() end
        ---@type any
        local instance = UI.UILoader.Load(pageNode, path)
        local page = assert(instance:GetRoot(), "设置页 UI 缺少根节点")
        page.RenderSlicedImage = M.RenderPageSlices
        local scroll = assert(instance:Find("settings_scroll"), "设置页 UI 缺少 settings_scroll")
        do
            local basePanStart = scroll.OnPanStart
            function scroll:OnPanStart(event)
                if event.pointerType ~= "mouse" then return basePanStart(self, event) end
                if not self.props.scrollX and not self.props.scrollY then return false end
                self:CancelSnap_()
                UI.CancelPointer(event.pointerId, event.pointerType)
                self.state.isDragging = true
                self.dragStartScrollX_ = self.state.scrollX
                self.dragStartScrollY_ = self.state.scrollY
                self.state.velocityX, self.state.velocityY = 0, 0
                return true
            end
        end
        local content = assert(instance:Find("settings_content"), "设置页 UI 缺少 settings_content")
        allocationHint = assert(instance:Find("auto_build_hint"))
        refreshAllocationHint()
        local tipsButton = assert(instance:Find("gameplay_tips_icon"), "设置页 UI 缺少游戏说明按钮")
        tipsButton.props.onClick = function() M.ShowGameplayTips() end
        ctx.common.bindPressFeedback(tipsButton)
        local copyButton = assert(instance:Find("copy_user_id"), "设置页 UI 缺少复制按钮")
        copyButton.props.onClick = function()
            if not uidText then
                ctx.common.gameToast("当前未获取到登录用户 ID。", { duration = 1.8, variant = 'warning' })
                return
            end
            local copied, err = pcall(function()
                ui.useSystemClipboard = true
                ui:SetClipboardText(uidText)
            end)
            if copied then
                ctx.common.gameToast("用户 ID 已复制。", { duration = 1.5 })
            else
                print("[settings] 复制用户 ID 失败: " .. tostring(err))
                ctx.common.gameToast("复制失败，当前用户 ID：" .. uidText, { duration = 3, variant = 'warning' })
            end
        end
        require("hero_scroll_skin").paintButton(copyButton,true)
        ctx.common.bindPressFeedback(copyButton)
        local audioChecks={}
        local function bindToggle(id, readValue, writeValue)
            local row = type(id) == 'table' and id or assert(instance:Find(id), "设置页 UI 缺少 " .. id)
            local name = type(id) == 'string' and id or 'gm_sword_debug'
            local box = assert(row:GetChildAt(1), "设置页 UI 缺少 " .. name .. " 勾选框")
            local tick = assert(box:GetChildAt(1), "设置页 UI 缺少 " .. name .. " 勾选标记")
            local function refresh()
                local enabled = readValue()
                box:SetStyle({ backgroundColor = enabled and ctx.common.rgba(ctx.common.colors.blue) or { 0, 0, 0, 0 },
                    borderColor = enabled and ctx.common.rgba(ctx.common.colors.blue) or { 130, 119, 101, 255 } })
                tick:SetVisible(enabled)
            end
            row.props.onClick = function() writeValue(not readValue()); refresh() end
            ctx.common.bindPressFeedback(row, box)
            refresh()
            if id=="music" or id=="sfx" then audioChecks[id]=refresh end
        end
        bindToggle("music", function() return audioSettings.musicEnabled == true end,
            function(enabled) Audio.SetMusicEnabled(enabled) end)
        bindToggle("sfx", function() return audioSettings.sfxEnabled == true end,
            function(enabled) Audio.SetSfxEnabled(enabled) end)
        bindToggle("fps", function() return M.IsFpsVisible() end, M.SetFpsVisible)
        bindToggle("cutout_screen", function() return GD.main.cutoutScreenLayout == true end, M.SetCutoutScreenLayout)
        -- 新主线统一即时制，不能通过旧偏好切回原战斗、任务与技能树。
        if not (GD.main.heroResources and GD.main.heroResources.gear) then
            local modeRow = UI.Panel { id = "battle_mode_row", flexDirection = "row", alignItems = "center",
                gap = 12, width = "100%", height = 72, flexShrink = 0, pointerEvents = "box-none" }
            modeRow:AddChild(UI.Label { text = "战斗表现", height = 32, fontSize = 18, fontWeight = "bold",
                whiteSpace = "nowrap", verticalAlign = "middle", fontColor = ctx.common.rgba(ctx.common.colors.ink) })
            -- BrawlForge HUD：直角、近黑 3D 外框（右/下更厚）、零模糊硬阴影、底部强调条、全 bold。
            local BF_BORDER = { 10, 16, 32, 255 }        -- $border
            local BF_SURFACE = { 33, 69, 138, 255 }      -- $surface（未选中）
            local BF_SURFACE_ACCENT = { 12, 44, 109, 255 }
            local BF_PRIMARY = { 31, 162, 255, 255 }     -- $primary（选中）
            local BF_PRIMARY_ACCENT = { 13, 126, 230, 255 }
            local BF_TEXT = { 255, 255, 255, 255 }
            local BF_TEXT_SEC = { 213, 226, 255, 255 }
            local modeButtons = {}
            local function refreshModeButtons()
                for mode, entry in pairs(modeButtons) do
                    local active = (GD.main.battleMode or "turn") == mode
                    entry.button:SetStyle({
                        backgroundColor = active and BF_PRIMARY or BF_SURFACE,
                        textColor = active and BF_TEXT or BF_TEXT_SEC,
                    })
                    entry.accent:SetStyle({ backgroundColor = active and BF_PRIMARY_ACCENT or BF_SURFACE_ACCENT })
                end
            end
            for _, spec in ipairs({ { "turn", "回合制" }, { "realtime", "即时制" } }) do
                local mode, label = spec[1], spec[2]
                local button = UI.Button { text = label, width = 150, height = 56, flexShrink = 0,
                    borderRadius = 0, borderWidth = { 2, 4, 4, 2 }, borderColor = BF_BORDER,
                    fontSize = 20, fontWeight = "bold", textTransform = "none",
                    fontColor = BF_TEXT_SEC, backgroundColor = BF_SURFACE,
                    hoverBackgroundColor = BF_SURFACE, pressedBackgroundColor = BF_PRIMARY,
                    boxShadow = { { x = 6, y = 6, blur = 0, color = { 0, 0, 0, 51 } } },
                    onClick = function()
                        if (GD.main.battleMode or "turn") == mode then return end
                        GD.main.battleMode = mode
                        GD.SaveSettingsNow()
                        refreshModeButtons()
                        ctx.common.gameToast(mode == "realtime" and "已切换为即时制（横版推图）。" or "已切换为回合制。", { duration = 2 })
                        -- 立即以新模式重建战斗；试炼/战斗测试等专用场景不在此处热重建。
                        if ctx.battle and not ctx.battleTestActive then
                            M.NewBattle(); M.InitScene(); ctx.actors.rebuildMonsters(); M.RefreshAll()
                        end
                    end }
                -- 底部强调条：绝对贴底，内缩避开右/下外框（2/4/4/2）。
                local accent = UI.Panel { position = "absolute", left = 2, right = 4, bottom = 4, height = 5,
                    backgroundColor = BF_SURFACE_ACCENT, pointerEvents = "none" }
                button:AddChild(accent)
                ctx.common.bindPressFeedback(button, button)
                modeButtons[mode] = { button = button, accent = accent }
                modeRow:AddChild(button)
            end
            content:AddChild(modeRow)
            refreshModeButtons()
        end
        local syncModeDropdown = assert(instance:Find("sync_mode"), "设置页 UI 缺少 sync_mode")
        setDropdownTextSize(syncModeDropdown, textStyle.dropdownSize)
        local saveSyncModeButton = assert(instance:Find("save_sync"), "设置页 UI 缺少 save_sync")
        saveSyncModeButton.props.onClick = function()
            GD.main.cloudSaveMode = pendingSyncMode
            GD.SaveSettingsNow()
            ctx.common.gameToast("自动同步方式已保存。", { duration = 1.8 })
        end
        local cloudSyncButton = assert(instance:Find("manual_sync"), "设置页 UI 缺少 manual_sync")
        cloudSyncButton.props.onClick = function()
            CloudSave.Push("manual", function(success, message)
                if success then
                    ctx.common.gameToast("云存档同步成功。", { duration = 1.8, variant = "success" })
                else
                    ctx.common.gameToast("云存档同步失败：" .. tostring(message or "未知错误"), { duration = 2.5, variant = 'warning' })
                end
            end)
        end
        require("hero_scroll_skin").paint(saveSyncModeButton, false, false, saveSyncModeButton:GetChildren()[1])
        ctx.common.bindPressFeedback(saveSyncModeButton)
        require("hero_scroll_skin").paint(cloudSyncButton, true, false, cloudSyncButton:GetChildren()[1])
        ctx.common.bindPressFeedback(cloudSyncButton)

        local buildDropdown = assert(instance:Find("build_dropdown"))
        setDropdownTextSize(buildDropdown, textStyle.dropdownSize)
        -- 设置页早于新手引导创建；每次打开都从当前配置同步，清除过期的待保存值。
        ctx.view.refreshBuildSettings = function()
            local latest = GD.main.autoBuildSettings
            local selected = latest.userSelected == true and latest.selectedBuildId or ""
            pendingBuildId = selected ~= "" and selected or "__none__"
            buildDropdown:SetValue(pendingBuildId)
            refreshAllocationHint()
        end
        local saveBuildButton = assert(instance:Find(gm and "gm_save_build" or "save_build"),
            "设置页 UI 缺少流派保存按钮")
        saveBuildButton.props.onClick = function()
            local buildSettings = GD.main.autoBuildSettings
            local selectedBuildId = pendingBuildId == "__none__" and "" or pendingBuildId
            local changedBuild = selectedBuildId ~= "" and
                (buildSettings.userSelected ~= true or buildSettings.selectedBuildId ~= selectedBuildId)
            local function saveBuild(replaceSkills)
                local previousBuildId, previousUserSelected = buildSettings.selectedBuildId, buildSettings.userSelected
                buildSettings.selectedBuildId, buildSettings.userSelected = selectedBuildId, true
                if not GD.SaveSettingsNow() then
                    buildSettings.selectedBuildId, buildSettings.userSelected = previousBuildId, previousUserSelected
                    M.ShowWarning("流派保存失败，请重试", nil, nil, true)
                    return
                end
                api.applyConfiguredAutoBuild(GD.session.run, { resetAttributes = changedBuild, replaceSkills = replaceSkills })
                M.RefreshAttr()
                M.ShowTips("保存成功：" .. (buildNames[selectedBuildId] or "关闭自动构筑"), nil, nil, true)
            end
            if changedBuild then
                local explanation = M.EquipmentEnabled() and M.realtimeMode()
                    and ('切换为「'..buildNames[selectedBuildId]..'」。\n是否同时替换上阵技能？\n替换仅使用已拥有的技能，换下的技能返回背包。')
                    or ("切换为「" .. buildNames[selectedBuildId] .. "」后，全部属性点将按新流派重新分配。\n是否同时替换上阵技能？\n替换仅使用已拥有的技能，换下的技能返回背包。")
                M.ShowChoice("切换流派", explanation,
                    "替换上阵技能", function() saveBuild(true) end,
                    { cancelLabel = "保留当前技能", onCancel = function() saveBuild(false) end })
            else
                saveBuild(false)
            end
        end
        require("hero_scroll_skin").paint(saveBuildButton, false, false, saveBuildButton:GetChildren()[1])
        ctx.common.bindPressFeedback(saveBuildButton)
        ctx.view.trafficLabel = assert(instance:Find("traffic"), "设置页 UI 缺少 traffic")
        ctx.view.updateRateLabel = assert(instance:Find("update_rate"), "设置页 UI 缺少 update_rate")

        if gm then
            local swordDebugRow = UI.Panel {id='gm_sword_debug',flexDirection='row',alignItems='center',
                width='100%',height=48,gap=8,flexShrink=0}
            local swordDebugBox = UI.Panel {width=28,height=28,borderRadius=5,borderWidth=2,
                borderColor={130,119,101,255},backgroundColor={0,0,0,0},justifyContent='center',alignItems='center'}
            local swordTick=require("ui_atlas_images").checkmark(21)
            swordTick:SetVisible(false)
            swordDebugBox:AddChild(swordTick)
            swordDebugRow:AddChild(swordDebugBox)
            swordDebugRow:AddChild(UI.Label {text='显示飞剑调试按钮',fontSize=20,fontColor=ctx.common.rgba(ctx.common.colors.ink),pointerEvents='none'})
            content:InsertChild(swordDebugRow,1)
            bindToggle(swordDebugRow,function() return M.gmSwordDebugVisible end,M.SetGmSwordDebugVisible)
            local feedbackTestButton = UI.Button { id = "gm_combat_feedback_test", text = "100层圣品暴击流 · 战斗测试",
                width = "100%", height = 52, fontSize = 22, flexShrink = 0,
                backgroundColor = ctx.common.rgba(ctx.common.colors.navy), fontColor = ctx.common.rgba(ctx.common.colors.white),
                onClick = function() M.ShowPage("battle_test"); M.StartCriticalFeedbackTest() end }
            ctx.common.bindPressFeedback(feedbackTestButton)
            content:InsertChild(feedbackTestButton, 1)
            local inspectStats = UI.Button { id = "gm_hero_stats", text = "统一属性核对 · 职业 2 模板",
                width = "100%", height = 52, fontSize = 22, flexShrink = 0,
                backgroundColor = ctx.common.rgba(ctx.common.colors.navy), fontColor = ctx.common.rgba(ctx.common.colors.white),
                onClick = function()
                    if not ctx.common.showGmSettings() then return end
                    local panel = require("hero_attributes").profession(2)
                    require("hero_stats_inspector").show(ctx.view.root, panel, ctx.common.colors, M.BuildAttrScroll, function(sample)
                        ctx.view.heroPreview=sample
                        M.ShowPage("attr")
                    end)
                end }
            ctx.common.bindPressFeedback(inspectStats)
            content:InsertChild(inspectStats, 1)
            local inspectRewards=UI.Button{id="gm_hero_rewards",text="奖励预览 · 掉落组 73（不发放）",
                width="100%",height=52,fontSize=22,flexShrink=0,
                backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=function()
                    if not ctx.common.showGmSettings() then return end
                    ctx.common.showHeroRewards(true,{grants=require("hero_drops").fixed({73})},true)
                end}
            ctx.common.bindPressFeedback(inspectRewards)
            content:InsertChild(inspectRewards,2)
            local modeButtons = {
                main = assert(instance:Find("gm_main"), "GM 设置 UI 缺少 gm_main"),
                trial = assert(instance:Find("gm_trial"), "GM 设置 UI 缺少 gm_trial"),
            }
            local function refreshModeButtons()
                for mode, button in pairs(modeButtons) do
                    button:SetStyle({ backgroundColor = ctx.common.rgba(settings.mode == mode and ctx.common.colors.blue or ctx.common.colors.navy) })
                end
            end
            for mode, button in pairs(modeButtons) do
                local selectedMode = mode
                button.props.onClick = function()
                    local trialRule = GD.cfg.modes.trial
                    if selectedMode == "trial" and (GD.main.bestLayer or 0) < trialRule.unlockLayer then
                        ctx.common.gameToast("试炼模式需主线达到第" .. trialRule.unlockLayer .. "层解锁", { duration = 2, variant = 'warning' })
                        return
                    end
                    if not CloudSave.IsGM() then return end
                    settings.mode = selectedMode
                    GD.SaveSettingsNow()
                    refreshModeButtons()
                    ctx.common.gameToast("设置已保存：" .. (selectedMode == "main" and "主线推图" or "试炼推图"), { duration = 1.5 })
                end
                ctx.common.bindPressFeedback(button)
            end
            refreshModeButtons()
            bindToggle("gm_hit_stop_adjust", function() return M.GMHitStop.enabled end, M.SetGmHitStopAdjust)
            for _, item in ipairs({
                { "gm_record_deaths", "recordDeaths" }, { "gm_record_kills", "recordKills" },
                { "gm_record_dps", "recordDps" },
            }) do
                local key = item[2]
                bindToggle(item[1], function() return settings[key] == true end, function(enabled)
                    settings[key] = enabled
                    GD.SaveSettingsNow()
                    api.refreshAutoStatsHud()
                end)
            end
            local function bindInputAction(id, buttonId, initial, apply)
                local field = assert(instance:Find(id), "GM 设置 UI 缺少 " .. id)
                local button = assert(instance:Find(buttonId), "GM 设置 UI 缺少 " .. buttonId)
                field:SetValue(tostring(initial or ""))
                api.centerInputText(field)
                local function submit()
                    local value = tonumber(field:GetValue())
                    if not value or value < 1 or value % 1 ~= 0 then
                        ctx.common.gameToast("请输入大于 0 的整数。", { duration = 1.6, variant = 'warning' })
                        return
                    end
                    apply(value, field)
                end
                field.props.onSubmit = submit
                button.props.onClick = submit
                ctx.common.bindPressFeedback(button)
                return field
            end
            ctx.view.currentLayerField = bindInputAction("current_layer", "gm_change_layer", GD.session.run.layer, function(value, field)
            local run = GD.session.run
            local ok = pcall(GD.resolveLayer, run.mode or GD.session.mode, value)
            if not ok then ctx.common.gameToast("该层没有可用的关卡配置。", { duration = 1.6, variant = 'warning' }); return end
            if ctx.battleTestActive then M.StopBattleTest() end
            run.layer, run.startWave = value, 1
            if GD.session.mode == "main" then GD.main.curLayer = value end
            GD.SaveNow()
            field:SetValue(tostring(value))
            resetAutoPushStats()
            M.NewBattle(); M.InitScene(); ctx.actors.rebuildMonsters(); M.RefreshAll()
            ctx.common.gameToast("已从第" .. tostring(value) .. "层第1波开始。", { duration = 1.8 })
        end)
            ctx.view.addAttrPointsField = bindInputAction("attr_points", "gm_add_attr", 1, function(value, field)
            local run = GD.session.run
            run.free = (run.free or 0) + value
            local autoApplied = api.applyConfiguredAutoBuild(run)
            GD.SaveNow()
            resetAutoPushStats()
            if ctx.battle then ctx.battle:applyPassives() end
            if GD.session.mode == "main" then GD.UploadRank("main") end
            M.RefreshAttr(); M.RefreshTop()
            field:SetValue("1")
            ctx.common.gameToast("已增加 " .. GD.fmtNum(value) .. " 点" ..
                (autoApplied and "，已按所选流派自动分配。" or "可用属性点。"), { duration = 1.8 })
        end)
            assert(instance:Find("gm_reset")).props.onClick = function()
                if not CloudSave.IsGM() then return end
                M.ShowChoice("确认重置进度", "将清除主线与试炼进度、境界、装备、属性分配、技能、宝石及主线击杀和死亡计数，此操作无法撤销。", "确认重置", function()
                    if not CloudSave.IsGM() then return end
                    if ctx.battleTestActive then M.StopBattleTest() end
                    if M.PetUI.testState then M.GMEndPetTest() end
                    local reset, reason = GD.ResetPlayerProgress()
                    if not reset then ctx.common.gameToast(reason or '重置失败', {duration=2,variant='warning'}); return end
                    resetAutoPushStats()
                    M.NewBattle(); M.InitScene(); ctx.actors.rebuildMonsters(); M.RefreshAll()
                    ctx.view.currentLayerField:SetValue("1")
                    ctx.common.gameToast("玩家进度已重置", { duration = 1.8 })
                end)
            end
            ctx.common.bindPressFeedback(assert(instance:Find("gm_reset")))
            local evolutionTests=UI.Row{height=64,gap=14,flexShrink=0}
            for _,test in ipairs({{'gm_evolution_guide','测试进化引导',function()M.GMTestEvolutionGuide()end},
                {'gm_skill_books_10','随机增加10本技能书',function()M.GMAddSkillBooks()end}})do
                local btn=UI.Button{id=test[1],text=test[2],width=430,height=58,fontSize=22,
                    backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=test[3]}
                ctx.common.bindPressFeedback(btn);evolutionTests:AddChild(btn)
            end
            assert(instance:Find('settings_content')):AddChild(evolutionTests)
            local petTests=UI.Row{height=64,gap=14,flexShrink=0}
            local petTestButton=UI.Button{id='gm_pet_test',text='测试宠物',width=210,height=58,fontSize=22,
                backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=function()M.GMTestPet()end}
            ctx.common.bindPressFeedback(petTestButton);petTests:AddChild(petTestButton)
            local petTestEndButton=UI.Button{id='gm_pet_test_end',text='结束宠物测试',width=210,height=58,fontSize=22,
                backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=function()M.GMEndPetTest()end}
            ctx.common.bindPressFeedback(petTestEndButton);petTests:AddChild(petTestEndButton)
            assert(instance:Find('settings_content')):AddChild(petTests)
            local equipmentTests=UI.Row{height=64,gap=14,flexShrink=0}
            local equipmentTestButton=UI.Button{id='gm_equipment_test',text='生成装备符文测试套装',width=430,height=58,fontSize=22,
                backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=function()M.GMAddEquipmentFixture()end}
            ctx.common.bindPressFeedback(equipmentTestButton);equipmentTests:AddChild(equipmentTestButton)
            local crystalTestButton=UI.Button{id='gm_crystals_1m',text='灵晶 +100万',width=250,height=58,fontSize=22,
                backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=function()M.GMAddCrystals(1000000)end}
            ctx.common.bindPressFeedback(crystalTestButton);equipmentTests:AddChild(crystalTestButton)
            local jadeTestButton=UI.Button{id='gm_jade_100k',text='引魂玉 +10万',width=250,height=58,fontSize=22,
                backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=function()M.GMAddJade(100000)end}
            ctx.common.bindPressFeedback(jadeTestButton);equipmentTests:AddChild(jadeTestButton)
            assert(instance:Find('settings_content')):AddChild(equipmentTests)
            ctx.view.gmSpeedButtons = {}
            for index, rule in ipairs(SPEED_RULES) do
                local speedIndex, speedLabel = index, ctx.speed.speedMultiplierText(rule)
                local button = assert(instance:Find("gm_speed_" .. index), "GM 设置 UI 缺少速度按钮")
                button.props.onClick = function()
                    ctx.speed.gameSetSpeed(speedIndex, true)
                    ctx.common.gameToast("GM战斗速度已设为 " .. speedLabel .. " 倍。", { duration = 1.6 })
                end
                ctx.view.gmSpeedButtons[speedIndex] = button
                ctx.common.bindPressFeedback(button)
            end
            ctx.view.localGmSpeedButtons = {}
            for _, multiplier in ipairs({ 5, 10 }) do
                local button = assert(instance:Find("gm_speed_" .. multiplier), "GM 设置 UI 缺少本地速度按钮")
                button:SetVisible(CloudSave.IsLocalPreview())
                button.props.onClick = function()
                    ctx.speed.gameSetLocalGmSpeed(multiplier)
                    ctx.common.gameToast("GM战斗速度已设为 " .. multiplier .. " 倍。", { duration = 1.6 })
                end
                ctx.view.localGmSpeedButtons[multiplier] = button
                ctx.common.bindPressFeedback(button)
            end
            ctx.speed.refreshGmSpeedButtons()
            ctx.view.adWatchLabel = UI.Label { text = "激励视频观看（完成/请求）：" .. ctx.speed.adWatchStatsText(),
                fontSize = 18, fontColor = { 92, 76, 53, 255 }, whiteSpace = "normal", maxLines = 2 }
            content:AddChild(ctx.view.adWatchLabel)
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
            if CloudSave.IsLocalPreview() then
                local arenaRow = UI.Row { height = 58, gap = 10, alignItems = "center" }
                local startArena = UI.Panel { flexGrow = 1, height = 52, backgroundColor = rgba(C.blue),
                    borderRadius = 10, justifyContent = "center", alignItems = "center" }
                startArena:AddChild(UI.Label { text = "挑战自己的镜像", fontSize = 21,
                    fontColor = C.white, fontWeight = "bold" })
                startArena.props.onClick = function() M.StartArenaTest() end
                bindPressFeedback(startArena)
                local exitArena = UI.Panel { width = 170, height = 52, backgroundColor = rgba(C.navy),
                    borderRadius = 10, justifyContent = "center", alignItems = "center" }
                exitArena:AddChild(UI.Label { text = "退出竞技场", fontSize = 20, fontColor = C.white })
                exitArena.props.onClick = function() M.StopArenaTest() end
                bindPressFeedback(exitArena)
                arenaRow:AddChild(startArena); arenaRow:AddChild(exitArena); content:AddChild(arenaRow)
            end
    ]====]
        end
        -- GM 动态附加项也必须排在版本号和游戏说明之前。
        content:AddChild(assert(instance:Find("version_info_row"), "设置页 UI 缺少 version_info_row"))
        -- 主线直接挂载同一个设置列表。旧模式继续使用原页和原权限。
        api.copyId=copyButton.props.onClick
        api.mountSettings=function(parent)
            -- 普通和 GM 模板的流派选择及保存按钮都在下拉框所在行。
            local hiddenRows={instance:Find("uid_row"),instance:Find("music"),instance:Find("sfx"),
                buildDropdown.parent,allocationHint}
            for _,row in ipairs(hiddenRows) do row:SetVisible(false) end
            parent:AddChild(scroll)
            scroll:SetScrollDirect(0,0)
            api.refreshTelemetryLabels()
            return function()
                page:AddChild(scroll)
                for _,row in ipairs(hiddenRows) do row:SetVisible(true) end
                for _,refresh in pairs(audioChecks) do refresh() end
            end
        end
        return page
    end

    --- 开/关帧率悬浮，并写入本机偏好（showFps 只存本地设置，不进云存档）
    function M.SetFpsVisible(enabled)
        api.fpsEnabled = enabled == true
        api.fpsTimer = 0
        if ctx.view.fpsLabel then
            ctx.view.fpsLabel:SetVisible(api.fpsEnabled)
            if not api.fpsEnabled then ctx.view.fpsLabel:SetText("") end
        end
        if GD.main then
            GD.main.showFps = api.fpsEnabled
            GD.SaveSettingsNow()
        end
    end

    function M.IsFpsVisible() return api.fpsEnabled end

    --- 每帧调用；实际只在 0.5 秒边界刷新数字。
    --- time:GetFramesPerSecond() 是引擎平滑后的读数，比自己按 dt 计数稳。
    function api.updateFps(dt)
        if not api.fpsEnabled or not ctx.view.fpsLabel then return end
        api.fpsTimer = api.fpsTimer + math.max(0, dt)
        if api.fpsTimer < 0.5 then return end
        api.fpsTimer = api.fpsTimer % 0.5
        local ok, value = pcall(function() return time:GetFramesPerSecond() end)
        ctx.view.fpsLabel:SetText("FPS " .. tostring(math.floor(ok and tonumber(value) or 0)))
    end

    local function formatBytes(b)
        if b >= 1024 * 1024 then return string.format("%.2f MB", b / (1024 * 1024)) end
        if b >= 1024 then return string.format("%.1f KB", b / 1024) end
        return string.format("%d B", math.floor(b))
    end

    api.refreshTelemetryLabels = function()
        if not ctx.view.trafficLabel or not ctx.view.updateRateLabel then return end
        ctx.view.trafficLabel:SetText("今日累计流量：" .. formatBytes(GD.TodayTrafficBytes())
            .. "（资源下载 + 云存档上行）")
        if telemetry.connected then
            ctx.view.updateRateLabel:SetText(string.format("数据更新频率：收 %.1f / 发 %.1f 包/秒；界面采样 1 次/秒",
                telemetry.inRate or 0, telemetry.outRate or 0))
        else
            ctx.view.updateRateLabel:SetText("数据更新频率：纯单机，无游戏服连接；界面采样 1 次/秒")
        end
        if ctx.view.adWatchLabel then
            ctx.view.adWatchLabel:SetText("激励视频观看（完成/请求）：" .. ctx.speed.adWatchStatsText())
        end
    end

    function api.updateTelemetry(dt)
        -- 连接速率：单机模式下 GetServerConnection() 返回 nil，这一整段都会跳过。
        local conn
        if network then pcall(function() conn = network:GetServerConnection() end) end
        telemetry.connected = conn ~= nil
        if conn then
            local inBytes, outBytes, inRate, outRate = 0, 0, 0, 0
            pcall(function() inBytes = math.max(0, conn:GetBytesInPerSec() or 0) end)
            pcall(function() outBytes = math.max(0, conn:GetBytesOutPerSec() or 0) end)
            pcall(function() inRate = math.max(0, conn:GetPacketsInPerSec() or 0) end)
            pcall(function() outRate = math.max(0, conn:GetPacketsOutPerSec() or 0) end)
            GD.AddTrafficBytes((inBytes + outBytes) * math.max(0, dt))
            telemetry.inRate, telemetry.outRate = inRate, outRate
        end
        telemetry.sampleTimer = telemetry.sampleTimer + math.max(0, dt)
        if telemetry.sampleTimer >= 1 then
            telemetry.sampleTimer = telemetry.sampleTimer % 1
            api.refreshTelemetryLabels()
            GD.FlushTraffic()
        end
    end
end
