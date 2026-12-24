-- 战斗数字使用真实秒计时；不影响战斗、Spine 或技能提示的倍速。
local M = {}

-- 飘字弹出时放大到 1.24 倍，峰值描边也限制在 720 宽的一像素内。
local peakScale = 1.24
local strokeWidth = 1.5 / peakScale
local styles = {
    damage = {size = 26, color = {250, 245, 225, 255}},
    critical = {size = 38, color = {255, 190, 55, 255}},
    hurt = {size = 34, color = {255, 125, 125, 255}},
    hurtCritical = {size = 44, color = {255, 85, 85, 255}},
    heal = {size = 32, color = {120, 235, 140, 255}},
    shield = {size = 32, color = {120, 205, 255, 255}},
}

function M.New()
    return {items = {}, pool = {}, serial = setmetatable({}, {__mode = "k"})}
end

-- 场景重建前调用：池中挂接已随旧场景作废，控件必须显式销毁，避免节点泄漏。
function M.Destroy(state)
    if not state then return end
    for i = #state.items, 1, -1 do
        local widget = state.items[i].widget
        if widget then widget:Destroy() end
        state.items[i] = nil
    end
    for _, widget in ipairs(state.pool or {}) do widget:Destroy() end
    if state.pool then for k in pairs(state.pool) do state.pool[k] = nil end end
end

local function clamp(value, low, high)
    return math.max(low, math.min(high, value))
end

local function pose(f)
    local t = clamp(f.elapsed / f.duration, 0, 1)
    local drift = 1 - (1 - t) ^ 3
    local scale
    if t < 0.12 then
        scale = 0.65 + (peakScale - 0.65) * (1 - (1 - t / 0.12) ^ 3)
    elseif t < 0.29 then
        scale = peakScale - (peakScale - 1) * (1 - (1 - (t - 0.12) / 0.17) ^ 2)
    else
        local ending = clamp((t - 0.72) / 0.28, 0, 1)
        scale = 1 - 0.25 * ending
    end
    return f.x + f.side * 18 * drift, f.y - f.rise * drift,
        scale, 1 - clamp((t - 0.65) / 0.35, 0, 1)
end

local function remove(state, index)
    local f = state.items[index]
    -- 控件隐藏后回收进池复用，避免每次命中同步销毁/新建 Label（命中帧尖刺来源）。
    local widget = f.widget
    if widget then
        widget:SetVisible(false)
        state.pool = state.pool or {}
        if #state.pool < 48 then state.pool[#state.pool + 1] = widget else widget:Destroy() end
    end
    table.remove(state.items, index)
end

local function overlapArea(x, y, width, height, other)
    local ox, oy = other.drawX, other.drawY
    -- 预留弹出最大缩放和双方的横向漂移，不只比较当前缩小后的字框。
    local overlapW = math.max(0, (width + other.width) * 0.62 + 36 - math.abs(x - ox))
    if overlapW == 0 then return 0 end
    local overlapH = math.max(0, (height + other.height) * 0.62 + 10
        - math.abs(y + height / 2 - oy - other.height / 2))
    return overlapW * overlapH
end

