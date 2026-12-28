-- 角色属性、加点与长按操作。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local GD = require("gamedata")
local AttrFlash = require("attr_flash")
local A = GD.cfg.assets

return function(M, ctx)
    local api = {}
    ctx.attributes = api

    -- 属性 +/- 按钮长按连发状态（同一时刻最多一个）：{ id, dir, t, fired, mouse }
    local attrHold = nil
    local attachAttrHold, attrBulkStep, clearAttrHold   -- 前置声明（buildAttrPage 早于定义处）

    -- 属性显示值（含软上限换算）
    function M.dispAttr(a, val)
        if a.id == "crit" then return GD.fmtPct(GD.critRate(val))
        elseif a.id == "acc" then return GD.fmtPct(GD.hitRate(0, val))
        elseif a.id == "evasion" then return GD.fmtPct(GD.dodgeRate(val, 0))
        elseif a.id == "effectHit" then return GD.fmtPct(GD.effectRate(val))
        elseif a.id == "controlResist" then return GD.fmtPct(GD.controlResistRate(val))
        elseif a.id == "lifesteal" then return GD.fmtPct(GD.lifestealRate(val))
        elseif a.id == "combo" then return GD.fmtPct(GD.comboRate(val))
        elseif a.id == "counter" then return GD.fmtPct(GD.counterRate(val))
        else
            -- 属性分配页保留完整数字，超过一亿后才用万；不改动榜单等页面的通用格式。
            val = val or 0
            if val > 1e8 then return GD.TXT("number_wan_fmt", val / 1e4) end
            return string.format("%d", math.floor(val + 0.5))
        end
    end

    local function displayEquipmentRating(attr, value)
        local balance=GD.Equipment.rules.attributeBalance
        if attr.id=='crit' or attr.id=='lifesteal' then
            return GD.fmtNum(math.floor(value+0.5))..' · '..GD.fmtPct(balance.RatingChance(attr.id,value,0.30))
        end
        return GD.fmtNum(math.floor(value+0.5))
    end

    function api.buildAttrPage()
        local page = ctx.common.makePageFrame()
        local head = UI.Row { height = 62, alignItems = "center", justifyContent = "space-between", paddingLeft = 24, paddingRight = 24 }
        -- 预留兑换按钮的位置，解锁前后标题区域保持稳定。
        -- 26pt的四字标题约139设计像素；为标题、间距和兑换按钮分别保留156、8、44，避免挤压换行。
        local heading = UI.Row { width = 208, padding = 0, borderWidth = 0, flexShrink = 0, gap = 8, alignItems = "center" }
        heading:AddChild(UI.Label { text = GD.TXT("attr_title"), width = 156, height = 44, padding = 0,
            flexShrink = 0, whiteSpace = "nowrap", fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        ctx.view.exchangeButton = UI.Panel { width = 44, height = 44, flexShrink = 0, backgroundImage = A.ui_btn_plus, backgroundFit = "contain" }
        ctx.view.exchangeButton.props.onClick = function() M.ShowExchange() end
        ctx.view.exchangeButton:SetVisible(false)
        ctx.common.bindPressFeedback(ctx.view.exchangeButton)
        heading:AddChild(ctx.view.exchangeButton)
        head:AddChild(heading)
        local right = UI.Row { gap = 10, alignItems = "center" }
        ctx.view.freeLabel = UI.Label { text = "", fontSize = 20, fontColor = { 152, 104, 22, 255 }, fontWeight = "bold" }
        right:AddChild(ctx.view.freeLabel)
        -- 洗点按钮：Btn_Reset 图标（蓝底循环箭头自带语义，故不叠文字）
        local resetBtn = UI.Panel { width = 56, height = 56, backgroundImage = A.ui_btn_reset,
            backgroundFit = "contain", justifyContent = "center", alignItems = "center" }
        resetBtn.props.onClick = function() M.ResetAttr() end
        ctx.common.bindPressFeedback(resetBtn)
        right:AddChild(resetBtn)
        head:AddChild(right)
        page:AddChild(head)

        -- 属性数量随新增属性扩展，固定高度页面容纳不下时在列表区域纵向滚动；标题保持固定。
        local attrScroll = M.BuildAttrScroll("attr_legacy_list")
        ctx.view.attrRows = {}
        for _, a in ipairs(GD.attrList) do
            -- 属性行沿用原有贴图。
            local row = UI.Row { height = 78, alignItems = "center", justifyContent = "space-between",
                backgroundImage = A.ui_attr_row_bg, backgroundFit = "fill",
                paddingLeft = 24, paddingRight = 24, gap = 8 }
            local flash = AttrFlash.Attach(row, a.id)
            row.props.onClick = function() flash:Play() end
            local leftBox = UI.Row { gap = 10, alignItems = "center", width = 240, height = 72 }
            leftBox:AddChild(ctx.common.icon(a.icon, 40, 40))
            leftBox:AddChild(UI.Label { text = a.name, fontSize = 26, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
            leftBox.props.onClick = function()
                flash:Play()
                local layout = leftBox:GetAbsoluteLayoutForHitTest()
                if layout then M.ShowAttrDescription(a, layout) end
            end
            row:AddChild(leftBox)
            local val = UI.Label { id='attr_value_'..a.id, text = "", width = 224, flexShrink = 0, whiteSpace = "nowrap",
                textAlign = "right", fontSize = 28, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
            row:AddChild(val)
            local minus = UI.Panel { width = 58, height = 58, backgroundImage = A.ui_btn_minus, backgroundFit = "contain", justifyContent = "center", alignItems = "center" }
            minus.props.onClick = function() M.ChangeAttr(a.id, -1) end
            attachAttrHold(minus, a.id, -1)
            ctx.common.bindPressFeedback(minus)
            row:AddChild(minus)
            local plus = UI.Panel { width = 58, height = 58, backgroundImage = A.ui_btn_plus, backgroundFit = "contain", justifyContent = "center", alignItems = "center" }
            plus.props.onClick = function() M.ChangeAttr(a.id, 1) end
            attachAttrHold(plus, a.id, 1)
            ctx.common.bindPressFeedback(plus)
            row:AddChild(plus)
            local plus10 = UI.Panel { width = 84, height = 46, paddingLeft = 39, justifyContent = "center", alignItems = "center" }
            require("hero_dialog").symbol(plus10,"plus",14,23/1.5,26)
            local plus10Label = UI.Label { text = "10", fontSize = 22, fontColor = ctx.common.colors.ink, pointerEvents = "none" }
            plus10:AddChild(plus10Label)
            plus10.props.onClick = function() M.ChangeAttr(a.id, attrBulkStep()) end
            attachAttrHold(plus10, a.id, 10)
            ctx.common.bindPressFeedback(plus10)
            row:AddChild(plus10)
            ctx.view.attrRows[a.id] = { val = val, minus = minus, plus = plus, bulk = plus10, bulkLabel = plus10Label, flash = flash }
            attrScroll:AddChild(row)
        end
        page:AddChild(attrScroll)
        return page
    end

    function M.RefreshAttr()
        if M.frameRefreshPending then M.frameRefreshPending.attr = true; return end
        return M.RefreshAttrImmediate()
    end

    -- 旧档保留原页。已迁入的主线角色使用资源段，同一份快照同时驱动三维、战力和各分页。
    function M.RefreshHeroPanel()
        if ctx.pageShown~="attr" then
            ctx.view.heroPreview=nil
            if ctx.view.heroPage then ctx.view.heroPage:SetVisible(false) end
            return false
        end
        local section=GD.main and GD.main.heroResources
        local panel=ctx.view.heroPreview
        if not panel and section and section.version=="2" and not ctx.battleTestActive
            and GD.session.run and GD.session.run.mode=="main" then
            if ctx.view.heroSnapshot~=section or ctx.view.heroPets~=GD.main.pets or ctx.view.heroFormation~=(GD.main.pets and GD.main.pets.formation) then
                local state=require("hero_resource_save").read(GD.main)
                ctx.view.heroPanel=state.gear and require("hero_gear_battle").panel() or require("hero_origin").panel(state.actor)
                ctx.view.heroPets,ctx.view.heroFormation=GD.main.pets,GD.main.pets and GD.main.pets.formation
                ctx.view.heroSnapshot=section
            end
            panel=ctx.view.heroPanel
        end
        if not panel then
            if ctx.view.heroPage then
                ctx.view.heroPage:SetVisible(false)
                ctx.view.page_attr:SetVisible(true)
            end
            return false
        end
        if not ctx.view.heroPage then
            local geo=require("gameui_layout")
            ctx.view.heroPage=UI.Panel{id="hero_panel",position="absolute",left=0,top=geo.pageTop,
                width=geo.W,height=geo.PAGE_H}
            ctx.view.updateHeroPage=require("hero_panel_ui").build(ctx.view.heroPage,{
                attributes=GD.attrList,createScroll=M.BuildAttrScroll,press=ctx.common.bindPressFeedback,
                close=function() M.OpenHeroDestination("battle") end})
            ctx.view.stage:AddChild(ctx.view.heroPage)
        end
        ctx.view.page_attr:SetVisible(false)
        ctx.view.heroPage:SetVisible(true)
        ctx.view.updateHeroPage(panel,ctx.view.heroPreview~=nil)
        return true
    end

    function M.RefreshAttrImmediate()
        if M.RefreshHeroPanel() then return end
        M.RefreshExchangeEntry()
        local run = (ctx.battleTestActive and ctx.battle and ctx.battle.run) or GD.session.run
        if not run then return end
        local buildSettings = GD.main and GD.main.autoBuildSettings
        local autoBuildEnabled = not ctx.battleTestActive and buildSettings ~= nil
            and buildSettings.userSelected == true
            and buildSettings.selectedBuildId ~= nil and buildSettings.selectedBuildId ~= ""
        local realtimeEquipment = M.EquipmentEnabled() and M.rt ~= nil and run.mode == 'main'
        ctx.view.freeLabel:SetText(realtimeEquipment and '属性由装备、境界和技能提升' or autoBuildEnabled and "自动构建属性分配中..."
            or GD.TXT("attr_remaining", GD.fmtNum(run.free)))
        local stats
        if realtimeEquipment and ctx.battle and ctx.battle.run==run then
            stats=ctx.battle:playerStats()
        else
            stats=GD.computeFinals(run.alloc, ctx.battle and ctx.battle.run == run and ctx.battle.playerBuff or nil)
            if run.mode == "main" and not ctx.battleTestActive then
                if GD.AdBuffSeconds("health") > 0 then stats.hp = (stats.hp or 0) * 1.5 end
                if GD.AdBuffSeconds("defense") > 0 then stats.def = (stats.def or 0) * 1.5 end
            end
        end
        -- 批量加点按钮随剩余点数切换档位，显示和点击共用同一计算。
        local bulk = GD.cfg.monsters.bulkAdd
        local showBulk = run.free > bulk.showAbove
        local step = attrBulkStep(run.free)
        for _, a in ipairs(GD.attrList) do
            local row = ctx.view.attrRows[a.id]
            if row then
                local allocated = run.alloc[a.id] or 0
                local sameRun = row.lastAllocRun == run
                local animate = sameRun and allocated ~= (row.lastAllocated or 0) and ctx.pageShown == "attr"
                if not sameRun then row.flash:Stop() end
                if animate then row.flash:Play() end
                row.lastAllocRun, row.lastAllocated = run, allocated
                local rating=stats.equipmentRatings and stats.equipmentRatings[a.id]
                row.flash:UpdateValue(row.val, rating and displayEquipmentRating(a,rating) or M.dispAttr(a, stats[a.id]), animate)
                row.plus:SetVisible(not realtimeEquipment)
                row.minus:SetVisible(not realtimeEquipment)
                row.plus:SetStyle({ imageTint = run.free <= 0 and { 120, 130, 145, 255 } or { 255, 255, 255, 255 } })
                if row.bulk then
                    row.bulk:SetVisible(showBulk and not realtimeEquipment)
                    if showBulk then
                        row.bulk:SetStyle({ width = step >= 10000 and 128 or step >= 1000 and 112 or step >= 100 and 96 or 84 })
                        row.bulkLabel:SetText(tostring(step))
                    end
                end
            end
        end
    end

    -- ============================================================================
    -- 交互
    -- ============================================================================
    function M.ChangeAttr(id, delta)
        if M.rt and M.EquipmentEnabled() then ctx.common.gameToast('即时制不使用属性加点', {duration=1,variant='warning'}); return end
        local run = GD.session.run
        if delta > 0 then
            delta = math.min(delta, run.free)
            if delta <= 0 then ctx.common.gameToast(GD.TXT("toast_no_point"), { duration = 1, variant = 'warning' }) return end
        else
            if (run.alloc[id] or 0) + delta < 0 then return end
        end
        run.alloc[id] = (run.alloc[id] or 0) + delta
        run.free = run.free - delta
        GD.SaveNow()
        if ctx.battle then ctx.battle:applyPassives() end
        if GD.session.mode == "main" then GD.UploadRank("main") end   -- 加点影响战力 → 刷新主线榜
        M.RefreshAttr(); M.RefreshTop()
    end

    --- 批量加步长：点击时按当前剩余点数取（与按钮显示同步）
    attrBulkStep = function(free)
        local bulk = GD.cfg.monsters.bulkAdd
        free = free or GD.session.run.free
        if free > 100000 then return 10000 end
        if free > 10000 then return 1000 end
        return (free > bulk.bigAbove) and bulk.bigStep or bulk.step
    end

    -- 属性 +/- 按钮长按连发：按住超过阈值后按节奏步进，松手/触点移出/点数耗尽即停
    -- 长按结束后 onClick 延迟一帧恢复：同帧 click 派发早于 Update，恢复前 click 已被抑制跳过
    local attrHoldPendingRestore = nil

    clearAttrHold = function()
        local h = attrHold
        if not h then return end
        attrHold = nil
        if h.fired then attrHoldPendingRestore = h end   -- onClick 保持 nil，下一帧恢复
    end

    api.attrHoldTick = function(dt)
        if attrHoldPendingRestore then
            local r = attrHoldPendingRestore
            attrHoldPendingRestore = nil
            r.btn.props.onClick = r.click
        end
        if not attrHold then return end
        local h = attrHold
        -- 鼠标：按键松开即停（UI 层对移出按钮的 pointerUp 不保证送达，按下状态兜底）
        if h.mouse and input and not input:GetMouseButtonDown(MOUSEB_LEFT) then clearAttrHold() return end
        h.t = h.t + dt
        if h.t < GD.cfg.global.attrHoldDelaySec then return end
        if not h.fired then
            h.fired = true
            h.btn.props.onClick = nil   -- 抑制抬手后的 click，避免连发结束再重复 +1/-1
        end
        h.acc = (h.acc or 0) + dt
        if h.acc < GD.cfg.global.attrHoldRepeatSec then return end
        h.acc = 0
        local run = GD.session.run
        if h.dir > 0 then
            if run.free <= 0 then clearAttrHold() return end   -- 无可用点数，停止连发
        elseif (run.alloc[h.id] or 0) <= 0 then
            clearAttrHold() return                            -- 该属性已为 0，停止连发
        end
        M.ChangeAttr(h.id, h.dir == 10 and attrBulkStep() or h.dir)
    end

    --- 给 +/-/批量 按钮挂长按连发（dir=10 表示批量步长按剩余点数动态取）
    attachAttrHold = function(btn, id, dir)
        btn.props.onPointerDown = function(ev)
            clearAttrHold()   -- 先结算上一个残留（含跨按钮场景）
            if attrHoldPendingRestore and attrHoldPendingRestore.btn == btn then
                btn.props.onClick = attrHoldPendingRestore.click
                attrHoldPendingRestore = nil
            end
            attrHold = { id = id, dir = dir, t = 0, acc = 0, fired = false, btn = btn,
                         click = btn.props.onClick,
                         mouse = (ev and ev.pointerType == "mouse") or false }
        end
        local function release()
            if attrHold and attrHold.btn == btn then clearAttrHold() end
        end
        btn.props.onPointerUp = release
        btn.props.onPointerCancel = release
    end

    function M.ResetAttr()
        if M.rt and M.EquipmentEnabled() then ctx.common.gameToast('即时制不使用属性加点', {duration=1,variant='warning'}); return end
        local run = GD.session.run
        local used = GD.allocUsed(run)
        for _, a in ipairs(GD.attrList) do run.alloc[a.id] = 0 end
        run.free = run.free + used
        GD.SaveNow()
        if ctx.battle then ctx.battle:applyPassives() end
        M.RefreshAttr(); M.RefreshTop()
        ctx.common.gameToast(GD.TXT("reset_confirm"), { duration = 1.4 })
    end
end
