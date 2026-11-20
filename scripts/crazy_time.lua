-- Boss 通关后的独立奖励转盘。图片不含文字；标题、数字、按钮字均由 UI 节点生成。
local UI = require("urhox-libs/UI")
local GD = require("gamedata")
local CloudSave = require("cloudsave")
local Audio = require("audio")
local WheelRules = require("wheel_rules")

local M = {}
local activeOverlay, tickSO, tickNode
local IMAGE = "image/crazy_time/"
local SLOT_COUNT = 32
local AUTO_OPERATE_DELAY = require("system_config_data").wheel.autoOperateDelay

---@return any
function M.Config()
    local config = GD.cfg.global.crazyTime
    if type(config) ~= "table" or config.enabled ~= true then return nil end
    if type(config.slots) ~= "table" or #config.slots ~= SLOT_COUNT then return nil end
    return config
end

function M.Claim(run, slotIndex, count)
    local config = M.Config()
    count = count or 1
    if (count ~= 1 and count ~= 10 and count ~= 100)
        or not config or not run or GD.CrazyTimeChanceCount() < count then return nil end
    -- 对话打开期间也继续战斗；死亡重试换run后，奖励进入当前主线而非失效快照。
    if GD.session.mode ~= "main" or not GD.session.run then return nil end
    run = GD.session.run
    if run.mode ~= "main" then return nil end
    if type(slotIndex) ~= "number" or slotIndex % 1 ~= 0 then return nil end
    local amount = config.slots[slotIndex]
    if type(amount) ~= "number" or amount < 1 or amount % 1 ~= 0 then return nil end
    local oldCount, oldFree = GD.CrazyTimeChanceCount(), run.free or 0
    local oldTotal, oldUpdated = GD.main.totalFree, GD.main.saveUpdatedAt
    local queue = GD.CrazyTimeChanceQueue()
    local removed = {}
    for i = 1, count do removed[i] = table.remove(queue, 1) end
    local reward = removed[1]
    amount = amount * count
    GD.main.crazyTimeTickets = oldCount - count
    run.free = (run.free or 0) + amount
    if not GD.SaveNow() then
        GD.main.crazyTimeTickets, run.free = oldCount, oldFree
        for i = count, 1, -1 do table.insert(queue, 1, removed[i]) end
        GD.main.totalFree, GD.main.saveUpdatedAt = oldTotal, oldUpdated
        return nil
    end
    return amount, reward
end

-- GM 入口复用同一转盘，但不占用 Boss 通关的待领奖状态。
function M.ClaimGM(run, slotIndex)
    local config = M.Config()
    if not CloudSave.IsGM() or not config or not run or run.crazyTimePendingLayer
        or GD.session.run ~= run then return nil end
    if type(slotIndex) ~= "number" or slotIndex % 1 ~= 0 then return nil end
    local amount = config.slots[slotIndex]
    if type(amount) ~= "number" or amount < 1 or amount % 1 ~= 0 then return nil end
    run.free = (run.free or 0) + amount
    GD.SaveNow()
    return amount
end

local function stopTick()
    if tickSO then tickSO:UnsubscribeFromEvent("Update") end
    tickSO, tickNode = nil, nil
end

function M.Close()
    stopTick()
    if activeOverlay then activeOverlay:Destroy(); activeOverlay = nil end
    Audio.SetWheelActive(false)
end

local function imagePanel(name, width, height)
    return UI.Panel {
        width = width, height = height, backgroundImage = IMAGE .. name .. ".png",
        backgroundFit = "contain", pointerEvents = "none",
    }
end

local function rewardSubtitle(reward)
    if reward and reward.layer and reward.layer >= 1 then
        return (reward.mode == "trial" and "试炼" or "") .. "第" .. reward.layer .. "层首领已击败"
    end
    return "待领取的首领奖励"
end

