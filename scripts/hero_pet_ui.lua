-- 洞府灵宠主界面。界面按 720 像素布局，档案与选择草稿分离。
local UI=require("urhox-libs/UI")
local D=require("hero_dialog")
local page=require("hero_fullscreen")
local roster=require("hero_pet_roster")
local P=require("hero_companions")
local petPalette=require("hero_reward_view").petPalette
local entry=require("hero_recruit_entry")
local effects=require("hero_pet_recruit_fx")
local dot=require("hero_auto_fx").diamond
local iconBatch=require("ui_nav_atlas_batch")
local put,plate,text,glyph=D.put,page.plate,page.text,page.glyph
local white,ink,brown,jade="#FFF9E7","#3D3026","#725039","#2A695F"
local Skin=require("hero_scroll_skin")
local M={}
function M.leave(c)
    effects.stop(c)
    c.updatePurchase=nil
    c.adRequest,c.flash,c.upgrade=nil,nil,nil
end
local function tap(p,id,x,y,w,h,fn)
    return put(p,UI.Panel{id="pet_"..id,onClick=fn},x,y,w,h)
end
local function actor(p,s,x,y,width,dim)
    local w=math.min(s.w,width)
    return put(p,UI.Panel{backgroundImage=s.art,backgroundFit="contain",pointerEvents="none",
        imageTint=dim and {110,110,110,255} or nil},x,y,w,w*s.h/s.w)
end
local function circle(p,x,y,size,fill,edge)
    put(p,UI.Panel{backgroundColor=fill,borderWidth=edge and 2 or 0,borderColor=edge,
        borderRadius=size,pointerEvents="none"},x,y,size,size)
end
local function badge(p,x,y,name,main)
    Skin.art(p,main and "jb_btn_02" or "jb_btn_01",x,y,main and 122 or 113,37)
    text(p,name,x,y,107,34,20,main and "#864419" or white):SetStyle{textStroke=not main and {width=2,color="#31587B"} or nil}
end
local function section(p,y,title)
    put(p,UI.Panel{backgroundImage="atlas:hero_pets:qc_ys_18_1",backgroundFit="fill",pointerEvents="none"},360,y,205,39)
    text(p,title,360,y,192,36,23,white):SetStyle{textStroke={width=2,color="#325C81"}}
end
local function action(p,x,y,w,h,label,size,enabled)
    Skin.actionFace(p,x,y,w,h,not enabled,not enabled)
    Skin.actionLabel(p,label,x,y-1,w-8,h-4,size,not enabled,not enabled)
end
local function scroll(p,opt,id,x,y,w,h,len)
    local list=put(p,UI.ScrollView{id=id,showScrollbar=false,scrollY=true},x,y,w,h)
    opt.setupScroll(list)
    local body=UI.Panel{width=w*1.5,height=math.max(len,h)*1.5,flexShrink=0,pointerEvents="box-none"}
    list:AddChild(body)
    return body,list
end
-- 底板、同排立绘、角标依次绘制。可滚动区域只为可见行申请合批纹理。
local function petRow(p,list,width,y,count)
    if count<2 then return end
    return iconBatch.Attach(UI,p,width*1.5,114*1.5,{sheet="hero_pets",clip=list,top=(y-57)*1.5,
        pattern="^image/fengshen_ui/(pet_%w+)%.png$",id="pet_row_"..y})
end
local function cardBack(p,v,x,y)
    local palette=petPalette(v.s)
    plate(p,x,y,148,205,palette.fill,palette.edge)
    plate(p,x,y,139,196,nil,palette.line):SetStyle{borderWidth=1.5}
    circle(p,x,y-20,122,{255,248,236,138},"#FFFAF4")
    return palette.line
end
local function card(p,v,x,y,accent,batch,click)
    local s=v.s
    local icon=actor(p,s,x,y-19,math.min(119,(v.star>0 and 94 or 109)*s.w/s.h))
    if batch then batch:AddIcon(icon) end
    require("hero_pet_detail").seatMark(p,v,x-74,y-102)
    glyph(p,s.icon,v.slot and x+49 or x-50,v.slot and y-69 or y-77,27)
    if v.star>0 then
        require("hero_pet_detail").stars(p,x,y+39,v.star,19,"pet_stars_"..v.uid)
    else D.rect(p,x,y+45,112,1,accent) end
    text(p,s.name,x,y+62,136,29,21)
    text(p,v.level.."级",x,y+84,112,24,16,brown)
    return tap(p,"card_"..v.uid,x,y,148,205,click)
