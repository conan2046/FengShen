-- 藏宝阁在来源页上方打开，首页、主城和符文召唤共用商品及原交易账本。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local shop=require("hero_coupon_shop")
local C=shop.cfg
local Geo=require("gameui_layout")
local D=require("hero_dialog")
local page=require("hero_fullscreen")
local day=require("hero_gear_battle").day
local put,word=D.put,D.word
local Blue=require("hero_scroll_skin")
local M={}
local current

function M.active() return current~=nil end
function M.close()
    if not current then return end
    current.opt.root.heroShopRaised=nil
    current.layer:Destroy()
    current=nil
end

local function balance(currency)
    return tonumber(GD.main.heroResources.items[tostring(currency)] or 0)
end

local function buy(view,row,title)
    if view~=current or view.modal then return end
    local opt,today=view.opt,day()
    if today~=view.day then view.refresh();opt.notify("已刷新今日商品");return end
    local price,left,item,grants=shop.quote(GD.main.heroResources,row.id,today)
    if left==0 then return end
    local currency=row.currency or C.id
    local gold=currency==shop.goldId
    local function pay(n)
        if view~=current then return end
        if day()~=today then view.refresh();opt.notify("已刷新今日商品");return end
        local req={id=row.id,price=shop.price(row.id,n),day=today,quantity=n}
        local function done(ok,res)
            if view~=current then return end
            if not ok then opt.notify(tostring(res):gsub("^.-:%d+: ",""),"warning");return end
            view.changed=true
            opt.refreshAuto()
            view.refresh()
            require("hero_reward_ui").enqueue(opt.root,true,res)
        end
        if currency==C.id and req.price>0 then require("hero_coupon_online").pay("couponShop",req,done);return end
        local seq=tonumber(GD.main.heroResources.sequence.couponShop or 0)+1
        done(GD.ChangeHeroResources("couponShop",seq,req))
    end
    if price==0 then pay(1);return end
    local owned=balance(currency)
    if owned<price then return require("hero_item_access_ui").show(currency,price) end
    local limit=shop.maxQuantity(row.id,owned,left,item.count)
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
    local p=Blue.floatingCard(mask,view.layer.props.width/3,view.layer.props.height/3,572,438,"coupon_quantity_card",
        gold and "确认购买" or "确认兑换","coupon_cancel",close,opt.bindPressFeedback)
    local pair=#grants==2
    local cx=pair and 400 or 345
    for i,grant in ipairs(grants) do
        D.reward(mask,p,grant,pair and 80+(i-1)*111 or 113,120,104)
    end
    word(p,pair and title.." · 每份" or title.." × "..item.count.." / 份",cx,94,pair and 280 or 330,45,26,D.ink)
    word(p,(gold and "持有金锭 " or "持有广告券 ")..owned,cx,145,300,40,22,"#38623b")
    require("hero_item_access_ui").hit(p,currency,cx,145,300,42,price)
    local single=limit==1
    local y=230
    local minusX,plusX=104,353
    local detail=require("hero_detail_ui")
    local setQuantity,minus,plus
    if single then
        setQuantity=detail.quantity(p,286,y,190,50,26,false,"coupon_quantity_value","js_bg_02")
    else
        setQuantity,minus,plus=detail.stepper(p,minusX,plusX,y,26,"coupon_quantity_value")
    end
    local total=put(p,D.label("",23,nil,nil,"coupon_total"),286,301,510,46)
    local count
    local function set(n)
        count=math.min(limit,math.max(1,n))
        setQuantity(single and (gold and "购买 1 份" or "兑换 1 份") or count)
        local gain=pair and ("共 "..count.." 份") or ("共得 "..(item.count*count).." 个")
        total:SetText(gain.."，整单消耗 "..shop.price(row.id,count)..(gold and " 金锭" or " 张广告券"))
    end
    local function button(id,text,x,y,small,fn)
        local b=D.button(p,"coupon_"..id,text,x,y,id=="return",fn,small)
        opt.bindPressFeedback(b)
    end
    if limit>1 then
        for i,kind in ipairs({"minus","plus"}) do
            local b=put(p,UI.Panel{id="coupon_"..kind,onClick=function()set(count+(i==1 and -1 or 1))end},
                i==1 and minusX or plusX,y,122,50)
            opt.bindPressFeedback(b,i==1 and minus or plus)
        end
        button("max","最大",490,230,true,function()set(limit)end)
    end
    set(1)
    button("return","取消",176,369,false,close)
    button("confirm",gold and "购买" or "兑换",396,369,false,function()if close() then pay(count) end end)
end