function M.Open(root, screenW, screenH, run, onReward, onContinue, gmMode)
    local config = M.Config()
    if not config or not root or not run then return false end
    if gmMode then
        if not CloudSave.IsGM() or run.crazyTimePendingLayer then return false end
    elseif run.mode ~= "main" or GD.CrazyTimeChanceCount() < 1 then
        return false
    end
    M.Close()


    local overlay = UI.Panel {
        position = "absolute", left = 0, top = 0, width = screenW, height = screenH,
        backgroundColor = { 0, 0, 0, 128 }, justifyContent = "center",
        alignItems = "center", zIndex = 1000,
    }
    activeOverlay = overlay
    local wheelSize = math.floor(math.min(800, screenW - 64, screenH * 0.43))
    local titleWidth = math.floor(math.min(850, screenW - 70))
    local buttonWidth = math.floor(math.min(540, screenW - 120))
    local content = UI.Panel {
        width = math.min(900, screenW - 28), alignItems = "center",
        justifyContent = "center", gap = 15,
    }

    local title = UI.Panel {
        width = titleWidth, height = math.floor(titleWidth * 0.31),
        backgroundImage = IMAGE .. "title.png", backgroundFit = "contain",
        justifyContent = "center", alignItems = "center", gap = 3,
    }
    title:AddChild(UI.Label {
        text = GD.TXT("crazy_title"), fontSize = math.floor(titleWidth * 0.075),
        fontWeight = "bold", fontColor = { 255, 217, 130, 255 }, translateY = 20,
    })
    local sourceText = UI.Label {
        text = gmMode and "GM 转盘测试" or rewardSubtitle(GD.PeekCrazyTimeChance()),
        fontSize = math.floor(titleWidth * 0.029), fontColor = { 255, 240, 207, 255 },
    }
    title:AddChild(sourceText)
    content:AddChild(title)

    local wrap = UI.Panel { width = wheelSize, height = wheelSize + 55, position = "relative" }
    local wheel = UI.Panel {
        position = "absolute", left = 0, top = 55,
        width = wheelSize, height = wheelSize,
        backgroundImage = IMAGE .. "wheel_face.png", backgroundFit = "contain",
        transformOrigin = "center", pointerEvents = "none",
    }
    local center = wheelSize / 2
    local step = 360 / SLOT_COUNT
    local slotLabels = {}
    for i, amount in ipairs(config.slots) do
        local angle = math.rad(-90 + (i - 1) * step)
        local radius = wheelSize * 0.36 + 20
        local label = UI.Label {
            position = "absolute", left = center + radius * math.cos(angle) - 30,
            top = center + radius * math.sin(angle) - 21,
            width = 60, height = 42, text = tostring(amount),
            textAlign = "center", fontSize = math.max(20, math.floor(wheelSize * 0.035)),
            fontWeight = "bold", fontColor = { 255, 250, 228, 255 },
            textStroke = { width = 2, color = { 29, 25, 31, 255 } },
            transformOrigin = "center", pointerEvents = "none",
        }
        wheel:AddChild(label)
        slotLabels[#slotLabels + 1] = label
    end
    -- 一张 peg.png 复用 32 次。软棒位于盘面内缘的格线处，随轮盘一起旋转。
    for i = 1, SLOT_COUNT do
        local angleDeg = -90 + (i - 0.5) * step
        local angle = math.rad(angleDeg)
        local radius = wheelSize * 0.44
        local pegWidth, pegHeight = wheelSize * 0.022, wheelSize * 0.052
        wheel:AddChild(UI.Panel {
            position = "absolute", left = center + radius * math.cos(angle) - pegWidth / 2,
            top = center + radius * math.sin(angle) - pegHeight / 2,
            width = pegWidth, height = pegHeight,
            backgroundImage = IMAGE .. "peg.png", backgroundFit = "contain",
            transformOrigin = "center", rotate = angleDeg + 270,
            pointerEvents = "none",
        })
    end
    wrap:AddChild(wheel)

    local hubSize = math.floor(wheelSize * 0.25)
    local hub = imagePanel("hub", hubSize, hubSize)
    hub:SetStyle({ position = "absolute", left = center - hubSize / 2,
        top = 55 + center - hubSize / 2 })
    wrap:AddChild(hub)
    local pointerWidth = math.floor(wheelSize * 0.095)
    local pointerHeight = math.floor(pointerWidth * 1.31)
    local pointer = imagePanel("pointer", pointerWidth, pointerHeight)
    pointer:SetStyle({ position = "absolute", left = center - pointerWidth / 2,
        top = 2, transformOrigin = "top" })
    wrap:AddChild(pointer)
    content:AddChild(wrap)

    local result = UI.Label {
        width = math.min(900, screenW - 28), height = 42,
        textAlign = "center", text = GD.TXT("crazy_hint"),
        fontSize = 27, fontWeight = "bold",
        fontColor = { 255, 239, 176, 255 },
    }
    local remainingText = UI.Label { text = gmMode and "转动转盘赢取属性点"
        or ("剩余转盘机会：" .. GD.CrazyTimeChanceCount() .. "次 · 战斗继续进行"),
        fontSize = 22, fontColor = {255,240,207,255}, textAlign = "center" }
    content:AddChild(remainingText)
    content:AddChild(result)
    local selectedCount = 1
    local countButtons = {}
    local spinning, finished = false, false
    local resetIdle
    local function refreshCounts()
        if not gmMode and selectedCount > GD.CrazyTimeChanceCount() then selectedCount = 1 end
        for _, item in ipairs(countButtons) do
            local available = GD.CrazyTimeChanceCount() >= item.count
            item.panel:SetStyle({ backgroundColor = selectedCount == item.count
                and { 171, 100, 36, 255 } or { 65, 46, 39, 230 } })
            item.label:SetStyle({ fontColor = available and { 255, 240, 207, 255 }
                or { 145, 135, 125, 255 } })
        end
    end
    if not gmMode then
        local row = UI.Panel { width = buttonWidth, height = 48, flexDirection = "row",
            justifyContent = "center", alignItems = "center", gap = 14 }
        for _, count in ipairs({ 1, 10, 100 }) do
            local option = UI.Panel { width = 125, height = 46, justifyContent = "center",
                alignItems = "center", borderRadius = 8 }
            local label = UI.Label { text = "×" .. count, fontSize = 25, fontWeight = "bold",
                pointerEvents = "none" }
            option:AddChild(label)
            row:AddChild(option)
            countButtons[#countButtons + 1] = { count = count, panel = option, label = label }
            option.props.onClick = function()
                if spinning or finished then return end
                if resetIdle then resetIdle() end
                if GD.CrazyTimeChanceCount() < count then
                    result:SetText("需要" .. count .. "次转盘机会")
                    return
                end
                selectedCount = count
                result:SetText(count > 1 and ("本次结果奖励 ×" .. count) or GD.TXT("crazy_hint"))
                refreshCounts()
                if resetIdle then resetIdle() end
            end
        end
        content:AddChild(row)
        refreshCounts()
    end
    local button = UI.Panel {
        width = buttonWidth, height = math.floor(buttonWidth * 0.25),
        backgroundImage = IMAGE .. "button.png", backgroundFit = "contain",
        justifyContent = "center", alignItems = "center",
    }
    local buttonText = UI.Label {
        position = "absolute", left = 0, top = 34, width = "100%", height = 64,
        padding = 0, textAlign = "center",
        text = GD.TXT("crazy_spin"), fontSize = math.floor(buttonWidth * 0.063),
        fontWeight = "bold", fontColor = { 62, 32, 18, 255 }, pointerEvents = "none",
    }
    button:AddChild(buttonText)
    content:AddChild(button)
    overlay:AddChild(content)
    root:AddChild(overlay)
    Audio.SetWheelActive(true)

    local idleElapsed = 0
    local updateSpin, finishSpin
    local lastButtonText
    local function refreshCountdown()
        if spinning then return end
        local text = finished and "领取" or (GD.TXT("crazy_spin") .. (selectedCount > 1 and " ×" .. selectedCount or ""))
        if not gmMode then text = text .. "(" .. math.max(0, math.ceil(AUTO_OPERATE_DELAY - idleElapsed)) .. ")" end
        if lastButtonText ~= text then buttonText:SetText(text); lastButtonText = text end
    end
    resetIdle = function()
        idleElapsed = 0
        refreshCountdown()
    end
    refreshCountdown()
    overlay.props.onPointerDown = resetIdle

    -- 手动和挂机共用同一入口，Claim 原子扣除机会，避免重复领奖。
    local function operate()
        if activeOverlay ~= overlay then return end
        if finished then
            if not gmMode and GD.CrazyTimeChanceCount() > 0 then
                finished = false
                sourceText:SetText(rewardSubtitle(GD.PeekCrazyTimeChance()))
                result:SetText(GD.TXT("crazy_hint"))
                resetIdle()
                return
            else
                M.Close()
                if onContinue then onContinue() end
                return
            end
        end
        if spinning then
            if finishSpin then finishSpin() end
            return
        end
        local index = WheelRules.Choose()
        local amount, reward
        local count = selectedCount
        if gmMode then amount = M.ClaimGM(run, index) else amount, reward = M.Claim(run, index, count) end
        if not amount then
            resetIdle()
            result:SetText("转盘领取失败，请稍后重试")
            return
        end
        spinning = true
        if not gmMode then
            sourceText:SetText(count > 1 and ("本次消耗" .. count .. "次转盘机会") or rewardSubtitle(reward))
            refreshCounts()
        end
        lastButtonText = nil
        if not gmMode then remainingText:SetText("剩余转盘机会：" .. GD.CrazyTimeChanceCount() .. "次 · 战斗继续进行") end
        buttonText:SetText("跳过动画")
        result:SetText(GD.TXT("crazy_spinning"))
        local target = 360 * (config.turns or 5) - (index - 1) * step
        local mainDuration = math.max(5, tonumber(config.spinSeconds) or 5)
        local fastDuration, slowDuration = mainDuration * 0.48, mainDuration * 0.52
        local slowStartAngle = target - 360
        local jackpotIndex, jackpotAmount, minimumAmount = nil, 0, math.huge
        for slot, value in ipairs(config.slots) do
            if value > jackpotAmount then jackpotIndex, jackpotAmount = slot, value end
            minimumAmount = math.min(minimumAmount, value)
        end
        local neighborIndex
        local nextIndex, previousIndex = index % SLOT_COUNT + 1, (index - 2) % SLOT_COUNT + 1
        if index == jackpotIndex then
            if config.slots[nextIndex] == minimumAmount then neighborIndex = nextIndex
            elseif config.slots[previousIndex] == minimumAmount then neighborIndex = previousIndex end
        elseif config.slots[index] == minimumAmount then
            if nextIndex == jackpotIndex then neighborIndex = nextIndex
            elseif previousIndex == jackpotIndex then neighborIndex = previousIndex end
        end
        local nearJackpot = neighborIndex ~= nil
        local jackpotMiss = config.slots[index] == minimumAmount and neighborIndex == jackpotIndex
        if not neighborIndex then
            neighborIndex = config.slots[nextIndex] >= config.slots[previousIndex]
                and nextIndex or previousIndex
        end
        local direction = neighborIndex == nextIndex and -1 or 1
        -- 大奖旁的保底格只贴近分界软棒，永远不跨进大奖格。
        local settleAngle = target + direction * step * (jackpotMiss and 0.46 or 0.5)
        local wobbleDuration = jackpotMiss and 8 or (nearJackpot and 4.4 or 3.8)
        local totalDuration = mainDuration + wobbleDuration
        local function hermite(startAngle, endAngle, startSpeed, endSpeed, duration, t)
            local u = math.min(1, math.max(0, t / duration))
            local u2, u3 = u * u, u * u * u
            return (2 * u3 - 3 * u2 + 1) * startAngle
                + (u3 - 2 * u2 + u) * duration * startSpeed
                + (-2 * u3 + 3 * u2) * endAngle
                + (u3 - u2) * duration * endSpeed
        end
        local function smoothBetween(a, b, u)
            u = math.min(1, math.max(0, u))
            return a + (b - a) * (u * u * (3 - 2 * u))
        end
        local nearMissStops = {
            { 0, 0.46 }, { 1.1, 0.18 }, { 2.35, 0.44 },
            { 3.55, 0.19 }, { 5.05, 0.39 }, { 5.8, 0.23 },
            { 6.65, 0.48 }, { 7.25, 0.14 }, { 8, 0 },
        }
        local function wobbleAngle(t)
            local u = math.min(1, t / wobbleDuration)
            if jackpotMiss then
                -- 每次贴近软棒都被弹回；最后一次最接近大奖，但始终停在保底格内。
                local proximity = 0
                for i = 2, #nearMissStops do
                    if t <= nearMissStops[i][1] then
                        local previous, current = nearMissStops[i - 1], nearMissStops[i]
                        local progress = (t - previous[1]) / (current[1] - previous[1])
                        proximity = smoothBetween(previous[2], current[2], progress)
                        break
                    end
                end
                return target + direction * step * proximity
            end
            local settleProgress = math.max(0, (u - 0.72) / 0.28)
            local damping = math.exp(-0.18 * t) * (1 - u * u)
            local sway = direction * step * 0.95
                * math.sin(2 * math.pi * 0.58 * t) * damping
            return smoothBetween(settleAngle, target, settleProgress) + sway
        end
        local elapsed, lastAngle, lastTick = 0, 0, 0
        local nearPegMode, lastPegPressure = false, 0
        finishSpin = function()
            if activeOverlay ~= overlay or not spinning then return end
            wheel:SetStyle({ rotate = target })
            for _, label in ipairs(slotLabels) do label:SetStyle({ rotate = -target }) end
            pointer:StopAnimation()
            pointer:SetStyle({ rotate = 0 })
            updateSpin, finishSpin = nil, nil
            result:SetText(GD.TXT("crazy_result", amount))
            spinning, finished = false, true
            resetIdle()
            if onReward then onReward(amount) end
        end
        updateSpin = function(dt)
            if activeOverlay ~= overlay or not spinning then return end
            elapsed = math.min(totalDuration, elapsed + dt)
            local angle
            if elapsed <= fastDuration then
                angle = hermite(0, slowStartAngle, 720, 220, fastDuration, elapsed)
            elseif elapsed <= mainDuration then
                angle = hermite(slowStartAngle, settleAngle, 220, 0, slowDuration,
                    elapsed - fastDuration)
            else
                angle = wobbleAngle(elapsed - mainDuration)
            end
            wheel:SetStyle({ rotate = angle })
            for _, label in ipairs(slotLabels) do label:SetStyle({ rotate = -angle }) end
            local tick = math.floor((angle + step / 2) / step)
            if jackpotMiss and elapsed >= mainDuration - 0.5 then
                if not nearPegMode then pointer:StopAnimation(); nearPegMode = true end
                local proximity = direction * (angle - target) / step
                local pressure = math.min(1, math.max(0, (proximity - 0.27) / 0.19))
                -- 擦边阶段每次重新压到软棒时响一次，持续受压期间不逐帧重复。
                if pressure > 0 and lastPegPressure <= 0 then Audio.PlaySfx("wheel_tick") end
                lastPegPressure = pressure
                pointer:SetStyle({ rotate = direction * 26 * pressure })
            elseif tick ~= lastTick then
                lastTick = tick
                local tickSpeed = math.abs(angle - lastAngle) / math.max(dt, 0.001)
                local tickDuration = math.max(0.08, math.min(elapsed > mainDuration and 0.55 or 0.34,
                    step / math.max(tickSpeed, 1) * (elapsed > mainDuration and 2 or 1.2)))
                local flick = angle >= lastAngle and 18 or -18
                pointer:StopAnimation()
                pointer:Animate({
                    keyframes = { [0] = { rotate = 0 }, [0.45] = { rotate = flick }, [1] = { rotate = 0 } },
                    duration = tickDuration, easing = "easeOut", fillMode = "forwards",
                })
                Audio.PlaySfx("wheel_tick")
            end
            lastTick = tick
            lastAngle = angle
            if elapsed < totalDuration then return end
            finishSpin()
        end
    end
    button.props.onClick = function()
        resetIdle()
        operate()
    end
    local closeSize = math.floor(math.min(72, titleWidth * 0.085))
    local close = UI.Panel {
        position = "absolute", right = 0, top = math.floor(titleWidth * 0.07),
        width = closeSize, height = closeSize,
        backgroundImage = "image/ui_common_right.png", backgroundFit = "contain",
    }
    close.props.onClick = function()
        if spinning and finishSpin then finishSpin() end
        if activeOverlay ~= overlay then return end
        M.Close()
        if onContinue then onContinue() end
    end
    title:AddChild(close)

    -- 使用原始 Update 时间，不随战斗倍速加速；动画结束后保留闲置检测，
    -- 同时兜底玩家手动转完却没有点击领取的情况。GM 测试仍保持手动操作。
    tickNode = Node()
    tickSO = tickNode:CreateScriptObject("LuaScriptObject")
    tickSO:SubscribeToEvent("Update", function(_, _, eventData)
        if activeOverlay ~= overlay then return end
        local dt = eventData["TimeStep"]:GetFloat()
        if not gmMode and not spinning then
            idleElapsed = math.min(AUTO_OPERATE_DELAY, idleElapsed + dt)
            refreshCountdown()
            if idleElapsed >= AUTO_OPERATE_DELAY then
                operate()
                if activeOverlay ~= overlay then return end
            end
        end
        if updateSpin then updateSpin(dt) end
    end)
    return true
end

return M