end
local function mini(p,v,x,y,chosen)
    local palette=petPalette(v.s)
    plate(p,x,y,88,88,palette.fill,palette.edge)
    local starred=v.star>0
    actor(p,v.s,x,y-(starred and 11 or 4),math.min(78,(starred and 59 or 72)*v.s.w/v.s.h))
    if starred then require("hero_pet_detail").stars(p,x-14,y+30,v.star,9) end
    text(p,v.level.."级",x+(starred and 25 or 19),y+30,49,26,starred and 14 or 16,white):SetStyle{textStroke={width=2,color=ink}}
    require("hero_pet_detail").seatMark(p,v,x-44,y-44,true)
    if chosen then
        D.selection(p,x,y,88)
        glyph(p,45,x+30,y-31,31)
    end
end

local slotX={360,119,601}
local function showSlot(figures,i,v,locked,hasPets)
    local x,y=slotX[i],i==1 and 452 or 402
    if v then
        local radius=i==1 and 96 or 66
        require("hero_realm_skin").ornament(figures,x,y,radius*2,22,function(_,_,vg)
            for _,scale in ipairs({1,.72}) do
                nvgBeginPath(vg)
                nvgEllipse(vg,radius,11,radius*scale,10*scale)
                nvgFillColor(vg,nvgRGBA(73,49,31,25))
                nvgFill(vg)
            end
        end)
        local w=math.min(v.s.w,i==1 and 236 or 182)
        actor(figures,v.s,x,y-w*v.s.h/v.s.w/2+(v.s.id=="falcon" and -12 or 3),w)
    else
        circle(figures,x,y-83,83,"#FFF7E9","#655C43")
        circle(figures,x,y-83,74,nil,"#AD9263")
        glyph(figures,locked and 35 or 36,x,y-83,60)
        if not locked and hasPets then dot(figures,x+30,y-112) end
    end
    badge(figures,x,y+32,roster.names[i],i==1)
    local name=v and v.s.name or locked and roster.unlock[i].."级开启" or "点击上阵"
    text(figures,name,x,y+71,181,40,i==1 and 25 or 21):SetStyle{textStroke={width=3,color="#FFF6DE"}}
    return y
end

