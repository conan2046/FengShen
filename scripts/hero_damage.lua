-- g.ai.role.skill.effect 的已解析快照。调用者先执行相应触发器，再交给判定或伤害函数。
-- rng() 返回 [0,1)，rng(lo,hi) 返回闭区间整数。禁止复用同一个随机浮动。
local A = require("hero_attributes")
local X = require("hero_math")
local war = require("hero_stats_config").war
local W, round = X.W, X.round
---@type number
local minimum = war.defMin / W
local M = {}

local function penetrate(resist, amount)
    return resist < 0 and resist or resist * (1-amount/W)
end

local function scoped(panel, key, id)
    if id == nil or id == 0 then return 0 end
    return A.get(panel, key, id)
end

local function fixed(rate, rng)
    if rate > W-1 then return true end
    if rate < 1 then return false end
    return W*rng() <= rate
end

function M.hit(a,b,c,rng)
    local mode = c.hitType
    if mode == "no" then return false end
    if mode == "sure" then return true end
    if mode == "stun" or mode == "lossMove" then
        local chance = A.get(a,mode) - A.get(b,mode.."Def")
        return chance > 0 and W*rng() <= chance
    end
    if c.forceHit then return true end
    if c.forceDodge then return false end
    if mode == "fixed" then return fixed(c.hitRate,rng) end
    assert(mode=="hit" or mode=="dodge","未知命中类型")
    local rate = A.get(a,"hit") + (c.seasonHit or 0) + scoped(a,"skillGroupHit",c.group)
        + scoped(a,"skillUsageHit",c.usage)
    if mode=="dodge" then
        -- 原函数直接比较万分制随机数，此下限不是 5%。
        rate = math.max(0.05,rate-penetrate(A.get(b,"dodge"),A.get(a,"dodgePnta")))
    end
    return W*rng() <= rate
end

-- 只供擂台双方和所属技能使用。战力和后段增伤来自本场实例。
function M.arena(c,owner,target)
    c.pvpMode,c.attackerPvp,c.targetPvp=true,true,true
    c.attacker,c.target=owner,target
    c.linkAdd=owner.arenaBoost or 1
    return c
end

-- 原怪物基础攻防由 resolveHit 结算。只补新面板乘区，避免重复减防。
local function scene(a,b,c)
    local kind=c and c.attackerPvp and c.targetPvp and "pvp" or "pve"
    local delta=A.get(a,kind.."Hurt")-A.get(b,kind.."HurtDef")
    return delta>=0 and 1+delta/W or W/(W-delta)
end

-- 最终增减伤是双方的面板属性，普通飞剑和未装神通的角色也参与结算。
function M.finalMultiplier(a,b,seasonFinal)
    local resist=penetrate(A.get(b,48),A.get(a,167))
    return math.max(minimum,round(1+(A.get(a,47)-resist)/W,4)+(seasonFinal or 0))
end

-- 主线旧模板不带战斗表的元素枚举。仅映射这八种普攻，独立房间的词缀自行结算元素。
local basicElement={m_goblin="Phy",m_goblin2="Phy",m_wolf="Phy",m_bone="Phy",m_mage="Ele",
    m_orc="Phy",m_golem="Phy",m_boss="Phy"}
function M.basicMultiplier(a,b,tid)
    local element=basicElement[tid]
    return element and M.elementMultiplier(a,b,element) or 1
end

