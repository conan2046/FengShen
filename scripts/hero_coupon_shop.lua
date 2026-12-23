-- 券价覆盖源商品，只有已接入且开放的商品可结算，掉落和限购由本地配置决定。
local C=require("hero_coupon_config")
local M={cfg=C,freeId=152,goods={}}
local offers={}
-- 已下架的礼包仍用于校验旧档，不进入商品列表，也不允许新交易。
local listed={}
for _,v in ipairs(C.offers) do
    offers[v.id]=v
    if v.tab==1 or v.id==M.freeId then
        listed[v.id]=v
        if v.id==M.freeId then table.insert(M.goods,1,v) else M.goods[#M.goods+1]=v end
    end
end

function M.remaining(st)
    return require("hero_main_task").remaining(st,C.task)
end
function M.canClaim(st,day)
    local daily=st.couponShop and st.couponShop.daily
    return M.remaining(st)==0 and (not daily or daily.day~=day or not daily.counts[tostring(M.freeId)])
end

function M.price(id)
    if id==M.freeId then return 0 end
    return assert(C.prices[id],"商品未配置券价")
end
function M.validate(st,validDay)
    local x=st.couponShop
    if not x then assert(not st.sequence.couponShop,"藏宝阁记录缺失");return end
    assert(st.sequence.couponShop and math.tointeger(st.sequence.couponShop) and st.sequence.couponShop>0)
    validDay(x.daily.day)
    for k,v in pairs(x.first) do
        assert(offers[tonumber(k)].bonus>0 and v==1 and tostring(tonumber(k))==k,"首兑记录无效")
    end
    for k,v in pairs(x.daily.counts) do
        local row=assert(offers[tonumber(k)])
        assert(tostring(row.id)==k and math.tointeger(v) and v>=1 and v<=row.daily,"礼包限购记录无效")
    end
end
function M.quote(st,id,day)
    local row=assert(listed[id],"商品暂未开放")
    local x,key=st.couponShop,tostring(id)
    local first=row.bonus>0 and not (x and x.first[key])
    local used=x and x.daily.day==day and tonumber(x.daily.counts[key]) or 0
    local left=row.daily>0 and row.daily-used or nil
    local drops=first and {row.drop,row.bonus} or {row.drop}
    return M.price(id),left,first,require("hero_drops").fixed(drops,tonumber(st.actor.profession))
end
function M.exchange(st,req,change)
    assert(st.gear and M.remaining(st)==0,"藏宝阁尚未开放")
    local price,left,first,grants=M.quote(st,req.id,req.day)
    assert(req.price==price and req.first==first,"商品已变化，请重新确认")
    local x=st.couponShop or {first={},daily={day=req.day,counts={}}}
    assert(req.day>=x.daily.day,"藏宝阁日期无效")
    assert(not left or left>0,"今日已领完")
    assert((st.items[tostring(C.id)] or 0)>=price,"广告券不足")
    if req.day>x.daily.day then x.daily={day=req.day,counts={}} end
    local k=tostring(req.id)
    if first then x.first[k]=1 end
    if left then x.daily.counts[k]=(x.daily.counts[k] or 0)+1 end
    if price>0 then change(st,C.id,-price) end
    for _,grant in ipairs(grants) do
        change(st,grant.itemId,grant.count)
        if st.progress then require("hero_progress").event(st,{type=6,itemId=grant.itemId,count=grant.count}) end
    end
    st.couponShop=x
    return {grants=grants,price=price,id=req.id}
end
return M
