-- 仓库是现有道具账本的视图。列表可直接读存档的十进制余额，结算只使用事务草稿。
local cfg=require("hero_warehouse_config")
local R=require("hero_resources")
local View=require("hero_reward_view")
local M={}
-- 来源查询和仓库开箱共用当前可开启条件及实际奖励池。
function M.giftContains(st,keyId,id,day)
    local gifts=require("hero_gifts")
    local info=gifts.preview(keyId,st)
    if not info or gifts.reason(st,info,day) then return false end
    for _,row in ipairs(info.rows) do
        if row.itemId==id then return true end
    end
    return false
end

-- 仅检查持有且本期可开启的礼包，多个礼包对应同一奖励时固定优先较小的编号。
function M.findGift(st,id,day)
    local gift
    for key,count in pairs(st.items) do
        local keyId=tonumber(key)
        if keyId~=id and count>0 and (not gift or keyId<gift) and M.giftContains(st,keyId,id,day) then
            gift=keyId
        end
    end
    return gift
end
local recipes={}
for id,row in pairs(cfg.recipes) do
    -- 封神未启用赛季，不能从请求传入赛季绕过限制。
    if #row.seasons==0 then recipes[id]=row end
end

local function count(st,id)
    return tonumber(st.items[tostring(id)]) or 0
end

local function ready(st,row)
    for _,cost in ipairs(row.costs) do
        if count(st,cost[1])<cost[2] then return false end
    end
    return true
end

function M.red(st)
    for _,row in pairs(recipes) do
        if row.red==0 and ready(st,row) then return true end
    end
    return false
end

function M.list(st,compose)
    local result={}
    if compose then
        for id,row in pairs(recipes) do
            result[#result+1]={id=id,count=count(st,id),kind=R.item(id).type,
                order=row.order,red=ready(st,row)}
        end
        table.sort(result,function(a,b)
            if a.order~=b.order then return a.order>b.order end
            if a.kind~=b.kind then return a.kind<b.kind end
            return a.id>b.id
        end)
    else
        local function append(id,n)
            if tonumber(n)>0 and not cfg.hidden[id] and not R.retiredItem(id) and cfg.types[R.item(id).type] then
                local item=View.describe(id)
                item.count=tonumber(n)
                result[#result+1]=item
            end
        end
        for key,n in pairs(st.items) do
            if key~="158" then append(tonumber(key),n) end
        end
        append(158,R.balance(st,158))
        table.sort(result,View.before)
    end
    return result
end

function M.recipe(id) return recipes[id] end

function M.rows(st,id)
    local rows={}
    for i,pair in ipairs(assert(recipes[id],"配方未开放").costs) do
        local have=count(st,pair[1])
        rows[i]={id=pair[1],cost=pair[2],have=have,max=have//pair[2],n=1}
    end
    return rows
end

-- 红点要求全部材料够一次。实际提交按热更逐行收集，不足或数量为零的行不提交。
function M.selection(rows)
    local amounts,total,available={},0,false
    for _,r in ipairs(rows) do
        if r.max>0 then available=true end
        if r.n>0 and r.n<=r.max then
            amounts[r.id]=r.n
            total=total+r.n
        end
    end
    return amounts,total,available
end

function M.apply(st,req,change)
    if req.op=="gift" then return require("hero_gifts").apply(st,req,change) end
    local id=req.id
    local recipe=assert(recipes[id],"配方未开放")
    local spent,total={},0
    -- 本地按每行材料的完整份数累计成品，不接受调用方指定产量或材料单价。
    for _,pair in ipairs(recipe.costs) do
        local key,cost=pair[1],pair[2]
        local n=req.amounts[key]
        if n~=nil then
            assert(math.type(n)=="integer" and n>0,"合成数量无效")
            assert(n<=R.balance(st,key)//cost,"合成材料不足")
            spent[key]=n*cost
            total=total+n
        end
    end
    for key in pairs(req.amounts) do assert(spent[key],"合成材料不匹配") end
    assert(total>0,"请选择合成数量")
    assert(total<=R.item(id).ownnum-R.balance(st,id),"成品持有量已达上限")
    for key,cost in pairs(spent) do change(st,key,-cost) end
    change(st,id,total)
    if st.progress then require("hero_progress").event(st,{type=6,itemId=id,count=total}) end
    return {grants={{itemId=id,count=total}},spent=spent}
end
return M