function M.incoming(a,b,damage,ctx)
    local final=M.finalMultiplier(a,b)
    local factor=ctx and ctx.basicTid and M.basicMultiplier(a,b,ctx.basicTid) or 1
    if ctx and ctx.crit then
        local rate=ctx.critMultiplier or (A.get(a,70)/W)
        if rate>0 then factor=factor*math.max(0,rate-A.get(b,71)/W)/rate end
        factor=factor*math.max(minimum,1-A.get(b,120)/W)
    end
    if ctx and ctx.kind=="HurtDot" then
        factor=factor*math.max(minimum,1+(A.get(a,51)-A.get(b,102))/W)
    end
    if ctx and ctx.kind=="HurtCa" then
        factor=factor*math.max(0,(A.get(a,75)-A.get(b,101))/W)*math.max(minimum,1-A.get(b,184)/W)
    end
    local extra=ctx and ctx.additionalBase or 0
    if extra>0 then
        damage=damage+math.max(1,extra*(A.get(a,50)-A.get(b,100))/W)*math.max(minimum,1-A.get(b,121)/W)
    end
    return damage*factor*final*scene(a,b,ctx)
end

function M.crit(a,b,c,rng)
    local mode=c.critType
    if mode=="no" then return false end
    if mode=="sure" or c.forceCrit then return true end
    if mode=="fixed" then return fixed(c.critRate,rng) end
    local chance=A.get(a,"crit")
    if mode=="critSkill" or mode=="critSkillDef" then
        chance=chance+scoped(a,"skillGroupCrit",c.group)+scoped(a,"skillUsageCrit",c.usage)
    else
        assert(mode=="crit" or mode=="critDef","未知暴击类型")
    end
    if mode=="critDef" or mode=="critSkillDef" then
        chance=chance-A.get(b,"critDef")
        if chance<=0 then return false end
    end
    return W*rng()<=chance
end

local function pvpPower(power)
    local x=power/1e16
    if x>101 then return (x-92)^4+20 end
    if x>21 then return (x-20)^2+20 end
    return x
end

-- 阵营和存活状态独立于面板，深渊传当前血条对应的基准。
function M.suppression(a,b,context)
    if not a or not b or not a.isLive or not b.isLive then return 1 end
    local mode=context.mode
    local atk,def=a.fightPower,b.fightPower
    local side=a.camp==1 or b.camp==1
    if side and mode=="AdventureAbyss" then
        assert(context.standard and context.standard>0 and context.powerLimitValX,"深渊血条基准缺失")
        if a.camp==1 then def=context.standard else atk=context.standard end
        assert(atk and atk>0 and def and def>0,"深渊战力缺失")
    end
    if not atk or not def or atk<=0 or def<=0 then return 1 end
    if side and (mode=="TeamTrial" or mode=="AdventureAbyss" or mode=="PlightAbyssEndless") then
        local ratio=a.camp==1 and atk/def or def/atk
        local factor
        if mode=="PlightAbyssEndless" then
            factor=ratio<1 and 1 or 0.3*math.min(3,ratio)^6+0.7
        else
            local lower=mode=="AdventureAbyss" and context.powerLimitValX or 0.75
            factor=ratio<1 and 1.7*math.max(lower,ratio)^3-0.7 or math.min(5,ratio)
        end
        return round(a.camp==1 and factor or 1/factor,5)
    end
    if context.pvpMode then atk,def=pvpPower(atk),pvpPower(def) end
    local high,low=math.max(atk,def),math.min(atk,def)
    local k=context.pvpMode and high>0.1 and math.min(3,high/10+1) or 1
    local factor=0.03*math.min(3,high/low)^(6*k)+0.97
    return round(atk>=def and factor or 1/factor,5)
end

local function element(a,b,kind)
    local scale=1+(A.get(a,"ele")-A.get(b,"eleDef"))/W
    if kind=="Phy" then
        scale=scale+(A.get(a,"elePhy")-penetrate(A.get(b,"elePhyDef"),A.get(a,"physPene")))/W
    elseif kind~="none" and kind~="All" then
        assert(kind=="Ele" or kind=="EleFire" or kind=="EleIce" or kind=="EleThunder","未知元素")
        scale=scale+(A.get(a,"eleEle")-penetrate(A.get(b,"eleEleDef"),A.get(a,"elePene")))/W
        if kind~="Ele" then
            local key="ele"..kind:sub(4)
            scale=scale+(A.get(a,key.."Dmg")-A.get(b,key.."Def"))/W
        end
    end
    return math.max(minimum,scale)
