-- 洞府仓库。两页复用同一格子，合成编辑期间只在窗口内保存所选份数。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local Skin=require("hero_scroll_skin")
local Art=require("hero_art")
local View=require("hero_reward_view")
local Award=require("hero_reward_ui")
local Access=require("hero_item_access_ui")
local Bag=require("hero_warehouse")
local GD=require("gamedata")
local dot=require("hero_auto_fx").diamond
local M={}
local current
local showGrid,compose
local function state() return GD.main.heroResources end
local function balance(id) return tonumber(state().items[tostring(id)]) or 0 end
local function curtain(c,id,layer,alpha)
    local veil=UI.Panel{id=id,position="absolute",left=0,top=0,width=c.opt.sw,height=c.opt.sh,
        backgroundColor={3,3,7,alpha},zIndex=layer,onClick=function()end}
    c.opt.root:AddChild(veil)
    return veil
end

function M.active() return current~=nil end
function M.close()
    local c=current
    if not c then return end
    current=nil
    Access.close(c.opt.root)
    if c.dialog then c.dialog:Destroy() end
    c.veil:Destroy()
    c.onClose()
end

local function hideRecipe(c)
    if c.dialog then c.dialog:Destroy();c.dialog=nil end
end

local function inspect(c,id,need)
    local extra={}
    if Bag.recipe(id) and id~=c.product then
        extra[1]={name="仓库",action="前往合成",page="compose"}
    end
    Access.open(c.opt,id,function(route)
        if current~=c then return end
        if route.page=="compose" then
            hideRecipe(c)
            if not c.compose then showGrid(c,true) end
            compose(c,id)
        else
            M.close()
            c.opt.go(route)
        end
    end,extra,need)
end

-- 道具、配方和材料共用征战方形品质框，保留图标、数量和原有特效。
local function reward(root,host,row,x,y,size,click,id)
    local cell=D.reward(root,host,row,x,y,size,click,id)
    local style=Art.frame("helmet",require("hero_resources").item(row.itemId).quality)
    style.borderWidth,style.borderRadius,style.backgroundColor=0,0,{0,0,0,0}
    cell:SetStyle(style)
    return cell
end

local function material(c,p,row,index,minimum)
    local y=312+(index-1)*138
    local key="compose_"..row.id
    D.rect(p,300,y,544,127,{97,53,12,23},nil,9)
    reward(c.opt.root,p,{itemId=row.id,count=""},92,y,87,
        function() inspect(c,row.id,row.cost*math.max(1,row.n)) end,key.."_material")
    local amount,minus,plus,slider
    local setQuantity=require("hero_detail_ui").quantity(p,474,y-31,166,42,23)
    local function paint()
        if amount then amount:Destroy() end
        local cost=row.n*row.cost
        local s="拥有 "..GD.fmtNum(row.have).."/"..GD.fmtNum(cost)
        local color=require("hero_detail_ui").amountColor(cost,row.have)
        amount=D.word(p,s,270,y-31,238,35,25,color,nil,"left")
        setQuantity("数量 "..row.n)
        local detail=require("hero_detail_ui")
        detail.stepEnabled(minus,row.max>0 and row.n>minimum)
        detail.stepEnabled(plus,row.n<row.max)
    end
    local function choose(n)
        if row.max==0 then return end
        n=math.max(minimum,math.min(row.max,math.floor(n+.5)))
        if n~=row.n then row.n=n;paint() end
        if slider then slider:SetValue(n) end
    end
    local function button(v)
        local b=D.put(p,UI.Panel{id=key..(v<0 and "_minus" or "_plus"),
            onClick=function() choose(row.n+v) end},352+v*176,y+24,48,47)
        return require("hero_detail_ui").stepKey(b,24,23.5,v>0)
    end
    minus,plus=button(-1),button(1)
    if row.max>0 then
        slider=D.put(p,UI.Slider{id=key.."_slider",value=1,min=0,max=row.max,step=1,
            trackHeight=17,thumbSize=42,trackBgColor={105,64,43,255},
            trackFillColor={218,138,48,255},thumbColor={255,212,101,255},
            onChange=function(_,n) choose(n) end},352,y+24,278,48)
    else
        -- 原版材料不足时隐藏拖动柄，保留整条金色底条。
        D.rect(p,352,y+24,278,16,{237,184,57,255},{117,75,37,255},4)
    end
    paint()
end

