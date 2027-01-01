-- 客户端只申请商品，服务器另用正式配置重算整单金额、周期与限购。
local C=require("hero_coupon_config")
local M={id=C.id,key=tostring(C.id),max=9007199254740991}
local events={sevenExchange="seven",arrivalExchange="arrival",encounterExchange="encounter"}
local labels={shop="藏宝阁兑换",fundActivate="基金激活",buyWeekly="每周进阶赏赐",title="永久称号",
    sevenExchange="七日目标",arrivalExchange="神器降临",encounterExchange="遗物奇遇",
    import="旧档首次导入",watch="观看广告",carry="在线补领",mail="运营邮件"}
function M.label(row)
    if row.kind=="online" then return "在线奖励 · "..row.item.." 分钟" end
    return labels[row.kind] or "广告券"
end
function M.date(now) return os.date("!%Y-%m-%d",now+28800) end
function M.order(group,r)
    local kind=group=="couponShop" and "shop" or group=="gear" and "title" or r.kind
    return {kind=kind,item=r.tier or r.id or 0,n=r.quantity or 1,day=r.day,bought=r.bought}
end
function M.quote(q,now)
    assert(type(q)=="table" and q.day==M.date(now))
    local id,n,k=math.tointeger(q.item),math.tointeger(q.n),q.kind
    assert(id and id>=0 and n and n>=1 and (n==1 or k=="shop"))
    local day=(now+28800)//86400
    local week=(day+3)//7
    local limit,cost=1,nil
    local period=0
    if k=="shop" then
        local shop=require("hero_coupon_shop")
        cost=shop.price(id,n)
        local row
        for _,r in ipairs(shop.goods) do if r.id==id then row=r;break end end
        assert(row and cost>0)
        if row.period==0 then limit=nil
        else
            limit=row.limit
            period=row.period==1 and day or week
        end
    elseif k=="fundActivate" then
        local t=assert(require("hero_fund_config").tiers[id])
        assert(t.enabled)
        cost=C.prices[t.product]
    elseif k=="buyWeekly" then
        assert(id==0)
        cost=C.prices[require("hero_weekly_config").product]
        period=week
    elseif k=="title" then
        cost=require("hero_profile_config").title[id].price
    elseif events[k] then
        for _,r in ipairs(require("hero_"..events[k].."_config").rows) do
            if r.id==id then
                cost,limit=r.cost,r.limit or 1
                if k=="encounterExchange" then period=day end
                break
            end
        end
    end
    assert(cost and cost>0 and cost<=M.max and (not limit or n<=limit))
    local bought=q.bought and math.tointeger(q.bought)
    if events[k] then assert(bought and bought>=0 and bought<limit) end
    return {kind=k,item=id,n=n,day=q.day,cost=cost,bought=bought},limit and ("ac_"..k:sub(1,4).."_"..id.."_"..period),limit
end
function M.request(q)
    local k=q.kind
    local today=require("hero_gear_battle").day()
    if k=="shop" then return "couponShop",{id=q.item,price=q.cost,day=q.day,quantity=q.n} end
    if k=="title" then return "gear",{action="profile",op="exchange",kind="title",id=q.item,
        price=q.cost,day=q.day,now=os.time()*1000} end
    if k=="buyWeekly" then
        local feature=require("hero_progress_config").daily.feature
        return "progress",{kind=k,day=today,period=require("hero_weekly").dayIndex(q.day)//7,price=q.cost,open={[feature]=true}}
    end
    if k=="fundActivate" then return "activity",{kind=k,tier=q.item,day=today,price=q.cost} end
    assert(events[k])
    return "activity",{kind=k,day=today,id=q.item,cost=q.cost,bought=q.bought}
end
return M
