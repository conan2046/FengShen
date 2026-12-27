-- 战斗倍速、激励视频请求和奖励回调。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")
local Audio = require("audio")
local CloudSave = require("cloudsave")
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
    -- 战斗加速（X1/X2/X3 单槽循环）+ 激励视频（解锁 X3，60 分钟）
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
        -- 限时倍率到期后使用已解锁的最高常规倍率，不受旧存档或之前选择 X1 影响。
        local index = 1
        for candidate, rule in ipairs(SPEED_RULES) do
            if not rule.requiresAd and (GD.main.bestLayer or 1) >= rule.unlockLayer
                and rule.multiplier > SPEED_RULES[index].multiplier then
                index = candidate
            end
        end
        return index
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
        -- speedSel和GM倍率仅属于主线；极限倍速只保存在本次挑战的run上。
        ctx.gameSpeed = GD.session.mode == "trial" and SPEED_RULES[M.TrialSpeedIndex()].multiplier
            or api.localGmSpeed or SPEED_RULES[api.speedSel].multiplier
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
            M.ShowTips(GD.TXT(rule.lockedText, rule.unlockLayer, api.speedMultiplierText(rule)), nil, nil, true)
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
    -- X3 时长到期 → 自动恢复最高常规倍率（当前为 X2，每秒检查，Update 驱动）
    local expChkT = 0
    function api.gameTickSpeed(dt)
        expChkT = expChkT + dt
        if expChkT < GD.cfg.global.speedExpiryCheckSec then return end
        expChkT = 0
        local rule = assert(SPEED_RULES[api.speedSel], "加速档位不存在: " .. tostring(api.speedSel))
        if GD.session.mode ~= "trial" and rule.requiresAd and not api.gmSpeedOverride and (GD.main.speed3End or 0) <= os.time() then
            api.gameSetSpeed(api.gameNormalSpeedIndex())
            if rule.expiredText then
                M.ShowTips(GD.TXT(rule.expiredText, api.speedMultiplierText(rule),
                    api.speedMultiplierText(SPEED_RULES[api.speedSel])), nil, nil, true)
            end
        elseif GD.session.mode ~= "trial" and rule.requiresAd and not api.gmSpeedOverride and ctx.view.speedCd then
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
            local fontSize, fontFace = Theme.FontSize(18), Theme.FontFace(nil, "bold")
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
        M.RefreshBag()
        for _, g in ipairs(granted) do
            if g.skillId and GD.skillsById[g.skillId] then
                ctx.common.gameToast("获得技能书", { duration = 2.5, skillId = g.skillId })
            else
                ctx.common.gameToast(GD.TXT("drop_ok", g.name), { duration = 2.5 })
            end
        end
        return #granted > 0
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

    -- 单独记账，页面关闭、倒计时结束等情况不会吞掉已完整观看的券。
    local function grantCoupon()
        local resources = GD.main and GD.main.heroResources
        if not resources then return end
        local seq = tonumber(resources.sequence.adCoupon or 0) + 1
        local saved, receipt = GD.ChangeHeroResources("adCoupon", seq)
        if saved and not receipt.duplicate then return receipt end
        print("[ad] 广告券入账失败: " .. tostring(receipt))
        M.ShowWarning("广告券保存失败，请检查存储空间", nil, nil, true)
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

        local coupon
        if not request.bypass then
            coupon = grantCoupon()
            if request.entry then GD.AdWatchRecordComplete(request.entry) end
        end
        -- 有通用领奖窗时合入同一张回执，其余入口使用独立到账提示。
        local shown = false
        local function appendCoupon(receipt)
            if not coupon or shown or not receipt.grants then return end
            table.insert(receipt.grants, coupon)
            shown = true
        end
        if request.worldResult then request.worldResult(true, nil, appendCoupon)
        else grantLocalReward(request) end
        if coupon and not shown then M.ShowTips("额外获得广告券 ×" .. coupon.count, nil, nil, true) end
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
        -- 当前已是广告加速档时，点击直接续时，不切回普通倍率。
        if SPEED_RULES[api.speedSel].requiresAd then
            api.pendingSpeedIndex = api.speedSel
            M.gameShowAd()
            return
        end
        local nx = api.speedSel % #SPEED_RULES + 1
        local rule = assert(SPEED_RULES[nx], "加速档位不存在: " .. tostring(nx))
        if (GD.main.bestLayer or 1) < rule.unlockLayer then
            showSpeedLocked(rule)
            return
        end
        if rule.requiresAd and (GD.main.speed3End or 0) <= os.time() then
            if M.AdPolicy.enabled then showSpeedLocked(rule) end
            api.pendingSpeedIndex = nx
            M.gameShowAd()
            return
        end
        api.gameSetSpeed(nx)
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
        GD.AdWatchRecordRequest(adEntry)
        Audio.SetAdMuted(true)
        -- 部分预览端可能同步回调，先等 SDK 确认接受，再结算第一条结果。
        local waiting, immediate = true, nil
        local called, accepted = pcall(function()
            return sdk:ShowRewardVideoAd(function(result)
                if waiting then
                    immediate = immediate or result or {success = false}
                    return
                end
                gameAdFinish(result, request)
            end)
        end)
        waiting = false
        if not called then
            print("[ad] 广告请求异常: " .. tostring(accepted))
            gameAdFinish({ success = false, msg = "request failed" }, request)
            return
        end
        if accepted ~= true then
            gameAdFinish({ success = false, msg = "not accepted" }, request)
        elseif immediate then
            gameAdFinish(immediate, request)
        end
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
    local function skillChestQualityText()
        local first, last
        local function add(quality)
            local order = GD.qOrder[quality]
            if order then
                if not first or order < first.order then first = GD.qById[quality] end
                if not last or order > last.order then last = GD.qById[quality] end
            end
        end
        local run = { bestLayer = GD.main.bestLayer or 1 }
        for _, entry in ipairs(GD.cfg.monsters.boxes[1001] or {}) do
            local item = entry.reward and GD.cfg.items[entry.reward[1]]
            if item and item.type == GD.cfg.types.item.skill_book and (entry.prob or 0) > 0
                and GD.isDropEntryUnlocked(run, entry) and GD.itemQualityAllowed(run, entry.reward[1]) then
                add(item.quality)
            end
        end
        if not first then return "暂无可获得的技能书" end
        local range = first == last and first.name or (first.name .. "至" .. last.name)
        return "随机获得" .. range .. "品质技能书"
    end

    function M.OnAdBtn()
        if ctx.battleTestActive then return end
        if api.adInFlight then return end
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height,
            backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
        local card = UI.Panel { width = 920, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 28,
            alignItems = "center", gap = 12, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
        local close = UI.Panel { width = 60, height = 48, alignSelf = "flex-end", justifyContent = "center", alignItems = "center" }
        close:AddChild(UI.Label { text = "×", fontSize = 36, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
        close.props.onClick = function() overlay:Destroy() end
        card:AddChild(close)
        for index, entry in ipairs({
            { kind = "skill", title = "技能宝箱", description = skillChestQualityText(), image = "image/book.png" },
            { kind = "damage", title = "伤害1.5倍", description = "60分钟内伤害提升至1.5倍", image = "image/buff_damage_native_20261107.png", buff = true },
            { kind = "defense", title = "防御1.5倍", description = "60分钟内防御提升至1.5倍", image = "image/buff_defense_native_20261107.png", buff = true },
            { kind = "health", title = "气血1.5倍", description = "60分钟内气血上限提升至1.5倍", image = "image/buff_health_native_20261107.png", buff = true },
        }) do
            if index > 1 then
                card:AddChild(UI.Panel { width = 826, height = 2, backgroundColor = { 201, 183, 138, 180 }, pointerEvents = "none" })
            end
            local row = UI.Row { id = "ad_reward_row_" .. entry.kind, width = 840, height = 140, gap = 20,
                alignItems = "center", justifyContent = "center" }
            row:AddChild(UI.Panel { width = 124, height = 124, backgroundImage = entry.image, backgroundFit = "contain", pointerEvents = "none" })
            local description = UI.Panel { width = 372, gap = 4, justifyContent = "center", pointerEvents = "none" }
            description:AddChild(UI.Label { text = entry.title, fontSize = 33, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
            description:AddChild(UI.Label { text = entry.description, fontSize = 21, fontColor = ctx.common.colors.ink })
            row:AddChild(description)
            local button = UI.Row { id = "ad_reward_button_" .. entry.kind, width = 304, height = 80, gap = 8,
                justifyContent = "center", alignItems = "center" }
            local limit = entry.buff and 10 or GD.AdChestDailyLimit(entry.kind)
            local remaining = entry.buff and GD.AdBuffRemainingToday(entry.kind) or GD.AdChestRemainingToday(entry.kind)
            local video = entry.buff or M.AdPolicy.enabled
            if video then button:AddChild(require("hero_entry_icons").videoIcon(30)) end
            local buttonText = video and "观看广告" or "领取奖励"
            local caption = UI.Label { text = string.format("%s %d/%d", buttonText, limit - remaining, limit),
                fontSize = 21, whiteSpace = "nowrap", pointerEvents = "none",
                fontWeight = "bold" }
            button:AddChild(caption)
            require("hero_scroll_skin").paint(button, false, remaining <= 0, caption)
            button.props.onClick = function()
                if entry.buff and GD.session.mode ~= "main" then M.ShowWarning("请在主线使用增益", nil, nil, true); return end
                local left = entry.buff and GD.AdBuffRemainingToday(entry.kind) or GD.AdChestRemainingToday(entry.kind)
                if left <= 0 then M.ShowTips(GD.TXT("ad_limit_reached"), nil, nil, true); return end
                api.pendingSpeedIndex, api.pendingAdAction = nil, entry.buff and "buff_" .. entry.kind or entry.kind
                overlay:Destroy()
                M.gameShowAd()
            end
            ctx.common.bindPressFeedback(button)
            row:AddChild(button)
            card:AddChild(row)
        end
        overlay:AddChild(card)
        ctx.view.root:AddChild(overlay)
    end
end