function M.Spawn(state, ui, scene, owner, x, y, text, kind, sceneW, sceneH)
    if not scene then return end
    local style = styles[kind] or styles.damage
    -- 极端高频时回收最旧的数字，限制 UI 数量；不改变任何实际伤害。
    local count, oldest = 0, nil
    for i, f in ipairs(state.items) do
        if f.owner == owner then count = count + 1; oldest = oldest or i end
    end
    if count >= 8 then remove(state, oldest) end
    if #state.items >= 48 then remove(state, 1) end
    local serial = (state.serial[owner] or 0) + 1
    state.serial[owner] = serial
    local side = serial % 2 == 1 and -1 or 1
    local width = math.max(110, math.min(300, (utf8.len(text) or #text) * style.size * 0.75 + 24))
    local height = style.size * 1.5
    local sw, sh = sceneW or 1080, sceneH or 640
    -- 技能名占场景顶部 60..128；数字整个上飘过程留在其下方。
    -- 纵向只向下错开最多 24，避免群攻/追击把数字推高数百设计像素。
    local rise = 36
    local maxY = math.max(0, sh - height * 1.24 - 8)
    local minY = math.min(140 + rise, maxY)
    local baseY = clamp(y, minY, maxY)
    rise = math.min(rise, math.max(0, baseY - 140))
    local bestX, bestY, bestScore, bestSide
    -- 沿用上一次实际绘制位置。同帧新飘字尚未移动，不必逐个重算旧飘字轨迹。
    -- 左右交替作为首选；按已显示数字的位置挑选较空的轨道，不使用战斗随机源。
    -- 文本容器较宽，但不能按容器宽度把飘字推到其他单位或空处。
    local stepX, stepY = 38, 12
    for row = 0, 2 do
        for lane = 1, 4 do
            local direction = lane % 2 == 1 and side or -side
            local laneOffset = lane <= 2 and 0.5 or 1.5
            local cx = clamp(x + direction * stepX * laneOffset, width * 0.62 + 24, sw - width * 0.62 - 24)
            local cy = clamp(baseY + row * stepY, minY, maxY)
            local score = row * 30 + (lane - 1) * 10
            for _, other in ipairs(state.items) do
                -- 重叠面积非负，平分时保留先入选的轨道。
                if bestScore and score >= bestScore then break end
                score = score + overlapArea(cx, cy, width, height, other)
            end
            if not bestScore or score < bestScore then
                bestX, bestY, bestScore, bestSide = cx, cy, score, direction
            end
        end
    end
    -- 所有候选都拥挤时回收挡住新数字的旧视觉，不再把新数字推到高处。
    -- 只操作 UI 生命周期，绝不合并、延后或减少实际伤害结算。
    for i = #state.items, 1, -1 do
        if state.items[i].owner == owner and overlapArea(bestX, bestY, width, height, state.items[i]) > 0 then
            remove(state, i)
        end
    end
    local widget = state.pool and #state.pool > 0 and table.remove(state.pool) or nil
    if widget then
        -- 池化复用：重置文本、样式与上一轮残留的动画属性，再挂回当前场景。
        widget:SetText(text)
        widget:SetStyle({
            left = bestX - width / 2, top = bestY, width = width, height = height,
            fontSize = style.size, fontColor = style.color,
            textStroke = {width = strokeWidth, color = "#17131B"},
            scale = 0.65, opacity = 1, translateX = 0, translateY = 0,
        })
        widget:SetVisible(true)
        scene:AddChild(widget)
    else
        widget = ui.Label {
            position = "absolute", left = bestX - width / 2, top = bestY,
            width = width, height = height, text = text, textAlign = "center", maxLines = 1,
            fontSize = style.size, fontColor = style.color, fontWeight = "bold",
            textStroke = {width = strokeWidth, color = "#17131B"}, pointerEvents = "none",
            scale = 0.65, transformOrigin = "center", zIndex = 110,
        }
        scene:AddChild(widget)
    end
    local f = {widget = widget, owner = owner, kind = kind, x = bestX, y = bestY,
        width = width, height = height, side = bestSide, elapsed = 0, drawX = bestX, drawY = bestY,
        duration = (kind == "critical" or kind == "hurtCritical") and 0.88 or 0.78,
        rise = rise}
    state.items[#state.items + 1] = f
    return f
end

function M.Update(state, dt, showDamage)
    if not state then return end
    for i = #state.items, 1, -1 do
        local f = state.items[i]
        f.elapsed = f.elapsed + math.max(0, dt)
        if f.elapsed >= f.duration or (showDamage==false and f.kind~="heal" and f.kind~="shield") then
            remove(state, i)
        else
            local x, y, scale, opacity = pose(f)
            f.drawX, f.drawY = x, y
            -- 飘字只改变绘制变换和透明度；直接更新表现属性，避免每个数字
            -- 每帧把整棵 Yoga 布局标脏。带显式过渡的控件保留原有路径。
            local widget = f.widget
            if widget.transitionConfig_ then
                widget:SetStyle({translateX = x - f.x, translateY = y - f.y,
                    scale = scale, opacity = opacity})
            else
                local props = widget.props
                props.translateX, props.translateY = x - f.x, y - f.y
                props.scale, props.opacity = scale, opacity
            end
        end
    end
end

return M
