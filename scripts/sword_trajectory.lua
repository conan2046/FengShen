-- 同一轮飞剑均匀覆盖随机角度范围，并在各区间内抖动。
local M = {}

function M.Angle(index, count, randomValue, maxDegrees)
    local n = math.max(1, count or 1)
    local sample = ((index - 1 + math.max(0, math.min(1, randomValue))) / n) * 2 - 1
    return sample * maxDegrees * math.pi / 180
end

function M.Bend(angle, distance)
    -- 二次曲线中点的实际偏移只有控制点偏移的一半；外侧飞剑需要更大的控制点偏移。
    local limit = distance * 2.4
    return math.max(-limit, math.min(limit, math.tan(angle) * distance * 2.0))
end

-- 计算固定目标时曲线首次进入命中半径的参数，补偿不同弧度的提前碰撞。
function M.ControlPoint(x0, y0, tx, ty, bend)
    local dx,dy = tx-x0,ty-y0
    local distance = math.max(1, math.sqrt(dx*dx+dy*dy))
    local cx,cy = (x0+tx)*0.5-dy/distance*bend, (y0+ty)*0.5+dx/distance*bend
    -- 根据参考图限制初始切线：向上约 52°、向下约 20°。
    local direction = dx < 0 and -1 or 1
    local forward = math.max(math.abs(dx)*0.25, direction*(cx-x0), 1)
    cx = x0 + direction*forward
    cy = math.max(y0-math.tan(math.rad(52))*forward,
        math.min(y0+math.tan(math.rad(20))*forward, cy))
    return cx,cy
end

function M.ImpactFraction(x0, y0, cx, cy, tx, ty, radius)
    local dx,dy=x0-tx,y0-ty
    if dx*dx+dy*dy <= radius*radius then return 0 end
    local lo, hi = 0, 1
    for _ = 1, 28 do
        local t = (lo + hi) * 0.5
        local u = 1 - t
        local x = u*u*x0 + 2*u*t*cx + t*t*tx - tx
        local y = u*u*y0 + 2*u*t*cy + t*t*ty - ty
        if x*x + y*y <= radius*radius then hi=t else lo=t end
    end
    return hi
end

return M
