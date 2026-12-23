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

local function buy(view,row,price,first,item)
    local opt=view.opt
    local function pay()
        if view~=current then return end
        if day()~=view.day then view.refresh();opt.notify("已刷新今日商品");return end
        local seq=tonumber(GD.main.heroResources.sequence.couponShop or 0)+1
        local ok,res=GD.ChangeHeroResources("couponShop",seq,{id=row.id,price=price,day=view.day,first=first})
        if not ok then opt.notify(tostring(res):gsub("^.-:%d+: ",""),"warning");return end
        view.changed=true
        opt.refreshAuto()
        view.refresh()
        require("hero_reward_ui").enqueue(opt.root,true,res)
    end
    if price==0 then pay();return end
    local balance=tonumber(GD.main.heroResources.items[tostring(C.id)] or 0)
    if balance<price then opt.notify("广告券不足，还差 "..(price-balance).." 张");return end
    opt.confirm("确认兑换","消耗 "..price.." 张广告券兑换 "..item.count.." 金锭？","兑换",pay)
end

local function card(view,line,x,row)
    local st=GD.main.heroResources
    local price,left,first,grants=shop.quote(st,row.id,view.day)
    local item=grants[1]
    local amount=first and item.count//2 or item.count
    local center=view.stride/2-4
    local p=page.plate(line,x,155,view.stride-8,302,"#FFF7EA","#9C805F")
    p:SetStyle{pointerEvents="box-none"}
    local free=row.id==shop.freeId
    local title=require("hero_resources").item(item.itemId).nameCN
    put(p,D.label(title,27),center,28,216,45)
    D.reward(view.layer,p,{itemId=item.itemId,count=amount},center,114,116,nil,"shop_item_"..row.id)
    local detail=free and ("每日限领 "..left.."/"..row.daily)
        or (first and "首兑加赠 "..amount.." 金锭" or "已享首兑加赠")
    word(p,detail,center,197,218,41,21,"#38623b")
    local enabled=left~=0 and view.remaining==0
    local button=put(p,UI.Panel{id="coupon_offer_"..row.id,borderRadius=19,
        borderWidth=3,borderColor="#693217",backgroundColor=enabled and (free and "#aae17e" or "#ffbc52") or "#c6b69d",
        onClick=enabled and function()buy(view,row,price,first,item)end or nil},center,257,192,57)
    if free then
        put(button,D.label(left==0 and "已领取" or "免费领取",25),94,26,182,46)
    else
        D.icon(button,C.id,64,26,47)
        put(button,D.label(tostring(price),26),122,26,78,48)
    end
    if enabled then view.opt.bindPressFeedback(button) end
end

local function layout(view,onBack,sw,sh,area)
    local layer,opt=view.layer,view.opt
    local offset=0
    if view.list then
        offset=select(2,view.list:GetScroll())
        layer:ClearChildren()
    end
    layer:SetStyle{width=sw,height=sh}
    page.mountMist(layer)
    local top=math.max(area.sysTopInset,area.menuBottomInset)/1.5
    local bottom=(sh-area.bottomInset)/1.5
    local width=sw/1.5
    view.stride=(width-24)/3
    local host=put(layer,UI.Panel{pointerEvents="box-none"},sw/3,sh/3,width,sh/1.5)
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
    function view.refresh()
        view.day=day()
        local balance=tonumber(GD.main.heroResources.items[tostring(C.id)] or 0)
        wallet:SetText("广告券  "..GD.fmtNum(balance))
        for _,line in ipairs(lines) do line:ClearChildren() end
        for i,row in ipairs(shop.goods) do
            card(view,lines[(i-1)//3+1],12+((i-1)%3+0.5)*view.stride,row)
        end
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
