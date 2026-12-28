local A=require("hero_attributes")
local X=require("hero_math")
local war=require("hero_stats_config").war
local M={}
local W=X.W

local function attr(panel,id,arg)
    return arg and arg~=0 and A.get(panel,id,arg) or 0
end

function M.haste(panel,lower)
    local resist=1+A.get(panel,107)/W
    return A.get(panel,42)-(A.get(panel,105)+(lower or 0))/resist,resist
end

function M.speed(panel)
    local fast,resist=M.haste(panel)
    return X.round((A.get(panel,43)-A.get(panel,106)/resist)*(1-A.get(panel,173)/(W*resist))
        *(fast/13333*(war.fastToSpeed/W)+1),4)
end

-- 关卡保留自己的基础行走速度，移速只作用于位移，不能同时加快普攻。
local walkBase
function M.walkFactor(panel)
    if not panel then return 1 end
    walkBase=walkBase or M.speed(A.profession(require("hero_skill_config").job))
    return math.max(0,M.speed(panel)/walkBase)
end

function M.pushDistance(panel,distance)
    return panel and distance/(1+math.max(0,A.get(panel,108))/W) or distance
end

function M.stunAllowed(source,target,rng)
    local chance=W+(source and A.get(source,79) or 0)-(target and A.get(target,80) or 0)
    return chance>=W or chance>0 and rng()*W<=chance
end

-- GEDRole 每次有效眩晕累积 25% 时长衰减，累计与满抗的恢复窗口均为 4 秒。
function M.stunSeconds(target,now,base,source)
    local reduce=now<(target.stunReset or 0) and target.stunReduction or 0
    local extend=source and math.max(0,A.get(source,157))/W or 0
    if reduce<1 then
        target.stunReset=now+4
        target.stunReduction=math.min(1,reduce+.25)
    end
    return base*math.max(0,1+extend-reduce)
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
            +(A.get(panel,45)+M.haste(panel))
    end
    if rate<=-W then return 0 end
    return X.round(effectiveDt*(rate/13333+1),2)
end

return M