end

M.elementMultiplier=element
function M.elementalBase(a,b,elementId)
    local atk=A.get(a,4)
    return math.max(atk-A.get(b,5),atk*war.damageFormulaParameterA/W)
        *element(a,b,elementId==6 and "EleThunder" or "Ele")
end

local function partner(a,b,c)
    local m=1.0
    if c.attackerPartner then m=m*(1+math.max(0,A.get(a,124)-A.get(b,124))/W) end
    if c.targetPartner then m=m*(W/(W+math.max(0,A.get(b,125)-A.get(a,125)))) end
    return round(m,4)
end

local empty={}
local function mechanism(c)
    -- 132/133 在角色中是 getGameInAttr 的已解析乘积，不能用面板原始点数直接乘。
    local up,down=c.hurtAdd or 1,c.hurtReduce or 1
    for _,v in ipairs(c.ownerHurtAdd or empty) do up=up*(1+v/W) end
    up=up*(c.linkAdd or 1)
    for _,v in ipairs(c.extraHurtAdd or empty) do up=up*(1+v/W) end
    down=down*(c.linkReduce or 1)
    for _,v in ipairs(c.targetHurtReduce or empty) do down=down*(1-v/W) end
    return up,down
end

local function extraScale(a,b,c)
    if c.kind=="HurtBuffAdd" or c.kind=="HurtCa" then
        -- 来源、锁定、标签筛选已完成，仅传本效果符合条件的层数。
        return X.pow(c.hurtAddScale,1)*assert(c.matchedLayers)
    elseif c.kind=="HurtAttrAdd" or c.kind=="HurtDot" then
        if c.kind=="HurtDot" and not c.attrArr then return 0 end
        local sum=0.0
        assert(#c.attrArr==#c.hurtAddScale,"追加属性与系数不匹配")
        for i,key in ipairs(c.attrArr) do
            sum=sum+A.get(c.useOwner and a or b,key)*c.hurtAddScale[i]
        end
        return math.floor(sum)
    end
    assert(c.kind=="HurtAttack" or c.kind=="HurtSkill","不属于直伤的效果")
    return 0
end

function M.skillBonus(a,b,c)
    local category=c.category
    if c.usage==1 then category="Base" elseif c.usage==2 then category="Core" end
    local diff=0.0
    if category=="Base" then diff=A.get(a,12)-A.get(b,118)
    elseif category=="Core" then diff=A.get(a,13)-A.get(b,119) end
    local bonus=scoped(a,14,c.skill)+scoped(a,23,c.group)+scoped(a,32,c.usage)
    return 1+(diff+bonus)/W
end

local function skillFactor(a,b,c)
    return M.skillBonus(a,b,c)*(c.season or 1)
end

local function sceneFactors(a,b,c)
    local companion=partner(a,b,c)
    local suppress=M.suppression(c.attacker,c.target,c)
    local guard=c.mountOwner and W/(A.get(c.mountOwner,183)+W) or 1
    return companion,suppress,guard
end

local function fluctuate(value,rng)
    return round(value*rng(war.hurtMin,war.hurtMax)/W)
end

-- calBloodPoolScale 在入池时计算。附段在跳伤时计算，源式未乘持续增伤。
function M.bleedValue(a,b,c,skill,base,additional)
    local v=c.vulnerable and 1+(A.get(a,52)+A.get(b,53))/W or 1
    local f=math.max(minimum,1+(A.get(a,47)-penetrate(A.get(b,48),A.get(a,167)))/W+(c.seasonFinal or 0))
    local up,down=mechanism(c)
    local companion,suppress,guard=sceneFactors(a,b,c)
    if additional then
        return base*v*element(a,b,"Phy")*f*scene(a,b,c)*skill
            *math.max(minimum,(W-A.get(b,121))/W)*up*down*companion*suppress*guard*(c.season or 1)
    end
    local value=v*element(a,b,"Phy")*f*math.max(minimum,1+(A.get(a,51)-A.get(b,102))/W)
        *scene(a,b,c)*skill*math.max(minimum,(W-A.get(b,122))/W)*up*down
    return base*value*companion*suppress*(c.season or 1)*guard
end

-- 返回扣盾前的负数分段，totalHurt 是原函数的绝对值。转流血需单独派发。
function M.direct(a,b,c,rng)
    local function group(key) return scoped(a,"skillGroup"..key,c.group) end
    local function usage(key) return scoped(a,"skillUsage"..key,c.usage) end
    local function all(key) return scoped(a,"skill"..key,c.skill)+group(key)+usage(key) end
    local atk,def=A.get(a,"atk"),A.get(b,"def")
    local raw=math.max(round(atk-def,4),round(atk*war.damageFormulaParameterA/W,4))
    local base=math.max(0,raw)
    local crit=c.critical and (A.get(a,70)+all("CritHurt"))/W-A.get(b,71)/W or 1
    local vulnerable=c.vulnerable and 1+(A.get(a,52)+A.get(b,53))/W or 1
    local season=c.season or 1
    local skill=skillFactor(a,b,c)
    local ele=element(a,b,c.element)
    local final=M.finalMultiplier(a,b,c.seasonFinal)
    local critDef=c.critical and math.max(minimum,round((W-A.get(b,120))/W,4)) or 1
    local blocked=c.forceBlock or W*rng()<=A.get(b,72)
    local block=blocked and round(def*(A.get(b,73)/W)*2) or 0
    local scale=(X.pow(c.scale,c.level)+extraScale(a,b,c))*(1+all("HurtScaleFactor")/W)/W
    local context=scene(a,b,c)
    local up,down=mechanism(c)
    local function common(damage)
        return damage*vulnerable*skill*ele*final*context*critDef
    end
    local main=common(-base*scale*crit+block)*up*down
    if c.kind=="HurtCa" then
        main=main*((A.get(a,75)-A.get(b,101))/W)*math.max(minimum,(W-A.get(b,184))/W)
    end
    local companion,suppress,guard=sceneFactors(a,b,c)
    local layers=c.multLayer and assert(c.layers) or 1
    -- 直伤的赛季乘区在技能和结尾各计算一次。
    main=fluctuate(math.min(0,main*companion*suppress*guard*season)*layers,rng)
    local additional=0.0
    if c.kind~="HurtAttack" then
        local amount=A.get(a,50)+group("DHitHurt")+usage("DHitHurt")
        local chance=A.get(a,49)+group("DHit")+usage("DHit")-A.get(b,130)
        local proc=c.forceAdditional or W*rng()<=chance
        if amount>0 and proc then
            local resist=math.max(minimum,round((W-A.get(b,121))/W,4))
            local value=common(-raw*((amount-A.get(b,100))/W)+block)*resist*up*down
            additional=fluctuate(math.min(-1,value)*layers*companion*suppress*guard*season,rng)
        end
    end
    if c.toBleed then return {bleedMain=math.abs(main),bleedAdditional=math.abs(additional)} end
    local parried=A.get(b,158)>0 and rng(0,W)<A.get(b,158)
    if parried then main=round(main*(5000/(5000+A.get(b,159)))) end
    return {main=main,additional=additional,totalHurt=math.abs(main+additional),
        blocked=blocked,block=block,parried=parried,base=base,disableShield=c.disableShield}
end

-- calcDHurt 使用原始攻守快照，附伤系数仅作正值检查，未使用主段层数。
local function dotAdditional(a,b,c,rng)
    if not c.forceAdditional and W*rng()>A.get(a,49)-A.get(b,130) then return 0 end
    if A.get(a,50)+scoped(a,113,c.group)+scoped(a,169,c.usage)<=0 then return 0 end
    local atk=A.get(a,4)
    local base=math.max(atk-A.get(b,5),atk*war.damageFormulaParameterA/W)
    local v=c.vulnerable and 1+(A.get(a,52)+A.get(b,53))/W or 1
    local f=math.max(minimum,1+(A.get(a,47)-penetrate(A.get(b,48),A.get(a,167)))/W+(c.seasonFinal or 0))
    local companion,suppress,guard=sceneFactors(a,b,c)
    local value=-base*v*element(a,b,"Phy")*f*scene(a,b,c)*skillFactor(a,b,c)
        *math.max(minimum,(W-A.get(b,121))/W)
        *((c.hurtAdd or 1)*(c.linkAdd or 1))*((c.hurtReduce or 1)*(c.linkReduce or 1))
        *companion*suppress*guard*(c.season or 1)
    return fluctuate(math.min(0,value),rng)
end

function M.dot(a,b,c,rng)
    assert(c.kind=="HurtDot")
    local atk=A.get(a,4)
    local base=math.max(0,round(atk-A.get(b,5),4),round(atk*war.damageFormulaParameterA/W,4))
    local crit=c.critical and A.get(a,70)/W-A.get(b,71)/W or 1
    local v=c.vulnerable and 1+(A.get(a,52)+A.get(b,53))/W or 1
    local f=math.max(minimum,1+(A.get(a,47)-penetrate(A.get(b,48),A.get(a,167)))/W+(c.seasonFinal or 0))
    local rate=(X.pow(c.scale,c.level)+extraScale(a,b,c))/W
    local sustained=math.max(minimum,1+(A.get(a,51)-A.get(b,102))/W)
    local critDef=c.critical and math.max(minimum,(W-A.get(b,120))/W) or 1
    local up,down=mechanism(c)
    local companion,suppress,guard=sceneFactors(a,b,c)
    local value=rate*(-base)*crit*v*skillFactor(a,b,c)*element(a,b,c.element)*f*sustained*scene(a,b,c)
        *up*down*critDef*math.max(minimum,(W-A.get(b,122))/W)*companion*suppress*guard
    local main=fluctuate(math.min(0,value)*(c.multLayer and assert(c.layers) or 1),rng)
    local extra=c.dHurt and dotAdditional(c.originalOwner or a,c.originalTarget or b,c,rng) or 0
    -- 原函数 totalHurt 只记持续主段，扣血时两段均传入。
    return {main=main,additional=extra,totalHurt=math.abs(main),disableShield=c.disableShield}
end

-- 受击反弹时 a 是原受击者，b 是原攻击者。
function M.thorns(a,b,c,rng)
    if not c.forceThorns and W*rng()>A.get(a,74)-A.get(b,131) then return nil end
    local atk=A.get(a,4)
    local base=math.max(0.0,atk-A.get(b,5),atk*war.damageFormulaParameterA/W)
    local v=c.vulnerable and 1+(A.get(a,52)+A.get(b,53))/W or 1
    local f=M.finalMultiplier(a,b,c.seasonFinal)
    local companion,suppress,guard=sceneFactors(a,b,c)
    local value=-base*((A.get(a,75)-A.get(b,101))/W)*v*element(a,b,"none")*f*scene(a,b,c)
        *((c.hurtReduce or 1)*(c.linkReduce or 1))*((c.hurtAdd or 1)*(c.linkAdd or 1))
        *math.max(minimum,(W-A.get(b,184))/W)*companion*suppress*guard*(c.season or 1)
    return {main=fluctuate(math.min(0,value),rng),additional=0}
end

function M.real(a,b,c)
    local value=A.get(b,6)*X.pow(c.scale,c.level)/W
    if c.attackScale and #c.attackScale>0 then
        local attack=A.get(a,4)*X.pow(c.attackScale,c.level)/W
        value=value>0 and math.min(value,attack) or attack
    end
    if value<=0 then return nil end
    return {main=-value,additional=0,real=true,disableShield=c.disableShield}
end

return M
