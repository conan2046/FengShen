-- 飘字、打击反馈、受击停顿与角色动画。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local GD = require("gamedata")
local Audio = require("audio")
local CloudSave = require("cloudsave")
local A = GD.cfg.assets
local GEO = require("gameui_layout")
local HERO_X, HERO_W, HERO_H = GEO.HERO_X, GEO.HERO_W, GEO.HERO_H

return function(M, ctx)
    local api = {}
    ctx.feedback = api

    M.GMHitStop = { enabled = false,
        draft = tostring(math.floor(GD.cfg.global.combatFeedback.basicHitStopMs*60/1000+0.5)) } -- 本地覆盖值，新波次生效。
    M.gmSwordDebugVisible = false -- 本次运行的 GM 调试开关，不写入玩家存档。
    function M.SetGmSwordDebugVisible(enabled)
        M.gmSwordDebugVisible = enabled == true and ctx.common.showGmSettings() and CloudSave.IsGM()
        require('flying_sword_debug').SetVisible(ctx.view.swordDebug, M.gmSwordDebugVisible)
        require('jinzha_sword_effect').SetDebugVisible(ctx.view.jinzhaEffect, M.gmSwordDebugVisible)
    end

    function M.SpawnFloat(x, y, text, color, big, followPlayer, playerOffsetY, stationary)
        if not ctx.view.scene then return end
        if followPlayer then
            x = (ctx.view.heroHpLeft or HERO_X) + 30
            y = (ctx.view.heroHpTop or ((GEO.heroY or 0) + M.HERO_HP_Y_OFFSET)) + (playerOffsetY or -76)
        end
        local l = UI.Label { position = "absolute", left = x, top = y, text = text, fontSize = big and 42 or 30,
            fontColor = color or { 255, 80, 80, 255 }, fontWeight = "bold", pointerEvents = "none",
            textStroke = { width = 3, color = "#000000" } }
        ctx.view.scene:AddChild(l)
        ctx.view.floaters = ctx.view.floaters or {}
        ctx.view.floaters[#ctx.view.floaters + 1] = {
            widget = l, x = x, y = y, elapsed = 0, duration = 0.9,
            followPlayer = followPlayer == true and not stationary,
            stationary = stationary == true,
            playerOffsetX = followPlayer and 30 or nil,
            playerOffsetY = followPlayer and (playerOffsetY or -76) or nil,
        }
    end

    function M.ShowSkillShout(text, color)
        if not ctx.view.scene then return end
        if not ctx.view.skillShout then
            local widget = UI.Label { position = "absolute", left = 60, top = 60,
                width = ctx.width - 120, height = 68, textAlign = "center", maxLines = 1,
                fontSize = 42, fontWeight = "bold", pointerEvents = "none", zIndex = 115,
                textStroke = {width = 3, color = "#17131B"} }
            ctx.view.scene:AddChild(widget)
            ctx.view.skillShout = {widget = widget}
        end
        ctx.view.skillShout.widget:SetText(text)
        ctx.view.skillShout.widget:SetStyle({fontColor = color, opacity = 1})
        ctx.view.skillShout.elapsed = 0
    end

    -- 战斗数字保留真实秒阅读时间，其余反馈继续跟随 Battle / Spine 倍速。
    function api.updateCombatFeedback(dt)
        local scaledDt = math.max(0, dt) * ctx.gameSpeed
        M.CombatFloaters.Update(ctx.view.combatFloaters, dt, GD.main and GD.main.showDamage)
        if ctx.view.skillShout then
            local shout = ctx.view.skillShout
            shout.elapsed = shout.elapsed + math.max(0, dt)
            if shout.elapsed >= 1 then
                shout.widget:Destroy()
                ctx.view.skillShout = nil
            else
                shout.widget:SetStyle({opacity = 1 - math.max(0, (shout.elapsed - 0.75) / 0.25)})
            end
        end
        if ctx.view.floaters then
            for i = #ctx.view.floaters, 1, -1 do
                local f = ctx.view.floaters[i]
                f.elapsed = f.elapsed + scaledDt
                local t = math.min(1, f.elapsed / f.duration)
                local eased = 1 - (1 - t) * (1 - t)
                if t >= 1 then
                    f.widget:Destroy()
                    table.remove(ctx.view.floaters, i)
                else
                    local left, top = f.x, f.y
                    if f.followPlayer then
                        left = (ctx.view.heroHpLeft or HERO_X) + f.playerOffsetX
                        top = (ctx.view.heroHpTop or ((GEO.heroY or 0) + M.HERO_HP_Y_OFFSET)) + f.playerOffsetY
                    end
                    f.widget:SetStyle({ left = left, top = top - (f.stationary and 0 or 120 * eased), opacity = 1 - t })
                end
            end
        end
    end

    -- 装备比较及首领窗口只暂停战斗逻辑，已经触发的死亡表现仍须收尾。
    function M.UpdateMonsterDeaths(dt)
        local scaledDt = math.max(0, dt) * ctx.gameSpeed
        for _, m in ipairs(ctx.battle and ctx.battle.monsters or {}) do
            local d = m._deathVisual
            if d and m._w then
                -- 致命一击停顿时，死亡动画和淡出计时一起等待。
                local deathDt = ctx.view.hitStops and ctx.view.hitStops[m._spine] and 0 or scaledDt
                d.elapsed = d.elapsed + deathDt
                local t = math.min(1, d.elapsed / d.duration)
                if t >= 1 then
                    m._w:SetVisible(false)
                    m._deathVisual = nil
                else
                    local opacity = t <= d.hold and 1 or (1 - (t - d.hold) / (1 - d.hold))
                    m._w:SetStyle({ opacity = opacity })
                end
            end
        end
    end

    function M.SpawnCombatFloat(target, amount, kind)
        if GD.main and GD.main.showDamage==false and kind~="heal" and kind~="shield" then return end
        if not ctx.view.scene then return end
        local player = target and target.__isPlayer
        local lay = target and target._lay
        if not player and not lay then return end
        -- 所有数字在命中/获得效果时取当前血条坐标；不再混用怪物初始站位。
        -- 数字生成后保留命中位置，不随角色回位移动。
        local hpLeft = player and (ctx.view.heroHpLeft or HERO_X) or (target._renderHpLeft or lay.x)
        local hpTop = player and (ctx.view.heroHpTop or (GEO.heroY + M.HERO_HP_Y_OFFSET))
            or (target._renderHpTop or (lay.y - math.min(14, math.max(0, lay.y - 2))))
        local x = hpLeft + (player and M.HERO_HP_WIDTH or (target._hpDisplayWidth or lay.w)) / 2
        local y = hpTop + 56
        local text = kind == "shield" and GD.TXT("float_shield", GD.fmtNum(amount))
            or ((kind == "heal" and "+" or "-") .. GD.fmtNum(amount))
        ctx.view.combatFloaters = ctx.view.combatFloaters or M.CombatFloaters.New()
        M.CombatFloaters.Spawn(ctx.view.combatFloaters, UI, ctx.view.scene, player and ctx.battle.player or target,
            x, y, text, kind, ctx.width, GEO.sceneH)
    end

    -- 战斗图片字保留1秒真实阅读时间，同一角色的相同提示重复触发时续时。
    function api.showCombatIcon(unit, assetKey, action, dodge)
        if not ctx.view.scene or not unit or not A[assetKey] then return end
        ctx.view.combatIcons = ctx.view.combatIcons or {}
        for _, entry in ipairs(ctx.view.combatIcons) do
            if entry.unit == unit and entry.assetKey == assetKey then
                entry.time, entry.action, entry.dodge = 0, action, dodge
                entry.widget:SetStyle({opacity = 1})
                return
            end
        end
        local widget = UI.Panel {
            position = "absolute", left = 0, top = 0, width = 113, height = 62, zIndex = 100,
            backgroundImage = A[assetKey], backgroundFit = "contain", backgroundImageOpacity = 1, pointerEvents = "none",
        }
        ctx.view.scene:AddChild(widget)
        table.insert(ctx.view.combatIcons, { unit = unit, assetKey = assetKey, widget = widget,
            time = 0, action = action, dodge = dodge })
    end

    function api.clearCombatIconsForAction(action)
        if not action or not ctx.view.combatIcons then return end
        for i = #ctx.view.combatIcons, 1, -1 do
            local entry = ctx.view.combatIcons[i] --[[@as table<string, any>]]
            if entry.action == action then
                -- 动作结束不缩短阅读时间，只解除动作关联。
                entry.action = nil
            end
        end
    end

    function M.UpdateCombatIcons(dt)
        if not ctx.view.combatIcons then return end
        for i = #ctx.view.combatIcons, 1, -1 do
            local entry = ctx.view.combatIcons[i] --[[@as table<string, any>]]
            entry.time = entry.time + math.max(0, dt)
            if entry.time >= 1 or (entry.unit.__isMonster and not entry.unit.alive) then
                entry.widget:Destroy()
                table.remove(ctx.view.combatIcons, i)
            end
        end
        local counts, indices = {}, {}
        for _, entry in ipairs(ctx.view.combatIcons) do counts[entry.unit] = (counts[entry.unit] or 0) + 1 end
        for i = #ctx.view.combatIcons, 1, -1 do
            local entry = ctx.view.combatIcons[i] --[[@as table<string, any>]]
            local unit = entry.unit
            local hpLeft, hpTop, hpWidth
            if unit.__isPlayer then
                hpLeft, hpTop, hpWidth = ctx.view.heroHpLeft or HERO_X,
                    ctx.view.heroHpTop or (GEO.heroY + M.HERO_HP_Y_OFFSET), M.HERO_HP_WIDTH
            else
                hpLeft, hpTop, hpWidth = unit._renderHpLeft, unit._renderHpTop, unit._hpDisplayWidth or (unit._lay and unit._lay.w)
            end
            if not hpLeft or not hpTop or not hpWidth then
                entry.widget:Destroy()
                table.remove(ctx.view.combatIcons, i)
            else
                local index = indices[unit] or 0
                indices[unit] = index + 1
                -- 暴击、连击、闪避可以同时显示，横向排开，避免延长时长后互相覆盖。
                local width = counts[unit] * 121 - 8
                local left = math.max(8, math.min(ctx.width - width - 8, hpLeft + (hpWidth - width) / 2))
                entry.widget:SetStyle({left = left + index * 121, top = hpTop - 60,
                    opacity = 1 - math.max(0, (entry.time - 0.8) / 0.2)})
            end
        end
    end

    -- ============================================================================
    -- 战斗事件
    -- ============================================================================

    -- 单位 → Spine 控件映射（主角 + 怪物），动画播放统一从这里取
    -- who.__isPlayer 时用 ctx.view.heroSpine，否则用 who._spine
    function api.unitSpine(who)
        if who and who.__isPlayer then return ctx.view.heroSpine end
        return who and who._spine
    end

    function M.BuildGmHitStopControls(top)
        if not ctx.common.showGmSettings() or not CloudSave.IsGM() then return end
        local panel = UI.Panel {id="gm_hit_stop_controls",position="absolute",left=36,top=196,
            width=274,height=78,gap=4,pointerEvents="box-none"}
        local row = UI.Row {width=274,height=50,gap=8,alignItems="center"}
        local field = UI.TextField {id="gm_hit_stop_frames",value=M.GMHitStop.draft,placeholder="0-60",maxLength=2,
            width=136,height=50,fontSize=24,textColor={0,0,0,255},cursorColor={0,0,0,255},
            placeholderColor={110,100,80,255},backgroundColor={255,246,220,245},
            borderColor=ctx.common.rgba(ctx.common.colors.gold),borderWidth=2,borderRadius=7,paddingHorizontal=10,
            onChange=function(_,value) M.GMHitStop.draft=value end,
            onSubmit=function() M.ConfirmGmHitStop() end}
        row:AddChild(field)
        row:AddChild(UI.Label {text="帧",width=26,height=40,fontSize=22,fontColor=ctx.common.rgba(ctx.common.colors.white),
            textAlign="center",textStroke={width=2,color="#17232e"}})
        local confirm = UI.Button {id="gm_hit_stop_confirm",text="确认",width=96,height=50,fontSize=22,
            backgroundColor=ctx.common.rgba(ctx.common.colors.blue),fontColor=ctx.common.rgba(ctx.common.colors.white),borderRadius=7,onClick=M.ConfirmGmHitStop}
        ctx.common.bindPressFeedback(confirm)
        row:AddChild(confirm);panel:AddChild(row)
        local status = UI.Label {id="gm_hit_stop_status",text="",width=274,height=24,fontSize=18,
            fontColor=ctx.common.rgba(ctx.common.colors.white),backgroundColor={0,0,0,150},borderRadius=5,
            textAlign="center",whiteSpace="nowrap",pointerEvents="none"}
        panel:AddChild(status);panel:SetVisible(false);top:AddChild(panel)
        ctx.view.gmHitStopPanel,ctx.view.gmHitStopField,ctx.view.gmHitStopStatus=panel,field,status
    end

    function M.RefreshGmHitStopControls()
        if not ctx.view.gmHitStopPanel then return end
        local visible=ctx.common.showGmSettings() and CloudSave.IsGM() and M.GMHitStop.enabled
        ctx.view.gmHitStopPanel:SetVisible(visible)
        if not visible then return end
        local bounds=ctx.view.hudButtonBounds
        local top=bounds.top+bounds.height+10
        if M.IsCutoutScreenLayout() and ctx.view.waveBlock then
            top=math.max(top,ctx.view.waveBlock.props.top+ctx.view.waveBlock.props.height+10)
        end
        ctx.view.gmHitStopPanel:SetStyle({left=bounds.left+24,top=top})
        if ctx.view.speedCdBox and not M.IsCutoutScreenLayout() then
            ctx.view.speedCdBox:SetStyle({left=bounds.left+310,top=top})
        end
        local active=ctx.battle and ctx.battle.hitStopFrames
        local cfg=GD.cfg.global.combatFeedback
        local text=active~=nil and ("当前"..active.."帧")
            or string.format("普%g / 暴%g帧",cfg.basicHitStopMs*60/1000,cfg.criticalHitStopMs*60/1000)
        local pending=M.GMHitStop.confirmed
        if pending~=nil and pending~=active then text=text.." · 下场"..pending.."帧" end
        ctx.view.gmHitStopStatus:SetText(text)
    end

    function M.SetGmHitStopAdjust(enabled)
        if not ctx.common.showGmSettings() or not CloudSave.IsGM() then return false end
        M.GMHitStop.enabled=enabled==true
        M.RefreshHudScreenLayout()
        return true
    end

    function M.ConfirmGmHitStop()
        if not ctx.common.showGmSettings() or not CloudSave.IsGM() or not M.GMHitStop.enabled then return false end
        local raw=ctx.view.gmHitStopField and ctx.view.gmHitStopField:GetValue() or M.GMHitStop.draft
        local digits=tostring(raw or ""):match("^%s*(%d+)%s*$")
        local frames=digits and tonumber(digits)
        if not frames or frames>60 then
            ctx.common.gameToast("请输入0-60的整数帧数，0为关闭顿帧。",{duration=2,variant='warning'})
            return false
        end
        M.GMHitStop.confirmed=frames
        M.GMHitStop.draft=tostring(frames)
        if ctx.view.gmHitStopField then ctx.view.gmHitStopField:SetValue(M.GMHitStop.draft) end
        M.RefreshGmHitStopControls()
        ctx.common.gameToast("顿帧"..frames.."帧，下一波战斗生效。",{duration=1.8})
        return true
    end

    function M.ApplyGmHitStopForWave()
        if not ctx.battle then return end
        ctx.battle.hitStopFrames=ctx.common.showGmSettings() and CloudSave.IsGM() and M.GMHitStop.enabled
            and M.GMHitStop.confirmed or nil
        M.RefreshGmHitStopControls()
    end

    -- 即时制小怪死亡时白闪和倒地连续播放。首领、非致命命中和 GM 指定顿帧仍按原设置。
    function M.ContinuousMonsterDeath(m)
        return M.rt and m and not m.__isPlayer and m.tier ~= "boss" and m.hp and m.hp <= 0
            and ctx.battle and ctx.battle.hitStopFrames == nil
    end

    -- 停顿只作用于碰撞双方，按实际时间保留，避免高倍速下短于一个显示帧。
    function M.PauseImpact(who, target, critical, action)
        if M.ContinuousMonsterDeath(target) then return end
        -- 远程施法及技能演示保留受击/白闪，不继承普攻或反击的碰撞顿帧。
        if M.skillEffectDemo or (not M.rt and ctx.battle and ctx.battle.pendingCast) then return end
        local cfg = GD.cfg.global.combatFeedback
        local frames=ctx.battle and ctx.battle.hitStopFrames
        if not cfg.enabled and frames==nil then return end
        local seconds=frames~=nil and frames/60 or (critical and cfg.criticalHitStopMs or cfg.basicHitStopMs)/1000
        if seconds <= 0 then return end
        ctx.view.hitStops = ctx.view.hitStops or {}
        local paused = false
        -- 即时制只停受击者骨骼，战斗时钟、飞剑、背景和其他角色继续运行。
        for _, unit in ipairs(M.rt and {target} or {who, target}) do
            local sp = api.unitSpine(unit)
            if sp then
                ctx.view.hitStops[sp] = math.max(ctx.view.hitStops[sp] or 0, seconds)
                sp:SetSpeed(0)
                paused = true
            end
        end
        local active = action or (ctx.battle and ctx.battle.action)
        if paused and active then
            active.hitStopRemaining = math.max(active.hitStopRemaining or 0, seconds * ctx.gameSpeed)
            active.hitStopSpeed = ctx.gameSpeed
        end
    end

    function M.UpdateHitStops(dt)
        local active = ctx.battle and ctx.battle.action
        if active and active.hitStopSpeed and (active.hitStopRemaining or 0) > 0 then
            active.hitStopRemaining = active.hitStopRemaining * ctx.gameSpeed / active.hitStopSpeed
            active.hitStopSpeed = ctx.gameSpeed
        end
        for sp, remaining in pairs(ctx.view.hitStops or {}) do
            remaining = remaining - math.max(0, dt)
            if remaining <= 0 then
                ctx.view.hitStops[sp] = nil
                ctx.speed.gameSpineSpeedOn(sp)
            else
                ctx.view.hitStops[sp] = remaining
            end
        end
    end

    -- 普通颜色是乘法染色，白色不会提亮贴图；双色 dark tint 才能填白不透明轮廓。
    -- 插槽覆盖保留到渲染队列消费完毕，下次动画更新前还原；受击轨道清除内置红染。
    function M.PrepareSpineFeedback(spine)
        if spine._feedbackRender then return end
        spine._feedbackRender = true
        local render, update = spine.Render, spine.Update
        spine.RestoreFlashColors = M.RealtimeHitFeedback.RestoreFlashColors
        function spine:Update(dt)
            M.RealtimeHitFeedback.RestoreAnimated(self)
            self._realtimeHit = M.RealtimeHitFeedback.Update(self._realtimeHit, dt, ctx.view.hitStops and ctx.view.hitStops[self])
            local before = not self._whiteFlashIndependent and self._whiteFlashRemaining
                and self:GetTrackTime(self._whiteFlashTrack or 0)
            -- 即时制怪物的 Move 按车道位移推进，每份位移只消费一次。
            -- 位移已含战斗倍速，抵消 Spine 自带倍速。受击停顿、攻击等沿用原时钟。
            local poseDt = dt
            local cast=self._skillWindup
            if dt>0 and cast then
                -- 施法跟随所属战场的逻辑时间。暂停和切换倍速都不改骨架的全局速度。
                local speed=self.props.speed or 1
                local now=cast.tail and math.max(cast.core.time,cast.tail.time) or cast.core.time
                local progress=math.min(1,(now-cast.start)/cast.windup)
                local remaining=cast.duration*progress-self:GetTrackTime(0)
                poseDt=speed>0 and math.max(0,remaining)/speed or 0
                if progress>=1 then self._skillWindup=nil end
            elseif dt>0 and self._rtMoveStep and self._currentAnimation==GD.cfg.monsters.spine.animMonster.move then
                local speed = self.props.speed or 1
                poseDt = speed>0 and self._rtMoveStep/speed or 0
                self._rtMoveStep = 0
            end
            update(self, poseDt)
            if self._whiteFlashIndependent and self._whiteFlashRemaining then
                local advanced = math.max(0, dt) * math.max(0, self.props.speed or 1)
                self._whiteFlashRemaining = math.max(0, self._whiteFlashRemaining - advanced)
                self._hitFlashStrength = self._whiteFlashRemaining / (self._whiteFlashDuration or GD.cfg.global.hitFlashSec)
                if self._whiteFlashRemaining <= 0 then self._whiteFlashIndependent = false end
            elseif before and self._whiteFlashRemaining then
                local advanced = math.max(0, self:GetTrackTime(self._whiteFlashTrack or 0) - before)
                self._whiteFlashRemaining = math.max(0, self._whiteFlashRemaining - advanced)
                self._hitFlashStrength = self._whiteFlashRemaining / GD.cfg.global.hitFlashSec
            end
        end
        spine:SetStartListener(function(track, animation)
            if track == 1 and animation == GD.cfg.monsters.spine.animPlayer.hurt then
                spine._overlayHurt = true
                spine._neutralHurt = true
                spine._whiteFlashTrack = 1
                spine._whiteFlashRemaining = GD.cfg.global.hitFlashSec
                spine._hitFlashStrength = 1
                return
            end
            if track ~= 0 then return end
            if animation~=GD.cfg.monsters.spine.animPlayer.skill then spine._skillWindup=nil end
            spine._currentAnimation = animation
            spine._completedAnimation = nil
            spine._neutralHurt = spine._overlayHurt or animation == GD.cfg.monsters.spine.animMonster.hurt or animation == GD.cfg.monsters.spine.animPlayer.hurt
            if spine._neutralHurt then
                if not spine._overlayHurt then
                    spine._whiteFlashTrack = 0
                    spine._whiteFlashRemaining = GD.cfg.global.hitFlashSec
                    spine._hitFlashStrength = 1
                end
            elseif animation ~= GD.cfg.monsters.spine.animMonster.die and not spine._whiteFlashIndependent then
                spine._whiteFlashRemaining = nil
                spine._hitFlashStrength = 0
            end
        end)
        spine:SetEndListener(function(track, animation)
            if track == 1 and animation == GD.cfg.monsters.spine.animPlayer.hurt and not spine._whiteFlashIndependent then
                spine._overlayHurt = false
                spine._neutralHurt = false
                spine._whiteFlashRemaining = nil
                spine._hitFlashStrength = 0
            end
        end)
        spine:SetCompleteListener(function(track, animation)
            if track == 0 and spine._currentAnimation == animation then
                spine._completedAnimation = animation
                if not M.rt and spine == ctx.view.heroSpine and animation == GD.cfg.monsters.spine.animPlayer.attack and ctx.view.jinzhaPendingTarget then
                    ctx.view.jinzhaFireReady, ctx.view.jinzhaPendingTarget = ctx.view.jinzhaPendingTarget, nil
                end
            end
        end)
        local function draw(self,nvg)
            local slot = self == ctx.view.heroSpine and self.spineInstance_:FindSlot('wuqi01') or nil
            local pc = self == ctx.view.heroSpine and M.rt and ctx.battle and ctx.battle.pendingCast --[[@as any]]
            local skill = pc and pc.sk --[[@as any]]
            local tint = pc and not pc.struck and require('jinzha_sword_effect').SkillTint(skill.familyId)
            local weapon = tint and self.spineInstance_:FindSlot('wuqi00') or nil
            local wr,wg,wb,wa
            if weapon and weapon:IsValid() then
                wr,wg,wb,wa=weapon:GetColor()
                weapon:SetColor(wr*tint[1]/255,wg*tint[2]/255,wb*tint[3]/255,wa)
            end
            if slot and slot:IsValid() then
                local r,g,b,a=slot:GetColor()
                slot:SetColor(r,g,b,0); render(self,nvg); slot:SetColor(r,g,b,a)
            else render(self,nvg) end
            if weapon and weapon:IsValid() then weapon:SetColor(wr,wg,wb,wa) end
        end
        function spine:Render(nvg)
            local strength = self._hitFlashStrength or 0
            if strength > 0 or self._neutralHurt then
                M.RealtimeHitFeedback.ApplyFlash(self, strength)
            elseif self._whiteFlashNeedsRestore or (self._whiteFlashSlots and self._whiteFlashSlots.strength ~= 0) then
                self:RestoreFlashColors()
            end
            draw(self,nvg)
        end
    end

    function M.StartRealtimeHitFeedback(unit, critical)
        if not M.rt then return end
        local sp = api.unitSpine(unit)
        M.FlashCombatSpine(sp,critical)
    end

    function M.FlashCombatSpine(sp,critical)
        if not sp then return end
        sp._realtimeHit = M.RealtimeHitFeedback.Start(critical)
        sp._whiteFlashIndependent = true
        sp._whiteFlashDuration = M.RealtimeHitFeedback.flashDuration
        sp._whiteFlashRemaining = sp._whiteFlashDuration
        sp._hitFlashStrength = 1
    end

    function M.ResetImpactFeedback()
        local stops = ctx.view.hitStops or {}
        ctx.view.hitStops = {}
        for sp in pairs(stops) do ctx.speed.gameSpineSpeedOn(sp) end
        ctx.view.rtLunge = {}   -- 清掉未完成的前冲，避免重建/切模式后残留位移
    end

    function api.locomotionAnimation(who)
        local config = who.__isPlayer and GD.cfg.monsters.spine.animPlayer or GD.cfg.monsters.spine.animMonster
        -- 即时制御剑推进时保持站姿；怪物仍按自身移动状态切换动作。
        if who.__isPlayer and M.rt and ctx.view.heroSword then return config.idle end
        local moving = M.rt and ((who.__isPlayer and M.rt._playerMoving)
            or (not who.__isPlayer and who.rt and who._rtVisualMoving and who.alive))
        return moving and config.move or config.idle
    end

    -- 一次性动作结束后回到当前移动或待机状态。
    local function playAnim(who, animName)
        local sp = api.unitSpine(who)
        if not sp or not animName or animName == "" then return end
        pcall(function()
            local playerAnim = GD.cfg.monsters.spine.animPlayer
            local hurt = animName == GD.cfg.monsters.spine.animMonster.hurt or animName == playerAnim.hurt
            -- 即时制我方受击只触发独立白闪，不改变任何动作轨道。
            if M.rt and who.__isPlayer and hurt then
                sp._whiteFlashIndependent = true
                sp._whiteFlashRemaining = GD.cfg.global.hitFlashSec
                sp._hitFlashStrength = 1
                return
            end
            if hurt and sp._hurtMixName ~= animName then
                for _, previous in ipairs(sp:GetAnimationNames() or {}) do sp:SetMix(previous, animName, 0) end
                sp._hurtMixName = animName
            end
            local realtimePlayerAttack = M.rt and who.__isPlayer and animName == playerAnim.attack
            local realtimeMonster = M.rt and not who.__isPlayer and who.rt
            local monsterAttack = realtimeMonster and animName == GD.cfg.monsters.spine.animMonster.attack
            local fastAttack = realtimePlayerAttack and ctx.gameSpeed > 1
            if monsterAttack then
                -- 接敌与出手可发生在同一帧，攻击起手不混入上一帧的跑姿。
                local previous = sp._currentAnimation
                if previous then sp:SetMix(previous, animName, 0) end
            elseif realtimePlayerAttack then
                local previous = sp._currentAnimation or playerAnim.idle
                if previous == playerAnim.idle or previous == playerAnim.move or previous == playerAnim.attack then
                    -- 倍速下默认混合可能只剩一帧，把上一动作的持枪姿势叠在攻击起手上。
                    sp:SetMix(previous, animName, fastAttack and 0 or sp.props.defaultMix)
                end
            end
            sp:SetAnimation(animName, false)
            -- 即时制在动作完成后按当时的接敌和移动状态收招，不预排旧的跑步动画。
            if not (M.rt and who.__isPlayer) and not realtimeMonster then
                sp:AddAnimation(api.locomotionAnimation(who), true)
            end
            -- 立即应用切入后的姿势，避免本帧继续渲染上一动作。
            if hurt or fastAttack or monsterAttack then sp:Update(0) end
        end)
    end

    -- 按"语义动作"（attack/hurt）从对应动画表取动画名播放（主角/怪物表分开配置）
    -- 攻击/施法动画：把真实时长回填给 battle（驱动状态机等动画播完再收招回位）
    -- 返回动画时长（秒），资源缺失返回 nil
    function api.playAct(who, kind, windup)
        local sp = GD.cfg.monsters.spine
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        local anim = ((who.__isPlayer or who.__arenaPlayer) and sp.animPlayer or sp.animMonster)[kind]
    ]====]
        local anim = (who.__isPlayer and sp.animPlayer or sp.animMonster)[kind]
        playAnim(who, anim)
        local dur = nil
        local w = api.unitSpine(who)
        if w then
            pcall(function() dur = w:GetAnimationDuration(0) end)
            if not dur or dur <= 0 then dur = nil end
        end
        if kind == "attack" then
            -- 碰撞声由 onAttackImpact 在成功命中时播放；起手与闪避不提前播放。
            local act = ctx.battle and ctx.battle.action
            if act and act.who == who and dur then act.atkDur = dur end
        elseif kind == "skill" then
            -- 施法攻击音效（技能仅主角释放）
            Audio.PlaySfx("skill_cast")
            if windup and windup>0 and dur and M.rt then
                local core=M.rt.core
                w._skillWindup={core=core,start=core.time,windup=windup,duration=dur}
                w:Update(0)
            else
                local pc = ctx.battle and ctx.battle.pendingCast
                if pc and not pc.struck and dur then pc.dur = dur end
            end
        elseif kind == "hurt" and who.__isPlayer then
            -- 受击音效：仅主角（怪物受击/死亡只有动画，不出声）
            Audio.PlaySfx("player_hit")
        end
        return dur
    end
end
