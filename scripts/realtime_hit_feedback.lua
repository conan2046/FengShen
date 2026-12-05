-- 独立于战斗坐标的受击表现：真实时间推进，重叠命中从头播放。
local M = { duration = 0.20, flashDuration = 0.14 }

function M.Start(critical)
    return { elapsed = 0, power = critical and 1.25 or 1 }
end

function M.Update(state, dt, held)
    if not state then return nil end
    if not held then state.elapsed = state.elapsed + math.max(0, dt or 0) end
    if state.elapsed >= M.duration then return nil end
    return state
end

function M.Sample(state, direction)
    if not state then return 1, 1, 0 end
    local t = math.min(1, math.max(0, state.elapsed / M.duration))
    local pulse = math.sin(math.pi * t) * (1 - t) * state.power
    return 1 + 0.24 * pulse, 1 - 0.20 * pulse, (direction or 1) * 18 * pulse
end

return M
