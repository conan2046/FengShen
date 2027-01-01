-- 原货架仍是广告券服务的商品白名单。金锭专区复用原币价格和掉落，限购独立。
local C=require("hero_coupon_config")
local M={cfg=C,freeId=1,goods={},goldTab=5,goldId=105}
local listed,legacy,firstByItem,free={},{},{},{}
local goldRows,goldByItem={},{}
-- 角色名跟随平台昵称。原始配置只留给已扣券的历史订单补发。
local unavailable={[141]=true}
local delisted={}
for _,row in ipairs(C.market) do
    if unavailable[row.item] then delisted[row.id]=row
    else M.goods[#M.goods+1]=row end
end
for _,row in ipairs(M.goods) do
    listed[row.id]=row
    if row.numerator==0 then free[#free+1]=row end
    if row.item then firstByItem[row.item]=firstByItem[row.item] or row end
    if row.sourceToken==M.goldId and row.sourcePrice>0 then
        local gold={}
        for k,v in pairs(row) do gold[k]=v end
        -- 与原货架、旧坊市和已下架的补给编号分开，旧存档无需迁移。
        gold.id,gold.tab,gold.currency=20000000+row.id,M.goldTab,M.goldId
        gold.numerator,gold.denominator=row.sourcePrice,1
        goldRows[#goldRows+1]=gold
        goldByItem[row.item]=goldByItem[row.item] or gold
        listed[gold.id]=gold
    end
end
for _,v in ipairs(C.offers) do legacy[v.id]=v end

-- 只接受旧档实际售出过的补给编号和当时的限额，不把它们加入在售表。
local retired={
    {[10000120]=5,[10000108]=3,[10000371]=1,[10000158]=2,[10000111]=2,[12000006]=2,
     [10000162]=2,[10001603]=3,[12000001]=2,[10000360]=1,[10000361]=1,[10000242]=2},
    {[10000110]=5,[10001604]=3,[10001606]=3,[10000238]=5,[10000239]=2,[10000240]=1,
     [10000131]=10},
}

function M.remaining(st)
    return require("hero_main_task").remaining(st,C.task)
end

local function rewards(row)
    local grants=require("hero_drops").fixed({row.drop},require("hero_skill_config").job,{season=0})
    if row.giftGroup then
        assert(#grants>=1 and #grants<=2,"礼包奖励配置异常")
    else
        assert(#grants==1 and grants[1].itemId==row.item and grants[1].count==row.count,"藏宝阁奖励配置异常")
    end
    return grants
end

local indexed,freeByItem=false,{}
function M.forItem(st,itemId,day)
    if not indexed then
        for _,row in ipairs(M.goods) do
            if row.giftGroup then
                for _,item in ipairs(rewards(row)) do
                    firstByItem[item.itemId]=firstByItem[item.itemId] or row
                    if row.numerator==0 then freeByItem[item.itemId]=row end
                end
            end
        end
        indexed=true
    end
    local gift=freeByItem[itemId]
    if gift and M.left(st,gift,day)>0 then return gift end
    return firstByItem[itemId]
end

function M.goldForItem(itemId)
    return goldByItem[itemId]
end

function M.shelf(st,tab)
    if tab==M.goldTab then return goldRows end
    local rows={}
    for _,row in ipairs(M.goods) do
        if row.tab==tab then rows[#rows+1]=row end
    end
    return rows
end

-- 旧档 152 与新表 1 都发放 6001，沿用原领取凭证，避免换版后重复领取。
local function key(id)
    return id==M.freeId and "152" or tostring(id)
end
local function week(day)
    return require("hero_weekly").dayIndex(day)//7
end
function M.left(st,row,day)
    if row.period==0 then return nil end
    local x=st.couponShop
    if not x then return row.limit end
    local counts
    if row.period==1 and x.daily.day==day then counts=x.daily.counts end
    if row.period==2 and week(x.daily.day)==week(day) then counts=x.weeklyCounts end
    return row.limit-(tonumber(counts and counts[key(row.id)]) or 0)
end
function M.canClaim(st,day,tab)
    if M.remaining(st)>0 then return false end
    for _,row in ipairs(free) do
        if (not tab or row.tab==tab) and M.left(st,row,day)>0 then return true end
    end
    return false
end

-- 原货架按整单折券，金锭商品分母为 1，直接按原价乘份数。
local safe=9007199254740991
function M.price(id,quantity)
    local row=assert(listed[id],"商品暂未开放")
    local n=quantity==nil and 1 or quantity
    assert(type(n)=="number" and math.tointeger(n) and n>=1
        and n<=safe//math.max(1,row.numerator),"购买数量无效")
    assert(row.batch~=false or n==1,"该礼包仅可单次兑换")
    if row.numerator==0 then return 0 end
    return math.max(1,row.numerator*math.tointeger(n)//row.denominator)
end

function M.maxQuantity(id,owned,remaining,count)
    local row=assert(listed[id],"商品暂未开放")
    local limit=math.min(remaining or safe,safe//count,safe//math.max(1,row.numerator))
    if row.batch==false then limit=math.min(limit,1) end
    if row.numerator==0 then return limit end
    if owned<1 then return 0 end
    -- 截断后的券价不超过余额，即原币总额严格小于 (余额+1)×汇率。
    local unit=row.denominator
    if owned>=safe//unit then return limit end
    return math.min(limit,((owned+1)*unit-1)//row.numerator)
end

function M.validate(st,validDay)
    local x=st.couponShop
    if not x then assert(not st.sequence.couponShop,"藏宝阁记录缺失");return end
    assert(st.sequence.couponShop and math.tointeger(st.sequence.couponShop) and st.sequence.couponShop>0)
    validDay(x.daily.day)
    for k,v in pairs(x.first) do
        local old=legacy[tonumber(k)]
        assert(old and old.bonus>0 and v==1 and tostring(old.id)==k,"首兑记录无效")
    end
    local function check(counts,period)
        for k,v in pairs(counts) do
            local id=tonumber(k)
            local row=listed[id] or delisted[id]
            local limit=row and row.period==period and key(id)==k and row.limit or retired[period][id]
            -- 兼容下架前保存的周限购记录。
            if period==2 and id==20 then limit=1 end
            if period==1 and legacy[id] then limit=legacy[id].daily end
            assert(limit and tostring(id)==k and math.tointeger(v) and v>=1 and v<=limit,"藏宝阁限购记录无效")
        end
    end
    check(x.daily.counts,1)
    if x.weeklyCounts then check(x.weeklyCounts,2) end
end

function M.quote(st,id,day,quantity)
    local row=assert(listed[id],"商品暂未开放")
    local grants=rewards(row)
    return M.price(id,quantity),M.left(st,row,day),grants[1],grants
end

local function deliver(st,n,grants,change)
    for _,item in ipairs(grants) do
        assert(n<=safe//item.count,"购买数量无效")
        item.count=item.count*n
        change(st,item.itemId,item.count)
        if st.progress then require("hero_progress").event(st,{type=6,itemId=item.itemId,count=item.count}) end
    end
end

-- 跨日或已下架的旧订单只补发，不再占用在售限额。
function M.needsRecovery(order,today)
    return order.day<today or delisted[order.item]~=nil
end

function M.recover(st,order,change)
    local row=assert(listed[order.item] or delisted[order.item])
    assert(not row.currency,"金锭商品不能使用广告券补单")
    -- 更名简的掉落组已移除，仅为已扣款的旧订单按原货架快照恢复余额。
    local grants=delisted[order.item] and {{itemId=row.item,count=row.count}} or rewards(row)
    change(st,C.id,-order.cost)
    deliver(st,order.n,grants,change)
    return grants
end

function M.exchange(st,req,change,bestLayer)
    assert(st.gear and M.remaining(st)==0,"藏宝阁尚未开放")
    local n=req.quantity==nil and 1 or req.quantity
    local total,remaining,_,grants=M.quote(st,req.id,req.day,n)
    local row=listed[req.id]
    assert(not remaining or n<=remaining,"已达限购次数")
    local currency=row.currency or C.id
    local balance=st.items[tostring(currency)] or 0
    assert(total<=balance,currency==M.goldId and "金锭不足" or "广告券不足")
    assert(req.price==total,"商品已变化，请重新确认")
    local x=st.couponShop or {first={},daily={day=req.day,counts={}}}
    assert(req.day>=x.daily.day,"藏宝阁日期无效")
    if req.day>x.daily.day then
        if week(req.day)~=week(x.daily.day) then x.weeklyCounts=nil end
        x.daily={day=req.day,counts={}}
    end
    if remaining then
        local counts=x.daily.counts
        if row.period==2 then
            x.weeklyCounts=x.weeklyCounts or {}
            counts=x.weeklyCounts
        end
        local k=key(req.id)
        counts[k]=(counts[k] or 0)+n
    end
    if total>0 then change(st,currency,-total) end
    deliver(st,n,grants,change)
    st.couponShop=x
    return {grants=grants,price=total,id=req.id,quantity=n}
end
return M