local function choose(c,slot,pick,offset)
    if c.mask then c.mask:Destroy() end
    local view=c.view
    local old=view.slots[slot]
    local v=pick or old or view.all[1]
    local function dismiss()
        c.mask:Destroy()
        c.mask=nil
        c.figures[slot]:SetVisible(true)
    end
    c.figures[slot]:SetVisible(false)
    local overlay=put(c.root,UI.Panel{id="pet_dismiss",backgroundColor={31,41,45,186},onClick=dismiss},360,c.height/2,720,c.height)
    local extra=math.max(-60,c.bottom-1280)
    c.mask=overlay
    overlay.petPicked=pick~=nil
    showSlot(overlay,slot,v)
    -- 主战名称下沿约 543，面板从 554 开始。遮罩仍覆盖整个屏幕。
    local mask=put(overlay,UI.Panel{pointerEvents="box-none"},360,c.height/2+35,720,c.height)
    tap(mask,"chooser",360,814+extra/2,628,590+extra,function()end)
    Skin.art(mask,"hz_bg_01",360,814+extra/2,628,590+extra)
    -- 头像与两排格子共用中线，首排避开蓝色标题栏。列表下沿固定在确认按钮上方。
    local detailY=662
    mini(mask,v,119,detailY)
    require("hero_pet_detail").formationSkills(mask,v,c.opt.notify,detailY)
    text(mask,roster.focus(v.s).."    收集加成  三维 +"..("%g%%"):format(v.bonus[1]/100),360,detailY+84,568,30,21,jade)
    local top,bottom=detailY+108,1014+extra
    Skin.art(mask,"bb_bg_01",360,(top+bottom)/2,574,bottom-top)
    section(mask,top+25,"可选灵宠")
    local listTop,listHeight=top+44,bottom-top-54
    -- 标准屏保留两行完整头像，长屏沿用原行距。
    local rowHeight=math.min(110,math.max(95,math.floor(listHeight/2)))
    local body,list=scroll(mask,c.opt,"choices",360,listTop+listHeight/2,560,listHeight,math.ceil(#view.all/5)*rowHeight)
    for i,item in ipairs(view.all) do
        local x,y=66+107*((i-1)%5),rowHeight*(.5+(i-1)//5)
        mini(body,item,x,y,item==v)
        tap(body,"pick_"..item.uid,x,y,99,math.min(99,rowHeight),function()
            choose(c,slot,item,select(2,list:GetScroll()))
        end)
    end
    if offset then list:SetScrollDirect(0,offset) end
    action(mask,360,1059+extra,195,58,old==v and "已上阵" or old and "替换" or "上阵",24,old~=v)
    tap(mask,"confirm",360,1059+extra,195,66,function()
        if old==v or c.busy then return end
        c.busy=true
        local ok,why=c.assign(slot,v.uid)
        c.busy=false
        if not ok then c.opt.notify(why);return end
        dismiss()
        c.refresh()
    end)
    local bar=put(mask,UI.Panel{pointerEvents="box-none"},360,559,628,80)
    Skin.panelClose(bar,"pet_chooser_close",dismiss,c.opt.bindPressFeedback)
    text(mask,"点击空白处返回",360,c.bottom-115,270,40,21,white)
end

local function home(c)
    local p,view=c.root,c.view
    c.cards={}
    c.figures={}
    for i,x in ipairs(slotX) do
        local v=view.slots[i]
        local locked=not v and view.level<roster.unlock[i]
        local figures=put(p,UI.Panel{id="pet_figure_"..i,pointerEvents="none"},360,280,720,560)
        c.figures[i]=figures
        local y=showSlot(figures,i,v,locked,#view.active>0)
        tap(p,"slot_"..i,x,y-43,193,263,function()
            if locked then c.opt.notify("角色达到"..roster.unlock[i].."级开启")
            elseif #view.all==0 then M.openTab(c,2)
            else choose(c,i) end
        end)
    end
    Skin.art(p,"qc_bg_02",360,591,650,57)
    text(p,"收集加成",119,591,119,34,21)
    D.rect(p,188,591,1,26,"#83A8BF")
    for i,name in ipairs({"攻击","生命","防御"}) do
        local x=233+150*(i-1)
        text(p,name,x,591,59,33,19,brown)
        text(p,string.format("+%g%%",view.bonus),x+68,591,98,33,21,jade)
    end
    tap(p,"bonus",360,591,650,56,function()c.opt.notify("收集同种灵宠只计算一次，天赋需上阵后生效")end)
    local function block(list) return math.max(1,math.ceil(#list/4))*224+60 end
    local height=block(view.active)+block(view.extra)
    local visible=c.bottom-88-632
    local body,list=scroll(p,c.opt,"roster",360,632+visible/2,720,visible,height)
    local function group(rows,y,label,empty)
        section(body,y,label.."（"..#rows.."）")
        if #rows==0 then
            if rows==view.active and #view.all==0 then
                D.emptyLink(body,"pet_empty_recruit","暂无灵宠，可通过招募获得，",360,y+83,625,function()
                    if c.list==list then M.openTab(c,2) end
                end)
            else text(body,empty,360,y+83,625,46,20,brown) end
        end
        local accents,batch={}
        for i,v in ipairs(rows) do
            local col,cy=(i-1)%4,y+140+224*((i-1)//4)
            if col==0 then
                local count=math.min(4,#rows-i+1)
                for k=0,count-1 do accents[k]=cardBack(body,rows[i+k],108+168*k,cy) end
                batch=petRow(body,list,720,cy-19,count)
            end
            c.cards[v.uid]=card(body,v,108+168*col,cy,accents[col],batch,function()
                c.offset=select(2,list:GetScroll())
                require("hero_pet_detail").show(c,v)
            end)
        end
    end
    group(view.active,33,"已生效","暂无已生效的灵宠")
    group(view.extra,29+block(view.active),"未生效","同种灵宠只生效一只")
    list:SetScrollDirect(0,c.offset or 0)
    c.list=list
end

local function tabX(i) return page.tabX(i,3) end
local function syncDot(parent,node,x,y,id)
    if node and node.props.id==id then return node end
    if node then node:Destroy() end
    if id then return dot(parent,x,y,id) end
end
function M.syncDots(c)
    -- 详情遮罩下仍能看见卡片和页签。共享材料变动时一起刷新，不重建滚动列表。
    if c.cards then
        for uid,b in pairs(c.cards) do
            local v=c.view.index[uid]
            local id=v and (v.canStar and "pet_star_dot_"..uid or v.canLevel and "pet_level_dot_"..uid)
            b.dot=syncDot(b,b.dot,141,6.5,id)
        end
    end
    local function markTab(i,active)
        c.tabDots[i]=syncDot(c.root,c.tabDots[i],tabX(i)+55,c.bottom-68,active and "pet_tab_dot_"..i)
    end
    markTab(1,c.view.canStar or c.view.canLevel)
    markTab(3,c.view.canClaim)
end
local function jadeAmount(p,x,y,amount)
    D.icon(p,106,x-29,y,38)
    text(p,tostring(amount),x+25,y,70,38,22)
end
local function trade(c,req,tab)
    if c.busy or c.entry or c.adRequest then return end
    local cost=req.action=="buy" and P.items[req.id].price or req.action=="refresh" and P.cfg.pool.refresh
    if cost and c.view.jade<cost[2] then return require("hero_item_access_ui").show(cost[1],cost[2]) end
    c.busy=true
    local ok,why=c.trade(req)
    c.busy=false
    if ok and tab then c.tab=tab end
    if ok and req.action=="claim" then
        c.claimOrder=c.claimOrder or {}
        c.claimCount=(c.claimCount or 0)+1
        c.claimOrder[req.id]=c.claimCount
        c.bookOffset,c.upgrade=0,nil
    end
    c.flash=ok and (req.action=="refresh" or req.action=="video")
    c.reveal=ok and (req.action=="open" or c.flash)
    c.mask=nil
    if req.action=="buy" and c.updatePurchase then
        local main=require("gamedata").main
        c.view=roster.read(main.pets,main.heroResources)
        if not c.updatePurchase(c.view) then c.refresh() end
    else c.refresh() end
    if not ok then c.opt.notify(why) end
    return ok
end

local function watch(c,round)
    if c.adRequest or c.entry or c.busy then return end
    local info=P.refreshInfo(require("gamedata").main.heroResources)
    if info.left<=0 then c.opt.notify("今日视频刷新次数已用完");return end
    local req={action="video",day=info.day,round=round}
    c.adRequest=req
    require("gameui").gameShowAd(function(success)
        if c.adRequest~=req then return end
        c.adRequest=nil
        if not success then c.opt.notify("视频未完成，未扣刷新次数");return end
        req.videoCompleted=true
        if trade(c,req) then c.opt.notify("视频奖励已到账，已免费刷新灵宠","success") end
    end,"pet_refresh")
end

local function recruit(c)
    local p,view=c.root,c.view
    local record=view.record
    if not record then return end
    local round=tonumber(record.round)
    local info=P.refreshInfo(require("gamedata").main.heroResources)
    local heading=put(p,UI.Panel{id="pet_heading",pointerEvents="box-none"},90,48+c.top,180,96)
    require("hero_item_access_ui").bindShopReturn(heading,function()
        local main=require("gamedata").main
        c.view=roster.read(main.pets,main.heroResources)
        if not c.updatePurchase or not c.updatePurchase(c.view) then c.refresh() end
    end)
    page.title(heading,"pet")
    local cards,offers={},{}
    Skin.art(p,"qc_bg_02",137,147+c.top,203,43)
    D.icon(p,106,57,147+c.top,38)
    local balance=text(p,"",134,147+c.top,120,38,22)
    local function updateBalance(value)
        local s=tostring(value)
        local theme=require("urhox-libs/UI/Core/Theme")
        local size=22
        while size>12 and UI.MeasureTextWidth(s,theme.FontSize(size),theme.FontFace(nil,"bold"))>112*1.5 do
            size=size-1
        end
        balance:SetStyle{fontSize=size}
        balance:SetText(s)
    end
    updateBalance(view.jade)
    D.symbol(p,"slotPlus",215,147+c.top,34)
    tap(p,"jade",137,147+c.top,210,56,function()require("hero_item_access_ui").show(106)end)
    for i,r in ipairs(record.offers) do
        local s=P.items[tonumber(r.item)]
        local p=put(p,UI.Panel{id="pet_offer_"..i,pointerEvents="box-none"},140+220*(i-1),471,200,418)
        cards[i]=p
        local x=100
        local sold=tonumber(r.bought)==1
        local w=math.min(s.w,182,173*s.w/s.h)
        effects.mount(c,p,i,s.q,c.flash)
        local portrait=actor(p,s,x,208-w*s.h/s.w/2,w,sold)
        local palette=petPalette(s)
        Skin.art(p,"qc_bg_02",x,266,146,41)
        text(p,s.name,x,266,140,36,21,palette.ink)
        local owned=view.best[s.id]~=nil
        local status=text(p,owned and "已获得" or "未获得",x,318,135,40,19,owned and brown or "#A33826")
        tap(p,"candidate_"..i,x,174,200,335,function()
            c.opt.notify(s.name.." · "..roster.focus(s).." · 三维+"..(s.bonus//100).."%")
        end)
        local buy=put(p,UI.Panel{pointerEvents="box-none"},x,381,170,62)
        local function showPrice(bought)
            buy:ClearChildren()
            if bought then action(buy,85,31,160,56,"已招募",21,false)
            else
                Skin.actionFace(buy,85,31,160,56,false)
                jadeAmount(buy,85,31,s.price[2])
                tap(buy,"buy_"..i,85,31,170,62,function()
                    if not sold then trade(c,{action="buy",slot=i,id=s.item,round=round}) end
                end)
                require("hero_item_access_ui").hit(buy,106,56,31,42,48,s.price[2])
            end
        end
        showPrice(sold)
        offers[i]=function(nextView,offer)
            if not offer or tonumber(offer.item)~=s.item then return false end
            if not owned and nextView.best[s.id] then
                owned=true
                status:SetText("已获得")
                status:SetFontColor(brown)
            end
            if not sold and tonumber(offer.bought)==1 then
                sold=true
                portrait:SetStyle{imageTint={110,110,110,255}}
                showPrice(true)
            end
            return true
        end
    end
    -- 同轮购买保留三个展示节点及循环光柱，同种候选同步更新拥有状态。
    c.updatePurchase=function(nextView)
        local nextRecord=nextView.record
        if not nextRecord or tonumber(nextRecord.round)~=round then return false end
        for i,update in ipairs(offers) do
            if not update(nextView,nextRecord.offers[i]) then return false end
        end
        updateBalance(nextView.jade)
        M.syncDots(c)
        return true
    end
    c.flash=nil
    local wishY=823+(c.bottom-1280)*.5
    section(p,wishY-100,"心愿灵宠")
    Skin.art(p,"qc_bg_02",360,wishY,628,127)
    local wish=P.items[tonumber(record.wish)]
    local wishColor=wish and petPalette(wish)
    if wishColor then plate(p,133,wishY,83,83,wishColor.fill,wishColor.edge)
    else Skin.art(p,"js_bg_02",133,wishY,83,83) end
    if wish then actor(p,wish,133,wishY,math.min(74,72*wish.w/wish.h)) else D.symbol(p,"slotPlus",133,wishY,38) end
    text(p,wish and ("接下来 "..info.wishLeft.." 只神话灵宠中") or "点击选择心仪灵宠",366,wishY-22,368,43,23)
    text(p,wish and ("必出「"..wish.name.."」") or ("每 "..P.cfg.pool.limit.." 只神话灵宠必出心愿"),366,wishY+22,378,40,22,wish and "#AC3923" or brown)
    tap(p,"wish",294,wishY,464,105,function()
        if c.entry or c.adRequest then return end
        local overlay=tap(p,"wish_close",360,c.height/2,720,c.height,function()c.mask=nil;c.refresh()end)
        c.mask=overlay
        overlay:SetStyle{backgroundColor={24,28,27,161}}
        local mask=put(overlay,UI.Panel{pointerEvents="box-none"},360,(c.top+c.bottom)/2,720,1280)
        Skin.art(mask,"hz_bg_01",360,640,648,412)
        text(mask,"选择心愿",360,468,270,54,34,white):SetStyle{textStroke={width=3,color="#315575"}}
        local bar=put(mask,UI.Panel{pointerEvents="box-none"},360,474,648,80)
        Skin.panelClose(bar,"pet_wish_cancel",overlay.props.onClick,c.opt.bindPressFeedback)
        for i,s in ipairs(P.wishes) do
            local x,y=138+148*((i-1)%4),566+143*((i-1)//4)
            actor(mask,s,x,y,math.min(104,85*s.w/s.h))
            text(mask,s.name,x,y+60,136,32,19,s==wish and jade or ink)
            tap(mask,"wish_"..s.id,x,y+18,134,127,function()
                trade(c,{action="wish",id=s==wish and 0 or s.item})
            end)
        end
        text(mask,"再次点击已选灵宠可取消心愿",360,811,500,32,18,"#325C81")
    end)
    Skin.art(p,"phb_btn_01",596,wishY,44,44)
    tap(p,"wish_info",596,wishY,64,70,function()c.opt.notify("设置心愿后，最多出现 "..P.cfg.pool.limit.." 只神话灵宠必出心愿，命中后重新计数")end)
    local cost=P.cfg.pool.refresh
    local button=put(p,UI.Panel{id="pet_refresh_group",pointerEvents="box-none"},360,c.bottom-231,630,176)
    local left,right=161,469
    local empty=info.left<=0
    text(button,("今日免费 %d/%d"):format(info.left,P.cfg.pool.ads),left,22,265,40,21,empty and brown or jade)
    jadeAmount(button,right,22,cost[2])
    require("hero_item_access_ui").hit(button,106,right,22,168,44,cost[2])
    Skin.actionFace(button,left,83,246,66,true,empty)
    if not empty then require("hero_rift_skin").video(button,left-74,83,42) end
    text(button,empty and "今日已用完" or "免费刷新",left+(empty and 0 or 24),83,181,53,24,white):SetStyle{textStroke={width=2,color="#325C81"}}
    tap(button,"video",left,83,246,72,function()watch(c,round)end)
    action(button,right,83,246,66,"刷新",26,true)
    tap(button,"refresh",right,83,246,72,function()trade(c,{action="refresh",round=round})end)
    local pity=info.privileged and ("再刷新 "..info.remaining.." 次内必出神话灵宠")
        or ("激活终身特权后，刷新 "..P.cfg.pool.pity.." 次内必出神话灵宠")
    text(button,pity,315,153,624,42,21,info.privileged and "#AB351D" or brown)
    if c.reveal then
        c.reveal=nil
        entry.play(c,heading,cards,button)
    end
end

local function percent(bp)
    return ("%g%%"):format(bp/100)
end
local bookStep=356
local function bookOffset(index) return (index-1)*bookStep*1.5 end
local function bookEditor(c,b,p,list,y)
    local edit,row=c.upgrade,b.next
    local pool=roster.bookMaterials(c.view,b)
    local ids={}
    for _,v in ipairs(pool) do if edit.selected[v.uid] then ids[#ids+1]=v.uid end end
    local function redraw()
        c.bookOffset=select(2,list:GetScroll())
        c.refresh()
    end
    local function button(id,x,dy,w,label,fn,enabled)
        if enabled==nil then
            Skin.actionFace(p,x,y+dy,w,49,true)
            text(p,label,x,y+dy,w-5,38,20,white):SetStyle{textStroke={width=2,color="#325C81"}}
        else
            action(p,x,y+dy,w,49,label,20,enabled)
        end
        tap(p,"book_"..id,x,y+dy,w,55,fn)
    end
    Skin.art(p,"jb_bg_01",323,y+166,608,327)
    text(p,("组合总星级 %d/%d　消耗%d品灵宠 %d/%d"):format(b.stars,row[1],row[2],#ids,row[3]),
        323,y+30,590,40,21,b.stars>=row[1] and jade or "#A33826")
    text(p,("下一级　攻防生各 +%s　最终增伤 +%s　最终减伤 +%s"):format(
        percent(row[4]),percent(row[7]),percent(row[8])),323,y+70,595,34,18,brown)
    local pages=math.max(1,math.ceil(#pool/5))
    edit.page=math.min(pages,edit.page)
    for i=1,5 do
        local v=pool[(edit.page-1)*5+i]
        if v then
            local x=323+(i-3)*108
            mini(p,v,x,y+142,edit.selected[v.uid])
            text(p,v.s.name,x,y+207,106,30,18)
            tap(p,"material_"..v.uid,x,y+154,103,129,function()
                if edit.selected[v.uid] then edit.selected[v.uid]=nil
                elseif #ids>=row[3] then return c.opt.notify("已选够本次升级材料")
                else edit.selected[v.uid]=true end
                edit.confirm=nil
                redraw()
            end)
        end
    end
    if #pool==0 then text(p,"没有符合条件的灵宠",323,y+154,536,43,22,brown) end
    text(p,edit.confirm and "选中的灵宠将永久消耗，请再次确认" or
        ("第 %d/%d 页　仅可选择未上阵的 1 级零星灵宠"):format(edit.page,pages),
        323,y+240,577,33,19,edit.confirm and "#A33826" or brown)
    button("prev",89,291,91,"上页",function()edit.page=math.max(1,edit.page-1);redraw()end)
    button("next",192,291,91,"下页",function()edit.page=math.min(pages,edit.page+1);redraw()end)
    button("auto",325,291,152,"自动放入",function()
        edit.selected,edit.confirm={},nil
        local n=0
        for _,v in ipairs(pool) do
            if v.s.place==0 and c.view.best[v.s.id]~=v and n<row[3] then
                edit.selected[v.uid]=true
                n=n+1
            end
        end
        redraw()
        if n<row[3] then c.opt.notify("自动放入仅选择多余的非限定灵宠") end
    end)
    button("submit",512,291,184,edit.confirm and "确认消耗" or "升 级",function()
        if b.stars<row[1] then return c.opt.notify("组合总星级不足") end
        if #pool<row[3] then
            return require("hero_item_access_ui").show(b.g.members[1],row[3],{
                name=row[2].."品灵宠",amount=#pool,description="需要未上阵、1级零星的同品质灵宠，可通过招募获得。",
                routes={{name="灵宠招募",action="前往招募",page="pet"}}})
        end
        if #ids~=row[3] then return c.opt.notify("请选择足够的灵宠材料") end
        if not edit.confirm then edit.confirm=true;return redraw() end
        if c.upgrade~=edit then return end
        c.upgrade=nil
        c.bookOffset=bookOffset(edit.index)
        if trade(c,{action="book",id=b.g.id,level=b.level,materials=ids}) then
            c.opt.notify(b.g.name.."已升至 "..(b.level+1).." 级","success")
        end
    end,b.stars>=row[1] and #ids==row[3])
end
-- 可领取、可升级、未集齐依次展示。其余已领组合中，本次领取的按领取顺序排在最后。
local function bookRows(c)
    local rows,order={},{}
    local size=#c.view.books
    for i,b in ipairs(c.view.books) do
        local claimedAt=c.claimOrder and c.claimOrder[b.g.id]
        order[b]=b.ready and i or b.canUpgrade and size+i or not b.claimed and 2*size+i
            or claimedAt and 4*size+claimedAt or 3*size+i
        rows[i]=b
    end
    table.sort(rows,function(a,b) return order[a]<order[b] end)
    return rows
end
local function book(c)
    local view=c.view
    local first,last=105+c.top,c.bottom-295
    local center=(first+last)/2
    Skin.art(c.root,"js_bg_02",360,center,662,last-first)
    local extra=c.upgrade and 338 or 0
    local height,length=last-first-28,#view.books*bookStep+extra
    local p,list=scroll(c.root,c.opt,"pet_book_list",360,center,646,height,length)
    local complete=0
    for i,b in ipairs(bookRows(c)) do
        local g=b.g
        local n,y=#g.members,25+bookStep*(i-1)+(c.upgrade and c.upgrade.index<i and extra or 0)
        Skin.art(p,"bb_bg_01",323,y+109,608,239)
        local batch=petRow(p,list,646,y+113,n)
        for k,id in ipairs(g.members) do
            local x=323+(k-(n+1)/2)*605/n
            local s=P.items[id]
            local owned=view.best[s.id]~=nil
            text(p,s.name,x,y+28,140,40,20)
            local icon=actor(p,s,x,y+113,math.min(118,112*s.w/s.h),not owned)
            if batch then batch:AddIcon(icon) end
            tap(p,"book_"..s.id,x,y+90,138,174,function()
                local amount=0
                for _,pet in ipairs(view.all) do if pet.s.item==id then amount=amount+1 end end
                require("hero_item_access_ui").show(id,nil,{amount=amount,hideCount=false})
            end)
        end
        if b.n==n then complete=complete+1 end
        text(p,g.name..(b.claimed and ("　"..b.level.."级") or ("（"..b.n.."/"..n.."）")),323,y+194,430,42,23,brown)
        local expanded=c.upgrade and c.upgrade.index==i
        if b.claimed then
            local row=g.levels[b.level] or {}
            text(p,"攻击、防御、生命各 +"..percent(row[4] or 0),231,y+260,402,40,20,jade)
            text(p,"最终增伤 +"..percent(row[7] or 0).."　最终减伤 +"..percent(row[8] or 0),231,y+303,415,40,19,brown)
        else
            for j,award in ipairs(g.rewards) do
                D.reward(c.opt.root,p,{itemId=award[1],count=award[2]},72+(j-1)*90,y+283,80,nil,
                    "pet_book_reward_"..g.id.."_"..j)
            end
        end
        local active=b.ready or b.canUpgrade
        local label=expanded and "取消" or b.claimed and (b.next and "升级" or "已满级") or b.ready and "领取" or "未集齐"
        action(p,538,y+283,145,46,label,21,active or expanded)
        if b.claimed and b.next then
            if b.canUpgrade then dot(p,604,y+263) end
            tap(p,"upgrade_"..g.id,538,y+283,156,64,function()
                c.bookOffset=bookOffset(i)
                c.upgrade=nil
                if not expanded then c.upgrade={index=i,selected={},page=1} end
                c.refresh()
            end)
            if expanded then bookEditor(c,b,p,list,y+325) end
        end
        if b.ready then
            dot(p,604,y+263)
            tap(p,"claim_"..g.id,538,y+283,156,64,function()
                c.bookOffset=select(2,list:GetScroll())
                trade(c,{action="claim",id=g.id})
            end)
        end
    end
    c.bookOffset=math.max(0,math.min(c.bookOffset or 0,(length-height)*1.5))
    list:SetScrollDirect(0,c.bookOffset)
    section(c.root,c.bottom-264,"图鉴总属性")
    Skin.art(c.root,"qc_bg_02",360,c.bottom-175,650,133)
    local attrs=roster.bookAttributes(view.record)
    for i,label in ipairs({"攻击","防御","生命","最终增伤","最终减伤"}) do
        local x=i<=3 and 360+(i-2)*208 or 360+(i-4.5)*300
        local y=c.bottom-(i<=3 and 215 or 175)
        text(c.root,label,x-(i<=3 and 54 or 65),y,i<=3 and 63 or 105,36,20,brown)
        text(c.root,percent(attrs[i].scale+attrs[i].up),x+(i<=3 and 36 or 50),y,125,36,21,jade)
    end
    D.rect(c.root,360,c.bottom-154,592,1,"#D4B998")
    text(c.root,"已收集 "..#view.active.."/"..#roster.species,206,c.bottom-132,250,34,19)
    text(c.root,"集齐组合 "..complete.."/"..#view.books,511,c.bottom-132,250,34,19)
end
local pages={home,recruit,book}
function M.openTab(c,i)
    if not c or c.adRequest then return end
    if i==2 and not c.view.record then trade(c,{action="open"},2);return end
    if i~=c.tab then
        entry.stop(c)
        M.leave(c)
        c.tab,c.reveal=i,i==2
        if i==3 then c.bookOffset=0 end
        c.refresh()
    end
end
function M.show(c)
    local p=c.root
    c.updatePurchase,c.cards,c.tabDots=nil,nil,{}
    effects.stop(c)
    if c.list then c.offset=select(2,c.list:GetScroll());c.list=nil end
    p:ClearChildren()
    c.mask=nil
    local tab=c.tab or 1
    if tab==3 then
        page.mount(put(p,UI.Panel{pointerEvents="none"},360,c.height/2,720,c.height),"js_bg_01")
    else
        local bg=put(p,UI.Panel{backgroundColor="#E0EFED",overflow="hidden",pointerEvents="none"},360,c.height/2,720,c.height)
        put(bg,UI.Panel{backgroundImage="image/ui_bg/bg_pets.jpg",backgroundFit="contain",pointerEvents="none"},360,tab==1 and 302 or 318,720,768)
        if tab==1 then Skin.art(bg,"js_bg_02",360,(632+c.bottom-88)/2,700,c.bottom-88-632) end
    end
    if tab~=2 then page.title(p,"pet",c.top) end
    put(p,UI.Panel{backgroundImage="atlas:hero_pets:cw_ys_04",backgroundFit="contain",pointerEvents="none"},c.helpX,c.top+42,50,50)
    glyph(p,39,c.helpX,c.top+42,44)
    text(p,"说明",c.helpX,c.top+78,82,30,17,white):SetStyle{textStroke={width=2,color="#274863"}}
    tap(p,"help",c.helpX,c.top+51,84,88,function()
        c.opt.notify(({"主战宠物出击，助战天赋加在主战宠物身上","点击价格招募，刷新会替换全部候选","集齐组合领奖，再升级图鉴获得属性加成"})[tab])
    end)
    local tabY=c.bottom-46
    page.back(p,c.opt,"pet_back",c.sourceBack or c.opt.back,tabY)
    for i,name in ipairs({"灵宠","招募","图鉴"}) do
        local x=tabX(i)
        page.bottomTab(p,x,tabY,name,i==tab)
        tap(p,"tab_"..i,x,tabY,154,78,function()
            M.openTab(c,i)
        end)
    end
    pages[tab](c)
    M.syncDots(c)
end
return M
