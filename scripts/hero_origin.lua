-- 登录包是已穿戴快照。先移除种子装备和初始称号，再按战斗分组重建当前面板。
local cfg=require("hero_origin_config")
local stats=require("hero_stats_config")
local Attr=require("hero_attributes")
local Power=require("hero_power")
local M={}

local function number(n)
    assert(type(n)=="number" and math.tointeger(n) and n>=0 and n<=9007199254740991,"角色数值越界")
    return n
end

function M.seed(job)
    local seed=cfg.origins[job]
    assert(seed and stats.professions[job]==seed.role,"职业缺失或版本冲突")
    return seed
end

function M.create(job)
    local row=M.seed(job)
    local items={}
    for _,v in ipairs(row.items) do items[v[1]]=v[2] end
    return {profession=job,title=row.title,level=row.level,experience=row.experience},items
end

function M.check(actor)
    local seed=M.seed(actor.profession)
    local title=assert(cfg.titles[actor.title],"称号不存在")
    local limit=assert(cfg.limits[seed.role][actor.level],"等级不存在")
    assert(actor.level<=title.cap and (number(actor.experience)<limit or actor.level==title.cap),
        "等级或经验不符合称号限制")
    return seed,title,limit
end

-- 与 resolveOfflineMonsterBatch 一致，到称号上限先保留溢出经验。
function M.gain(actor,amount)
    local seed,title,limit=M.check(actor)
    local level=actor.level
    local exp=number(actor.experience+number(amount))
    while exp>=limit and level<title.cap do
        exp=exp-limit
        level=level+1
        limit=assert(cfg.limits[seed.role][level],"缺少下一级经验")
    end
    return {profession=actor.profession,title=actor.title,level=level,experience=exp}
end

local function originBase(seed)
    local base={}
    for _,v in ipairs(seed.attributes) do base[v[1]]=v[2] end
    local function subtract(v)
        base[v[1]]=number((base[v[1]] or 0)-v[2])
    end
    for _,gear in ipairs(seed.gear) do
        for _,attr in ipairs(gear[5]) do subtract(attr) end
    end
    for _,v in ipairs(cfg.titles[seed.title].attributes) do subtract(v) end
    local initial={}
    for k,v in pairs(base) do initial[#initial+1]={k,v,0} end
    return initial
end

-- sources.equip 传入完整替换列表，空表表示卸下所有装备。advance 由当前称号独占。
function M.panel(actor,sources,trace,context)
    local seed,title=M.check(actor)
    local groups={advance={}}
    for name,values in pairs(sources or {}) do
        assert(name~="advance","禁止重复计入称号")
        groups[name]=values
    end
    if not groups.equip then
        groups.equip={}
        for _,gear in ipairs(seed.gear) do
            for _,v in ipairs(gear[5]) do
                table.insert(groups.equip,{type=v[1],up=v[2],uid=gear[1]})
            end
        end
    end
    for _,v in ipairs(title.attributes) do
        table.insert(groups.advance,{type=v[1],up=v[2],scale=v[3],res=v[4],arg=v[5]})
    end
    local initial=originBase(seed)
    local panel=Attr.calculate(initial,groups,trace)
    if context then
        -- 只保留本次面板的静态来源。候选装备必须按原分组顺序合成，不能从成品战力倒扣。
        groups.equip=nil
        context.initial,context.sources=initial,groups
    end
    panel.roleId,panel.professionId,panel.propId=seed.role,actor.profession,stats.roles[seed.role]
    panel.level,panel.title=actor.level,actor.title
    return panel
end

function M.verify(job)
    local seed=M.seed(job)
    local actor=M.create(job)
    local panel=M.panel(actor,nil,true)
    local seen={}
    for _,v in ipairs(seed.attributes) do
        assert(Attr.get(panel,v[1])==v[2],"登录属性不一致 "..v[1])
        seen[v[1]]=true
    end
    for id,value in pairs(panel.values) do assert(seen[id] or value==0,"额外登录属性 "..id) end
    assert(Power.calculate(panel)==seed.power,"登录战力不一致")
    return panel
end

return M
