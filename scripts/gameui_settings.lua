-- 个人信息中的设置列表、帧率及兼容存档的构筑应用。
local UI = require("urhox-libs/UI")
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")
local CloudSave = require("cloudsave")
local SPEED_RULES = GD.cfg.speedRules

return function(M, ctx)
    local api = {}
    ctx.settings = api

    -- 帧率悬浮显示：每 0.5 秒刷新一次数字（每帧刷会让读数抖动到没法看）
    api.fpsEnabled = false
    api.fpsTimer = 0

    function api.refreshAutoStatsHud()
        if not ctx.view.autoStatsLabel then return end
        if M.frameRefreshPending then M.frameRefreshPending.autoStats = true; return end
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
        ctx.view.autoStatsLabel:SetVisible(#parts > 0)
    end

    local function resetAutoPushStats()
        GD.main.autoPushStats = { deaths = 0, kills = 0, lastWaveDamagePerRound = 0 }
        ctx.autoWaveDamage, ctx.autoWaveDamagePerRound = 0, 0
        GD.SaveNow()
        api.refreshAutoStatsHud()
    end

    function api.applyConfiguredAutoBuild(run, options)
        if not run then return false end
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
        if M.RefreshTop then M.RefreshTop() end
        return true
    end

    function api.copyId()
        local uid=CloudSave.GetUserId()
        local uidText=uid and tostring(uid)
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

    local function centerInputText(field)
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

    local function formatBytes(b)
        if b >= 1024 * 1024 then return string.format("%.2f MB", b / (1024 * 1024)) end
        if b >= 1024 then return string.format("%.1f KB", b / 1024) end
        return string.format("%d B", math.floor(b))
    end

    local function showTelemetry(trafficLabel,updateRateLabel)
        trafficLabel:SetText("今日累计流量：" .. formatBytes(GD.TodayTrafficBytes())
            .. "（资源下载 + 云存档上行）")
        local conn
        if network then pcall(function() conn = network:GetServerConnection() end) end
        if conn then
            local inRate,outRate=0,0
            pcall(function() inRate = math.max(0, conn:GetPacketsInPerSec() or 0) end)
            pcall(function() outRate = math.max(0, conn:GetPacketsOutPerSec() or 0) end)
            updateRateLabel:SetText(string.format("打开设置时收 %.1f / 发 %.1f 包/秒",inRate,outRate))
        else
            updateRateLabel:SetText("纯单机，无游戏服连接")
        end
    end

    -- 列表随个人信息创建和销毁，不创建独立的设置页。
    function api.mountSettings(parent,owner)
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
        local versionNode = assert(findNode(document, "game_version"), "设置页 UI 缺少 game_version")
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
        local syncNode = assert(findNode(document, "sync_mode"), "设置页 UI 缺少 sync_mode")
        -- 下拉层会盖住流量统计，普通和 GM 设置都用不透明底，选中文字和勾号共用亮色。
        syncNode.fontSize, syncNode.fontWeight, syncNode.itemHeight = 25, "bold", 58
        syncNode.triggerBgColor = { 33, 63, 97, 255 }
        syncNode.popupBgColor = { 25, 49, 77, 255 }
        syncNode.arrowColor = { 255, 255, 255, 255 }
        syncNode.itemHoverBgColor = { 48, 83, 119, 255 }
        syncNode.itemSelectedColor = { 41, 81, 120, 255 }
        syncNode.itemSelectedTextColor = { 255, 229, 140, 255 }
        syncNode.value = pendingSyncMode
        syncNode.onChange = function(_, value) pendingSyncMode = value end
        ---@type any
        local instance = UI.UILoader.Load(document, path)
        local scroll = assert(instance:GetRoot(), "个人设置缺少滚动列表")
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
        end
        bindToggle("fps", function() return M.IsFpsVisible() end, M.SetFpsVisible)
        bindToggle("cutout_screen", function() return GD.main.cutoutScreenLayout == true end, M.SetCutoutScreenLayout)
        local syncModeDropdown = assert(instance:Find("sync_mode"), "设置页 UI 缺少 sync_mode")
        setDropdownTextSize(syncModeDropdown, syncNode.fontSize)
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

        showTelemetry(assert(instance:Find("traffic")),assert(instance:Find("update_rate")))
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
            bindToggle("gm_hit_stop_adjust", function() return M.GMHitStop.enabled end, M.SetGmHitStopAdjust)
            local settings = GD.main.autoPushSettings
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
                local campaign=id=="current_layer" and GD.session.mode=="main" and require("hero_campaign")
                field:SetValue(campaign and campaign.label(initial) or tostring(initial or ""))
                centerInputText(field)
                local function submit()
                    local value = campaign and campaign.parseLabel(field:GetValue()) or tonumber(field:GetValue())
                    if not value or value < 1 or value % 1 ~= 0 then
                        ctx.common.gameToast(campaign and "请输入有效关卡，如 1-3。" or "请输入大于 0 的整数。", { duration = 1.6, variant = 'warning' })
                        return
                    end
                    apply(value, field)
                end
                field.props.onSubmit = submit
                button.props.onClick = submit
                ctx.common.bindPressFeedback(button)
            end
            bindInputAction("current_layer", "gm_change_layer", GD.session.run.layer, function(value, field)
                local run = GD.session.run
                local ok = pcall(GD.resolveLayer, run.mode or GD.session.mode, value)
                if not ok then ctx.common.gameToast("没有对应的关卡配置。", { duration = 1.6, variant = 'warning' }); return end
                run.layer, run.startWave = value, 1
                if GD.session.mode == "main" then GD.main.curLayer = value end
                GD.SaveNow()
                local label=require("hero_campaign").label(value,GD.session.mode)
                field:SetValue(GD.session.mode=="main" and label or tostring(value))
                resetAutoPushStats()
                M.NewBattle(); M.InitScene(); ctx.actors.rebuildMonsters(); M.RefreshAll()
                ctx.common.gameToast("已从 "..label.." 第1波开始。", { duration = 1.8 })
            end)
            bindInputAction("attr_points", "gm_add_attr", 1, function(value, field)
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
                    local reset, reason = GD.ResetPlayerProgress()
                    if not reset then ctx.common.gameToast(reason or '重置失败', {duration=2,variant='warning'}); return end
                    resetAutoPushStats()
                    M.NewBattle(); M.InitScene(); ctx.actors.rebuildMonsters(); M.RefreshAll()
                    ctx.common.gameToast("玩家进度已重置", { duration = 1.8 })
                end)
            end
            ctx.common.bindPressFeedback(assert(instance:Find("gm_reset")))
            local equipmentTests=UI.Row{height=64,gap=14,flexShrink=0}
            local equipmentTestButton=UI.Button{id='gm_equipment_test',text='生成装备符文测试套装',width=430,height=58,fontSize=22,
                backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=function()M.GMAddEquipmentFixture()end}
            ctx.common.bindPressFeedback(equipmentTestButton);equipmentTests:AddChild(equipmentTestButton)
            local crystalTestButton=UI.Button{id='gm_crystals_1m',text='灵晶 +100万',width=250,height=58,fontSize=22,
                backgroundColor=ctx.common.rgba(ctx.common.colors.navy),fontColor=ctx.common.rgba(ctx.common.colors.white),onClick=function()M.GMAddCrystals(1000000)end}
            ctx.common.bindPressFeedback(crystalTestButton);equipmentTests:AddChild(crystalTestButton)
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
            local adWatchLabel = UI.Label { text = "激励视频观看（完成/请求）：" .. ctx.speed.adWatchStatsText(),
                fontSize = 18, fontColor = { 92, 76, 53, 255 }, whiteSpace = "normal", maxLines = 2 }
            content:AddChild(adWatchLabel)
        end
        -- 后台权限来自认证会话，与本地 GM 开关无关。快照可能在打开个人信息后才到。
        local pilot=require("hero_mail_online")
        if owner then
            local send=UI.Button{id="pilot_send",text="发奖后台",width="100%",height=68,fontSize=26,
                flexShrink=0,visible=pilot.admin()==true,backgroundColor=ctx.common.rgba(ctx.common.colors.navy),
                fontColor=ctx.common.rgba(ctx.common.colors.white),
                onClick=function() require("hero_mail_compose").open(owner,centerInputText) end}
            ctx.common.bindPressFeedback(send)
            content:AddChild(send)
            local history=UI.Button{id="coupon_history",text="广告券流水",width="100%",height=68,fontSize=26,
                flexShrink=0,visible=pilot.admin()==true,backgroundColor=ctx.common.rgba(ctx.common.colors.navy),
                fontColor=ctx.common.rgba(ctx.common.colors.white),
                onClick=function() require("hero_mail_compose").history(owner,centerInputText) end}
            ctx.common.bindPressFeedback(history)
            content:AddChild(history)
            local tick,elapsed=content.Update,0.0
            function content:Update(dt)
                if tick then tick(self,dt) end
                elapsed=elapsed+dt
                if elapsed<0.5 then return end
                elapsed=0.0
                local allowed=pilot.admin()==true
                if send:IsVisible()~=allowed then send:SetVisible(allowed) end
                if history:IsVisible()~=allowed then history:SetVisible(allowed) end
                if not allowed and owner.mailEditor then require("hero_mail_compose").close(owner) end
            end
        end
        -- 版本号排在所有动态调试项之后。
        content:AddChild(assert(instance:Find("version_info_row"), "个人设置缺少版本号"))
        parent:AddChild(scroll)
        if gm then
            local view=ctx.view
            return function()
                view.gmSpeedButtons,view.localGmSpeedButtons=nil,nil
            end
        end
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
end
