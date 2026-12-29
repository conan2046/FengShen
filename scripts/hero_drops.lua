-- OfflineDropCatalog 的两条独立解析路径。结果是待结算明细，展示列不能参与发放。
local pages=require("hero_config_pages")
local config=require("hero_drop_config")
local job=require("hero_skill_config").job
local random=require("hero_random")
local M={group=pages(config.groups),content=pages(config.contents)}
---@return integer
local function natural(n,minimum)
    assert(type(n)=="number" and math.tointeger(n) and n>=(minimum or 1) and n<=9007199254740991,
        "掉落参数越界")
    return (assert(math.tointeger(n)))
end

local function standard(group)
    assert(group.fortuneProbability==0 and group.fallCD==0,
        "幸运与冷却掉落需专用处理")
    assert(#group.repeatFalling==0,"重复掉落需专用处理")
end

local function append(dst,source)
    for _,v in ipairs(source) do dst[#dst+1]=v end
end

local function seasonRows(rows,season)
    local same,base={},{}
    for _,entry in ipairs(rows) do
        assert(#entry==5)
        natural(entry[5],0)
        if entry[5]==season then same[#same+1]=entry
        elseif entry[5]==0 then base[#base+1]=entry end
    end
    return #same>0 and same or base
end

-- opt.serverEntries 仅对源 serverFixedRewards、arenaRankRewards 路径开启。
function M.fixed(ids,profession,opt)
    opt=opt or {}
    if profession~=nil then assert(profession==job,"未支持的职业") end
    if opt.season~=nil then natural(opt.season,0) end
    local out,byId={},{}
    for _,id in ipairs(ids) do
        local g=assert(M.group(natural(id)),"固定掉落组缺失")
        standard(g)
        assert(g.probability==10000 and g.fallingContent==0 and #g.randomType==0 and
            g.hasRandom==0,"不能将随机掉落当固定奖励")
        if not profession then
            assert(g.hasJobFixed==0,"缺少职业")
        end
        local chosen=profession and g.fixedFalling or {}
        local common=g.commonFixedFalling
        local rows={}
        if opt.season~=nil then
            rows=seasonRows(#common>0 and common or chosen,opt.season)
        else
            append(rows,common)
            append(rows,chosen)
        end
        assert(#rows>0,"固定奖励为空")
        for _,row in ipairs(rows) do
            assert(#row==5 and row[1]==0 and row[4]==0 and
                (row[5]==0 or opt.season~=nil or opt.serverEntries),"未支持的固定奖励")
            natural(row[5],0)
            local key=natural(row[2])
            local item=byId[key]
            if not item then
                item={itemId=key,count=0}
                byId[key]=item
                out[#out+1]=item
            end
            item.count=natural(item.count+natural(row[3]))
        end
    end
    -- 由结算方计算的固定加成，仍通过 reward 的物品白名单、入账与进度事件。
    if opt.bonusItem and opt.bonusItem.count>0 then
        local bonus=opt.bonusItem
        local row=byId[natural(bonus.itemId)]
        if row then row.count=natural(row.count+natural(bonus.count))
        else out[#out+1]={itemId=bonus.itemId,count=natural(bonus.count)} end
    end
    return out
end

local function choose(rng,list)
    local total=0
    for _,v in ipairs(list) do total=natural(total+v.weight,0) end
    local roll=rng:nextInt(total)
    for i,v in ipairs(list) do
        if roll<v.weight then return i end
        roll=roll-v.weight
    end
    error("权重无效")
end

local function amount(rng,value,season)
    if type(value)=="number" then return natural(value) end
    for _,n in ipairs(value) do natural(n,season~=0 and 0 or 1) end
    return value[rng:nextInt(#value)+1]
end

local function validType(k)
    return k==0 or k==1 or k==5
end

-- 预览与实抽共用内容引用、职业路由和季节校验。只读路径不建立随机流。
local function source(g)
    return g.fallingContent~=0 and assert(M.content(g.fallingContent),"掉落内容缺失") or g
end
local function pool(src,season)
    local candidates={}
    for _,rows in ipairs({src.commonRandomFalling,src.randomFalling}) do
        for _,v in ipairs(rows) do
            local level
            if season~=0 and #v==7 and v[1]==3 and v[6]==0 and (v[7]==0 or v[7]==season) then
                level=natural(v[5])
                natural(v[4])
            else
                assert(#v==6 and validType(v[1]) and v[5]==0 and (v[6]==0 or v[6]==season),"未支持的随机项")
            end
            candidates[#candidates+1]={power=level~=nil or v[1]==5,weight=natural(v[2]),
                id=natural(v[3]),count=v[4],level=level}
        end
    end
    return candidates
end

function M.randomCandidates(id,profession,season)
    assert(profession==job,"未支持的职业")
    local g=assert(M.group(id),"掉落组缺失")
    standard(g)
    return pool(source(g),season)
end

-- 同时列出固定项和可抽取的随机项，不改变 randomCandidates 的纯随机语义。
function M.previewGroup(id,profession,season)
    assert(profession==nil or profession==job,"未支持的职业")
    local g=M.group(id)
    local result={}
    if not g or g.probability==0 then return result end
    standard(g)
    local src=source(g)
    for _,rows in ipairs({src.commonFixedFalling,src.fixedFalling}) do
        for _,v in ipairs(rows) do
            if (v[5]==0 or v[5]==season) and v[3]~=0 then
                result[#result+1]={id=v[2],power=v[1]==5}
            end
        end
    end
    for _,count in ipairs(g.randomType) do
        if count[1]>0 and count[2]>0 then
            append(result,pool(src,season))
            break
        end
    end
    return result
end

local function draw(g,season,rng,out)
    standard(g)
    if rng:nextInt(10000)>=g.probability then return end
    local src=source(g)
    local function add(power,id,n,level)
        local count=amount(rng,n,season)
        if season~=0 and count==0 then return end
        out[#out+1]={kind=power and "power" or "item",itemId=natural(id),count=natural(count),level=level}
    end
    for _,rows in ipairs({src.commonFixedFalling,src.fixedFalling}) do
        for _,v in ipairs(rows) do
            assert(#v==5 and validType(v[1]) and v[4]==0 and (v[5]==0 or v[5]==season),"未支持的固定项")
            add(v[1]==5,v[2],v[3])
        end
    end
    local candidates=pool(src,season)
    ---@type {count:integer,weight:integer}[]
    local counts={}
    for _,v in ipairs(g.randomType) do
        assert(#v==2)
        counts[#counts+1]={count=natural(v[1],season~=0 and 0 or 1),weight=natural(v[2],0)}
    end
    if #counts==0 then return end
    local count=counts[choose(rng,counts)].count
    for _=1,math.min(count,#candidates) do
        local v=table.remove(candidates,choose(rng,candidates))
        add(v.power,v.id,v.count,v.level)
    end
end

function M.randomized(ids,profession,state,season,giftIndex,privilegeAfter)
    assert(profession==job,"未支持的职业")
    local rng,out=random(state),{}
    season=natural(season or 0,0)
    for index,id in ipairs(ids) do
        assert(not config.retired[id],"该掉落组已下架")
        local group=M.group(natural(id))
        local first=#out+1
        if group then draw(group,season,rng,out) end
        if index==giftIndex then
            for i=first,#out do out[i].gift=true end
        end
        if privilegeAfter and index>privilegeAfter then
            for i=first,#out do out[i].privilege=true end
        end
    end
    return out,rng.state
end

return M
