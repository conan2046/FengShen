-- 战斗倍速、激励视频请求和奖励回调。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")
local Audio = require("audio")
local CloudSave = require("cloudsave")
local RealtimeRules = require("battle_realtime_rules")
local SPEED_RULES = GD.cfg.speedRules

return function(M, ctx)
    local api = {}
    ctx.speed = api

    -- 战斗加速档位来自 SpeedRule：影响 battle 时钟 / Spine 动画 / 音效变调；BGM 不变
    api.speedSel = GD.main and GD.main.battleSpeedIndex or 1
    ctx.gameSpeed = SPEED_RULES[1].multiplier
    api.gmSpeedOverride = CloudSave.IsGM() and GD.main and GD.main.gmSpeedOverride == true or false
    api.localGmSpeed = nil -- 本地预览临时倍率，不写入玩家存档
    M.AdPolicy = {enabled = true, -- true 播放广告；false 直接发放对应奖励。
        notice = "因平台调整，广告无法观看，将直接给与奖励！希望给个五星好评"}

    api.adInFlight = false  -- 激励视频请求进行中（防连点）
    api.pendingSpeedIndex = nil
    api.pendingAdAction = nil   -- 技能宝箱或增益
    local adRequestSerial = 0
    local activeAdRequest = nil  -- 每次请求独立保留账号、奖励来源和回调。

    -- ============================================================================
    -- 倍速键只轮换已开放的档位，限时加速由广告奖励面板单独开启或续时。
    -- 倍率同时作用于：battle 逻辑时钟、Spine 动画播放速度、音效变调（BGM 不变）
    -- ============================================================================
    function api.gameSpineSpeedOn(sp)
        if sp then pcall(function() sp:SetSpeed(ctx.view.hitStops and ctx.view.hitStops[sp] and 0 or ctx.gameSpeed) end) end
    end
    function api.gameApplySpineSpeed()
        api.gameSpineSpeedOn(ctx.view.heroSpine)
        if ctx.battle then
            for _, m in ipairs(ctx.battle.monsters or {}) do api.gameSpineSpeedOn(m._spine) end
        end
    end
    function M.TrialSpeedIndex()
        local run = GD.session.run
        if run and SPEED_RULES[run.battleSpeedIndex] then return run.battleSpeedIndex end
        local code = assert(GD.cfg.modes.trial.defaultSpeedCode, "极限模式缺少默认倍速")
        for index, rule in ipairs(SPEED_RULES) do
            if rule.code == code then return index end
        end
        error("极限模式默认倍速不存在: " .. tostring(code))
    end
    function api.refreshGmSpeedButtons()
        local inTrial = GD.session.mode == "trial"
        local activeIndex = inTrial and M.TrialSpeedIndex() or api.speedSel
        for index, button in ipairs(ctx.view.gmSpeedButtons or {}) do
            button:SetStyle({ backgroundColor = ctx.common.rgba((inTrial or not api.localGmSpeed) and activeIndex == index and ctx.common.colors.blue or ctx.common.colors.navy) })
        end
        for multiplier, button in pairs(ctx.view.localGmSpeedButtons or {}) do
            button:SetStyle({ backgroundColor = ctx.common.rgba(not inTrial and api.localGmSpeed == multiplier and ctx.common.colors.blue or ctx.common.colors.navy) })
        end
    end
    function api.gameNormalSpeedIndex()
        local index = GD.main.normalBattleSpeedIndex
        local rule = SPEED_RULES[index]
        if rule and not rule.requiresAd and (GD.main.bestLayer or 1)>=rule.unlockLayer then return index end
        return 1
    end
    function M.SelectedBattleSpeed()
        return SPEED_RULES[GD.session.mode=="trial" and M.TrialSpeedIndex() or api.speedSel].multiplier
    end
    local function playbackSpeed()
        if GD.session.mode=="trial" then return M.SelectedBattleSpeed() end
        return api.localGmSpeed or RealtimeRules.entryPlaybackSpeed(M.rt,M.SelectedBattleSpeed())
    end
    function api.gameRefreshSpeedBtn()
        local inTrial = GD.session.mode == "trial"
        local rule = assert(SPEED_RULES[inTrial and M.TrialSpeedIndex() or api.speedSel], "加速档位不存在: " .. tostring(api.speedSel))
        if ctx.view.speedValue then ctx.view.speedValue:SetText(string.format("×%g", rule.multiplier)) end
        if ctx.view.speedCd then ctx.view.speedCd:SetVisible(not inTrial and rule.requiresAd == true and not api.gmSpeedOverride) end
        if ctx.view.localGmSpeedLabel then
            ctx.view.localGmSpeedLabel:SetText(api.localGmSpeed and ("GM X" .. api.localGmSpeed) or "")
            ctx.view.localGmSpeedLabel:SetVisible(not inTrial and api.localGmSpeed ~= nil)
        end
    end
    function M.ApplyModeSpeed()
        -- 主线和历练共用选择，极限试炼的档位只保存在本次挑战中。
        ctx.gameSpeed = playbackSpeed()
        Audio.sfxRate = ctx.gameSpeed
        api.gameApplySpineSpeed()
        api.gameRefreshSpeedBtn()
        api.refreshGmSpeedButtons()
    end
    function api.gameSetSpeed(index, isGmOverride, mainOnly)
        if isGmOverride and not CloudSave.IsGM() then return false end
        local rule = assert(SPEED_RULES[index], "加速档位不存在: " .. tostring(index))
        if GD.session.mode == "trial" and not mainOnly then
            GD.session.run.battleSpeedIndex = index
            M.ApplyModeSpeed()
            return true
        end
        api.localGmSpeed = nil
        api.speedSel = index
        api.gmSpeedOverride = isGmOverride == true
        GD.main.battleSpeedIndex = index
        GD.main.gmSpeedOverride = api.gmSpeedOverride
        -- X3 不覆盖玩家最近选择的常规档位，本地 GM 倍率也不写入该偏好。
        if not rule.requiresAd then GD.main.normalBattleSpeedIndex = index end
        M.ApplyModeSpeed()
        GD.SaveNow()
        GD.SaveSettingsNow()
    end
    function api.gameSetLocalGmSpeed(multiplier)
        if GD.session.mode == "trial" then return end
        if not CloudSave.IsGM() or not CloudSave.IsLocalPreview() then return end
        if multiplier ~= 5 and multiplier ~= 10 then return end
        api.localGmSpeed = multiplier
        api.gmSpeedOverride = true
        ctx.gameSpeed = multiplier
        Audio.sfxRate = multiplier
        api.gameApplySpineSpeed()
        api.gameRefreshSpeedBtn()
        api.refreshGmSpeedButtons()
    end
    local function speedDurationSec(rule)
        if not rule.buffId then return 0 end
        local buff = assert(GD.cfg.buffs[rule.buffId], rule.code .. " 缺少时长 Buff")
        return assert(buff.time, rule.code .. " 的 Buff 缺少 BuffTime") / 1000
    end
    function api.speedMultiplierText(rule)
        return string.format("%g", rule.multiplier)
    end
    local function showSpeedLocked(rule)
        if not rule.lockedText then return end
        if rule.requiresAd then
            M.ShowTips(GD.TXT(rule.lockedText, math.floor(speedDurationSec(rule) / 60), api.speedMultiplierText(rule)), nil, nil, true)
        else
            M.ShowTips("通关 "..require("hero_campaign").label(rule.unlockLayer).." 后解锁 X"..api.speedMultiplierText(rule).." 加速", nil, nil, true)
        end
    end
    local gameAdFinish   -- 前向声明（广告 watchdog 会调用它）
    function M.CheckAdWatchdog(dt)
        local request = activeAdRequest
        if not request then return end
        -- 主循环在后台暂停。回前台只开始等结果，绝不把停留在广告页的时间算成回调超时。
        if dt == nil then
            request.returnWait = GD.cfg.global.adWatchdogSec
            return
        end
        if not request.returnWait then
            -- 有些宿主覆盖游戏时仍在跑帧，没有前后台事件。等游戏重新收到操作才允许超时。
            request.elapsed = request.elapsed + math.max(0, dt)
            if request.elapsed > 1 and input and (input:GetNumTouches() > 0 or input:GetMouseButtonPress(MOUSEB_LEFT)) then
                request.returnWait = math.max(3, GD.cfg.global.adWatchdogSec - request.elapsed)
            end
            return
        end
        request.returnWait = request.returnWait - math.max(0, dt)
        if request.returnWait > 0 then return end
        request.timedOut = true
        gameAdFinish({ success = false, msg = "ad response timeout" }, request)
    end
    -- 历练中主战场暂停，两个入口都要按现实时间检查。切回常规档后不会重复结算。
    function M.CheckSpeedExpiry()
        local rule=SPEED_RULES[api.speedSel]
        if GD.session.mode=="trial" or not rule.requiresAd or api.gmSpeedOverride
            or (GD.main.speed3End or 0)>os.time() then return end
        api.gameSetSpeed(api.gameNormalSpeedIndex())
        if rule.expiredText then
            M.ShowTips(GD.TXT(rule.expiredText,api.speedMultiplierText(rule),
                api.speedMultiplierText(SPEED_RULES[api.speedSel])),nil,nil,true)
        end
    end
    -- 入场阶段只调整播放节奏，不改存档档位或限时加速的现实到期时间。
    local expChkT = 0
    function api.gameTickSpeed(dt)
        M.CheckSpeedExpiry()
        local rate=playbackSpeed()
        if ctx.gameSpeed~=rate then
            ctx.gameSpeed=rate
            Audio.sfxRate=rate
            api.gameApplySpineSpeed()
        end
        expChkT = expChkT + dt
        if expChkT < GD.cfg.global.speedExpiryCheckSec then return end
        expChkT = 0
        local rule = assert(SPEED_RULES[api.speedSel], "加速档位不存在: " .. tostring(api.speedSel))
        if GD.session.mode ~= "trial" and rule.requiresAd and not api.gmSpeedOverride and ctx.view.speedCd then
            -- 剩余 >=1 小时显示 HH:MM:SS；不足 1 小时显示 MM:SS
            local s = math.max(0, (GD.main.speed3End or 0) - os.time())
            local text
            if s >= 3600 then
                text = string.format("%02d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
            else
                text = string.format("%02d:%02d", s // 60, s % 60)
            end
            -- Yoga 的宽度包含左右内边距；按最宽数字测量，避免每秒改变底框宽度。
            local sample = text:gsub("%d", "8")
            local fontSize, fontFace = Theme.FontSize(ctx.view.speedCd.props.fontSize), Theme.FontFace(nil, "bold")
            local measured = math.max(UI.MeasureTextWidth(sample, fontSize, fontFace), UI.MeasureTextWidth(text, fontSize, fontFace))
            local width = math.max(160, tonumber(ctx.view.speedCd.props.width) or 0, math.ceil(measured) + 32)
            if ctx.view.speedCd.props.width ~= width then
                ctx.view.speedCd:SetStyle({ width = width })
                if ctx.view.speedCdBox then ctx.view.speedCdBox:SetStyle({ width = width }) end
            end
            ctx.view.speedCd:SetText(text)
        end
    end
    -- 广告按钮奖励：1001 单抽箱，沿用主线最高层数的掉落解锁与品质规则。
    local function grantAdSkillBook()
        local tempRun = { bag = GD.main.bag, dex = GD.main.dex, bestLayer = GD.main.bestLayer }
        local granted = GD.rollDropBox(ctx.synthRng, tempRun, 1001, 0)
        ctx.settings.applyConfiguredAutoBuild(GD.session.run)
        GD.SaveNow()
        for _, g in ipairs(granted) do
            if g.skillId and GD.skillsById[g.skillId] then
                ctx.common.gameToast("获得技能书", { duration = 2.5, skillId = g.skillId })
            else
                ctx.common.gameToast(GD.TXT("drop_ok", g.name), { duration = 2.5 })
            end
        end
        return #granted > 0
    end

    -- 即时制不逐帧重算气血上限。领取和到期共用战斗内核的同步规则，续时不额外回血。
    function api.syncAdHealth()
        local battle = ctx.battle
        if not M.rt or not battle or not battle.player
            or GD.session.mode ~= "main" or battle.run ~= GD.session.run then return end
        local active = GD.AdBuffSeconds("health") > 0
        if battle.adHealthActive == active then return end
        battle:syncPlayerMaxHp()
        battle.adHealthActive = active
    end

    local function grantLocalReward(request)
        local granted = false
        if request.speedIndex then
            local index = request.speedIndex
            local rule = assert(SPEED_RULES[index], "加速档位不存在: " .. tostring(index))
            local durationSec = speedDurationSec(rule)
            local base = math.max(os.time(), GD.main.speed3End or 0)
            GD.main.speed3End = base + durationSec
            -- 若等待时已切到极限，奖励仍属于主线，不覆盖极限当前倍速。
            api.gameSetSpeed(index, false, true)
            if rule.grantedText then
                M.ShowTips(GD.TXT(rule.grantedText, api.speedMultiplierText(rule), math.floor(durationSec / 60)), nil, nil, true)
            end
            GD.AdConsumeDaily()   -- 沿用入口的每日次数
            granted = true
        elseif request.action then
            local kind = request.action
            local buffKind = kind:match("^buff_(.+)$")
            if buffKind then
                granted = GD.AdBuffGrant(buffKind)
                if granted and buffKind == "health" then api.syncAdHealth() end
                M.ShowTips(granted and "增益时间增加60分钟" or "增益保存失败，请重试", nil, nil, true)
            else
                granted = kind == "skill" and grantAdSkillBook()
            end
            if granted and not buffKind then
                GD.AdChestConsumeDaily(kind)
            elseif not granted then
                print("[ad] 宝箱奖励发放失败，未计次: " .. tostring(kind))
            end
        end
        if request.bypass and granted then M.ShowModal("温馨提示", M.AdPolicy.notice, "continue") end
    end

    gameAdFinish = function(result, request)
        if not request or request.finished or activeAdRequest ~= request then return end
        request.finished = true
        activeAdRequest = nil
        api.adInFlight = false
        api.pendingSpeedIndex, api.pendingAdAction = nil, nil
        Audio.SetAdMuted(false)

        local ok = type(result) == "table" and result.success == true
        local msg = type(result) == "table" and tostring(result.msg or "") or ""
        print("[ad] 请求结算 #" .. request.serial .. " success=" .. tostring(ok) .. " msg=" .. msg)
        if not request.bypass and request.account ~= GD.main then return end
        if not ok then
            local closed = msg:find("manual close", 1, true) or msg:find("跳过", 1, true)
                or msg:find("关闭", 1, true) or msg:find("未完成", 1, true) or msg:find("skip", 1, true)
            local reason = GD.TXT(request.timedOut and "ad_wait_timeout" or closed and "ad_close_no_reward" or "ad_fail")
            if request.worldResult then request.worldResult(false, reason)
            else M.ShowTips(reason, nil, nil, true) end
            return
        end

        if not request.bypass then
            if request.entry then GD.AdWatchRecordComplete(request.entry) end
            require("hero_coupon_online").complete(request.ticket,function(saved)
                if saved and request.account==GD.main then
                    M.ShowTips("额外获得广告券 ×"..GD.cfg.global.adCouponPerWatch,nil,nil,true)
                end
            end)
        end
        -- 广告本身提供的主线效果不等待券的网络回执。
        if request.worldResult then request.worldResult(true, nil, function() end)
        else grantLocalReward(request) end
    end

    function M.OnSpeedBtn()
        if api.adInFlight then return end
        if GD.session.mode == "trial" then
            api.gameSetSpeed(M.TrialSpeedIndex() % #SPEED_RULES + 1)
            return
        end
        if api.localGmSpeed then
            api.gameSetSpeed(1)
            return
        end
        if api.gmSpeedOverride then
            api.gmSpeedOverride = false
            api.gameRefreshSpeedBtn()
            api.refreshGmSpeedButtons()
        end
        local timed = (GD.main.speed3End or 0)>os.time()
        for offset=1,#SPEED_RULES-1 do
            local index=(api.speedSel+offset-1)%#SPEED_RULES+1
            local rule=SPEED_RULES[index]
            if (GD.main.bestLayer or 1)>=rule.unlockLayer and (not rule.requiresAd or timed) then
                api.gameSetSpeed(index)
                return
            end
        end
    end
    -- 所有新视频入口调用 gameShowAd(done, 入口名)，无需登记或自行发券。
    -- done(ok, reason, appendCoupon) 可在原奖励保存成功后用 appendCoupon(receipt) 合并领奖展示。
    function api.gameShowAd(worldResult,rewardEntry)
        if api.adInFlight then
            if worldResult then worldResult(false, "已有广告正在播放") end
            return
        end
        local buffKind = api.pendingAdAction and api.pendingAdAction:match("^buff_(.+)$")
        if api.pendingAdAction and not buffKind and api.pendingAdAction ~= "skill" then
            api.pendingAdAction = nil
            if worldResult then worldResult(false, "奖励入口已关闭") end
            return
        end
        if worldResult then
            if api.pendingAdAction or api.pendingSpeedIndex or not M.AdPolicy.enabled or not (sdk and sdk.ShowRewardVideoAd) then
                worldResult(false, "广告暂不可用，未扣充能")
                return
            end
        -- 世界等级有独立充能，其余入口沿用各自的每日次数。
        elseif buffKind and GD.AdBuffRemainingToday(buffKind) <= 0
            or api.pendingAdAction and not buffKind and GD.AdChestRemainingToday(api.pendingAdAction) <= 0
            or not api.pendingAdAction and GD.AdRemainingToday() <= 0 then
            M.ShowTips(GD.TXT("ad_limit_reached"), nil, nil, true)
            api.pendingAdAction, api.pendingSpeedIndex = nil, nil
            return
        end
        if not M.AdPolicy.enabled and not buffKind then
            adRequestSerial = adRequestSerial + 1
            local request = {serial = adRequestSerial, speedIndex = api.pendingSpeedIndex,
                action = api.pendingAdAction, bypass = true}
            activeAdRequest = request
            api.adInFlight = true
            gameAdFinish({success = true, msg = "ads disabled"}, request)
            return
        end
        if not (sdk and sdk.ShowRewardVideoAd) then
            api.pendingAdAction, api.pendingSpeedIndex = nil, nil
            M.ShowWarning(GD.TXT("tip_feature_locked"), nil, nil, true) return
        end
        api.adInFlight = true
        adRequestSerial = adRequestSerial + 1
        local requestSerial = adRequestSerial
        local adEntry = worldResult and (rewardEntry or "world") or api.pendingSpeedIndex and "speed" or (api.pendingAdAction == "skill" and "chest_skill" or api.pendingAdAction)
        local request = {serial = requestSerial, speedIndex = api.pendingSpeedIndex, action = api.pendingAdAction, entry = adEntry,
            account = GD.main, elapsed = 0, worldResult = worldResult}
        activeAdRequest = request
        require("hero_coupon_online").watch(function(ok,reply)
            if request.finished or activeAdRequest~=request then return end
            if not ok or request.account~=GD.main or not reply.ad then
                gameAdFinish({success=false,msg="unavailable"},request)
                return
            end
            request.ticket=reply.ad
            GD.AdWatchRecordRequest(adEntry)
            Audio.SetAdMuted(true)
            -- 部分预览端可能同步回调，先等 SDK 确认接受，再结算第一条结果。
            local waiting,immediate=true,nil
            local called,accepted=pcall(function()
                return sdk:ShowRewardVideoAd(function(result)
                    if waiting then
                        immediate=immediate or result or {success=false}
                        return
                    end
                    gameAdFinish(result,request)
                end)
            end)
            waiting=false
            if not called or accepted~=true then
                gameAdFinish({success=false,msg="not accepted"},request)
            elseif immediate then gameAdFinish(immediate,request) end
        end)
    end
    M.gameShowAd = api.gameShowAd
    function api.adWatchStatsText()
        local parts = {}
        for _, e in ipairs({ { key = "speed", name = "加速" }, { key = "chest_skill", name = "技能宝箱" },
            { key = "buff_damage", name = "伤害增益" }, { key = "buff_defense", name = "防御增益" }, { key = "buff_health", name = "气血增益" } }) do
            local s = GD.AdWatchGet(e.key)
            parts[#parts + 1] = string.format("%s %d/%d", e.name, s and s.completed or 0, s and s.requests or 0)
        end
        return table.concat(parts, "  |  ")
    end

    function M.OnAdBtn()
        if api.adInFlight then return end
        local D = require("hero_dialog")
        local skin = require("hero_scroll_skin")
        local overlay = UI.Panel { id = "ad_reward_overlay", position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
        local rewards = {
            { kind = "damage", title = "伤害1.5倍", description = "60分钟内伤害提升至1.5倍", image = "image/buff_damage_native_20261107.png" },
            { kind = "defense", title = "防御1.5倍", description = "60分钟内防御提升至1.5倍", image = "image/buff_defense_native_20261107.png" },
            { kind = "health", title = "气血1.5倍", description = "60分钟内气血上限提升至1.5倍", image = "image/buff_health_native_20261107.png" },
        }
        for i,rule in ipairs(SPEED_RULES) do
            if rule.requiresAd then
                local duration=math.floor(speedDurationSec(rule)/60)
                rewards[#rewards+1]={kind="speed",speedIndex=i,image=rule.icon,
                    title="战斗"..api.speedMultiplierText(rule).."倍速",
                    description=((GD.main.speed3End or 0)>os.time() and "续时" or "开启")..duration.."分钟，可切换倍速"}
            end
        end
        -- 与道具详情共用 720 宽坐标。次数单列，按钮保留图集原始比例。
        local rowW, rowH, gap, inset = 620, 118, 12, 20
        local w = rowW + 2 * inset
        local h = skin.headerHeight + 2 * inset + #rewards * (rowH + gap) - gap
        local card = UI.Panel { id = "ad_reward_card", width = w * 1.5, height = h * 1.5 }
        skin.frame(card, "广告奖励", "ad_reward_close", function() overlay:Destroy() end, nil, ctx.common.bindPressFeedback)
        for index, entry in ipairs(rewards) do
            local y = skin.headerHeight + inset + rowH / 2 + (index - 1) * (rowH + gap)
            local row = D.put(card, UI.Panel { id = "ad_reward_row_" .. entry.kind }, w / 2, y, rowW, rowH)
            skin.art(row, "js_bg_02", rowW / 2, rowH / 2, rowW, rowH)
            D.put(row, UI.Panel { backgroundImage = entry.image, backgroundFit = "contain", pointerEvents = "none" },
                56, rowH / 2, 84, 84)
            D.word(row, entry.title, 260, 40, 296, 42, 30, "#183F68", nil, "left")
            D.word(row, entry.description, 260, 80, 296, 34, 21, "#416C86", nil, "left")
            local limit = entry.speedIndex and (GD.cfg.global.adDailyLimit or 24) or 10
            local function remainingToday()
                if entry.speedIndex then return GD.AdRemainingToday() end
                return GD.AdBuffRemainingToday(entry.kind)
            end
            local remaining = remainingToday()
            local exhausted = remaining <= 0
            local button = D.put(row, UI.Row { id = "ad_reward_button_" .. entry.kind, gap = 8,
                justifyContent = "center", alignItems = "center" }, 512, 45, 183, 72)
            if not exhausted then button:AddChild(require("hero_entry_icons").videoIcon(30)) end
            local caption = D.label(exhausted and "已达上限" or "观看广告", 26)
            button:AddChild(caption)
            skin.paint(button, false, exhausted, caption)
            D.word(row, string.format("今日已领 %d/%d", limit - remaining, limit), 512, 96, 190, 30, 20, "#416C86")
            button.props.onClick = function()
                if GD.session.mode ~= "main" then M.ShowWarning("请在主线使用增益", nil, nil, true); return end
                if api.adInFlight then return end
                if remainingToday() <= 0 then M.ShowTips(GD.TXT("ad_limit_reached"), nil, nil, true); return end
                if entry.speedIndex then
                    local rule=SPEED_RULES[entry.speedIndex]
                    if (GD.main.bestLayer or 1)<rule.unlockLayer then showSpeedLocked(rule);return end
                    api.pendingSpeedIndex,api.pendingAdAction=entry.speedIndex,nil
                else
                    api.pendingSpeedIndex,api.pendingAdAction=nil,"buff_"..entry.kind
                end
                overlay:Destroy()
                M.gameShowAd()
            end
            ctx.common.bindPressFeedback(button)
        end
        overlay:AddChild(card)
        ctx.view.root:AddChild(overlay)
    end
end
