-- 掉落阶段只创建威能实例，穿戴、强化与精炼不在此处叠加。
local config=require("hero_special_config")
local pages=require("hero_config_pages")
local random=require("hero_random")
local group,entry=pages(config.groups),pages(config.entries)
local M={rune=pages(config.runes),power=pages(config.powers)}

local function integer(n,min)
    assert(type(n)=="number" and math.tointeger(n) and n>=min and n<=9007199254740991,"特殊掉落参数无效")
    return n
end

function M.hunterRuneItem(id)
    local row=M.rune(id)
    assert(row and row.hunter>0,"职业符文未匹配")
    return row.hunter
end

function M.resolve(id,job)
    local row=assert(M.power(id),"未知威能")
    if row.profession==job then return id end
    assert(job==7 and row.hunter>0,"威能掉落职业不匹配")
    return row.hunter
end

-- 源表系数均为非负整数。可接受的乘积小于 2^46，可精确表示。
function M.base(coeff,level,slotLevel)
    local s,l=integer(slotLevel,0)+0.0,integer(level,0)+0.0
    local a,b,c,d,e,f,g,h=table.unpack(coeff)
    local product=(((a*s+b)*s+c)*s+d)*(((e*l+f)*l+g)*l+h)
    assert(product<=0xffffffff*10000,"威能基础属性超出范围")
    return (math.max(1,math.tointeger(product))+9999)//10000
end

local function draw(groupId,seen,rng)
    local list=assert(group(groupId)).entries
    local total=0
    for _,v in ipairs(list) do
        if not seen[entry(v[1]).effect[1]] then total=total+v[2] end
    end
    assert(total>0,"威能词条组无可用候选")
    local roll=rng:nextInt(total)
    for _,v in ipairs(list) do
        local e=entry(v[1]).effect
        if not seen[e[1]] then
            if roll<v[2] then
                local perfect=rng:nextInt(10000)<e[6]
                local function range(pair)
                    if #pair==0 then return 0 end
                    return perfect and pair[2] or pair[1]+rng:nextInt(pair[2]-pair[1]+1)
                end
                local up=range(e[2])
                return {entryId=v[1],type=e[1],up=up,scale=range(e[3]),arg=e[5]}
            end
            roll=roll-v[2]
        end
    end
    error("威能词条权重无效")
end

function M.generate(id,level,slotLevel,uid,createdAt,seed)
    local row=assert(M.power(id),"未知威能")
    local power={id=id,type=row.slot,quality=row.quality,level=integer(level,1),uid=integer(uid,1),
        createdAt=integer(createdAt,1),attributes={},randomAttributes={}}
    local rng,seen=random(seed),{}
    for i,v in ipairs(row.base) do power.attributes[i]={v[1],M.base(v[2],level,slotLevel)} end
    for i,key in ipairs(row.groups) do
        local item=draw(key,seen,rng)
        power.randomAttributes[i],seen[item.type]=item,true
    end
    return power,rng.state
end

local function array(t,size)
    assert(type(t)=="table" and #t==size,"威能数组不完整")
    for i in pairs(t) do assert(integer(i,1)<=size,"威能数组键无效") end
end

-- 保留实例的真实词条，不在读档时重抽。
function M.validate(bag,job)
    integer(bag.nextId,1)
    local seen={}
    array(bag.list,#bag.list)
    for _,p in ipairs(bag.list) do
        local row=assert(M.power(p.id),"未知威能")
        assert((not job or row.profession==job) and p.type==row.slot and p.quality==row.quality)
        assert(integer(p.uid,1)<bag.nextId and not seen[p.uid],"威能编号冲突")
        seen[p.uid]=true
        integer(p.level,1)
        integer(p.createdAt,1)
        array(p.attributes,#row.base)
        for i,v in ipairs(row.base) do
            local value=p.attributes[i]
            array(value,2)
            assert(value[1]==v[1] and integer(value[2],1)<=0xffffffff)
        end
        array(p.randomAttributes,#row.groups)
        local types={}
        for i,k in ipairs(row.groups) do
            local v=p.randomAttributes[i]
            local effect
            for _,pair in ipairs(group(k).entries) do
                if pair[1]==v.entryId then effect=entry(v.entryId).effect break end
            end
            assert(effect and effect[1]==v.type and not types[v.type] and effect[5]==v.arg,"威能词条无效")
            types[v.type]=true
            local function check(value,range)
                assert(integer(value,range[1] or 0)<=(range[2] or 0),"威能词条值无效")
            end
            check(v.up,effect[2])
            check(v.scale,effect[3])
        end
    end
end

return M
