-- 藏宝阁在来源页上方打开，首页、主城和符文召唤共用商品及原交易账本。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local shop=require("hero_coupon_shop")
local C=shop.cfg
local Geo=require("gameui_layout")
local D=require("hero_dialog")
local page=require("hero_fullscreen")
local day=require("hero_gear_battle").day
local put,rect,word=D.put,D.rect,D.word
local M={}
local current

function M.active() return current~=nil end
function M.close()
    if not current then return end
    current.layer:Destroy()
    current=nil
end

local function balance()
    return tonumber(GD.main.heroResources.items[tostring(C.id)] or 0)
end

local function buy(view,row,title)
    if view~=current or view.modal then return end
    local opt,today=view.opt,day()
    if today~=view.day then view.refresh();opt.notify("已刷新今日商品");return end
    local price,left,item=shop.quote(GD.main.heroResources,row.id,today)
    if left==0 then return end
    local function pay(n)
        if view~=current then return end
        if day()~=today then view.refresh();opt.notify("已刷新今日商品");return end
        local seq=tonumber(GD.main.heroResources.sequence.couponShop or 0)+1
        local ok,res=GD.ChangeHeroResources("couponShop",seq,{id=row.id,price=price*n,day=today,quantity=n})
        if not ok then opt.notify(tostring(res):gsub("^.-:%d+: ",""),"warning");return end
        view.changed=true
        opt.refreshAuto()
        view.refresh()
        require("hero_reward_ui").enqueue(opt.root,true,res)
    end
    if price==0 then pay(1);return end
    local owned=balance()
    if owned<price then opt.notify("广告券不足，还差 "..(price-owned).." 张");return end
    local limit=math.min(left or math.huge,owned//price,9007199254740991//item.count)
    local mask=UI.Panel{id="coupon_quantity",position="absolute",left=0,top=0,width="100%",height="100%",
        backgroundColor={16,22,28,170},zIndex=5}
    view.modal=mask
    view.layer:AddChild(mask)
    local function close()
        if view.modal~=mask then return false end
        view.modal=nil
        mask:Destroy()
        return true
    end
    mask.props.onClick=close
    local p=D.card(mask,view.layer.props.width/3,view.layer.props.height/3,572,438,opt,"coupon_quantity_card")
    require("hero_realm_skin").heading(p,"确认兑换","coupon_cancel",close,opt.bindPressFeedback)
    D.reward(mask,p,item,113,120,104)
    word(p,title.." × "..item.count.." / 份",345,94,330,45,26,D.ink)
    word(p,"持有广告券 "..owned,345,145,345,40,22,"#38623b")
    local num=put(p,D.label("",26,nil,nil,"coupon_quantity_value"),245,230,190,54)
    local total=put(p,D.label("",23,nil,nil,"coupon_total"),286,301,510,46)
    local count
    local function set(n)
        count=math.min(limit,math.max(1,n))
        num:SetText(limit==1 and "兑换 1 份" or tostring(count))
        total:SetText("共得 "..(item.count*count).." 个，消耗 "..(price*count).." 张广告券")
    end
    local function button(id,text,x,y,small,fn)
        local b=D.button(p,"coupon_"..id,text,x,y,id=="return",fn,small)
        opt.bindPressFeedback(b)
    end
    if limit>1 then
        button("minus","−",104,230,true,function()set(count-1)end)
        button("plus","＋",353,230,true,function()set(count+1)end)
        button("max","最大",490,230,true,function()set(limit)end)
    else
        num:SetStyle{left=(286-100)*1.5,width=300}
        if item.itemId==2029 then
            num:SetStyle{top=265}
            word(p,"仅发放称号道具，暂未开放佩戴",286,256,506,38,22,"#993a24")
        end
    end
    set(1)
    button("return","取消",176,369,false,close)
    button("confirm","兑换",396,369,false,function()if close() then pay(count) end end)
end

local function card(view,line,x,row)
    local price,_,item=shop.quote(GD.main.heroResources,row.id,view.day)
    local center=view.stride/2-4
    local p=page.plate(line,x,155,view.stride-8,302,"#FFF7EA","#9C805F")
    p:SetStyle{pointerEvents="box-none"}
    local free=row.id==shop.freeId
    local title=require("hero_reward_view").describe(item.itemId).name
    local discounted=row.before>price and not free
    put(p,D.label(title,27),center+(discounted and 10 or 0),28,196,45)
    D.reward(view.layer,p,item,center,114,116,nil,"shop_item_"..row.id)
    if discounted then
        local discount=string.format("%g折",10*price/row.before)
        -- 原图自带左上斜边，文字沿飘带中线排版。
        local ribbon=put(p,UI.Panel{backgroundImage="image/hero_town/sd_ys_02.png",
            backgroundFit="contain",pointerEvents="none"},43.5,42,93,90)
        -- 文字按自然宽度排版。固定宽度的斜向裁切会覆盖滚动区的裁切边界。
        local axis=put(ribbon,UI.Panel{alignItems="center",justifyContent="center",
            pointerEvents="none"},29,28,76,32)
        local text=D.label(discount,23,D.white,"#8C321F")
        text:SetStyle{rotate=-45}
        axis:AddChild(text)
    end
    local detail=word(p,"",center,197,218,41,21,"#38623b")
    local button=put(p,UI.Panel{id="coupon_offer_"..row.id,borderRadius=19,
        borderWidth=3,borderColor="#693217"},center,257,192,57)
    local icon=D.icon(button,C.id,57,26,47)
    local caption=put(button,D.label("",25),94,26,182,46)
    view.opt.bindPressFeedback(button)
    local function selectOffer() buy(view,row,title) end
    return function()
        local left=shop.left(GD.main.heroResources,row,view.day)
        local sold=left==0
        local enabled=not sold and view.remaining==0
        local prefix=free and "每日限领" or row.period==1 and "每日限购" or "每周限购"
        detail:SetText(left and (prefix.." "..left.."/"..row.limit) or "")
        detail:SetStyle{fontColor=sold and "#93362a" or "#38623b"}
        button:SetStyle{disabled=not enabled,backgroundColor=enabled and (free and "#aae17e" or "#ffbc52") or "#c6b69d"}
        button.props.onClick=enabled and selectOffer or nil
        icon:SetVisible(not free and not sold)
        caption:SetStyle{left=(free or sold) and 0 or 45}
        caption:SetText(sold and (free and "已领取" or "售罄") or free and "免费领取" or tostring(price))
    end
end

local function layout(view,onBack,sw,sh,area)
    local layer,opt=view.layer,view.opt
    local offset=0
    if view.list then
        offset=select(2,view.list:GetScroll())
        require("hero_item_access_ui").closeDetail(layer)
        view.modal=nil
        layer:ClearChildren()
    end
    layer:SetStyle{width=sw,height=sh}
    page.mountMist(layer)
    local top=math.max(area.sysTopInset,area.menuBottomInset)/1.5
    local bottom=(sh-area.bottomInset)/1.5
    local width=sw/1.5
    view.stride=(width-24)/3
    -- 道具提示触发层级排序时，商品区仍须在背景的两层云雾上方。
    local host=put(layer,UI.Panel{pointerEvents="box-none",zIndex=1},sw/3,sh/3,width,sh/1.5)
    page.title(host,"treasure",top)
    page.back(host,opt,"treasure_back",function()
        if current~=view then return end
        M.close()
        if onBack then onBack(view.changed) end
    end,bottom-46)
    local banner=math.min(330,math.max(170,bottom-top-1022))
    put(host,UI.Panel{backgroundImage="image/hero_town/treasure_unlocked.png",backgroundFit="contain",pointerEvents="none"},
        width/2,top+banner/2,banner,banner)
    rect(host,width-129,top+48,216,40,{40,56,55,230},"#bea478",20)
    D.icon(host,C.id,width-217,top+48,50)
    local wallet=put(host,D.label("",21,D.white,nil,"treasure_balance"),width-114,top+47,178,39)
    view.remaining=shop.remaining(GD.main.heroResources)
    local y=top+banner
    if view.remaining>0 then
        word(host,"再完成 "..view.remaining.." 条主线任务后可领取和兑换",width/2,y+24,704,47,23,"#623B23")
        y=y+48
    end
    local h=bottom-92-y
    local list=put(host,UI.ScrollView{id="coupon_list",scrollY=true,showScrollbar=false,
        scrollbarInteractive=false},width/2,y+h/2,width,h)
    opt.setupScroll(list)
    view.list=list
    local lines={}
    for i=1,math.ceil(#shop.goods/3) do
        lines[i]=UI.Panel{width=sw,height=465,flexShrink=0,pointerEvents="box-none"}
        list:AddChild(lines[i])
    end
    local updates={}
    view.day=day()
    for i,row in ipairs(shop.goods) do
        updates[i]=card(view,lines[(i-1)//3+1],12+((i-1)%3+0.5)*view.stride,row)
    end
    function view.refresh()
        if view.modal then view.modal:Destroy();view.modal=nil end
        view.day=day()
        wallet:SetText("广告券  "..GD.fmtNum(balance()))
        for _,refresh in ipairs(updates) do refresh() end
    end
    view.refresh()
    if offset>0 then list:SetScrollDirect(0,math.min(offset,math.max(0,#lines*465-h*1.5))) end
end

function M.open(opt,onBack)
    M.close()
    D.prepare()
    local layer=UI.Panel{id="treasure_shop",position="absolute",left=0,top=0,
        backgroundColor="#FCF3E7",zIndex=170,onClick=function()end}
    opt.root:AddChild(layer)
    local view={layer=layer,opt=opt}
    current=view
    local watch=Geo.watchViewport(function(w,h,area)layout(view,onBack,w,h,area)end)
    watch(true)
    local elapsed=0
    function layer:Update(dt)
        if current~=view then return end
        watch()
        elapsed=elapsed+dt
        if elapsed>=1 then
            elapsed=0
            if current==view and day()~=view.day then view.refresh() end
        end
    end
end
return M
