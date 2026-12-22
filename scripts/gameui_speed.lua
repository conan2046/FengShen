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
    local adWatchT = 0        -- 前台剩余秒数；请求另存墙钟截止时间，覆盖熄屏暂停。
    api.pendingSpeedIndex = nil
    api.pendingAdAction = nil   -- 宝箱类型：skill / gem
    local adRequestSerial = 0
    local activeAdRequest = nil  -- 每次请求独立保留奖励快照；超时结束本次请求，不发奖。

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
        if not api.adInFlight or not activeAdRequest then return end
        adWatchT = adWatchT - math.max(0, dt or 0)
        if adWatchT > 0 and os.time() < activeAdRequest.expiresAt then return end
        local request = activeAdRequest
        request.timedOut = true
        -- 与正常回调共用一次性结算，迟到回调不能发奖或清掉新请求。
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

    local function grantAdGem()
        local total = 0
        for _, gem in ipairs(GD.cfg.gems.list) do total = total + gem.dropWeight end
        if total <= 0 then return false end
        local roll = ctx.synthRng:range(1, total)
        for _, gem in ipairs(GD.cfg.gems.list) do
            roll = roll - gem.dropWeight
            if roll <= 0 then
                local ok, result = GD.addGemToBag(GD.main, gem.id)
                if not ok then M.ShowTips(result, nil, nil, true); return false end
                GD.main.gemBagUnread = true
                if GD.session.mode == "main" and GD.session.run then GD.session.run.gemBagUnread = true end
                GD.SaveNow()
                M.RefreshSkillRedDot()
                if ctx.pageShown == "gem" then M.RefreshGemBag() end
                ctx.common.gameToast("获得" .. gem.name, { duration = 2.5 })
                return true
            end
        end
        return false
    end

    -- 广告成功发奖：按 pending 来源分支（X3 时长 / 随机技能书），并计入每日次数
    gameAdFinish = function(result, request)
        if not request or request.finished then return end
        request.finished = true
        -- 旧请求回调不能清掉新请求的等待、奖励来源或广告静音状态。
        if activeAdRequest == request then
            activeAdRequest = nil
            api.adInFlight = false
            adWatchT = -1
            api.pendingSpeedIndex, api.pendingAdAction = nil, nil
            Audio.SetAdMuted(false)
        end
        print("[ad] 请求结算 #" .. request.serial .. " success=" .. tostring(result and result.success == true)
            .. " delayed=" .. tostring(request.timedOut == true) .. " msg=" .. tostring(result and result.msg))
        local ok = result and result.success == true
        -- 世界等级只认本次完整播放，不能进入倍速的免广告或不可用补发分支。
        if request.worldResult then
            local expired = request.timedOut or os.time() >= request.expiresAt
            request.worldResult(ok and not expired, expired and "广告响应超时，未扣充能" or "广告未完成，未扣充能")
            return
        end
        if not ok then
            if request.action and request.action:match("^buff_") then
                M.ShowTips(GD.TXT("ad_fail"), nil, nil, true)
                return
            end
            if request.timedOut then
                -- 无回调超时只解锁并恢复声音，不走广告不可用的补发奖励策略。
                M.ShowTips(GD.TXT("ad_wait_timeout"), nil, nil, true)
                return
            end
            local msg = tostring(result and result.msg or "")
            local playedButIncomplete = msg:find("manual close", 1, true)
                or msg:find("跳过", 1, true) or msg:find("关闭", 1, true)
                or msg:find("未完成", 1, true) or msg:find("skip", 1, true)
            if playedButIncomplete then
                -- 广告已展示但玩家提前关闭：通道正常，不发奖、不弹补发提示
                print("[ad] 玩家未完整观看，不发奖: " .. msg)
                M.ShowTips(GD.TXT("ad_close_no_reward"), nil, nil, true)
                return
            end
            -- 广告未拉起/加载失败/平台不支持：视为不可用，直接补发奖励并提示
            print("[ad] 广告不可用，直接发放奖励: " .. msg)
            request.bypass = true
            ok = true
        end
        if ok then
            if request.entry and not request.bypass then GD.AdWatchRecordComplete(request.entry) end
            local granted = false
            if request.speedIndex then
                local index = request.speedIndex
                local rule = assert(SPEED_RULES[index], "加速档位不存在: " .. tostring(index))
                local durationSec = speedDurationSec(rule)
                local base = math.max(os.time(), GD.main.speed3End or 0)
                GD.main.speed3End = base + durationSec
                -- 若超时后已切到极限，奖励仍属于主线，不覆盖极限当前倍速。
                api.gameSetSpeed(index, false, true)
                if rule.grantedText then
                    M.ShowTips(GD.TXT(rule.grantedText, api.speedMultiplierText(rule), math.floor(durationSec / 60)), nil, nil, true)
                end
                GD.AdConsumeDaily()   -- 完整观看成功 → 计入当日广告次数
                granted = true
            elseif request.action then
                local kind = request.action
                local buffKind = kind:match("^buff_(.+)$")
                if buffKind then
                    granted = GD.AdBuffGrant(buffKind)
                    M.ShowTips(granted and "增益时间增加60分钟" or "增益保存失败，请重试", nil, nil, true)
                else
                    granted = kind == "skill" and grantAdSkillBook() or kind == "gem" and grantAdGem()
                end
                if granted and not buffKind then
                    GD.AdChestConsumeDaily(kind)
                elseif not granted then
                    print("[ad] 宝箱奖励发放失败，未计次: " .. tostring(kind))
                end
            end
            if request.bypass and granted then M.ShowModal("温馨提示", M.AdPolicy.notice, "continue") end
        else
            print("[ad] 广告未完成: " .. tostring(result and result.msg))
            M.ShowTips(GD.TXT("ad_fail"), nil, nil, true)
        end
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
    -- 激励视频请求：防连点；无回调超时后结束请求、恢复操作。
    function api.gameShowAd(worldResult,rewardEntry)
        if api.adInFlight then
            if worldResult then worldResult(false, "已有广告正在播放") end
            return
        end
        local buffKind = api.pendingAdAction and api.pendingAdAction:match("^buff_(.+)$")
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
        adWatchT = GD.cfg.global.adWatchdogSec
        adRequestSerial = adRequestSerial + 1
        local requestSerial = adRequestSerial
        local adEntry = worldResult and (rewardEntry or "world") or api.pendingSpeedIndex and "speed" or (api.pendingAdAction == "skill" and "chest_skill" or api.pendingAdAction == "gem" and "chest_gem" or api.pendingAdAction)
        local request = {serial = requestSerial, speedIndex = api.pendingSpeedIndex, action = api.pendingAdAction, entry = adEntry,
            expiresAt = os.time() + adWatchT, worldResult = worldResult}
        activeAdRequest = request
        GD.AdWatchRecordRequest(adEntry)
        Audio.SetAdMuted(true)
        -- 部分预览端可能同步回调，先等 SDK 确认接受，再结算第一条结果。
        local waiting, immediate = worldResult ~= nil, nil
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
        if accepted == false or (worldResult and accepted ~= true) then
            gameAdFinish({ success = false, msg = "not accepted" }, request)
        elseif immediate then
            gameAdFinish(immediate, request)
        end
    end
    M.gameShowAd = api.gameShowAd
    function api.adWatchStatsText()
        local parts = {}
        for _, e in ipairs({ { key = "speed", name = "加速" }, { key = "chest_skill", name = "技能宝箱" }, { key = "chest_gem", name = "宝石宝箱" },
            { key = "buff_damage", name = "伤害增益" }, { key = "buff_defense", name = "防御增益" }, { key = "buff_health", name = "气血增益" } }) do
            local s = GD.AdWatchGet(e.key)
            parts[#parts + 1] = string.format("%s %d/%d", e.name, s and s.completed or 0, s and s.requests or 0)
        end
        return table.concat(parts, "  |  ")
    end
    function M.AdChestQualityText(kind)
        local first, last
        local function add(quality)
            local order = GD.qOrder[quality]
            if order then
                if not first or order < first.order then first = GD.qById[quality] end
                if not last or order > last.order then last = GD.qById[quality] end
            end
        end
        if kind == "skill" then
            local run = { bestLayer = GD.main.bestLayer or 1 }
            for _, entry in ipairs(GD.cfg.monsters.boxes[1001] or {}) do
                local item = entry.reward and GD.cfg.items[entry.reward[1]]
                if item and item.type == GD.cfg.types.item.skill_book and (entry.prob or 0) > 0
                    and GD.isDropEntryUnlocked(run, entry) and GD.itemQualityAllowed(run, entry.reward[1]) then
                    add(item.quality)
                end
            end
        else
            for _, gem in ipairs(GD.cfg.gems.list) do
                if (gem.dropWeight or 0) > 0 then add(gem.quality) end
            end
        end
        if not first then return "暂无可获得的" .. (kind == "skill" and "技能书" or "宝石") end
        local range = first == last and first.name or (first.name .. "至" .. last.name)
        return "随机获得" .. range .. "品质" .. (kind == "skill" and "技能书" or "宝石")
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
            { kind = "skill", title = "技能宝箱", description = M.AdChestQualityText("skill"), image = "image/book.png" },
            { kind = "gem", title = "宝石宝箱", description = M.AdChestQualityText("gem"), image = "image/gen.png" },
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
            local description = UI.Panel { width = 414, gap = 4, justifyContent = "center", pointerEvents = "none" }
            description:AddChild(UI.Label { text = entry.title, fontSize = 33, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
            description:AddChild(UI.Label { text = entry.description, fontSize = 21, fontColor = ctx.common.colors.ink })
            row:AddChild(description)
            local button = UI.Panel { id = "ad_reward_button_" .. entry.kind, width = 260, height = 80,
                backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill",
                justifyContent = "center", alignItems = "center" }
            local limit = entry.buff and 10 or GD.AdChestDailyLimit(entry.kind)
            local remaining = entry.buff and GD.AdBuffRemainingToday(entry.kind) or GD.AdChestRemainingToday(entry.kind)
            local buttonText = not entry.buff and not M.AdPolicy.enabled and "领取奖励" or "观看广告"
            button:AddChild(UI.Label { text = string.format("%s %d/%d", buttonText, limit - remaining, limit),
                fontSize = 24, fontColor = ctx.common.colors.ink, fontWeight = "bold" })
            button.props.onClick = function()
                if entry.buff and GD.session.mode ~= "main" then M.ShowWarning("请在主线使用增益", nil, nil, true); return end
                local left = entry.buff and GD.AdBuffRemainingToday(entry.kind) or GD.AdChestRemainingToday(entry.kind)
                if left <= 0 then M.ShowTips(GD.TXT("ad_limit_reached"), nil, nil, true); return end
                if entry.kind == "gem" and #(GD.main.gemBag or {}) >= GD.cfg.gems.settings.bagCapacity then
                    M.ShowWarning("宝石背包已满", nil, nil, true); return
                end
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
