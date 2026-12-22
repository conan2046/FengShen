-- 券价覆盖源商品，只有已接入且开放的商品可结算，掉落和限购由本地配置决定。
local C=require("hero_coupon_config")
local M={cfg=C}
local offers={}
for _,v in ipairs(C.offers) do offers[v.id]=v end

function M.price(id)
    if id==152 then return 0 end
    return assert(C.prices[id],"商品未配置券价")
end
function M.validate(st,validDay)
    local x=st.couponShop
    if not x then assert(not st.sequence.couponShop,"坊市记录缺失");return end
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
    local row=assert(offers[id],"商品暂未开放")
    local x,key=st.couponShop,tostring(id)
    local first=row.bonus>0 and not (x and x.first[key])
    local used=x and x.daily.day==day and tonumber(x.daily.counts[key]) or 0
    local left=row.daily>0 and row.daily-used or nil
    local drops=first and {row.drop,row.bonus} or {row.drop}
    return M.price(id),left,first,require("hero_drops").fixed(drops,tonumber(st.actor.profession))
end
function M.exchange(st,req,change)
    assert(st.gear and st.gear.taskIndex>C.task,"坊市尚未开放")
    local price,left,first,grants=M.quote(st,req.id,req.day)
    assert(req.price==price and req.first==first,"商品已变化，请重新确认")
    local x=st.couponShop or {first={},daily={day=req.day,counts={}}}
    assert(req.day>=x.daily.day,"坊市日期无效")
    assert(not left or left>0,"今日已领完")
    assert((st.items[tostring(C.id)] or 0)>=price,"广告代金券不足")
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