local giftNames={[1]="灵宠养成",[2]="灵晶金钥",[3]="神通寻访",[6]="丹炉祈珍"}
local function card(view,line,x,row)
    local price,_,item,grants=shop.quote(GD.main.heroResources,row.id,view.day)
    local center=view.stride/2-4
    local p=Blue.art(line,"qc_bg_02",x,170,view.stride-8,330)
    p:SetStyle{pointerEvents="box-none"}
    local free=price==0
    local group=giftNames[row.giftGroup]
    local describe=require("hero_reward_view").describe
    local title=group and group.."礼包" or describe(item.itemId).name
    local discounted=row.before and row.before>row.sourcePrice and not free
    local focused=row.id==view.focus
    Blue.art(p,focused and "jb_btn_02" or "js_bg_02",center,29,view.stride-24,40)
    put(p,D.label(title,27,focused and "#844118" or "#25466B"),center+(discounted and 11 or 0),29,196,45)
    for i,grant in ipairs(grants) do
        D.reward(view.layer,p,grant,center+(i-(#grants+1)/2)*106,119,#grants==1 and 116 or 98,
            nil,"shop_item_"..row.id..(i==1 and "" or "_"..i))
    end
    if discounted then
        local discount=string.format("%g折",10*row.sourcePrice/row.before)
        -- 原图自带左上斜边，文字沿飘带中线排版。
        local ribbon=put(p,UI.Panel{backgroundImage="atlas:hero_town:sd_ys_02",
            backgroundFit="contain",pointerEvents="none"},43.5,42,93,90)
        -- 文字按自然宽度排版。固定宽度的斜向裁切会覆盖滚动区的裁切边界。
        local axis=put(ribbon,UI.Panel{alignItems="center",justifyContent="center",
            pointerEvents="none"},29,28,76,32)
        local text=D.label(discount,23,D.white,"#8C321F")
        text:SetStyle{rotate=-45}
        axis:AddChild(text)
    end
    local use=row.use
    if group then
        use=describe(item.itemId).name
        if grants[2] then use=use.."、"..describe(grants[2].itemId).name end
    end
    word(p,use,center,201,208,31,21,"#496886")
    local detail=word(p,"",center,233,214,33,row.limit>=1000 and 19 or 21,"#346637")
    local button=put(p,UI.Panel{id="coupon_offer_"..row.id},center,286,192,57)
    -- 货币图标保留查来源热区，不能覆盖价格按钮中心的购买点击。
    local currency=row.currency or C.id
    local ix=64
    local icon=D.icon(button,currency,ix,57/2,48)
    local caption=put(button,D.label("",25),94,57/2,182,46)
    local source=require("hero_item_access_ui").hit(button,currency,ix,57/2,51,51,price)
    view.opt.bindPressFeedback(button)
    local function selectOffer() buy(view,row,title) end
    return function()
        local left=shop.left(GD.main.heroResources,row,view.day)
        local sold=left==0
        local enabled=not sold and view.remaining==0
        local prefix=free and "每日限领" or row.period==1 and "每日限购" or "每周限购"
        detail:SetText(left and (prefix.." "..left.."/"..row.limit) or "不限购")
        detail:SetStyle{fontColor=sold and "#93362a" or "#38623b"}
        button:SetStyle{disabled=not enabled}
        Blue.paint(button,false,not enabled,caption)
        button.props.onClick=enabled and selectOffer or nil
        icon:SetVisible(not free and not sold)
        source:SetVisible(not free and not sold)
        caption:SetStyle{left=(free or sold) and 0 or 75,width=(free or sold) and 288 or 213}
        caption:SetText(sold and (free and "已领取" or "售罄") or free and "免费领取" or tostring(price))
    end
end

local tabs={"常用材料","养成材料","秘境材料","限购礼包",[shop.goldTab]="金锭专区"}
local skin=require("hero_realm_skin")
local pitch=340

local function footer(view,host,width,bottom,extent)
    local x=width/2
    if extent<=1 then
        word(host,"每日限购 0 点刷新，周限购每周一 0 点刷新",x+17,bottom-47,width-176,42,20,"#496886")
        return
    end
    local list=view.list
    local more=put(host,UI.Panel{id="coupon_scroll_more"},x,bottom-48,286,84)
    local caption=word(more,"上滑查看更多",143,41,270,36,22,"#496886")
    local arrow=skin.ornament(more,143,14,26,12,function(path)
        path({1,9,13,1,25,9,23,12,13,5,3,12},0x5793B7)
    end)
    local atEnd=false
    function more:Update()
        local last=select(2,list:GetScroll())>=extent-1
        if last==atEnd then return end
        atEnd=last
        caption:SetText(last and "下滑返回顶部" or "上滑查看更多")
        arrow:SetStyle{rotate=last and 180 or 0,transformOrigin="center",top=(last and 62 or 8)*1.5}
    end
    more.props.onClick=function() list:SetScrollDirect(0,atEnd and 0 or extent) end
end

local function layout(view,onBack,sw,sh,area,selected)
    local layer,opt=view.layer,view.opt
    if view.list then
        view.offsets[view.tab]=select(2,view.list:GetScroll())
        require("hero_item_access_ui").closeDetail(layer)
        view.modal=nil
        layer:ClearChildren()
    end
    view.tab=selected or view.tab
    view.day=day()
    local st=GD.main.heroResources
    local rows=shop.shelf(st,view.tab)
    layer:SetStyle{width=sw,height=sh}
    page.mount(layer,"js_bg_01")
    local top=math.max(area.sysTopInset,area.menuBottomInset)/1.5
    local bottom=(sh-area.bottomInset)/1.5
    local width=sw/1.5
    view.stride=(width-24)/3
    local host=put(layer,UI.Panel{pointerEvents="box-none",zIndex=1},sw/3,sh/3,width,sh/1.5)
    page.title(host,"treasure",top)
    page.back(host,opt,"treasure_back",function()
        if current~=view then return end
        M.close()
        if onBack then onBack(view.changed) end
    end,bottom-46)
    local currency=view.tab==shop.goldTab and shop.goldId or C.id
    local wallet=D.wallet(host,currency,width-104,top+48,balance(currency),"treasure_balance")
    local tw=(width-24)/#tabs
    for i,name in ipairs(tabs) do
        local b=put(host,UI.Panel{id="coupon_tab_"..i,onClick=function()
            if view==current and not view.modal and view.tab~=i then layout(view,onBack,sw,sh,area,i) end
        end},12+(i-.5)*tw,top+119,tw,68)
        Blue.tab(b,tw/2,34,name,view.tab==i,false,tw-6,62)
        opt.bindPressFeedback(b)
    end
    local dots={}
    for _,tab in ipairs({1,4}) do
        dots[tab]=put(host,UI.Panel{id=tab==1 and "coupon_free_dot" or "coupon_gift_dot",
            backgroundImage=GD.cfg.assets.ui_red_dot,backgroundFit="contain",pointerEvents="none"},tab*tw-3,top+94,23,23)
    end
    view.remaining=shop.remaining(st)
    local y=top+164
    if view.remaining>0 then
        word(host,"再完成 "..view.remaining.." 条主线任务后可领取和兑换",width/2,y+24,704,47,23,"#21476D")
        y=y+48
    end
    local h=bottom-96-y
    local list=put(host,UI.ScrollView{id="coupon_list",scrollY=true,showScrollbar=false,
        scrollbarInteractive=false},width/2,y+h/2,width,h)
    opt.setupScroll(list)
    view.list=list
    local total,offset=0,view.offsets[view.tab] or 0
    local updates={}
    local function section(row)
        if view.tab~=4 then return end
        return giftNames[row.giftGroup] or "多件装"
    end
    local first,previous=1,nil
    while first<=#rows do
        local name=section(rows[first])
        if name~=previous then
            local height=first==1 and 85 or 105
            local header=UI.Panel{width=sw,height=height*1.5,flexShrink=0,pointerEvents="none"}
            list:AddChild(header)
            skin.titlePlate(header,name,width/2,height-38,222,27,50)
            total=total+height
            previous=name
        end
        local line=UI.Panel{width=sw,height=pitch*1.5,flexShrink=0,pointerEvents="box-none"}
        list:AddChild(line)
        local i=first
        while i<=math.min(first+2,#rows) and section(rows[i])==name do
            if rows[i].id==view.focus then offset=total*1.5 end
            updates[i]=card(view,line,12+(i-first+.5)*view.stride,rows[i])
            i=i+1
        end
        first=i
        total=total+pitch
    end
    view.focus=nil
    function view.refresh()
        if day()~=view.day then return layout(view,onBack,sw,sh,area) end
        if view.modal then view.modal:Destroy();view.modal=nil end
        wallet(balance(currency))
        for tab,dot in pairs(dots) do dot:SetVisible(shop.canClaim(GD.main.heroResources,view.day,tab)) end
        for _,refresh in ipairs(updates) do refresh() end
    end
    view.refresh()
    local extent=math.max(0,(total-h)*1.5)
    if offset>0 then list:SetScrollDirect(0,math.min(offset,extent)) end
    footer(view,host,width,bottom,extent)
end

function M.open(opt,onBack,itemId,aboveSource,gold)
    local row
    if gold then row=shop.goldForItem(itemId)
    elseif itemId then row=shop.forItem(GD.main.heroResources,itemId,day(),GD.main.bestLayer) end
    if itemId and not row then
        opt.notify("该材料暂未上架")
        return
    end
    M.close()
    -- 保留器灵、灵宝等 9800 层窗口，领奖、详情和获取途径继续盖在商店之上。
    opt.root.heroShopRaised=aboveSource
    local layer=UI.Panel{id="treasure_shop",position="absolute",left=0,top=0,
        backgroundColor="#DDEEFF",zIndex=aboveSource and 11000 or 170,onClick=function()end}
    opt.root:AddChild(layer)
    local view={layer=layer,opt=opt,tab=row and row.tab or 1,focus=row and row.id,offsets={}}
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