compose=function(c,id)
    if current~=c or c.dialog then return end
    local rows=Bag.rows(state(),id)
    local sequence=tonumber(state().sequence.compose or 0)+1
    local owner=curtain(c,"warehouse_recipe",440,168)
    c.dialog,c.product=owner,id
    local function close()
        if c.dialog==owner then hideRecipe(c);c.product=nil end
    end
    local h=406+#rows*138
    local p=Skin.titledCard(owner,c.opt.sw/3,c.center,600,h,"compose_card","道具详情","compose_close",close,60)
    c.recipeCard=p
    local info=View.describe(id)
    reward(c.opt.root,p,{itemId=id,count=balance(id)},99,126,104,
        function() inspect(c,id) end,"compose_target")
    D.word(p,info.name,336,82,328,38,31,{142,55,28,255},nil,"left")
    local desc=D.put(p,UI.ScrollView{scrollY=true,showScrollbar=false},367,148,394,96)
    c.opt.setupScroll(desc)
    desc:AddChild(UI.Label{width=535,fontFamily="sans",fontSize=20,lineHeight=1.19,
        text=info.description,whiteSpace="normal",fontColor=D.ink,flexShrink=0,pointerEvents="none"})
    for _,cx in ipairs({126,474}) do D.rect(p,cx,220,176,1.5,{168,118,67,145}) end
    D.word(p,"合成材料",300,220,152,38,26)
    for i,row in ipairs(rows) do material(c,p,row,i,#rows>1 and 0 or 1) end
    local busy=false
    local submit=Skin.action("compose_ok","合成",177,66,false,function()
        if busy or current~=c or c.dialog~=owner then return end
        local amounts,total,available=Bag.selection(rows)
        if not available then inspect(c,rows[1].id,rows[1].cost);return end
        if total==0 then c.opt.notify("合成数量至少为 1");return end
        busy=true
        local ok,receipt=GD.ChangeHeroResources("compose",sequence,{id=id,amounts=amounts})
        if not ok then
            busy=false
            c.opt.notify(tostring(receipt):gsub("^.-:%d+: ",""),"warning")
            return
        end
        close()
        showGrid(c,true)
        c.refresh()
        if not receipt.duplicate then Award.enqueue(c.opt.root,true,receipt) end
    end)
    D.put(p,submit,300,h-69,177,66)
end

local function ancientGift(c)
    local F=require("hero_forge")
    local Q=require("hero_spirit")
    local stock=balance(F.rule.box)
    local owner=curtain(c,"ancient_gift",440,168)
    c.dialog=owner
    local function close() if c.dialog==owner then hideRecipe(c) end end
    local h=math.min(960,c.opt.sh/1.5-94)
    local p=Skin.titledCard(owner,c.opt.sw/3,c.center,624,h,"gift_card","太古自选匣","gift_close",close,60)
    c.recipeCard=p
    D.word(p,"选择 50 级器灵 · 词条随机     持有 "..stock.." 匣",312,102,560,45,24,D.ink)
    local scroll=D.put(p,UI.ScrollView{id="gift_list",scrollY=true,showScrollbar=false},312,h/2-26,556,h-320)
    c.opt.setupScroll(scroll)
    local body=UI.Panel{width=556*1.5,height=math.ceil(#F.pool/4)*138*1.5,flexShrink=0,pointerEvents="box-none"}
    scroll:AddChild(body)
    local id,n,box=nil,1,nil
    local function footer()
        if box then box:Destroy() end
        box=D.put(p,UI.Panel{},312,h-106,584,166)
        D.word(box,id and ("已选  "..Q.cfg.items[id].nameCN.."  × "..n) or "请点选一件器灵",292,22,554,42,25,D.ink)
        D.button(box,"gift_minus","减少",84,86,true,function()n=math.max(n-1,1);footer()end,true)
        D.button(box,"gift_plus","增加",224,86,true,function()n=math.min(stock,n+1);footer()end,true)
        D.button(box,"gift_max","全部",84,140,true,function()n=math.min(stock,Q.bagCapacity);footer()end,true)
        D.button(box,"gift_open","开匣",454,102,false,function()
            if not id then c.opt.notify("请先选择器灵");return end
            if c.dialog~=owner then return end
            local ok,receipt=require("hero_gear_battle").change{action="rift",op="ancientGift",item=id,count=n}
            if not ok then c.opt.notify(tostring(receipt):gsub("^.-:%d+: ",""));return end
            close();showGrid(c,false);c.refresh()
            if not receipt.duplicate then Award.enqueue(c.opt.root,true,receipt) end
        end)
    end
    local highlight
    for i,key in ipairs(F.pool) do
        local row=Q.cfg.items[key]
        local x,y=70+(i-1)%4*138,56+(i-1)//4*138
        local slot=Q.slots[row.slot]
        local cell=D.put(body,UI.Panel(Art.frame(slot,row.quality)),x,y,96,96)
        D.put(cell,UI.Panel{backgroundImage=Art.icon(slot,row.art),backgroundFit="contain",pointerEvents="none"},48,48,78,78)
        D.word(body,row.nameCN,x,y+66,136,34,math.min(20,122/utf8.len(row.nameCN)),D.ink)
        D.put(body,UI.Panel{id="gift_item_"..key,onClick=function()
            id=key
            if highlight then highlight:Destroy() end
            highlight=D.word(cell,"已选",48,77,90,32,21,"#FFFFFF","#236146")
            footer()
        end},x,y+11,134,132)
    end
    footer()
end

-- 仓库沿用原页签热区。图案和字色取自修仙背包的分类按钮。
local function tab(frame,id,name,x,y,selected,click)
    local button=D.put(frame,UI.Panel{id=id,onClick=click},x,y,122,50)
    Skin.art(button,selected and "js_btn_02" or "js_btn_03",61,25,122,50)
    D.word(button,name,61,25,105,37,28,selected and "#AE691D" or "#FFFFFF",not selected and "#247DAB" or nil)
end

showGrid=function(c,recipes)
    c.compose=recipes
    if c.panel then c.panel:Destroy() end
    -- 保持基准屏上下留白，标题、格子和页签不随高度缩放。
    local cardH=c.opt.sh/1.5-c.top-c.bottom-60
    local listH=cardH-64-45
    local listY=64+listH/2
    local frame=D.put(c.veil,UI.Panel{},c.opt.sw/3,c.top+(cardH+60)/2,649,cardH+60)
    local p=Skin.titledCard(frame,324.5,cardH/2,649,cardH,"warehouse_card","仓库","warehouse_close",M.close)
    c.panel=frame
    -- 以列表底板裁切滚动内容，原视口、五列坐标和可滚动距离不变。
    local inset=Skin.headerHeight+4-64
    local plate=Skin.art(p,"js_bg_02",324.5,listY+inset/2,587,listH-inset)
    plate:SetStyle{overflow="hidden",pointerEvents="box-none"}
    local rows=Bag.list(state(),recipes)
    local scroll=D.put(plate,UI.ScrollView{id="warehouse_list",scrollY=true,showScrollbar=false},
        587/2,listH/2-inset,587,listH)
    c.opt.setupScroll(scroll)
    local body=UI.Panel{width=880,height=math.max(listH,math.ceil(#rows/5)*115+14)*1.5,flexShrink=0,pointerEvents="box-none"}
    scroll:AddChild(body)
    if #rows==0 then D.word(p,"暂无道具",324.5,listY,520,50,27) end
    for i,item in ipairs(rows) do
        local icon=reward(c.opt.root,body,{itemId=item.id,count=item.count},
            64+(i-1)%5*115,64+(i-1)//5*115,102,function()
                if current~=c or c.dialog or frame~=c.panel then return end
                if recipes then compose(c,item.id)
                elseif item.id==462 then ancientGift(c)
                else inspect(c,item.id) end
            end,"warehouse_item_"..item.id)
        if item.red then dot(icon,96,6,"warehouse_ready_"..item.id) end
    end
    tab(frame,"warehouse_items","道具",397,cardH+22,not recipes,function()
        if c.compose then showGrid(c,false) end
    end)
    tab(frame,"warehouse_recipes","合成",534,cardH+22,recipes,function()
        if not c.compose then showGrid(c,true) end
    end)
    if Bag.red(state()) then dot(frame,590,cardH+1,"warehouse_recipes_red") end
end

function M.open(opt,onClose,refresh,offset,recipe)
    if current then return end
    local c={opt=setmetatable({},{__index=opt}),onClose=onClose,refresh=refresh}
    current=c
    c.veil=curtain(c,"warehouse_modal",420,171)
    local watch=require("gameui_layout").watchViewport(function(w,h,area)
        local top=math.max(area.sysTopInset,area.menuBottomInset)/1.5
        local bottom=area.bottomInset/1.5
        local center=(h/1.5+top-bottom)/2
        top,bottom=math.max(158.5,top+32),math.max(98.5,bottom)
        if c.top==top and c.bottom==bottom and c.center==center and c.opt.sw==w and c.opt.sh==h then return end
        c.top,c.bottom,c.center=top,bottom,center
        c.opt.sw,c.opt.sh=w,h
        c.veil:SetStyle{width=w,height=h}
        if c.dialog then
            c.dialog:SetStyle{width=w,height=h}
            local box=c.recipeCard
            box:SetStyle{left=(w-box.props.width)/2,top=center*1.5-box.props.height/2}
        end
        showGrid(c,c.compose or false)
    end,true)
    watch(true)
    if recipe and Bag.recipe(recipe) then showGrid(c,true);compose(c,recipe) end
    local elapsed=0
    function c.veil:Update(dt)
        if current~=c then return end
        elapsed=elapsed+dt
        watch(elapsed>=.5)
        if elapsed>=.5 then elapsed=0 end
    end
end
return M
