-- 技能槽展示与冷却刷新。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local GD = require("gamedata")
local GEO = require("gameui_layout")
local W = GEO.W

return function(M, ctx)
    function M.RefreshEquip()
        if M.frameRefreshPending then M.frameRefreshPending.equip = true; return end
        local run = (ctx.battleTestActive and ctx.battle and ctx.battle.run) or GD.session.run
        if not run then return end
        if ctx.inventory.dragCtx and ctx.inventory.dragCtx:IsDragging() and ctx.inventory.dragCtx:GetDragData().kind == "equip" then ctx.inventory.dragCtx:EndDrag(nil) end
        local st=M.UsesHeroGear() and GD.main.heroResources
        ctx.view.shentongBar=not not st
        if ctx.view.shentongBar then
            M.SkillEffects.WarmHero(ctx.view.skillEffects,st)
            local skills=require("hero_skill_ui")
            skills.battleSlots(ctx.view.equipSlots,ctx.view.slotCd,ctx.view.compactHome and 90 or GEO.SLOT_SIZE,st,function(slot,s)
                if not ctx.view.compactHome then return M.ShowPage("skill") end
                M.CloseSkillTip()
                ctx.skill_tips.activeSkillTip=skills.battleTip(ctx.view.root,slot,s,M.CloseSkillTip)
            end)
            return
        end
        for i = 1, GD.skillSlotCount() do
            local slot = ctx.view.equipSlots[i]
            slot:SetVisible(true)
            local cd = ctx.view.slotCd[i]
            slot:ClearChildren()
            local frameWidget = UI.Panel {
                position = "absolute", left = (GEO.SLOT_SIZE - GEO.SLOT_FRAME_SIZE) / 2, top = (GEO.SLOT_SIZE - GEO.SLOT_FRAME_SIZE) / 2,
                width = GEO.SLOT_FRAME_SIZE, height = GEO.SLOT_FRAME_SIZE,
                backgroundImage = GD.qById["q1"].frame, backgroundFit = "fill", pointerEvents = "none",
            }
            slot:AddChild(frameWidget)
            local sid = run.equip[i]
            local frame = GD.qById["q1"].frame
            slot.props.onPointerDown = nil; slot.props.onPointerMove = nil; slot.props.onPointerUp = nil
            slot.props.onPointerCancel = nil; slot.props.onLongPressStart = nil; slot.props.iconWidget = nil
            slot.props.onClick = nil; slot.props.finishPickup = nil
            local unlocked = GD.isSlotUnlocked(run, i)
            if not unlocked then
                -- 未解锁：显示锁链图，点击提示解锁条件；摘除拖拽落点（canDrop 依赖 slotData）
                slot.props.slotData = nil
                frame = 'image/fengshen_ui/locked_skill_slot.png'
                slot.props.onClick = function()
                    -- 提示贴着技能槽上方居中显示
                    local message=i==1 and GD.skillTreeUnlockHint or GD.TXT("slot_locked_tip", GD.slotUnlockLayer(i))
                    M.ShowWarning(message, { 255, 90, 90, 255 }, GEO.slotsTop - 80)
                end
            else
                slot.props.slotData = { kind = "equip", idx = i }
                if not sid or sid == "" then
                    slot.props.onClick = function()
                        local l = slot:GetAbsoluteLayout()
                        M.ShowEmptyGemSlotTip(i, l.x + l.w / 2, l.y + l.h / 2)
                    end
                end
            end
            if unlocked and sid and sid ~= "" and GD.skillsById[sid] then
                local sk = GD.skillsById[sid]
                M.SkillEffects.WarmFamily(ctx.view.skillEffects,sk.familyId,not M.rt)
                local skillIcon = ctx.common.icon(sk.icon, GEO.SLOT_ICON, GEO.SLOT_ICON, "fill") --[[@as any]]
                slot:AddChild(skillIcon)
                slot.props.iconWidget = skillIcon
                frame = GD.qById[sk.quality].frame
                -- 拖拽起点（阈值区分点击）：按住拖动=拖出卸下，未拖=点击弹详情
                local startX, startY, startTime, moved, dragging, pressed
                slot.props.finishPickup = function()
                    pressed, dragging = false, false
                end
                local ghostSize = GEO.SLOT_ICON
                local function moveGhost(x, y, begin)
                    ctx.inventory.moveDragGhost(x, y, ghostSize, begin)
                end
                local function beginPickup(x, y, isMouse)
                    if dragging or not pressed then return end
                    dragging, ctx.inventory.dragIsMouse = true, isMouse
                    slot.props.draggingSkill = true
                    local initialScale = (skillIcon.renderProps_ and skillIcon.renderProps_.scale) or skillIcon.props.scale or 1
                    skillIcon:StopAnimation(); skillIcon:SetStyle({ scale = 1 })
                    skillIcon:SetVisible(false)
                    if cd then cd.overlay:SetVisible(false) end
                    ctx.inventory.dragCtx:StartDrag({ kind = "equip", idx = i, skillId = sid }, slot, sk.name, x, y)
                    ctx.inventory.dragCtx.dragIconLabel_:SetText("")
                    ctx.inventory.dragCtx.dragIcon_:SetStyle({ width = ghostSize, height = ghostSize, scale = initialScale,
                        backgroundColor = { 0, 0, 0, 0 }, borderRadius = 8, borderWidth = GEO.SLOT_BORDER,
                        borderColor = GD.qById[sk.quality].rgba, backgroundImage = sk.icon, backgroundFit = "fill" })
                    ctx.inventory.animateDragScale(ctx.inventory.dragCtx.dragIcon_, 1.3)
                    moveGhost(x, y, true)
                end
                slot.props.onPointerDown = function(ev, w)
                    if ctx.inventory.dragCtx:IsDragging() then return end
                    startX = ev.x; startY = ev.y; startTime = ev.timestamp
                    moved = false; dragging = false; pressed = true
                    ctx.inventory.dragPointerId = ev.pointerId
                    beginPickup(ev.x, ev.y, ev.pointerType == "mouse")
                end
                slot.props.onPointerMove = function(ev, w)
                    if not pressed then return end
                    if startX and ((ev.x - startX) ^ 2 + (ev.y - startY) ^ 2) > 225 then moved = true end
                    if dragging then moveGhost(ev.x, ev.y) end
                end
                slot.props.onPointerUp = function(ev, w)
                    if not pressed then return end
                    if startX and ((ev.x - startX) ^ 2 + (ev.y - startY) ^ 2) > 225 then moved = true end
                    pressed = false
                    if dragging then
                        moveGhost(ev.x, ev.y)
                        local target = moved and (ctx.inventory.pointInWidget(ctx.view.page_skill, ev.x, ev.y)
                            or ctx.inventory.pointInWidget(ctx.view.page_skill_tree, ev.x, ev.y)) and ctx.view.bagDropTarget or nil
                        ctx.inventory.dragCtx:EndDrag(target); dragging = false
                    end
                    if not moved and startTime and ev.timestamp - startTime < 1000 then
                        local l = slot:GetAbsoluteLayout()
                        M.ShowSkillTip(sid, l.x + l.w / 2, l.y + l.h / 2, l.h, i)
                    end
                end
                slot.props.onPointerCancel = function()
                    if not pressed then return end
                    pressed = false
                    if dragging then dragging = false; ctx.inventory.dragCtx:EndDrag(nil) else ctx.inventory.animateDragScale(skillIcon, 1) end
                end
            end
            if ctx.battleTestActive then
                slot.props.slotData = nil
                slot.props.onPointerDown = nil; slot.props.onPointerMove = nil; slot.props.onPointerUp = nil
                slot.props.onPointerCancel = nil; slot.props.onLongPressStart = nil
                slot.props.onClick = nil
            end
            frameWidget:SetStyle({ backgroundImage = frame })
            if cd then slot:AddChild(cd.overlay) end   -- 遮罩最后挂载，保证盖在图标上
            local sockets = (run.gemSlots or {})[tostring(i)] or {}
            -- 技能框宽度四等分：每颗宝石为一份正方形，复用背包品质底框，不额外描边。
            local gemSize = GEO.SLOT_FRAME_SIZE / 4
            local gemTray
            if #sockets > 0 then
                gemTray = UI.Panel { position = "absolute", left = (GEO.SLOT_SIZE - GEO.SLOT_FRAME_SIZE) / 2,
                    top = (GEO.SLOT_SIZE - GEO.SLOT_FRAME_SIZE) / 2 - gemSize - 6, width = GEO.SLOT_FRAME_SIZE, height = gemSize,
                    backgroundColor = { 0, 0, 0, 0 }, pointerEvents = "none" }
                slot:AddChild(gemTray)
            end
            for j, entry in ipairs(sockets) do
                local gem = GD.gemsById[GD.skillGemId(entry)]
                if gem then
                    local gemCell = UI.Panel { position = "absolute", left = (j - 1) * gemSize, top = 0,
                        width = gemSize, height = gemSize, backgroundImage = GD.qById[gem.quality].frame,
                        backgroundFit = "fill", pointerEvents = "none" }
                    local gemIconSize = gemSize * GEO.BAG_ICON / GEO.BAG_FRAME_SIZE
                    gemCell:AddChild(UI.Panel { position = "absolute", left = (gemSize - gemIconSize) / 2,
                        top = (gemSize - gemIconSize) / 2, width = gemIconSize, height = gemIconSize,
                        backgroundImage = gem.icon, backgroundFit = "fill", pointerEvents = "none",
                        imageTint=GD.gemAppliesToSkill(gem,GD.skillsById[sid]) and {255,255,255,255} or {125,125,125,255} })
                    gemTray:AddChild(gemCell)
                end
            end
        end
    end

    -- 技能冷却遮罩：每帧按 battle.skillState 刷新（扇形逆时针扫描 + 剩余秒数）
    function M.RefreshSkillCd()
        if not ctx.view.slotCd then return end
        local states = ctx.battle and ctx.battle.skillState
        for i = 1, GD.skillSlotCount() do
            local cd = ctx.view.slotCd[i] --[[@as table<string, any>]]
            local st = states and states[i]
            local left = st and st.cdLeft or 0
            local max = st and st.cdMax or 0
            local run = GD.session.run
            local skill = not ctx.view.shentongBar and run and GD.skillsById[run.equip[i]]
            local delay = ctx.battle and skill and ctx.battle:skillWaveDelayLeft(skill) or 0
            if M.rt then
                -- 即时制：冷却读引擎独立通道（rules.realtimeCdSec 精确秒数 → 到期时刻），
                -- 剩余随 core.time 逐帧连续递减 → 扇形丝滑、时长精确（2 回合=5 秒）。
                local cdSec, cdMaxSec = M.rt:cdDisplay(i)
                -- 波内延迟仍走 round 域：用 (round+delay)*spr − time 的到期时刻公式保持连续
                local delaySec = 0
                if delay > 0 then
                    local core = M.rt.core
                    delaySec = math.max(0, (core.round + delay) * (M.Realtime.RULES.secondPerRound or 1) - core.time)
                end
                left = math.max(cdSec, delaySec)
                max = math.max(cdMaxSec, delaySec)
            else
                left, max = math.max(left, delay), math.max(max, delay)
            end
            if ctx.view.equipSlots[i].props.draggingSkill then
                cd.overlay:SetVisible(false)
            elseif left > 0 and max > 0 then
                if not cd.overlay:IsVisible() then cd.overlay:SetVisible(true) end
                -- 扇形随剩余冷却推进 + 中央显示剩余：回合制=回合数，即时制=真实秒数
                cd.sweep.cdP = math.min(1, left / max)
                if M.rt then
                    cd.text:SetText(tostring(math.ceil(left)) .. "s")
                else
                    cd.text:SetText(tostring(math.ceil(left)))
                end
            elseif cd.overlay:IsVisible() then
                cd.overlay:SetVisible(false)
            end
        end
    end

    function M.EquipmentModalTop()
        for _,slot in ipairs(ctx.view.equipSlots or {}) do
            if slot:IsVisible() then
                local bounds=slot:GetAbsoluteLayoutForHitTest()
                if bounds and bounds.h>0 then return bounds.y+(GEO.SLOT_SIZE-GEO.SLOT_FRAME_SIZE)/2 end
            end
        end
        return GEO.slotsTop+GEO.SLOT_GEM_SPACE
    end

    function M.RefreshSkillGemAccess()
        if not ctx.view.skillTreeTab or not ctx.view.skillGemTab then return end
        local unlocked=GD.SkillGemUnlocked(GD.session.run)
        ctx.view.skillGemTab:SetVisible(unlocked)
        ctx.view.skillTreeTab:SetStyle({left=unlocked and 316 or 435})
    end

    -- 仅征战页重排共用控件，切页时还原布局与冷却遮罩，战斗状态不变。
    function M.LayoutHome(id,tall)
        local home=id=="battle" and not not M.UsesHeroGear()
        if M.EquipmentUI then require("hero_compare").showPage(id,ctx.view.stage) end
        if not ctx.view.homeProfile then return end
        ctx.view.homeProfile:SetVisible(home)
        local changed=ctx.view.compactHome~=home
        ctx.view.compactHome=home
        ctx.view.roomProgress.homeTop=home and require("hero_campaign_hud").homeTop*1.5 or nil
        ctx.view.roomProgress:SetStyle{left=home and 216 or 285}
        ctx.view.roomProgress:sync(M.rt)
        local bounds=ctx.view.hudButtonBounds
        for i,b in ipairs(ctx.view.combatButtons) do
            if i==2 and changed then b:SetBackgroundImage(home and "image/ad.png" or GD.cfg.assets.ui_ad) end
            if i==3 then b:SetVisible(not M.UsesHeroGear() or id=="auto_push_settings") end
            b:SetStyle{left=(home and 903 or bounds.left)+(i-1)*92,
                top=home and GEO.pageTop-48 or bounds.top}
        end
        ctx.view.speedCdBox:SetStyle{left=home and 620 or 0,top=home and GEO.pageTop-30 or bounds.top+bounds.height}
        ctx.view.autoStatsLabel:SetStyle{top=home and (require("hero_campaign_hud").homeRowY+44)*1.5 or bounds.top+89}
        local regular=GEO.slotsTop+(tall and (tall.props.top-GEO.pageTop) or 0)
        ctx.view.equipArea:SetStyle{left=home and 18 or 0,top=home and GEO.pageTop-68 or regular,
            width=home and 770 or W,height=home and 110 or GEO.SLOTS_H,paddingTop=home and 0 or GEO.SLOT_GEM_SPACE,
            justifyContent=home and "flex-start" or "center",gap=home and 25 or GEO.SLOT_GAP}
        if not changed then return end
        M.RefreshAdBuffIcons()
        local side=home and 90 or GEO.SLOT_SIZE
        local mask=home and 100 or GEO.CD_MASK_SIZE
        for i,slot in ipairs(ctx.view.equipSlots) do
            slot:SetStyle{width=side,height=side}
            local cd=ctx.view.slotCd[i]
            cd.overlay:SetStyle{left=(side-mask)/2,top=(side-mask)/2,width=mask,height=mask}
            cd.sweep:SetStyle{width=mask,height=mask}
            cd.text:SetStyle{fontSize=home and 32 or 40}
        end
        if M.UsesHeroGear() or ctx.view.shentongBar then M.RefreshEquip() end
    end
end
