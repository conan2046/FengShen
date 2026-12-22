local GD=require("gamedata")
local shop=require("hero_coupon_shop")
local C=shop.cfg
local R=require("hero_rune")
local U=require("hero_skill_ui")
local resources=require("hero_resources")
local tile=require("hero_icon")
local p=U.parts
local box,word=p.box,p.word
local day=require("hero_gear_battle").day
local M={}
local function text(grant)
    return resources.item(grant.itemId).nameCN.." ×"..grant.count
end
function M.open(ctx,n,tab)
    local st=GD.main.heroResources
    local today=day()
    local function back() require("hero_rune_ui").summon(ctx,n) end
    local a=p.popup(ctx,"仙家坊市",1610,back)
    local balance=R.count(st,C.id)
    word(a,"广告代金券 "..balance.."　　 金锭 "..R.count(st,R.cfg.pool.coin[1]),470,178,820,70,23)
    for i,name in ipairs({"金锭兑换","每日礼包"}) do
        local b=box(a,291+(i-1)*358,279,325,85,i==tab and 0xb64c26 or 0xf5dfba,25,0x934720,
            function()M.open(ctx,n,i)end,"coupon_tab_"..i)
        word(b,name,162,42,310,72,24,i==tab and 0xffefcf or 0x693318)
    end
    local list=p.scroll(a,"coupon_list",470,899,833,1090)
    local function offer(row)
        local id=row.id
        local price,left,first,grants=shop.quote(st,id,today)
        local line=p.row(list,833,214)
        local card=box(line,416,107,826,200,0xf6e6c9,20)
        local function pay()
            if day()~=today then M.open(ctx,n,tab);ctx.tip("已刷新今日礼包");return end
            local seq=tonumber(GD.main.heroResources.sequence.couponShop or 0)+1
            local ok,res=GD.ChangeHeroResources("couponShop",seq,{id=id,price=price,day=today,first=first})
            if not ok then ctx.tip(tostring(res):gsub("^.-:%d+: ",""));return end
            ctx.refresh()
            M.open(U.show(ctx.root,ctx),n,tab)
            require("hero_reward_ui").enqueue(ctx.access.root,true,res)
        end
        local function selectOffer()
            if price==0 then pay();return end
            if balance<price then ctx.tip("广告代金券不足，还差 "..(price-balance).." 张");return end
            local names={}
            for _,v in ipairs(grants) do names[#names+1]=text(v) end
            ctx.confirm("确认兑换","消耗 "..price.." 张广告代金券兑换\n"..table.concat(names,"、").."？","兑换",pay)
        end
        if tab==1 then
            local coin=grants[1]
            p.put(card,tile("rewards",resources.item(coin.itemId).icon,111),92,100,111,111)
            local amount=first and coin.count//2 or coin.count
            word(card,"金锭 ×"..amount,351,73,366,65,26,nil,"left")
            word(card,first and "首兑加赠 "..amount.." 金锭" or "已享首兑加赠",351,139,366,62,20,0xa44c16,"left")
        else
            for j,v in ipairs(grants) do
                local y=100+(j-(#grants+1)/2)*59
                p.put(card,tile("rewards",resources.item(v.itemId).icon,60),66,y,60,60)
                local name=text(v)
                word(card,name,324,y,430,65,math.min(22,math.floor(307/utf8.len(name))),nil,"left")
            end
        end
        local title=left==0 and "已领完" or price==0 and "免费领取" or price.." 广告代金券"
        p.button(card,678,tab==1 and 100 or 76,238,title,left~=0 and selectOffer or nil,"coupon_offer_"..id)
        if left then word(card,"今日剩余 "..left.."/"..row.daily,678,150,256,54,19,0x845635) end
    end
    for _,row in ipairs(C.offers) do if row.tab==tab then offer(row) end end
    local b=box(a,470,1513,598,77,0xf5dfba,25,0xac6937,function()
        require("hero_item_access_ui").open(ctx.access,R.cfg.pool.coin[1])
    end,"coupon_coin_route")
    word(b,"查看金锭掉落途径",299,38,586,70,22)
end
return M
