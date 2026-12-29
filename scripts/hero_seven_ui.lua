-- 七日目标、神器降临和遗物奇遇共用卷轴及领奖流程。
local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local Seven=require("hero_seven")
local diamond=require("hero_auto_fx").diamond
local put,word=D.put,D.word
local ink,pale,green,muted="#692D19","#FFF4CC","#1D6937","#825538"
local M={}

local function art(p,key,x,y,w,h,slice,scale)
    local b=put(p,UI.Panel{pointerEvents="none",backgroundImage="atlas:hero_seven:kfkh_"..key,
        backgroundFit=slice and "sliced" or "fill",backgroundSlice=slice},x,y,w,h)
    if slice then b.atlasSliceScale=scale or 1.5 end
end
local function action(p,id,x,y,w,h,label,enabled,fn)
    local b=put(p,S.action(id,label,w,h,not enabled,fn,w>150 and 27 or 23),x,y,w,h)
    if not enabled then b:SetStyle{opacity=.65} end
    return b
end
local function rewards(root,p,items,x,y,size,gap)
    for j,item in ipairs(items) do D.reward(root,p,item,x+(j-1)*gap,y,size) end
end
local function confirm(c,row)
    local r=row.r
    local box,close=c.exchange()
    local list=c.event.grants(r)
    word(box,r.title,273,100,440,40,27,"#244E79")
    rewards(c.opt.root,box,list,273-(#list-1)*48.5,174,77,97)
    D.icon(box,Seven.coupon,108,263,42)
    require("hero_item_access_ui").hit(box,Seven.coupon,108,263,52,52,r.cost)
    word(box,"消耗 "..r.cost.." 张广告券    持有 "..c.v.coupons.." 张",301,262,367,42,23,"#244E79")
    action(box,"seven_cancel",162,337,169,66,"取消",false,close):SetStyle{opacity=1}
    action(box,"seven_buy",384,337,169,66,"确认兑换",true,function()
        if close() then c.take({kind=c.event.prefix.."Exchange",id=r.id,cost=r.cost,bought=row.count}) end
    end)
end
local function header(c)
    local p,v=c.p,c.v
    local function title(y,col,edge,width)
        local t=D.label(c.event.name,(c.arrival or c.encounter) and 64 or 70,col)
        t:SetStyle{textStroke={width=width,color=edge}}
        put(p,t,234,y,340,100)
    end
    title(170,"#82331C","#82331C",7)
    title(164,"#FFF5BE","#F3761C",4)
    word(p,c.encounter and "完成每日任务，领取开宝锤" or "逐日解锁  ·  奖励永久可领",231,234,317,36,22,"#FFE8A0","#9E3B1C")
    D.icon(p,c.encounter and 157 or c.event.cfg.point,114,287,34)
    word(p,c.encounter and "累计寻宝  "..v.points.." 次" or "当前积分   "..v.points,238,286,215,38,
        c.encounter and v.points>=10000 and 19 or 24,"#FFECAF")
    local chest=put(p,UI.Panel{id="seven_chest",onClick=function()
        if c.encounter then
            if c.active() then require("hero_item_access_ui").go("seek") end
        else c.jump(2) end
    end},531,212,180,190)
    art(chest,"ys_04",92,79,143,143)
    local labels
    if c.encounter then
        put(chest,require("hero_relic_ui").portrait(80010,222),90,82,148,148)
        word(chest,"前往寻宝  >",92,170,180,36,24,"#FFFAD7","#AD3F18")
        labels={"每日任务","累计寻宝","奇遇礼包"}
    elseif c.arrival then
        put(chest,UI.Panel{pointerEvents="none",backgroundImage="atlas:duobao:banner",backgroundFit="contain"},90,87,150,151)
        word(chest,"万灵幡",90,183,180,36,25,"#FFFAD7","#AD3F18")
        labels={"神器任务","积分奖励","神器礼包"}
    else
        local last=Seven.cfg.rows[48]
        D.icon(chest,Seven.grants(last)[1].itemId,92,78,117)
        word(chest,last.goal.."积分大奖",90,165,180,36,23,"#FFFAD7","#AD3F18")
        labels={"目标任务","积分奖励","七日礼包"}
    end
    for i,name in ipairs(labels) do
        local active=i==c.tab
        local b=put(p,UI.Panel{id="seven_tab_"..i,onClick=function()c.jump(i)end},128+125*(i-1),403,116,56)
        art(b,active and "btn_05" or "btn_04",58,28,116,56)
        word(b,name,58,27,108,35,22,active and "#803713" or pale,not active and "#8D4230" or nil)
        if v.tabs[i] then diamond(b,107,8) end
    end
    if c.tab==3 then
        D.wallet(p,Seven.coupon,554,403,v.coupons,"seven_balance")
    else
        local taken,total=v.claimed,#v.rows
        if c.arrival or c.encounter then taken,total=v.taken[c.tab],v.totals[c.tab] end
        word(p,"已领 "..taken.." / "..total,553,403,166,36,22,ink)
    end
end

local function days(c)
    art(c.p,"bg_01",106,750.5,89,613,{19,17,16,18})
    for i=1,7 do
        local locked=i>c.v.days
        local b=put(c.p,UI.Panel{id="seven_day_"..i,onClick=function()
            if locked then
                if c.active() then c.opt.notify("第"..i.."天开放","info") end
            else c.jump(c.tab,i) end
        end},106,490+(i-1)*87,79,79)
        art(b,locked and "btn_03" or i==c.day and "btn_02" or "btn_01",39.5,39.5,79,79)
        if locked then
            art(b,"ys_03",39.5,30.5,25,26)
            word(b,"第"..i.."天",39.5,54.5,57,24,16,pale,"#715446")
        else
            art(b,string.format("nm_%02d",i+7),39.5,39.5,62,25)
            if c.v.red[c.tab][i] then diamond(b,65,12) end
        end
    end
end
local destinations={[4]="advance",[5]="battle",[10]="normal",[16]="summon",[27]="arena",
    [28]="rift",[31]="equipmentGems",[38]="pet",[42]="invasion",[45]="seek"}
local function receive(c,p,row,x,y)
    local r=row.r
    local paid=(r.cost or 0)>0
    if row.got then
        word(p,"已领取",x,y,139,42,23,muted)
    elseif not row.ready and not paid then
        local target=r.page or r.cond and destinations[r.cond[1]]
        -- 有可培养的灵宠时直达列表。品质目标或只缺数量时仍前往招募。
        if target=="pet" and (r.cond[4]>0 or r.cond[5]>0) and #c.v.roster>row.have then
            target="petTrain"
        end
        if target and c.encounter then
            put(p,S.action("seven_go_"..r.id,r.goal and "去寻宝" or "前往",140,55,true,function()
                if c.active() then require("hero_item_access_ui").go(target) end
            end,23),x,y,140,55)
        elseif target then
            D.link(p,"seven_go_"..r.id,"前往",x,y,122,58,24,function()
                if c.active() and c.day==r.day and c.tab==1 then require("hero_item_access_ui").go(target) end
            end)
        else
            word(p,r.goal and c.v.points.." / "..r.goal or "未达成",x,y,148,42,22,muted)
        end
    else
        if paid and c.encounter then
            D.icon(p,Seven.coupon,x-150,y,34)
            require("hero_item_access_ui").hit(p,Seven.coupon,x-130,y,90,50,r.cost)
            word(p,tostring(r.cost),x-106,y,52,32,21,row.ready and green or "#B73826")
        elseif paid then
            D.icon(p,Seven.coupon,x-28,y-23,29)
            require("hero_item_access_ui").hit(p,Seven.coupon,x,y-23,112,36,r.cost)
            word(p,tostring(r.cost),x+14,y-24,66,30,21,row.ready and green or "#B73826")
            y=y+15
        end
        local w=c.encounter and 140 or 122
        local b=action(p,"seven_get_"..r.id,x,y,w,c.encounter and 55 or 48,paid and "兑换" or r.cost and "免费领取" or "领取",row.ready,function()
            if not c.active() then return end
            if not row.ready then return require("hero_item_access_ui").coupon(r.cost) end
            if paid then confirm(c,row) else c.take({kind=c.event.prefix.."Claim",id=r.id}) end
        end)
        if row.ready and not (c.encounter and paid) then diamond(b,w-8,5) end
    end
end
local function score(c,rows)
    for i,row in ipairs(rows) do
        local r,y=row.r,494+(i-1)*106
        art(c.p,"ys_06",360,y-1.5,570,101,{39,15,15,15},1.13)
        word(c.p,"累计获得 "..r.goal.." 积分",257,y-36,320,30,21,ink,nil,"left")
        local item=c.event.grants(r)[1]
        D.reward(c.opt.root,c.p,item,128,y+14,57)
        word(c.p,require("hero_reward_view").describe(item.itemId).name,316,y+13,278,36,22,ink,nil,"left")
        receive(c,c.p,row,557,y+14)
    end
    local hint=c.arrival and "领取不扣积分，集齐100片可合成1枚天魔晶刺" or "领取奖励不会消耗积分"
    word(c.p,hint,360,1100,565,36,21,ink)
end
local function rank(row) return row.got and 2 or row.ready and 0 or 1 end
local function list(c,rows,offset)
    days(c)
    local task=c.tab==1
    if task then table.sort(rows,function(a,b)
        if rank(a)==rank(b) then return a.r.id<b.r.id end
        return rank(a)<rank(b)
    end) end
    local step=task and 141 or 157
    local scroll=put(c.p,UI.ScrollView{id="seven_scroll",scrollY=true,showScrollbar=false},401,750.5,492,613)
    c.scroll=scroll
    c.opt.setupScroll(scroll)
    local body=UI.Panel{width=738,height=((#rows-1)*step+133)*1.5,flexShrink=0,pointerEvents="box-none"}
    scroll:AddChild(body)
    local count=0
    for i,row in ipairs(rows) do
        local r,y=row.r,66.5+(i-1)*step
        local title=r.title
        if not c.arrival and r.cond and r.cond[1]==10 then title="器灵秘境·普通模式通关第"..row.goal.."层" end
        if r.cond and r.cond[1]==31 then title="合成装备宝石"..row.goal.."次" end
        if r.cond and r.cond[1]==4 then title=title..require("hero_realm_config").titles[r.cond[2]].name end
        art(body,"ys_06",246,y,484,133)
        local wide=c.arrival and task
        word(body,title,wide and 173 or 202,y-47,wide and 302 or 360,36,22,ink,nil,"left")
        local progress=task and math.min(row.have,row.goal).."/"..row.goal or row.count.."/"..(r.limit or 1)
        word(body,progress,wide and 394 or 429,y-47,wide and 151 or 81,34,22,(row.ready or row.got) and green or ink,nil,"right")
        rewards(c.opt.root,body,c.event.grants(r),50,y+18,62,75)
        receive(c,body,row,409,y+18)
        if row.got then count=count+1 end
    end
    if offset then scroll:SetScrollDirect(0,offset) end
    if task then
        word(c.p,"第"..c.day.."天已领 "..count.." / "..#rows,230,1091,301,40,23,ink)
        action(c.p,"seven_all",521,1093,166,65,"一键领取",c.v.red[1][c.day],function()
            if not c.active() then return end
            if not c.v.red[1][c.day] then c.opt.notify("暂无可领取任务","info");return end
            c.take({kind=c.event.prefix.."All",index=c.day})
        end)
    else
        local hint=c.arrival and "按所示次数限购，兑换需消耗广告券" or "每份礼包限领一次，兑换需消耗广告券"
        word(c.p,hint,360,1091,533,40,23,ink)
    end
end

-- 随机残片只展示通用拼片。结算回执显示实际抽中的灵宝。
local function fragment(p,x,y,n)
    local art=require("hero_relic_ui").fragment
    local b=put(p,UI.Panel{borderColor="#FFBD2B",borderWidth=4,borderRadius=10,
        backgroundColor="#8B5D14",onClick=function()
            require("hero_item_access_ui").show({name="随机灵宝残片",hideCount=true,
                description="从当前已开放的天品灵宝中随机选取一件，获得其残片 ×"..n.."。已达五星时转为天品精华。",
                base="#FBD097",border="#D38A42",drawIcon=art,routes={{page="seek",name="灵宝寻宝",action="前往寻宝"}}})
        end},x,y,66,66)
    art(b,30,28,44)
    word(b,tostring(n),29,52,57,25,20,"#FFFFFF","#27150B","right")
    word(p,"随机残片",x+92,y,108,32,20,ink)
end

local function encounterList(c,rows,offset)
    local tab=c.tab
    local step=({154,138,140})[tab]
    local height=step-(tab==1 and 11 or 9)
    local scroll=put(c.p,UI.ScrollView{id="seven_scroll",scrollY=true,showScrollbar=false},360,749,580,610)
    c.opt.setupScroll(scroll)
    c.scroll=scroll
    local body=UI.Panel{width=870,height=((#rows-1)*step+height+4)*1.5,flexShrink=0,pointerEvents="box-none"}
    scroll:AddChild(body)
    for i,row in ipairs(rows) do
        local r,top=row.r,2+(i-1)*step
        local cy=top+height/2
        art(body,"ys_06",290,cy,574,height,{40,20,18,20})
        word(body,r.title or "累计寻宝 "..r.goal.." 次",220,top+19,390,36,22,ink,nil,"left")
        local text
        if tab==3 then
            text=(r.cost==0 and "今日限领 " or "今日限兑 ")..row.count.." / "..r.limit
        else
            text=math.min(row.have,row.goal).." / "..row.goal
        end
        word(body,text,459,top+19,185,36,21,tab~=3 and (row.got or row.ready) and green or ink,nil,"right")
        local y=cy+18
        for j,g in ipairs(c.event.grants(r)) do
            local x=60+(j-1)*(tab==1 and 191 or 84)
            if g.itemId==r.replace then
                fragment(body,x,y,g.count)
            else
                D.reward(c.opt.root,body,g,x,y,tab==1 and 72 or 66)
                if tab==1 then
                    word(body,require("hero_reward_view").describe(g.itemId).name,x+102,y,114,34,20,ink,nil,"left")
                end
            end
        end
        receive(c,body,row,481,y)
    end
    if offset then scroll:SetScrollDirect(0,offset) end
    if tab==3 then
        word(c.p,"每日零点重置领取和兑换次数",360,1092,536,40,22,ink)
    else
        word(c.p,tab==1 and "每日零点刷新" or "累计次数永久保留",219,1092,294,40,22,ink)
        action(c.p,"seven_all",532,1092,178,70,"一键领取",c.v.tabs[tab],function()
            if not c.active() then return end
            if not c.v.tabs[tab] then c.opt.notify("暂无可领取奖励","info");return end
            c.take({kind="encounterAll",index=tab})
        end)
    end
end
local function same(a,b)
    if a.points~=b.points or a.coupons~=b.coupons or a.days~=b.days or a.claimed~=b.claimed then return false end
    for i,r in ipairs(a.rows) do
        local v=b.rows[i]
        if v.count~=r.count or r.have~=v.have then return false end
    end
    return true
end
function M.open(p,opt,ready,exchange,submit,event)
    event=event or Seven
    local current
    local function draw(tab,day,offset,refresh)
        local v=event.view(GD.main.heroResources,GD.main.pets)
        if refresh and current and same(v,current.v) then return end
        if not day then
            for i=1,v.days do if v.red[1][i] then day=i;break end end
        end
        local c={event=event,arrival=event.prefix=="arrival",encounter=event.prefix=="encounter",
            p=p,opt=opt,v=v,day=day or v.days,tab=tab,exchange=exchange}
        current=c
        function c.active() return current==c and ready() end
        function c.jump(t,d) if c.active() then draw(t,d or c.day) end end
        function c.take(req)
            if not c.active() then return end
            local pos=c.scroll and select(2,c.scroll:GetScroll())
            if submit(req) then draw(tab,c.day,pos) end
        end
        p:ClearChildren()
        header(c)
        local rows={}
        for _,row in ipairs(v.rows) do
            if row.tab==tab and (not row.r.day or row.r.day==c.day) then rows[#rows+1]=row end
        end
        if c.encounter then encounterList(c,rows,offset)
        elseif tab==2 then score(c,rows) else list(c,rows,offset) end
    end
    draw(1)
    return function()
        if ready() then draw(current.tab,current.day,current.scroll and select(2,current.scroll:GetScroll()),true) end
    end
end
return M
