-- 藏宝阁只上架常规黑市商品。旧坊市充值表与黑市商品 ID 可能相同，不能混用券价。
local C=require("hero_coupon_config")
local M={cfg=C,freeId=1,goods=C.market}
local listed,legacy={},{}
for _,v in ipairs(C.market) do listed[v.id]=v end
for _,v in ipairs(C.offers) do legacy[v.id]=v end

function M.remaining(st)
    return require("hero_main_task").remaining(st,C.task)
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
function M.canClaim(st,day)
    return M.remaining(st)==0 and M.left(st,listed[M.freeId],day)>0
end

-- 同一商品整单折券，保留原货币价格用于折扣展示和批量计算。
local safe=9007199254740991
function M.price(id,quantity)
    local row=assert(listed[id],"商品暂未开放")
    local n=quantity==nil and 1 or quantity
    assert(type(n)=="number" and math.tointeger(n) and n>=1
        and n<=safe//math.max(1,row.sourcePrice),"购买数量无效")
    if row.sourcePrice==0 then return 0 end
    return math.max(1,row.sourcePrice*math.tointeger(n)//C.marketRates[row.sourceToken])
end

function M.maxQuantity(id,owned,remaining,count)
    local row=assert(listed[id],"商品暂未开放")
    local limit=math.min(remaining or safe,safe//count,safe//math.max(1,row.sourcePrice))
    if row.sourcePrice==0 then return limit end
    if owned<1 then return 0 end
    -- 截断后的券价不超过余额，即原币总额严格小于 (余额+1)×汇率。
    local unit=C.marketRates[row.sourceToken]
    if owned>=safe//unit then return limit end
    return math.min(limit,((owned+1)*unit-1)//row.sourcePrice)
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
            local row=listed[id]
            local limit=row and row.period==period and key(id)==k and row.limit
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
    -- 玄门钥同时配置了赛季奖励，常规货架只读非赛季的固定掉落。
    local grants=require("hero_drops").fixed({row.drop},tonumber(st.actor.profession),{season=0})
    assert(#grants==1,"藏宝阁奖励配置异常")
    return M.price(id,quantity),M.left(st,row,day),grants[1]
end

function M.exchange(st,req,change)
    assert(st.gear and M.remaining(st)==0,"藏宝阁尚未开放")
    local n=req.quantity==nil and 1 or req.quantity
    local total,remaining,item=M.quote(st,req.id,req.day,n)
    local row=listed[req.id]
    assert(not remaining or n<=remaining,"已达限购次数")
    local balance=st.items[tostring(C.id)] or 0
    assert(total<=balance,"广告券不足")
    assert(req.price==total and n<=safe//item.count,"商品已变化，请重新确认")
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
    if total>0 then change(st,C.id,-total) end
    local count=item.count*n
    change(st,item.itemId,count)
    if st.progress then require("hero_progress").event(st,{type=6,itemId=item.itemId,count=count}) end
    st.couponShop=x
    return {grants={{itemId=item.itemId,count=count}},price=total,id=req.id,quantity=n}
end
return M
