-- 掉落阶段只创建器灵实例，穿戴、强化与精炼不在此处叠加。
local config=require("hero_special_config")
local pages=require("hero_config_pages")
local random=require("hero_random")
local group,entry=pages(config.groups),pages(config.entries)
local M={rune=pages(config.runes),power=pages(config.powers)}

local function integer(n,min)
    assert(type(n)=="number" and math.tointeger(n) and n>=min and n<=9007199254740991,"特殊掉落参数无效")
    return n
end

function M.resolve(id,job)
    local row=assert(M.power(id),"未知器灵")
    assert(row.profession==job,"器灵掉落职业不匹配")
    return id
end

-- 源表系数均为非负整数。可接受的乘积小于 2^46，可精确表示。
function M.base(coeff,level,slotLevel)
    local s,l=integer(slotLevel,0)+0.0,integer(level,0)+0.0
    local a,b,c,d,e,f,g,h=table.unpack(coeff)
    local product=(((a*s+b)*s+c)*s+d)*(((e*l+f)*l+g)*l+h)
    assert(product<=0xffffffff*10000,"器灵基础属性超出范围")
    return (math.max(1,math.tointeger(product))+9999)//10000
end

-- GameSvc.calcEquipPowerRandomAttr：两个数值共用一次 Perfect 判定，
-- 未命中仍可从闭区间自然抽到最大值。空区间不消耗随机数。
function M.rollValues(effect,rng)
    local perfect=rng:nextInt(10000)<effect[6]
    local function range(pair)
        if #pair==0 then return 0 end
        return perfect and pair[2] or pair[1]+rng:nextInt(pair[2]-pair[1]+1)
    end
    local up=range(effect[2])
    return up,range(effect[3])
end

local function scoped(e)
    if (e[1]==145 or e[1]==147) and e[5]>0 then return e[1].."/"..e[5] end
end
local function draw(groupId,seen,rng,season)
    local list=assert(group(groupId)).entries
    local total=0
    for _,v in ipairs(list) do
        if not seen[entry(v[1]).effect[1]] then total=total+v[2] end
    end
    -- S1 末两条指定同一组，已占用 145 时仅剩 147。只在类型耗尽时按神通参数去重。
    local fallback=total==0 and season==1
    if fallback then
        for _,v in ipairs(list) do
            local key=scoped(entry(v[1]).effect)
            if key and not seen[key] then total=total+v[2] end
        end
    end
    assert(total>0,"器灵词条组无可用候选")
    local roll=rng:nextInt(total)
    for _,v in ipairs(list) do
        local e=entry(v[1]).effect
        local key=fallback and scoped(e)
        if not seen[e[1]] or key and not seen[key] then
            if roll<v[2] then
                local up,scale=M.rollValues(e,rng)
                return {entryId=v[1],type=e[1],up=up,scale=scale,arg=e[5]}
            end
            roll=roll-v[2]
        end
    end
    error("器灵词条权重无效")
end

-- 楼层专属补抽，与基础生成/洗炼隔离。按每件至少一条满值统计，先抵扣自然命中。
function M.perfectRule(floor,quality)
    if not floor or floor.season~=1 then return end
    local cfg=require("hero_rift_config")
    for _,row in ipairs(cfg.loot[floor.id].maxEntry) do
        local rule=cfg.perfect[row[3]]
        if rule and floor.level>=rule.firstFloor and (not quality or row[1]==quality) then
            return rule.chanceBp,row[4]
        end
    end
end

function M.perfectCount(piece)
    local count=0
    for _,v in ipairs(piece.randomAttributes)do
        local e=entry(v.entryId).effect
        if v.up==(e[2][2] or 0) and v.scale==(e[3][2] or 0) then count=count+1 end
    end
    return count
end

