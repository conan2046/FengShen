-- OfflineCombatPower 的角色战力，输入为已结算面板。与旧权重、准入值分离。
local config = require("hero_stats_config")
local mathx = require("hero_math")
local M = {}

-- 战力预览沿用表中十进制原文，截取两位小数，避免高层大数精度损失。
local units={"万","亿","兆","京","垓"}
function M.format(value)
    local n=(#value-1)//4
    if #value<=8 or not units[n] then return value end
    local digits=#value-4*n
    return value:sub(1,digits).."."..value:sub(digits+1,digits+2)..units[n]
end

local function safe(value)
    assert(math.tointeger(value) and math.abs(value + 0.0) <= 9007199254740991, "角色战力数值超出安全整数")
    return value + 0.0
end

local function coeff(letter)
    return safe(config.war["forceFormulaParameter" .. letter]) / mathx.W
end

function M.calculate(panel)
    local function x(id)
        local value = safe(panel.values[id] or 0)
        if id >= 4 and id <= 6 then return value end
        return value / mathx.W
    end
    local attack, defense, hp = x(4), x(5), x(6)
    local critical = attack * coeff("A")
    local base = (1-x(68))*critical + x(70)*(x(68)*critical)
    base = defense*coeff("A") + base
    base = x(50)*(x(49)*attack)*coeff("B") + base
    local damage = 1 + x(12)*coeff("C") + x(13)*coeff("D") + x(51)*coeff("E")
    local offense = base * (1+x(52)) * damage
    offense = (1+x(64)+x(66)) * offense * (1+x(47))
    local thorns = x(74)*attack*x(75)*coeff("F")*(1+x(52))*(1+x(64))*(1+x(47))

    local survival = hp*coeff("G") + (x(57)*attack)*(1+x(55))*coeff("B")
    survival = survival * (1+x(8)) * (1+x(65)+x(67))
    survival = survival * (1+x(71)+x(100)+x(101)+x(102)) * (1+x(48))
    survival = survival + (x(72)*defense)*x(73)*coeff("O")

    local other = (x(107)+x(42)+x(80)+x(43)+x(108))*hp*coeff("K")
    other = x(95)*hp*coeff("L") + other
    other = x(44)*hp*coeff("M") + other
    other = (x(61)+x(60))*hp*coeff("N") + other
    other = x(104)*hp*coeff("O") + other
    local power = math.ceil(thorns + offense + survival + other)
    assert(power >= 0, "角色战力为负")
    safe(power)
    return power
end

return M
