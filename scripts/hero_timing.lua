local A=require("hero_attributes")
local X=require("hero_math")
local war=require("hero_stats_config").war
local M={}
local W=X.W

local function attr(panel,id,arg)
    return arg and arg~=0 and A.get(panel,id,arg) or 0
end

local function haste(panel)
    local resist=1+A.get(panel,107)/W
    return A.get(panel,42)-A.get(panel,105)/resist,resist
end

function M.speed(panel)
    local fast,resist=haste(panel)
    return X.round((A.get(panel,43)-A.get(panel,106)/resist)*(1-A.get(panel,173)/(W*resist))
        *(fast/13333*(war.fastToSpeed/W)+1),4)
end

local function cooldownFactor(panel,skill)
    local rate=attr(panel,15,skill.id)+A.get(panel,44)
        +attr(panel,24,skill.group)+attr(panel,33,skill.usage)
    return 1-math.min(6000,rate)/W
end

function M.cooldown(panel,skill)
    return math.max(0,skill.cd)*cooldownFactor(panel,skill)
end

function M.cooldownStep(panel,skill,dt,timeSpeed,firing)
    if skill.cd<=0 or (firing and skill.cdFireAdd~=true and skill.cdFireAdd~=1) then return 0 end
    return X.round(dt*timeSpeed/cooldownFactor(panel,skill),2)
end

-- effectiveDt 已含时间流速、重复、冻结及 speedFire 等上游倍率。
function M.castStep(panel,skill,effectiveDt)
    if effectiveDt<=0 then return 0 end
    local rate=0.0
    if skill.kind~="StopMountSkill" and skill.kind~="MountSupportSkill" then
        rate=attr(panel,16,skill.id)+attr(panel,25,skill.group)+attr(panel,34,skill.usage)
            +(A.get(panel,45)+haste(panel))
    end
    if rate<=-W then return 0 end
    return X.round(effectiveDt*(rate/13333+1),2)
end

return M
