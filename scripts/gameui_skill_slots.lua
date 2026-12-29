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
            -- 模拟战斗只展示技能图标和冷却，不挂载背包、拖拽或旧技能详情。
            slot.props.onClick=nil
            local sid=run.equip[i]
            local sk=GD.skillsById[sid]
            local frame=GD.qById.q1.frame
            if not GD.isSlotUnlocked(run,i) then
                frame='image/fengshen_ui/locked_skill_slot.png'
            elseif sk then
                M.SkillEffects.WarmFamily(ctx.view.skillEffects,sk.familyId,not M.rt)
                slot:AddChild(ctx.common.icon(sk.icon,GEO.SLOT_ICON,GEO.SLOT_ICON,"fill"))
                frame=GD.qById[sk.quality].frame
            end
            frameWidget:SetStyle({ backgroundImage = frame })
            if cd then slot:AddChild(cd.overlay) end   -- 遮罩最后挂载，保证盖在图标上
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

    -- 仅征战页重排共用控件，切页时还原布局与冷却遮罩，战斗状态不变。
    function M.LayoutHome(id)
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
        local settings=not M.UsesHeroGear() or id=="auto_push_settings"
        if settings then ctx.view.ensureSettingsButton() end
        for i,b in ipairs(ctx.view.combatButtons) do
            if i==2 and changed then b:SetBackgroundImage(home and "image/ad.png" or GD.cfg.assets.ui_ad) end
            if i==3 then b:SetVisible(settings) end
            b:SetStyle{left=(home and 903 or bounds.left)+(i-1)*92,
                top=home and GEO.pageTop-48 or bounds.top}
        end
        ctx.view.speedCdBox:SetStyle{left=home and 620 or 0,top=home and GEO.pageTop-30 or bounds.top+bounds.height}
        if ctx.view.autoStatsLabel then
            ctx.view.autoStatsLabel:SetStyle{top=home and (require("hero_campaign_hud").homeRowY+44)*1.5 or bounds.top+89}
        end
        ctx.view.equipArea:SetStyle{left=home and 18 or 0,top=home and GEO.pageTop-68 or GEO.slotsTop,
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