local function enhance(piece,floor,rng)
    local target,weights=M.perfectRule(floor,piece.quality)
    if not target or M.perfectCount(piece)>0 then return end
    local natural=assert(require("hero_rift_config").naturalPerfect[piece.id],"缺少器灵自然满值概率")
    local chance=(target/10000-natural)/(1-natural)
    if rng:nextInt(100000000)>=math.floor(chance*100000000+.5) then return end
    local total=0
    for _,weight in ipairs(weights)do total=total+weight end
    local n=rng:nextInt(total)
    local available={table.unpack(piece.randomAttributes)}
    for count,weight in ipairs(weights)do
        if n<weight then
            for _=1,math.min(count,#available) do
                local v=table.remove(available,1+rng:nextInt(#available))
                local e=entry(v.entryId).effect
                v.up,v.scale=e[2][2] or 0,e[3][2] or 0
            end
            return
        end
        n=n-weight
    end
end

function M.generate(id,level,slotLevel,uid,createdAt,seed,floor)
    local row=assert(M.power(id),"未知器灵")
    local power={id=id,type=row.slot,quality=row.quality,level=integer(level,1),uid=integer(uid,1),
        createdAt=integer(createdAt,1),attributes={},randomAttributes={}}
    local rng,seen=random(seed),{}
    for i,v in ipairs(row.base) do power.attributes[i]={v[1],M.base(v[2],level,slotLevel)} end
    local sealed=row.season==1 and require("hero_forge").sealed(id) or 0
    for i,key in ipairs(row.groups) do
        if i>#row.groups-sealed then break end
        local item=draw(key,seen,rng,row.season)
        power.randomAttributes[i],seen[item.type]=item,true
        local scope=scoped(entry(item.entryId).effect)
        if scope then seen[scope]=true end
    end
    if floor and row.season==1 then enhance(power,floor,rng) end
    if row.quality==11 then
        local m=require("hero_depths_config").mutations[id]
        if m and rng:nextInt(m.normal+m.promoted)>=m.normal then power.mutation=m.mutation end
    end
    return power,rng.state
end

local function array(t,size)
    assert(type(t)=="table" and #t==size,"器灵数组不完整")
    for i in pairs(t) do assert(integer(i,1)<=size,"器灵数组键无效") end
end

function M.unseal(piece,index,rng)
    if piece.randomAttributes[index] then return end -- 老件保留原洗炼值
    local seen={}
    for _,item in ipairs(piece.randomAttributes) do
        seen[item.type]=true
        local key=scoped(entry(item.entryId).effect)
        if key then seen[key]=true end
    end
    piece.randomAttributes[index]=draw(M.power(piece.id).groups[index],seen,rng,1)
end

function M.reroll(id,index,seed)
    local rng=random(seed)
    local item=draw(M.power(id).groups[index],{},rng)
    return item,rng.state
end

function M.checkEntry(k,v)
    local effect
    for _,pair in ipairs(group(k).entries) do
        if pair[1]==v.entryId then effect=entry(v.entryId).effect break end
    end
    assert(effect and effect[1]==v.type and effect[5]==v.arg,"器灵词条无效")
    local function check(value,range)
        assert(integer(value,range[1] or 0)<=(range[2] or 0),"器灵词条值无效")
    end
    check(v.up,effect[2])
    check(v.scale,effect[3])
end

-- 保留实例的真实词条，不在读档时重抽。
function M.validate(bag,job)
    integer(bag.nextId,1)
    local seen={}
    array(bag.list,#bag.list)
    for _,p in ipairs(bag.list) do
        local row=assert(M.power(p.id),"未知器灵")
        assert((not job or row.profession==job) and p.type==row.slot and p.quality==row.quality)
        if p.mutation~=nil then
            local m=require("hero_depths_config").mutations[p.id]
            assert(m and p.mutation==m.mutation,"器灵升华记录无效")
        end
        assert(integer(p.uid,1)<bag.nextId and not seen[p.uid],"器灵编号冲突")
        seen[p.uid]=true
        integer(p.level,1)
        integer(p.createdAt,1)
        array(p.attributes,#row.base)
        for i,v in ipairs(row.base) do
            local value=p.attributes[i]
            array(value,2)
            assert(value[1]==v[1] and integer(value[2],1)<=0xffffffff)
        end
        local size=#p.randomAttributes
        if size~=#row.groups then
            assert(row.season==1 and require("hero_forge").sealed(p.id)>0
                and size==require("hero_forge").available(p),"蚀梦器灵解锁数量异常")
        end
        array(p.randomAttributes,size)
        local types={}
        for i,k in ipairs(row.groups) do
            if i>size then break end
            local v=p.randomAttributes[i]
            M.checkEntry(k,v)
            if not v.refreshable then
                local scope=scoped(entry(v.entryId).effect)
                if types[v.type] then
                    assert(row.season==1 and scope and not types[scope],"器灵初始词条重复")
                    for _,pair in ipairs(group(k).entries) do
                        local candidate=entry(pair[1]).effect[1]
                        if not types[candidate] and not p.refreshNum then error("器灵初始词条未按类型排除") end
                    end
                end
                if scope then types[scope]=true end
                types[v.type]=true
            end
        end
    end
end

return M
