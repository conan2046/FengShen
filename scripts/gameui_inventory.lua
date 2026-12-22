-- 技能与宝石背包、虚拟列表、拖拽和合成。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local IconRowAtlasBatch = require("ui_icon_row_atlas_batch")
local UIInput = require("urhox-libs/UI/Core/Input")
local GD = require("gamedata")
local GEO = require("gameui_layout")
local W = GEO.W

return function(M, ctx)
    local api = {}
    ctx.inventory = api

    local createBagCell   -- 定义在下方；buildSkillPage 先于它执行，需前向声明

    ---@type any
    api.dragCtx = nil

    -- 背包数据（排序后的扁平表）：VirtualList 的池化格子按全局索引回查它取数据。
    -- 索引超出道具数时为 nil → 渲染成空槽。
    local bagEntries = {}
    local gemEntries = {}
    -- 鼠标按下时落在背包「非空格」上：此时必须阻止 ScrollView 抢走 pan 手势。
    -- 原因：手势系统 panMinDistance=5，而格子的拖拽阈值是 15px。鼠标一动（>5px）就会触发
    -- PanStart → enableMousePanScroll 的鼠标分支调 UI.CancelPointer → 格子 pressed 被清成
    -- false → 15px 阈值永远达不到，拖拽彻底失效（旧版 SimpleGrid 层级不同，没踩到这个）。
    api.bagPressOnCell = false
    api.dragIsMouse = true
    api.dragPointerId = nil -- 跟踪起拖指针，触摸丢失松手回调时也能清理浮层。
    api.synthPickup = false -- 背包格拾取拖拽态：ScrollView 吸收 pan 手势，避免 CancelPointer 断掉 pointerUp

    -- ============================================================================
    -- 技能页
    -- ============================================================================
    function api.buildSkillPage(isGem)
        local path = "ui/skill-page.ui.json"
        local file = assert(cache:GetFile(path), "加载技能页 UI 失败: " .. path)
        local content = file:ReadString()
        file:Close()
        local ok, document = pcall(cjson.decode, content)
        assert(ok and type(document) == "table", "技能页 UI JSON 解析失败: " .. tostring(document))
        local function findNode(node, id)
            if node.id == id then return node end
            for _, child in ipairs(node.children or {}) do
                local found = findNode(child, id)
                if found then return found end
            end
        end
        local pageNode = assert(findNode(document, "skill_page"), "技能页 UI 缺少 skill_page")
        pageNode.left = 1
        pageNode.width = W - 2
        pageNode.backgroundImage = GEO.PAGE_FRAME_IMG
        pageNode.backgroundFit = 'sliced'
        pageNode.backgroundSlice = { 90, 112, 90, 112 }
        pageNode.backgroundColor = { 0, 0, 0, 0 }
        local listNode = assert(findNode(pageNode, "bag_list"), "技能页 UI 缺少 bag_list")
        if isGem then
            local hint = pageNode.children and pageNode.children[3]
            if hint then hint.text = "点击上阵技能的空孔选择宝石，同槽类型不可重复" end
            -- 宝石内容嵌入技能树框体，保留共用的标题和页签。
            pageNode.top = 88
            pageNode.bottom = nil
            pageNode.height = 630
            pageNode.backgroundImage = nil
            pageNode.paddingVertical = 12
        end
        -- 预览屏幕不进入游戏树；底部安全区仍由当前设备决定。
        if type(pageNode.bottom) == "number" then pageNode.bottom = pageNode.bottom + GEO.bottomInset end
        listNode.createItem = function()
            ---@type any
            local row = UI.Row { width = GEO.PAGE_CONTENT_W + GEO.BAG_OVERFLOW * 2, height = GEO.BAG_FRAME_SIZE,
                gap = GEO.BAG_GAP, justifyContent = "center", alignItems = "center" }
            local iconBatch=IconRowAtlasBatch.Attach(UI,row,GEO.PAGE_CONTENT_W + GEO.BAG_OVERFLOW * 2,GEO.BAG_FRAME_SIZE)
            row.cells_ = {}
            for col = 1, GEO.BAG_COLS do
                local cell = createBagCell(isGem)
                row:AddChild(cell)
                iconBatch:AddIcon(cell.atlasIcon_,cell.atlasFrame_,cell)
                row.cells_[col] = cell
            end
            -- 格子尺寸由 JSON 决定；放大后收紧列间距，避免六列被布局压缩。
            local cellWidth = tonumber(row.cells_[1].props.width)
            if cellWidth and GEO.BAG_COLS > 1 then
                local available = GEO.PAGE_CONTENT_W + GEO.BAG_OVERFLOW * 2
                row:SetStyle({ gap = math.min(GEO.BAG_GAP, math.max(0, (available - GEO.BAG_COLS * cellWidth) / (GEO.BAG_COLS - 1))) })
            end
            return row
        end
        listNode.bindItem = function(row, rowData, rowIndex)
            for col = 1, GEO.BAG_COLS do row.cells_[col].bind_(rowData[col]) end
        end
        ---@type any
        local instance = UI.UILoader.Load(pageNode, path)
        local page = assert(instance:GetRoot(), "技能页 UI 缺少根节点")
        page.RenderSlicedImage = M.RenderPageSlices
        local title = assert(instance:Find("bag_title"), "技能页 UI 缺少 bag_title")
        if isGem then ctx.view.gemTitle = title else ctx.view.bagTitle = title end
        local synthBox = assert(instance:Find("synth_toggle"), "技能页 UI 缺少 synth_toggle")
        if isGem then synthBox:SetStyle({translateY=-4}) end
        local checkMark = assert(instance:Find("synth_box"), "技能页 UI 缺少 synth_box")
        local checkTick = assert(instance:Find("synth_tick"), "技能页 UI 缺少 synth_tick")
        local synthLabel = assert(instance:Find("synth_label"), "技能页 UI 缺少 synth_label")
        local synthKind = isGem and "gem" or "skill"
        local function refreshSynthBox()
            local enabled = GD.SynthesisEnabled(synthKind)
            synthLabel:SetText(GD.AutoSynthUnlocked() and "自动合成" or "批量合成")
            checkMark:SetStyle({
                backgroundColor = enabled and ctx.common.rgba(ctx.common.colors.blue) or { 0, 0, 0, 0 },
                borderColor = enabled and ctx.common.rgba(ctx.common.colors.blue) or { 90, 74, 48, 255 },
            })
            checkTick:SetVisible(enabled)
        end
        refreshSynthBox()
        synthBox.props.onClick = function()
            if not GD.SetSynthesisEnabled(synthKind, not GD.SynthesisEnabled(synthKind)) then
                M.ShowWarning("合成设置保存失败，请重试。", nil, nil, true)
                return
            end
            refreshSynthBox()
            if not ctx.battleTestActive then
                GD.TryAutoSynthesize(GD.session.run, synthKind, ctx.synthRng)
                M.FlushAutoSynthesis()
            end
        end
        ctx.common.bindPressFeedback(synthBox, checkMark)
        if isGem then ctx.view.refreshGemSynthBox = refreshSynthBox else ctx.view.refreshSynthBox = refreshSynthBox end
        local list = assert(instance:Find("bag_list"), "技能页 UI 缺少 bag_list")
        if isGem then ctx.view.gemList = list else ctx.view.bagList = list end
        -- 提前准备下一行，避免页面首次显示时视口布局尚未更新而漏掉底部格子。
        local calculateVisibleRange = list.CalculateVisibleRange
        function list:CalculateVisibleRange()
            local first, last = calculateVisibleRange(self)
            if first == 0 then return first, last end
            return first, math.min(#self.props.data, last + 1)
        end
        -- 初次填充数据可能早于布局完成；尺寸变化后按真实视口重新计算可见行。
        local listUpdate = list.Update
        local lastViewportHeight = 0
        function list:Update(dt)
            listUpdate(self, dt)
            local height = self:GetLayout().h
            if height > 0 and height ~= lastViewportHeight then
                lastViewportHeight = height
                self:UpdateVisibleItems()
            end
        end
        if isGem then ctx.view.gemScroll = list.scrollView_ else ctx.view.bagScroll = list.scrollView_ end
        ctx.common.enableMousePanScroll(list.scrollView_, function() return api.synthPickup or api.bagPressOnCell end)
        ctx.common.enableScrollInertia(list.scrollView_)
        return page
    end

    -- ============================================================================
    -- 拖拽
    -- ============================================================================
    function api.animateDragScale(widget, target)
        local current = (widget.renderProps_ and widget.renderProps_.scale) or widget.props.scale or 1
        widget:StopAnimation()
        widget:SetStyle({ scale = target })
        widget:Animate({ keyframes = { [0] = { scale = current }, [1] = { scale = target } },
            duration = 0.2, easing = "easeOut", fillMode = "backwards" })
    end

    -- 使用布局坐标跟随指针；渲染 translate 会被图标自身的缩放一起放大。
    function api.moveDragGhost(x, y, size, begin)
        local ghost = api.dragCtx.dragIcon_
        if begin then
            local platform = GEO.platformName()
            api.dragCtx.ghostOffsetPhysicalY_ = (platform == "Android" or platform == "iOS" or platform == "HarmonyOS") and 100 or 0
        end
        -- 触点上方固定 100 个物理像素；按当前缩放反算布局偏移，拖动中缩放变化也保持距离。
        local uiScale = UI.GetScale() or 1
        if uiScale <= 0 then uiScale = 1 end
        api.dragCtx.ghostOffsetY_ = (api.dragCtx.ghostOffsetPhysicalY_ or 0) / uiScale
        local layout = api.dragCtx:GetAbsoluteLayout()
        ghost:SetStyle({ left = x - layout.x - size / 2,
            top = y - layout.y - size / 2 - (api.dragCtx.ghostOffsetY_ or 0), translateX = 0, translateY = 0 })
        api.dragCtx.cursorX_, api.dragCtx.cursorY_ = x, y
    end

    function api.cancelActiveDrag()
        if not api.dragCtx or not api.dragCtx:IsDragging() then return end
        local pointerId, pointerType = api.dragPointerId, api.dragIsMouse and "mouse" or "touch"
        local pointer = pointerId ~= nil and UIInput.GetPointer(pointerId) or nil
        api.dragCtx:EndDrag(nil) -- 无落点：只还原源格，绝不镶嵌、合成或卸下。
        if pointerId ~= nil then
            UI.CancelPointer(pointerId, pointerType)
            UI.Gesture.HandlePointerCancel(UI.PointerEvent.new(UI.PointerEvent.Types.PointerCancel, {
                pointerId = pointerId, pointerType = pointerType,
                x = pointer and pointer.x or 0, y = pointer and pointer.y or 0,
            }))
        end
    end

    function M.SetupDrag()
        api.dragCtx = UI.DragDropContext {
            canDrop = function(data, source, target)
                return target and target.props and target.props.slotData ~= nil
            end,
            onDragEnd = function(data, source, target, success)
                api.synthPickup, api.bagPressOnCell, api.dragPointerId = false, false, nil
                if source and source.props and source.props.finishPickup then source.props.finishPickup() end
                local ghost = api.dragCtx.dragIcon_
                local ghostScale = (ghost.renderProps_ and ghost.renderProps_.scale) or ghost.props.scale or 1
                local image, size = ghost.props.backgroundImage, ghost.props.width
                local x, y = api.dragCtx.cursorX_, api.dragCtx.cursorY_
                local offsetY = api.dragCtx.ghostOffsetY_ or 0
                local borderWidth, borderColor = ghost.props.borderWidth, ghost.props.borderColor
                local function animateDrop()
                    if not ctx.view.root or not image or not size or not x or not y then return end
                    local rootLayout = ctx.view.root:GetAbsoluteLayout()
                    local visual = UI.Panel { position = "absolute", left = x - rootLayout.x - size / 2,
                        top = y - rootLayout.y - size / 2 - offsetY, width = size, height = size,
                        scale = ghostScale, backgroundImage = image, backgroundFit = "fill",
                        borderWidth = borderWidth, borderColor = borderColor, borderRadius = 8,
                        pointerEvents = "none", zIndex = 290 }
                    ctx.view.root:AddChild(visual)
                    visual:SetStyle({ scale = 1 })
                    visual:Animate({ keyframes = { [0] = { scale = ghostScale }, [1] = { scale = 1 } },
                        duration = 0.2, easing = "easeOut", fillMode = "backwards",
                        onComplete = function() visual:Destroy() end })
                end
                -- 拖拽结束（无论成败）恢复源格图标
                if source and source.props and source.props.iconWidget then
                    source.props.iconWidget:StopAnimation()
                    source.props.iconWidget:SetStyle({ scale = 1 })
                    source.props.iconWidget:SetVisible(true)
                end
                if source and source.props and source.props.lockMark then
                    local slot = source.props.slotData
                    source.props.lockMark:SetVisible(slot ~= nil and slot.locked == true)
                end
                if source and source.props then source.props.draggingSkill = false end
                if data and data.kind == "equip" and M.RefreshSkillCd then M.RefreshSkillCd() end
                -- 还原库默认幻影样式（SetStyle 合并会跳过 nil，backgroundImage 需直接清）
                ghost:StopAnimation()
                api.dragCtx.dragIcon_:SetStyle({
                    width = 64, height = 64,
                    scale = 1, translateX = 0, translateY = 0,
                    backgroundColor = { 60, 60, 80, 200 }, borderWidth = 2, borderRadius = 8,
                })
                api.dragCtx.dragIcon_.props.backgroundImage = nil
                if not data or not success or not target then return end
                local td = target.props.slotData
                if not td then return end
                local run = GD.session.run
                if data.kind == "bag" and td.kind == "bag" then
                    if data.locked or td.locked then M.ShowWarning("锁定物品不能合成", nil, nil, true); return end
                    if data.quality == td.quality then
                        -- 拖拽同品质触发合成：未勾选一键=只合成一组，勾选=这种品质全合成；失败提示原因
                        local ok, n, _, reason = GD.batchSynthesize(run, data.quality, ctx.synthRng, not GD.SynthesisEnabled("skill"))
                        if ok then
                            M.AfterSynth()
                            animateDrop()
                            M.ShowTips(GD.TXT("toast_synth", n, ""), nil, nil, true)
                        else
                            M.ShowWarning(reason or GD.TXT("toast_no_synth"), nil, nil, true)
                        end
                    else
                        M.ShowWarning(GD.TXT("synth_fail_diff"), nil, nil, true)
                    end
                elseif data.kind == "gem" and td.kind == "gem" and data.uid ~= td.uid then
                    if data.locked or td.locked then M.ShowWarning("锁定物品不能合成", nil, nil, true); return end
                    if data.quality ~= td.quality then
                        M.ShowWarning("只能合成同品质的宝石", nil, nil, true)
                    else
                        local ok, result = GD.synthesizeGems(run, data.quality, ctx.synthRng, not GD.SynthesisEnabled("gem"))
                        if ok then
                            M.CloseSkillTip()
                            if not ctx.battleTestActive then GD.TryAutoSynthesize(run, "gem", ctx.synthRng) end
                            M.SaveCheck(); M.RefreshGemBag()
                            animateDrop()
                            M.ShowTips("宝石合成成功：" .. #result .. "颗", nil, nil, true)
                        else M.ShowWarning(result, nil, nil, true) end
                    end
                elseif data.kind == "bag" and td.kind == "equip" then
                    local ok, reason = GD.equipSkill(run, data.skillId, td.idx, data.uid)
                    if ok then M.OnEquipChanged(); animateDrop()
                    elseif reason then M.ShowWarning(reason, { 255, 210, 64, 255 }, nil, true) end
                elseif data.kind == 'tree_skill' and td.kind == 'equip' then
                    local ok, reason = GD.equipTreeSkill(run,data.skillId,td.idx)
                    if ok then M.OnEquipChanged(); animateDrop()
                    elseif reason then M.ShowWarning(reason,{255,210,64,255},nil,true) end
                elseif data.kind == "tree_equipped" and td.kind == "equip" then
                    local from, to = data.idx, td.idx
                    if from ~= to and GD.isSlotUnlocked(run, to) and run.equip[from] == data.skillId then
                        run.equip[from], run.equip[to] = run.equip[to], run.equip[from]
                        run.equipLocks = run.equipLocks or {}
                        local fromKey, toKey = tostring(from), tostring(to)
                        local locks = run.equipLocks --[[@as table<string, any>]]
                        locks[fromKey], locks[toKey] = locks[toKey], locks[fromKey]
                        if run.treeEquipSlots then
                            local slots = run.treeEquipSlots --[[@as table<string, any>]]
                            slots[fromKey],slots[toKey]=slots[toKey],slots[fromKey]
                        end
                        if run.autoBuildHoldEmpty then
                            run.autoBuildHoldEmpty[fromKey] = not run.equip[from] or run.equip[from] == '' or nil
                            run.autoBuildHoldEmpty[toKey] = nil
                        end
                        M.OnEquipChanged(); animateDrop()
                    end
                elseif data.kind == "equip" and td.kind == "bag" then
                    if GD.unequipSkill(run, data.idx) then M.OnEquipChanged(); animateDrop() end
                end
            end,
        }
        -- 拖拽层的默认绘制直接调用 Render，不应用缩放变换；通过 UI 子树绘制保留动画。
        function api.dragCtx:Render(nvg)
            if self.isDragging_ and self.dragIcon_ then
                UI.QueueOverlay(function() UI.RenderWidgetSubtree(self.dragIcon_, nvg) end)
            end
        end
    end

    -- 拖拽落点检测：不用库的 FindDropTargetAt——它取 GetAbsoluteLayout（不含 ScrollView 滚动
    -- 偏移），背包下滑后落点永远判不中；这里用含滚动偏移的可视化布局做命中。
    -- Widget:IsVisible() 只查自身、不查祖先；GetAbsoluteLayoutForHitTest 也不查可见性。
    -- 背包改用 VirtualList 后，池化格子被回收时自身仍 visible=true（隐藏的是所属行），
    -- 若只看自身就会把屏幕外/已回收的格子误判为落点。这里补上祖先链检查。
    local function effectivelyVisible(w)
        local node = w
        while node do
            if node.props and node.props.visible == false then return false end
            node = node.parent
        end
        return true
    end

    function api.pointInWidget(w, x, y)
        if not w or not effectivelyVisible(w) then return false end
        local l = w:GetAbsoluteLayoutForHitTest()
        return l ~= nil and x >= l.x and x <= l.x + l.w and y >= l.y and y <= l.y + l.h
    end
    -- 背包改用 VirtualList 后，格子是池化复用的：能接落点的格子随滚动/换行变化，
    -- 所以不能像以前那样维护一份固定列表，改为遍历当前在用的行容器。
    -- 用 slotData ~= nil 过滤空格，与 DragDropContext 的 canDrop 判定保持同一口径
    -- （空格在旧实现里也不可放置，因为它是无 slotData 的裸 Panel）。
    function api.findDropTarget(x, y)
        local list = ctx.pageShown == "gem" and ctx.view.gemList or ctx.view.bagList
        local pool = list and list.pool_
        for _, row in pairs(pool and pool.inUse or {}) do
            for _, cell in ipairs(row.cells_ or {}) do
                if cell.props.slotData and api.pointInWidget(cell, x, y) then return cell end
            end
        end
        for _, slot in ipairs(ctx.view.equipSlots or {}) do
            if api.pointInWidget(slot, x, y) then
                return slot
            end
        end
        return nil
    end

    -- 技能树复用技能书上阵规则；已上阵的节点可以在技能槽之间移动。
    function M.BindTreeSkillDrag(button, sk)
        local startX, startY, startTime, moved, dragging, pressed
        button.props.finishPickup = function() pressed, dragging = false, false end
        button.props.onPointerDown = function(ev)
            if api.dragCtx:IsDragging() then return end
            local run = GD.session.run
            local data
            for i, sid in pairs(run.equip or {}) do
                if sid == sk.id then data = {kind='tree_equipped',idx=i,skillId=sk.id,fromTree=true}; break end
            end
            if not data and GD.session.mode=='main' and GD.main
                and GD.SkillTree.Level(GD.main.skillTree,sk.id)>0 then
                data={kind='tree_skill',skillId=sk.id,fromTree=true}
            end
            if not data then
                for _, entry in ipairs(run.bag or {}) do
                    if entry.skillId == sk.id then
                        data = {kind='bag',skillId=sk.id,uid=entry.uid,quality=sk.quality,locked=entry.locked==true,fromTree=true}
                        break
                    end
                end
            end
            if not data then return end
            startX, startY, startTime = ev.x, ev.y, ev.timestamp
            moved, dragging, pressed = false, true, true
            api.dragPointerId, api.dragIsMouse = ev.pointerId, ev.pointerType == 'mouse'
            if api.dragIsMouse then api.bagPressOnCell = true else api.synthPickup = true end
            api.dragCtx:StartDrag(data,button,sk.name,ev.x,ev.y)
            api.dragCtx.dragIconLabel_:SetText('')
            api.dragCtx.dragIcon_:SetStyle {width=96,height=96,scale=1,backgroundColor={0,0,0,0},
                borderRadius=8,borderWidth=GEO.SLOT_BORDER,borderColor=GD.qById[sk.quality].rgba,
                backgroundImage=sk.icon,backgroundFit='fill'}
            api.animateDragScale(api.dragCtx.dragIcon_,1.3)
            api.moveDragGhost(ev.x,ev.y,96,true)
        end
        button.props.onPointerMove = function(ev)
            if not pressed then return end
            if (ev.x-startX)^2+(ev.y-startY)^2>225 then moved=true end
            if dragging then api.moveDragGhost(ev.x,ev.y,96) end
        end
        button.props.onPointerUp = function(ev)
            if not pressed then return end
            if (ev.x-startX)^2+(ev.y-startY)^2>225 then moved=true end
            local tapped=not moved and startTime and ev.timestamp-startTime<1000
            pressed, api.bagPressOnCell, api.synthPickup = false, false, false
            if dragging then
                dragging=false
                api.moveDragGhost(ev.x,ev.y,96)
                api.dragCtx:EndDrag(moved and api.findDropTarget(ev.x,ev.y) or nil)
            end
            if tapped then
                local l=button:GetAbsoluteLayoutForHitTest()
                if l then M.ShowSkillTip(sk.id,l.x+l.w/2,l.y+l.h/2,l.h,nil,nil,true) end
            end
        end
        button.props.onPointerCancel = function()
            if not pressed then return end
            pressed, api.bagPressOnCell, api.synthPickup = false, false, false
            if dragging then dragging=false; api.dragCtx:EndDrag(nil) end
        end
    end

    --- 背包格：按下立即拾取，移动后拖拽；未移动且短于 1000ms 松手显示详情。
    --- 修复两个拖拽失效 bug：
    --- ① 落点检测：库 FindDropTargetAt 用 GetAbsoluteLayout（不含 ScrollView 滚动偏移），
    ---    背包下滑后落点永远判不中 → EndDrag(nil) 静默失败。改用 findDropTarget（含滚动偏移）。
    --- ② 非空格按下后阻止 ScrollView 抢占手势，空白区域仍可滚动。
    --- 建一个空背包格（不含数据）。VirtualList 池化复用它，数据由 bindBagCell 按索引刷入。
    createBagCell = function(isGem)
        -- 视觉结构由编辑器文档提供，数据、拖拽和点击仍由下方 Lua 绑定。
        local instance, loadError = UI.LoadJSON("ui/bag-cell.ui.json")
        assert(instance, "加载背包格 UI 失败: " .. tostring(loadError))
        local cell = assert(instance:GetRoot(), "背包格 UI 缺少根节点")
        local frame = assert(instance:Find("quality_frame"), "背包格 UI 缺少 quality_frame")
        local ic = assert(instance:Find("skill_icon"), "背包格 UI 缺少 skill_icon")
        cell.atlasFrame_,cell.atlasIcon_=frame,ic
        local lockMark = UI.Panel { position = "absolute", left = 0, top = 0, width = 40, height = 23.75,
            zIndex = 10, backgroundImage = "image/df_ys_21.png", backgroundFit = "fill", pointerEvents = "none" }
        cell:AddChild(lockMark)
        cell.props.lockMark = lockMark
        cell.props.iconWidget = ic   -- 起拖时隐藏，拖拽结束恢复
        api.dragCtx:RegisterDropTarget(cell)

        -- 幻影使用原尺寸，缩放由按下和拖放动画控制。
        local GHOST = GEO.BAG_ICON
        local function moveGhost(x, y, begin)
            api.moveDragGhost(x, y, GHOST, begin)
        end
        -- 当前绑定的数据索引（池化复用会变），所有取数都走它，避免闭包抓到旧 entry
        local cellIndex

        local function currentSkill()
            local entries = isGem and gemEntries or bagEntries
            local e = cellIndex and entries[cellIndex]
            return e and (isGem and GD.gemsById[e.gemId] or GD.skillsById[e.skillId]) or nil
        end

        local function showGhost(initialScale)
            local sk = currentSkill()
            if not sk then return end
            api.dragCtx.dragIconLabel_:SetText("")   -- 库默认会把传入文字画进幻影，清空
            api.dragCtx.dragIcon_:SetStyle({
                width = GHOST, height = GHOST, scale = initialScale,
                backgroundColor = { 0, 0, 0, 0 }, borderRadius = 8,
                borderWidth = isGem and 0 or GEO.SLOT_BORDER, borderColor = GD.qById[sk.quality].rgba,
                backgroundImage = sk.icon, backgroundFit = "fill",
            })
            api.animateDragScale(api.dragCtx.dragIcon_, 1.3)
        end

        local startX, startY, startTime, moved, dragging, pressed
        cell.props.finishPickup = function()
            pressed, dragging = false, false
        end

        local function beginPickup(gx, gy, isMouse)
            if dragging then return end
            local sk = currentSkill()
            if not sk then return end
            dragging = true
            api.dragIsMouse = isMouse   -- 供 M.Update 兜底：触摸拖拽时鼠标键恒不按下，不能误取消
            if not isMouse then api.synthPickup = true end   -- 触摸拾取态：ScrollView 吸收 pan（见 buildSkillPage）
            local initialScale = (ic.renderProps_ and ic.renderProps_.scale) or ic.props.scale or 1
            ic:StopAnimation(); ic:SetStyle({ scale = 1 }); ic:SetVisible(false)
            lockMark:SetVisible(false)
            local e = isGem and gemEntries[cellIndex] or bagEntries[cellIndex]
            local data = isGem and {kind = "gem", gemId = sk.id, uid = e.uid, quality = sk.quality, locked = e.locked == true}
                or {kind = "bag", skillId = sk.id, uid = e.uid, quality = sk.quality, locked = e.locked == true}
            api.dragCtx:StartDrag(data, cell, sk.name, gx, gy)
            showGhost(initialScale); moveGhost(gx, gy, true)
        end

        cell.props.onPointerDown = function(ev, w)
            if api.dragCtx:IsDragging() then return end
            startX = ev.x; startY = ev.y; startTime = ev.timestamp
            moved = false; dragging = false; pressed = true
            api.dragPointerId = ev.pointerId
            if ev.pointerType == "mouse" then api.bagPressOnCell = currentSkill() ~= nil end
            beginPickup(ev.x, ev.y, ev.pointerType == "mouse")
        end
        cell.props.onPointerMove = function(ev, w)
            if not pressed then return end   -- 仅按住时才可能起拖，避免鼠标滑过误触发拖拽幻影
            if startX and ((ev.x - startX) ^ 2 + (ev.y - startY) ^ 2) > 225 then moved = true end
            if dragging then moveGhost(ev.x, ev.y) end
        end
        cell.props.onPointerUp = function(ev, w)
            if not pressed then return end
            if startX and ((ev.x - startX) ^ 2 + (ev.y - startY) ^ 2) > 225 then moved = true end
            -- EndDrag 合成后会刷新、复用格子，并把 moved 重置；先保存这次抬手是否为点击。
            local tapped = not moved and startTime and ev.timestamp - startTime < 1000
            pressed = false
            api.bagPressOnCell = false
            if dragging then
                dragging = false; api.synthPickup = false
                moveGhost(ev.x, ev.y)
                api.dragCtx:EndDrag(moved and api.findDropTarget(ev.x, ev.y) or nil)
            end
            if tapped then
                local sk = currentSkill()
                if sk then
                    local l = cell:GetAbsoluteLayoutForHitTest()
                    if l then
                        local entry = isGem and gemEntries[cellIndex] or bagEntries[cellIndex]
                        if isGem then M.ShowGemTip(sk.id, l.x + l.w / 2, l.y + l.h / 2, l.h, entry)
                        else M.ShowSkillTip(sk.id, l.x + l.w / 2, l.y + l.h / 2, l.h, nil, entry) end
                    end
                end
            end
        end
        cell.props.onPointerCancel = function(ev, w)
            if not pressed then return end
            pressed = false; api.synthPickup = false; api.bagPressOnCell = false
            if dragging then dragging = false; api.dragCtx:EndDrag(nil) else api.animateDragScale(ic, 1) end
        end

        --- 把第 index 个背包数据刷进这个格子（含空槽）。池化复用时重置全部瞬时状态。
        ---@param index integer|nil
        local function bindBagCell(index)
            -- 战斗掉落会刷新池化格子；先结束源格拖拽，再重置 pressed/dragging。
            -- 否则下一次 pointerUp 会提前返回，留下全局拖拽幻影。
            if api.dragCtx:IsDragging() and api.dragCtx:GetSourceSlot() == cell then api.cancelActiveDrag() end
            cellIndex = index
            if isGem then cell:SetVisible(index ~= nil) end
            -- 复用前清掉上一轮遗留的拖拽态，否则池化格子会带着旧图/旧描边回来
            pressed, dragging, moved = false, false, false
            api.synthPickup = false
            ic:StopAnimation(); ic:SetStyle({ scale = 1 })
            ic:SetVisible(true)

            local entries = isGem and gemEntries or bagEntries
            local e = index and entries[index]
            local sk = e and (isGem and GD.gemsById[e.gemId] or GD.skillsById[e.skillId])
            lockMark:SetVisible(sk ~= nil and e.locked == true)
            if sk then
                local q = GD.qById[sk.quality]
                frame:SetStyle({ backgroundImage = q.frame })
                ic:SetStyle({ backgroundImage = sk.icon })
                cell.props.slotData = isGem and {kind = "gem", gemId = sk.id, uid = e.uid, quality = sk.quality, locked = e.locked == true}
                    or {kind = "bag", skillId = sk.id, uid = e.uid, quality = sk.quality, locked = e.locked == true}
            else
                -- 空槽统一回到凡品框；slotData 置空 → 既不作拖拽源也不接落点
                frame:SetStyle({ backgroundImage = GD.qById["q1"].frame })
                ic:SetStyle({ backgroundImage = "" })
                cell.props.slotData = nil
            end
        end

        cell.bind_ = bindBagCell
        return cell
    end

    function M.RefreshBag()
        if M.frameRefreshPending then M.frameRefreshPending.bag = true; return end
        if not ctx.view.bagList then return end
        if ctx.view.refreshSynthBox then ctx.view.refreshSynthBox() end
        M.RefreshSkillRedDot()
        local t0 = time:GetElapsedTime()
        local run = GD.session.run
        -- 取消堆叠：每件技能独立一格，格数 = 道具数（上限 200）
        local entries = {}
        for _, e in ipairs(run.bag) do entries[#entries + 1] = e end
        table.sort(entries, function(a, b)
            local qa = GD.qOrder[GD.skillsById[a.skillId].quality] or 0
            local qb = GD.qOrder[GD.skillsById[b.skillId].quality] or 0
            if qa ~= qb then return qa > qb end
            return a.skillId < b.skillId
        end)
        -- 按配置容量切成每行 GEO.BAG_COLS 个交给 VirtualList；超出道具数的索引自然取到 nil，
        -- 由 bindBagCell 渲染成空槽，从而保留「容量可视化」的效果。
        local bagCapacity = GD.cfg.global.bagCapacity
        bagEntries = entries
        local rows = {}
        for i = 1, bagCapacity, GEO.BAG_COLS do
            local row = {}
            for col = 0, GEO.BAG_COLS - 1 do row[col + 1] = i + col end   -- 行内存全局索引
            rows[#rows + 1] = row
        end
        local t1 = time:GetElapsedTime()
        ctx.view.bagList:SetData(rows)
        local t2 = time:GetElapsedTime()
        ctx.view.bagTitle:SetText(GD.TXT("bag_title", #run.bag, bagCapacity))
        print(string.format("[perf] RefreshBag items=%d build=%.1fms setData=%.1fms total=%.1fms",
            #run.bag, (t1 - t0) * 1000, (t2 - t1) * 1000, (time:GetElapsedTime() - t0) * 1000))
    end

    function M.RefreshGemBag()
        if M.frameRefreshPending then M.frameRefreshPending.gemBag = true; return end
        if not ctx.view.gemList or not GD.session.run then return end
        if ctx.view.refreshGemSynthBox then ctx.view.refreshGemSynthBox() end
        local run = GD.session.run
        local entries = {}
        for _, entry in ipairs(run.gemBag or {}) do
            if GD.gemsById[entry.gemId] then entries[#entries + 1] = entry end
        end
        table.sort(entries, function(a, b)
            local ga, gb = GD.gemsById[a.gemId], GD.gemsById[b.gemId]
            local qa, qb = GD.qOrder[ga.quality], GD.qOrder[gb.quality]
            if qa ~= qb then return qa > qb end
            if ga.id ~= gb.id then return ga.id < gb.id end
            return a.uid < b.uid
        end)
        gemEntries = entries
        local capacity = GD.cfg.gems.settings.bagCapacity
        local rows = {}
        for i = 1, capacity, GEO.BAG_COLS do
            local row = {}
            for col = 0, GEO.BAG_COLS - 1 do
                local index = i + col
                if index <= capacity then row[col + 1] = index end
            end
            rows[#rows + 1] = row
        end
        ctx.view.gemList:SetData(rows)
        ctx.view.gemTitle:SetText("宝石背包 " .. #(run.gemBag or {}) .. "/" .. capacity)
    end

    function M.AutoSynth()
        local run = GD.session.run
        local consumed, produced = GD.autoSynthesize(run, ctx.synthRng)
        if consumed == 0 then
            ctx.common.gameToast(GD.TXT("toast_no_synth"), { duration = 1.4, variant = 'warning' })
        else
            M.AfterSynth()
            ctx.common.gameToast(GD.TXT("toast_synth", consumed, #produced), { duration = 2 })
        end
    end

    function M.OnEquipChanged()
        GD.SaveNow()
        if ctx.battle then
            if M.rt and M.rt.core == ctx.battle then M.rt:syncEquippedSkillStates() end
            ctx.battle:applyPassives(); ctx.battle:syncUnlockedSkillStates()
        end
        M.RefreshEquip(); M.RefreshBag(); M.RefreshAttr(); M.RefreshTop()
        if ctx.pageShown == 'skill_tree' then M.SkillTreeUI.Refresh() end
        local run = GD.session.run
        ---@cast run any
        for slot = 1, GD.skillSlotCount() do
            local skill = GD.skillsById[(run.equip or {})[slot]]
            for _, entry in ipairs((run.gemSlots or {})[tostring(slot)] or {}) do
                local gem = GD.gemsById[GD.skillGemId(entry)]
                if gem and not GD.gemAppliesToSkill(gem, skill) then
                    M.ShowWarning("第" .. slot .. "槽的" .. gem.name .. "暂不生效，点击该技能槽可查看并卸下", nil, nil, true)
                    return
                end
            end
        end
    end
    function M.AfterSynth()
        M.CloseSkillTip()
        local run = GD.session.run
        if not ctx.battleTestActive then
            GD.TryAutoSynthesize(run, "skill", ctx.synthRng)
            GD.TryAutoSynthesize(run, "gem", ctx.synthRng)
        end
        run.autoSynthDirty = nil
        ctx.settings.applyConfiguredAutoBuild(GD.session.run)
        GD.RequestCombatSave(run)
        if GD.session.mode == "trial" then GD.SaveTrial() end
        if ctx.battle then ctx.battle:applyPassives(); ctx.battle:syncUnlockedSkillStates() end
        M.RefreshEquip(); M.RefreshBag(); M.RefreshGemBag(); M.RefreshAttr(); M.RefreshTop()
    end

    function M.FlushAutoSynthesis()
        local run = GD.session.run
        if ctx.battleTestActive or not run or not run.autoSynthDirty then return end
        api.cancelActiveDrag()
        M.AfterSynth()
    end
end
