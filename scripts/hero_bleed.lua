-- 一个受击角色共用一个流血池。调用方先完成 Buff 条件筛选与快照，再按源顺序派发每段。
local A=require("hero_attributes")
local X=require("hero_math")
local D=require("hero_damage")
local config=require("hero_stats_config")
local war=config.war
local W,R=X.W,X.round
local M={}

local function add(pool,owner,a,b,id,c)
    local row=assert(config.bleeds[id],"缺少流血配置")
    local spec=row.bleed
    local duration=(c.duration or X.pow(row.time,c.level))+(c.extTime or 0)
    assert(duration>0 and spec[2]>1 and owner~=nil)
    local period=duration/spec[2]
    if c.bleedHaste then period=period/(1+c.bleedHaste/W) end
    if pool.period then
        local left=pool.elapsed-pool.period*(pool.times-pool.fired)+pool.offset
        pool.offset=left/pool.period*period
    else
        pool.offset,pool.rows,pool.map=0,{},{}
    end
    pool.times,pool.fired,pool.elapsed,pool.total=0,0,0,spec[2]
    pool.period,pool.id,pool.level=period,id,c.level
    local item=pool.map[owner]
    if not item then
        item={owner=owner,flat=0,scale=0,res=0}
        pool.rows[#pool.rows+1]=item
        pool.map[owner]=item
    end
    item.panel,item.skill=a,D.skillBonus(a,b,c)
    local multiplier=1+A.get(b,"bleedUpScaleBe")/W
    if spec[1]==3 then
        -- addDamageBleed 的附段只传飘字，formDamage 仅为主段绝对值。
        item.flat=item.flat+assert(c.bleedMain)*war.bleedPercent/W*multiplier
    else
        -- 打表检查仅允许现有的攻击力分支。res 在源中同时记入属性和固定部分。
        item.hasAttack=true
        local scale=X.pow(spec[6],c.level)*multiplier
        item.scale=item.scale+D.bleedValue(a,b,c,item.skill,scale,false)
        local flat=X.pow(spec[7],c.level)*multiplier
        item.res,item.flat=item.res+flat,item.flat+flat
    end
    return item
end
M.add=add

-- 计算已入池、尚未结算的基础创伤，不提前抽取暴击和浮动。
function M.remaining(pool,b)
    local total=0
    for _,item in ipairs(pool and pool.rows or {}) do
        local atk=A.get(item.panel,4)
        local base=math.max(atk-A.get(b,5),atk*war.damageFormulaParameterA/W)
        total=total+item.scale/W*base+item.res+item.flat
    end
    return total
end

-- filters 只包含 buffFilterEffect 返回的生效项。
local function filter(filters,level,key)
    local rate,flat,hurt=0,0,0
    if filters then
        for _,f in ipairs(filters) do
            rate=rate+X.pow(f[key],level)
            flat=flat+X.pow(f[key.."Res"],level)
            hurt=hurt+X.pow(f.hurt,level)
        end
    end
    return rate/W,flat,hurt/W
end

local function critical(a,b,c,level,rng,once)
    local chance,scale=A.get(a,"crit"),A.get(a,70)-A.get(b,71)
    if not once then
        if not c.critFilters or #c.critFilters==0 then return false,1,1 end
        local rate,flat,hurt=filter(c.critFilters,level,"crit")
        chance,scale=rate*chance+flat,hurt*scale
    end
    if W*rng()>chance-A.get(b,"critDef") then return false,1,1 end
    return true,math.max(0.05,scale/W),math.max((W-A.get(b,120))/W,war.defMin/W)
end

local function extra(item,b,c,level,rng,base)
    local a=item.panel
    local rate,flat,hurt=filter(c.dHitFilters,level,"dHit")
    local chance=rate*A.get(a,49)+flat
    if not c.forceAdditional and W*rng()>chance-A.get(b,130) then return 0 end
    local amount=math.max(1.0,hurt*(A.get(a,50)-A.get(b,100)))
    local value=D.bleedValue(a,b,c,item.skill,amount/W*(-base),true)
    return R(math.min(0,value)*rng(war.hurtMin,war.hurtMax)/W)
end

local function part(item,key,divisor,clear)
    local value=R(item[key]/divisor)
    if clear then item[key]=item[key]-value end
    return value
end

local function resolve(pool,item,b,c,rng,divisor,clear,fire,once)
    local a=item.panel
    local main,additional,crit=0.0,0.0,false
    if item.hasAttack then
        local atk=A.get(a,4)
        local base=math.max(atk-A.get(b,5),atk*war.damageFormulaParameterA/W)
        main=part(item,"scale",divisor,clear)/W*base+part(item,"res",divisor,clear)
        if once and main~=0 then
            main=main*rng(war.hurtMin,war.hurtMax)/W
            local scale=once.addScale/W
            if once.addHurtScale and once.addHurtScale~=0 then
                local hit=c.forceAdditional or W*rng()<=A.get(a,49)-A.get(b,130)
                if hit and A.get(a,50)>0 then
                    local value=main*(A.get(a,50)-A.get(b,100))/W*(once.addHurtScale/W)*scale
                        *math.max(war.defMin/W,(W-A.get(b,121))/W)
                    additional=-R(value*rng(war.hurtMin,war.hurtMax)/W)
                end
            end
            local yes,bonus,resist=critical(a,b,c,pool.level,rng,true)
            if yes then crit=true; main=main*(bonus*resist*(once.critHurtScale/W)) end
            main=-R(main*scale)
        elseif not once then
            if not fire then
                local yes,bonus,resist=critical(a,b,c,pool.level,rng,false)
                if yes then crit=true; main=main*bonus*resist end
            end
            if main~=0 then
                main=-R(main*rng(war.hurtMin,war.hurtMax)/W)
                if not fire then additional=extra(item,b,c,pool.level,rng,base) end
            end
        end
    end
    main=R(main-part(item,"flat",divisor,clear))
    return {main=main,additional=additional,critical=crit,owner=item.owner,isBleedDot=true}
end

-- 立即引爆单次新增量，不并入现有池。
function M.once(owner,a,b,id,c,rng,once)
    local pool={}
    local item=add(pool,owner,a,b,id,c)
    return resolve(pool,item,b,c,rng,1,false,false,assert(once))
end

-- 每跳后立即回调以处理护盾、死亡与触发。emit 返回 false 提前终止。
function M.run(pool,elapsed,b,c,rng,emit,fire)
    pool.elapsed=elapsed
    if c.invincible then return end
    while fire or pool.period*(pool.times+1)<=elapsed+pool.offset do
        local remaining=pool.total-pool.times
        if not fire and remaining<=0 then return end
        local divisor=fire and 1.0/(fire.scale/W) or remaining
        pool.times=pool.times+1
        if fire then pool.fired=pool.fired+1 end
        for _,item in ipairs(pool.rows) do
            if not fire or fire.owner==item.owner then
                local value=resolve(pool,item,b,c,rng,divisor,not fire or fire.clear==true,fire)
                if emit(value)==false then return end
            end
        end
        if fire then return end
    end
end

return M
