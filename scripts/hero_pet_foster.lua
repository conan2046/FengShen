-- 升星、洗练和返还弹窗共用详情会话，切换时重新读取持有实例。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local G=require("hero_pet_growth")
local D=require("hero_dialog")
local F=require("hero_fullscreen")
local Skin=require("hero_scroll_skin")
local detail=require("hero_pet_detail")
local P=detail.parts
local tile,area,im,button=P.tile,P.area,P.im,P.button
local txt,plate,glyph=F.text,F.plate,F.glyph
local ink,jade,brown,red="#402E23","#235A50","#815739","#A43B25"
local M={}
local function petIcon(p,v,x,y)
    local s=v.s
    local palette=require("hero_reward_view").petPalette(s)
    plate(p,x,y,88,88,palette.fill,palette.edge)
    im(p,s.art,x,y,80,80)
    detail.seatMark(p,v,x-44,y-44,true)
end
local function cancel(p,x,y,w,fn)
    Skin.actionFace(p,x,y,w,60,true)
    txt(p,"取 消",x,y,w,48,25,"#FFFFFF"):SetStyle{textStroke={width=2,color="#315575"}}
    area(p,"pet_cancel",x,y,w,64,fn)
end
function M.refund(c,reset)
    local v=c.v
    if v.pending then return c:notice("请先处理洗练结果") end
    if reset and v.level==1 and v.awake==0 then return c:notice("灵宠已是初始状态") end
    if not reset and v.slot then return c:notice("请先将灵宠替换下阵") end
    local rows,id,n=G.refund(v,reset,GD.main.heroResources)
    local verb=reset and "重置" or "放逐"
    local h=(reset and 448 or 380)+math.max(0,#rows-1)*46
    local p,close=c:popup(verb,h)
    txt(p,verb.."「"..v.s.name.."」将返还",285,121,485,44,25,ink)
    for i,r in ipairs(rows) do
        local y=174+(i-1)*46
        D.icon(p,r[1],169,y,43)
        txt(p,("×%d（%g%%）"):format(r[2],r[3]/100),326,y,275,42,24,jade)
    end
    if reset then
        txt(p,"等级和觉醒阶数将恢复至初始状态，星级保留。",285,h-210,540,40,21,brown)
        txt(p,"确定重置这只灵宠？",285,h-172,500,40,23,ink)
        P.price(p,id,n,408,h-126)
    else
        txt(p,"放逐后无法找回，确定放逐这只灵宠？",285,h-140,525,42,22,red)
    end
    cancel(p,158,h-68,179,close)
    button(p,"pet_accept","确 定",410,h-68,179,function()
        if reset and n>0 and P.balance(id)<n then return require("hero_item_access_ui").show(id,n) end
        if c:submit{action=reset and "reset" or "release"} then c:notice("灵宠已"..verb.."，材料已返还") end
    end,false,true)
end
local function power()
    local state=require("hero_resource_save").read(GD.main)
    return require("hero_power").calculate(require("hero_gear").panel(state,nil,nil,nil,GD.main.pets))
end
local function success(c,old,change,start)
    local v=c.v
    local p,close=c:popup("升星成功",735)
    local after=power()
    im(p,v.s.art,285,182,v.s.w,v.s.h)
    Skin.art(p,"qc_bg_02",285,306,366,49)
    txt(p,"战力  "..after,222,306,226,42,22,ink)
    txt(p,("%+d"):format(after-start),395,306,136,40,23,jade)
    local stars=require("hero_pet_detail").stars
    if old.star==0 then txt(p,"未升星",194,370,128,50,23,brown)
    else stars(p,194,370,old.star,22) end
    txt(p,"->",285,370,51,42,27,brown)
    stars(p,376,370,v.star,22)
    Skin.art(p,"qc_bg_02",285,471,454,139)
    for j,k in ipairs({1,3,2}) do
        local y=429+(j-1)*42
        txt(p,({"攻击","生命","防御"})[j],132,y,91,36,21,ink)
        txt(p,("+%g%%"):format(old.bonus[k]/100),240,y,128,36,21,brown)
        txt(p,"->",318,y,52,36,21,brown)
        txt(p,("+%g%%"):format(v.bonus[k]/100),413,y,135,36,22,jade)
    end
    for i=1,4 do
        local x=285+(i-2.5)*117
        if change[i] then plate(p,x,617,112,79,"#FFCF6A","#AC6127") end
        tile(p,v,i,x,617,101,66)
        if change[i] then txt(p,"提升",x,567,110,30,18,jade) end
    end
    txt(p,"点击空白处返回",285,693,260,42,20,"#FFFFFF"):SetStyle{textStroke={width=3,color="#315575"}}
    p.props.onClick=close
end
local function material(c,list)
    if #list==0 then return require("hero_item_access_ui").show(c.v.s.item,1,{amount=0,description="升星需要未上阵、可作为材料的同名灵宠。"}) end
    local p,close=c:popup("选择升星材料",584)
    local h=math.max(435,#list*106)
    local scroll=D.put(p,UI.ScrollView{scrollY=true,showScrollbar=false},285,324,510,436)
    c.ctx.opt.setupScroll(scroll)
    local body=UI.Panel{width=765,height=h*1.5,flexShrink=0}
    scroll:AddChild(body)
    for j,u in ipairs(list) do
        local y=53+(j-1)*106
        Skin.art(body,"qc_bg_02",255,y,490,97)
        petIcon(body,u,76,y)
        txt(body,("%s  %d级  %d星  觉醒%d阶"):format(u.s.name,u.level,u.star,u.awake),309,y-17,356,36,20,ink)
        txt(body,"天赋 "..#u.ids.." 项",309,y+18,320,36,19,jade)
        area(body,"material_"..u.uid,255,y,490,97,function() c.material=u;c.auto=false;c:draw() end)
    end
end
local function strip(p,u,y)
    Skin.art(p,"qc_bg_02",223,y,404,182)
    petIcon(p,u,76,y-9)
    txt(p,u.level.."级",76,y+53,100,32,18,brown)
    for i=1,8 do tile(p,u,i,161+(i-1)%4*73,y-39+((i-1)//4)*78,69,67) end
end
local function star(c,p)
    local v=c.v
    local list=G.materials(c.ctx.view,v)
    if c.auto then c.material=list[1] end
    local u=c.material
    strip(p,v,519)
    if u then
        strip(p,u,744)
        txt(p,"角色加成",520,463,147,42,23,ink)
        local gain=math.min(v.cap-v.star,1+u.star)
        for j,k in ipairs({1,3,2}) do
            txt(p,({"攻击","生命","防御"})[j]..(" +%g%%"):format(v.s.growth[k][7]*gain/100),519,471+j*40,159,39,20,jade)
        end
        txt(p,"天赋提升 ×"..gain,519,635,169,42,20,brown)
    else
        Skin.art(p,"qc_bg_02",223,744,404,182)
        D.symbol(p,"slotPlus",223,714,38)
        txt(p,"放入同名灵宠，获得或提升天赋",223,791,390,38,20,brown)
    end
    txt(p,"升",223,631,85,40,26,brown)
    area(p,"detail_material",223,744,404,183,function()material(c,list)end)
    plate(p,462,713,27,27,"#F6EAD3","#916842")
    if c.auto then glyph(p,45,462,713,29) end
    txt(p,"自动放入",534,713,118,41,21,ink)
    area(p,"detail_auto",517,713,161,61,function()
        c.auto=not c.auto;c.material=nil;c:draw()
    end)
    button(p,"detail_star","升 星",517,796,155,function()
        if not u then return material(c,list) end
        local function go()
            local start=power()
            local result=c:submit{action="star",material=u.uid,confirm=true}
            if result then success(c,v,result.changed,start) end
        end
        if u.awake>0 or v.star+1+u.star>v.cap or u.star>0 or u.level>1 then
            local panel,close=c:popup("确认升星",330)
            txt(panel,("将消耗 %d 级、%d 星、觉醒 %d 阶的%s"):format(u.level,u.star,u.awake,u.s.name),285,127,525,40,22,ink)
            txt(panel,"材料无法找回，超出上限的星级不保留。",285,178,515,37,21,red)
            cancel(panel,155,258,173,close)
            button(panel,"star_confirm","确 定",415,258,173,go,false,true)
        else go() end
    end,not u,true)
end
local function result(c)
    local v=c.v
    local p,close=c:popup("洗练结果",656)
    for j,ids in ipairs({v.ids,v.pending}) do
        local y=99+(j-1)*205
        txt(p,j==1 and "原有天赋" or "洗练后",285,y,235,36,21,brown)
        for i=1,8 do tile(p,v,i,285+((i-1)%4-1.5)*121,y+60+((i-1)//4)*77,110,68,ids) end
    end
    txt(p,"取消将保留原天赋，消耗的材料不退还",285,525,532,40,20,brown)
    cancel(p,155,587,175,function() c:submit{action="discard"} end)
    button(p,"detail_keep","保 留",415,587,175,function() c:submit{action="keep"} end,false,true)
end
local function wash(c,p)
    local v=c.v
    Skin.art(p,"qc_bg_02",222,633,406,429)
    txt(p,"重抽未锁定的天赋，天赋等级不变。",222,465,398,37,21,ink)
    txt(p,"洗练后可选择保留或取消。",222,505,388,37,20,brown)
    local count,total=0,0
    for i=1,8 do if G.visible(v,i) then total=total+1;if c.locks[i] then count=count+1 end end end
    for i=1,8 do
        if G.visible(v,i) then
            local x,y=222+((i-1)%4-1.5)*97,(total>4 and 592 or 656)+((i-1)//4)*144
            tile(p,v,i,x,y,90,69)
            Skin.actionFace(p,x,y+62,81,38,c.locks[i])
            txt(p,c.locks[i] and "解锁" or "锁定",x,y+62,84,34,19,c.locks[i] and "#FFF8DD" or brown)
            area(p,"detail_lock_"..i,x,y+61,93,52,function()
                if c.locks[i] then c.locks[i]=nil
                elseif count>=total-1 then return c:notice("请至少保留一个未锁天赋")
                else c.locks[i]=true end
                c:draw()
            end)
        end
    end
    txt(p,"已锁定 "..count.." 项",516,627,162,37,21,brown)
    local cost=G.cfg.wash[count+1].cost
    P.price(p,cost[1],cost[2],518,717)
    button(p,"detail_wash",v.pending and "查 看" or "洗 练",516,784,158,function()
        if v.pending then return result(c) end
        if P.balance(cost[1])<cost[2] then return require("hero_item_access_ui").show(cost[1],cost[2]) end
        c:submit{action="wash",locks=c.locks}
    end,false,true)
    if v.pending then result(c) end
end
function M.page(c,p)
    if c.tab==2 then star(c,p) else wash(c,p) end
end
return M
