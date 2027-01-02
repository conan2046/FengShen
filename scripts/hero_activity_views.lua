local UI=require("urhox-libs/UI")
local GD=require("gamedata")
local D=require("hero_dialog")
local S=require("hero_scroll_skin")
local art=require("hero_activity_skin")
local Parts=require("hero_skill_ui").parts
local Award=require("hero_reward_ui")
local Access=require("hero_item_access_ui")
local tile=require("hero_icon")
local diamond=require("hero_auto_fx").diamond
local Activity=require("hero_activity")
local Battle=require("hero_gear_battle")
local put,word,rect,ink=D.put,D.word,D.rect,D.ink
local M={}
local opt,mask,alert,page,openedDay,timeLabel,elapsedDay
local manualUpdate,sevenUpdate,alchemy,rewardUpdate,pageBack
local function state() return GD.main.heroResources end
local function dismiss()
    if alert then alert:Destroy();alert=nil end
end
function M.active() return mask~=nil end
function M.close()
    pageBack=nil
    dismiss()
    if alchemy then alchemy.close();alchemy=nil end
    if mask then
        Access.closeDetail(opt.root)
        mask:Destroy()
        mask=nil
    end
    timeLabel,page,manualUpdate,sevenUpdate,rewardUpdate=nil,nil,nil,nil,nil
end

-- 只有玩家退出时才回来源。重绘、换页和销毁旧角色不应唤起助手。
local function exitPage()
    local back=pageBack
    M.close()
    if back then back() end
end

local function window(title,w,h,id,close,layer)
    local goals=id=="seven" or id=="arrival" or id=="encounter"
    local host=UI.Panel{id=id,position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        backgroundColor=id=="forecast" and {0,0,0,128} or goals and {5,8,17,212} or {3,3,7,194},
        zIndex=layer,onClick=close}
    opt.root:AddChild(host)
    local center=require("hero_fullscreen").centerPage(host)
    if id=="fund" then return host,center end
    if id=="attendance" then return host,art.attendance(center,w,h,close) end
    if goals then return host,art.seven(center,close) end
    local furnace=id=="alchemy" or id=="alchemy_rates" or id=="assistant"
    local y=id=="online" and 628 or furnace and 640 or 644
    local panel=S.titledCard(center,360,y,w,h,nil,title,id.."_close",close,furnace and 68 or 62)
    return host,panel
end

local function tick(cell,size)
    rect(cell,size/2-2,size/2-2,size-3,size-3,{32,18,9,95},nil,9)
    Parts.icon(cell,45,size*.71,size*.6,size*.94)
end

local function submit(req)
    local seq=tonumber(state().sequence.activity or 0)+1
    return GD.ChangeHeroResources("activity",seq,req)
end

local function claim(owner,req,scroll)
    if owner~=mask or alert or Award.isOpen(opt.root) then return end
    req.day=openedDay
    local ok,result=submit(req)
    if not ok then opt.notify(result);return end
    if result.duplicate then return end
    if page=="online" then
        require("hero_coupon_online").refresh()
        rewardUpdate(state().activity)
    else M.open(opt,page,scroll and select(2,scroll:GetScroll()),pageBack) end
    Award.enqueue(opt.root,true,result)
end

local images={
    [2]="image/fengshen_ui/nav_skill_normal.png",[4]="image/fengshen_ui/pet_turtle.png",
    [6]="atlas:hero_camp:pet_unlocked",[8]="image/monster_atlas_spine/icon/016.png",
    [13]="atlas:hero_gems:camp_gem_unlocked",[14]="atlas:hero_spirit:weapon_spirit_24",
    [15]="atlas:hero_camp:power_unlocked",[46]="atlas:hero_camp:relic_unlocked",
    [54]="atlas:hero_town:library_unlocked",[79]="atlas:hero_town:palace_unlocked",
    [123]="atlas:hero_camp:mark_unlocked",[138]="image/monster_atlas_spine/icon/031.png",
    [193]="atlas:hero_camp:mount_unlocked",
    [38]="atlas:hero_camp:juling_unlocked",[87]="atlas:hero_town:tower_unlocked",
}
local icons={[82]=17,[84]=96,[88]=123,[153]=7,[165]=148,[166]=414,[178]=78}
local function featureIcon(b,id)
    if id==5 then Parts.icon(b,37,88,86,116);return end
    local node
    if id==11 then node=tile("actions",4,112)
    elseif id==18 then node=tile("home",9,112)
    elseif id==3 then node=tile("wings",1,114)
    elseif icons[id] then node=tile("rewards",icons[id],112)
    else node=UI.Panel{backgroundImage=assert(images[id]),backgroundFit="contain",pointerEvents="none"} end
    local side=(id==2 and 66 or (id==18 or id==3) and 76 or 82)
    put(b,node,58,57,side,side)
end
M.featureIcon=featureIcon
local condition="#2D5983"
local function forecast(offset)
    local p
    mask,p=window("功能预告",610,838,"forecast",M.close,420)
    local owner=mask
    local rows=Activity.forecast(state(),GD.main.bestLayer,GD.main.pets)
    local step,scroll=123
    local function bind(cell,row)
        if cell.row==row then return end
        cell.row=row
        cell:ClearChildren()
        local cfg,ready=row.config,row.rank==1
        local b=put(cell,UI.Panel{id="forecast_row_"..row.id,pointerEvents="box-none"},273,step/2,542,115)
        art.card(b,271,57.5,542,115)
        featureIcon(b,row.id)
        put(b,D.label(cfg.name,25,ready and "#A55018" or "#255486"),244,30,270,36):SetStyle{textAlign="left"}
        local split=utf8.len(cfg.desc)>11 and (cfg.desc:find("，") or utf8.offset(cfg.desc,12))
        if split then
            local last=split+(cfg.desc:sub(split,split+2)=="，" and 2 or -1)
            word(b,cfg.desc:sub(1,last),244,60,270,29,25,ink,nil,"left")
            word(b,cfg.desc:sub(last+1),244,89,270,29,25,ink,nil,"left")
        else word(b,cfg.desc,244,73,270,36,25,ink,nil,"left") end
        if row.rank==2 then
            if row.page then
                local function go()
                    if owner==mask and cell.row==row and not alert and not Award.isOpen(opt.root) then Access.go(row.page) end
                end
                local title=row.page=="battle" and "前往征战" or row.page=="petBook" and "灵宠图鉴" or row.first
                local hit=put(b,UI.Panel{id="forecast_go_"..row.id,onClick=go},459,57,158,105)
                D.link(hit,"forecast_link_"..row.id,title,79,19,155,36,20,go)
                if title==row.first or row.first=="征战" then
                    word(hit,row.second,79,64,154,40,19,condition)
                else
                    word(hit,row.first,79,53,154,30,18,condition)
                    word(hit,row.second,79,80,154,30,18,condition)
                end
            else
                word(b,row.first,459,43,143,31,18,condition)
                word(b,row.second,459,72,143,31,18,condition)
            end
        else
            local function take()
                if cell.row==row then claim(owner,{kind="forecast",id=row.id},scroll) end
            end
            local cell=D.reward(opt.root,b,{itemId=cfg.itemId,count=cfg.count},459,57,75,
                ready and take,"forecast_item_"..row.id)
            if ready then diamond(cell,70,3,"forecast_red_"..row.id) else tick(cell,75) end
        end
    end
    -- 六行各留上下 4 像素，首尾同样留白。回收后重绑图标、按钮和领取状态。
    local list=UI.VirtualList{id="forecast_list",data=rows,width=819,height=step*9,itemHeight=step*1.5,
        createItem=function()return UI.Panel{width=819,height=step*1.5,pointerEvents="box-none"}end,
        bindItem=bind,showScrollbar=false,poolBuffer=1}
    put(p,list,305,441,546,step*6)
    scroll=list.scrollView_
    rewardUpdate=function()
        if opt.root.heroItemDetail or Award.isOpen(opt.root) then return end
        for i,r in ipairs(Activity.forecast(state(),GD.main.bestLayer,GD.main.pets)) do
            if r.id~=rows[i].id or r.rank~=rows[i].rank then
                M.open(opt,page,select(2,scroll:GetScroll()))
                return
            end
        end
    end
    opt.setupScroll(scroll)
    if offset then scroll:SetScrollDirect(0,math.max(0,math.min(offset,(#rows-6)*step*1.5))) end
end

local function repair(owner,index,cycle)
    if alert or owner~=mask then return end
    local p
    alert,p=window("补签确认",596,383,"repair",dismiss,460)
    local dialog=alert
    local cfg=Activity.sign
    local balance=tonumber(state().items[tostring(cfg.itemId)] or 0)
    word(p,"补领第 "..index.." 天的签到赏赐",298,106,516,52,27)
    local enough=balance>=cfg.cost
    require("hero_detail_ui").cost(p,cfg.itemId,cfg.cost,balance,298,191,450,48)
    D.button(p,"repair_cancel","取消",188,299,true,dismiss)
    local btn=D.button(p,"repair_confirm",enough and "确认补签" or "金锭不足",408,299,false,function()
        if dialog~=alert then return end
        if not enough then return Access.show(cfg.itemId,cfg.cost) end
        dismiss()
        claim(owner,{kind="makeup",index=index,cycle=cycle})
    end)
    if not enough then btn:SetStyle{opacity=.55} end
end

local function remaining()
    local sec=(Activity.sign.days-elapsedDay+1)*86400-(Battle.now()//1000+28800)%86400
    if sec>=86400 then return string.format("本期剩余 %d天 %02d小时",sec//86400,sec//3600%24) end
    return string.format("本期剩余 %02d:%02d:%02d",sec//3600,sec//60%60,sec%60)
end
local function attendance()
    local p
    mask,p=window("七日签到",635,906,"attendance",exitPage,420)
    local owner=mask
    local days,today,cycle=Activity.calendar(state())
    elapsedDay=today
    local repairs={}
    rewardUpdate=function()
        local enough=Activity.canRepair(state())
        for _,dot in ipairs(repairs) do dot:SetVisible(enough) end
    end
    for i,row in ipairs(days) do
        local wide=i==7
        local w=wide and 553 or 271
        local x=wide and 317.5 or (i%2==1 and 176.5 or 458.5)
        local y=170+((i-1)//2)*190
        local signed,makeup,ready=row.status=="claimed",row.status=="makeup",row.status=="ready"
        local function onClick()
            if owner~=mask or alert or opt.root.heroItemDetail or Award.isOpen(opt.root) then return end
            if ready then claim(owner,{kind="sign",index=i,cycle=cycle})
            elseif makeup then repair(owner,i,cycle)
            elseif not signed then opt.notify("签到时辰未到","info") end
        end
        local b=put(p,UI.Panel{id="sign_day_"..i,onClick=onClick},x,y,w,180)
        art.day(b,w,wide,ready,signed)
        local cx=w/2-2
        local title=signed and "已签到" or "第"..i.."天"..(makeup and " · 补签" or ready and " · 可领取" or "")
        local color=(wide or ready) and "#89420D" or signed and "#82524B" or "#AA292E"
        put(b,D.label(title,22,color,"#FFF5DF"),cx,23,w-24,38)
        if makeup or ready then
            local dot=diamond(b,w-13,9,"sign_red_"..i)
            if makeup then
                repairs[#repairs+1]=dot
                dot:SetVisible(Activity.canRepair(state()))
            end
        end
        local rows=Activity.rewards(state(),row)
        for j,r in ipairs(rows) do
            local function inspect(cell)
                if owner~=mask or alert or opt.root.heroItemDetail or Award.isOpen(opt.root) then return end
                Access.detail(opt.root,r.itemId,cell)
            end
            local cell=D.reward(opt.root,b,r,cx+(j-(#rows+1)/2)*(wide and 124 or 112),109,80,inspect,"sign_item_"..i.."_"..j)
            if signed then tick(cell,80) end
        end
    end
    timeLabel=word(p,remaining(),317.5,856,448,40,19,{112,65,32,255})
    local preview=Access.detailPreview()
    if preview then preview.entry(p,opt.root) end
end

local function syncDay(day)
    if not Activity.needsSync(state(),day) then return true end
    local a=state().activity
    if a and require("hero_weekly").dayIndex(day)<tonumber(a.last) then return false,"设备日期早于活动记录" end
    require("hero_online_session").tick()
    if Activity.needsSync(state(),day) then return false,"活动进度保存失败，请稍后重试" end
    return true
end

local function pay(owner,req,redraw,event)
    require("hero_coupon_online").pay("activity",req,function(ok,result)
        if owner~=mask then return end
        if not ok then opt.notify(result);return end
        if event and not event.visible(state()) then exitPage()
        elseif redraw then redraw() end
        Award.enqueue(opt.root,true,result)
    end)
end

local function submitManual(req)
    req.day=Battle.day()
    local ok,err=syncDay(req.day)
    if not ok then return false,err end
    return submit(req)
end

function M.refreshRewards()
    if rewardUpdate then rewardUpdate(state().activity) end
end

function M.refreshManual()
    if manualUpdate then manualUpdate(state().manual) end
end

function M.refreshSeven()
    if sevenUpdate then sevenUpdate() end
end

function M.refreshAlchemy()
    if alchemy then alchemy.refresh() end
end

function M.sync()
    local day=Battle.day()
    if Activity.needsSync(state(),day) then
        local ok,err=syncDay(day)
        if not ok then return false,err end
    end
    if mask and openedDay~=day and not manualUpdate and not alchemy then M.open(opt,page,nil,pageBack) end
    if alchemy then alchemy.refresh() end
    if timeLabel then timeLabel:SetText(remaining()) end
    if page=="online" then M.refreshRewards() end
    if sevenUpdate then sevenUpdate() end
    return true
end

function M.open(options,name,offset,back,giftDay)
    M.close()
    opt,page,openedDay,pageBack=options,name,Battle.day(),back
    if not state().activity or Activity.needsSync(state(),openedDay) then
        opt.notify("活动日期已变化，请稍后重试")
        if back then back() end
        return
    end
    if name=="online" then
        local p
        mask,p=window("在线奖励",610,932,"online",exitPage,420)
        local owner=mask
        local function active()
            return mask==owner and not opt.root.heroItemDetail and not opt.root.heroItemAccess and not Award.isOpen(opt.root)
        end
        rewardUpdate=require("hero_online_ui")(p,opt.root,active,function(req) claim(owner,req) end,tick)
        M.refreshRewards()
    elseif name=="fund" then
        if not require("hero_fund").open(state()) then return end
        local center,close
        mask,center=window("",666,1110,"fund",function() if close then close() end end,420)
        local owner=mask
        local function ready()
            return mask==owner and not alert and not opt.root.heroItemDetail and not Award.isOpen(opt.root)
        end
        local function confirm()
            local box
            alert,box=window("确认激活",546,402,"fund_confirm",dismiss,460)
            local dialog=alert
            return box,function()
                if owner~=mask or alert~=dialog then return false end
                dismiss()
                return true
            end
        end
        close,rewardUpdate=require("hero_fund_ui").open(center,opt,ready,confirm,function(req,redraw)
            req.day=openedDay
            if req.kind=="fundActivate" then pay(owner,req,redraw);return false end
            local ok,result=submit(req)
            if not ok then opt.notify(tostring(result):gsub("^.-:%d+: ",""),"warning");return false end
            if result.duplicate then return false end
            Award.enqueue(opt.root,true,result)
            return owner==mask
        end,exitPage)
    elseif name=="assistant" then
        local guide=require("hero_assistant_ui")
        if not guide.available(state()) then return end
        local p,backToQuestion
        mask,p=window("玩法助手",664,1118,"assistant",function()
            if not backToQuestion or not backToQuestion() then exitPage() end
        end,420)
        local owner=mask
        local optionsAtOpen=opt
        backToQuestion=guide.open(p,opt,offset,function(target,position)
            if owner~=mask then return end
            M.close()
            local game=require("gameui")
            local player=GD.main
            local function resume()
                if not player or GD.main~=player or game.HeroEquipmentOptions().root~=optionsAtOpen.root then return end
                player=nil
                M.open(optionsAtOpen,"assistant",position,back)
            end
            if target=="alchemy" then M.open(optionsAtOpen,"alchemy",nil,resume)
            elseif target=="warehouse" then
                game.WarehouseUI=require("hero_warehouse_ui")
                game.WarehouseUI.open(optionsAtOpen,resume,game.RefreshPetRedDot)
            elseif target=="power" or target=="refine" or target=="forge" or target=="train" then
                game.SpiritUI=require("hero_spirit_ui")
                game.SpiritUI.open(optionsAtOpen,function()game.RefreshHeroHome();resume()end,target,true)
            elseif target=="marks" or target=="markMastery" or target=="rebuild" then
                game.OpenHeroDestination("marks",target,nil,resume)
            elseif target=="skill" or target=="rune" or target=="passive" or target=="plans"
                or target=="peak" or target=="resonance" or target=="recommend" then
                game.ShowPage("skill",target,nil,resume)
            elseif target=="relic" then
                require("hero_relic_ui").open(optionsAtOpen,function()
                    game.RefreshHeroHome();game.RefreshPetRedDot();resume()
                end)
            elseif target=="profile" then game.OpenHeroDestination("profile","title",nil,resume)
            elseif target=="equipmentGems" then game.OpenHeroDestination(target,nil,nil,resume)
            elseif target=="scrolls" then game.OpenHeroDestination("library","scrolls",nil,resume)
            elseif target=="duobao" or target=="parts" or target=="array" then game.OpenHeroDestination("duobao",target,nil,resume)
            elseif target=="petGrowth" then game.ShowPage("pet","petTrain",nil,resume)
            else Access.go(target=="trinket" and "mount" or target,resume)
            end
        end)
        return
    elseif name=="alchemy" then
        local lock=require("hero_progress").drawLock(state())
        if lock then
            opt.notify(lock)
            if back then back() end
            return
        end
        local owner
        local function exit()
            if owner==mask and alchemy and not alchemy.busy() then
                M.close()
                if back then back() end
            end
        end
        local p
        mask,p=window("丹炉祈珍",666,1080,"alchemy",exit,420)
        owner=mask
        local optionsAtOpen=opt
        alchemy=require("hero_alchemy_ui").open(p,opt,function()return owner==mask end,function()
            if owner~=mask then return end
            M.close()
            return function() M.open(optionsAtOpen,"alchemy",nil,back) end
        end,function()
            if owner~=mask or alert then return end
            local box
            alert,box=window("祈珍概率",666,908,"alchemy_rates",dismiss,460)
            return box
        end)
    elseif name=="seven" or name=="arrival" or name=="encounter" then
        local event=require("hero_"..name)
        if not event.visible(state()) then return end
        if name=="arrival" then require("ui_atlas_images").prefetch({"hero_seven","duobao"}) end
        local p
        mask,p=window(event.name,720,1280,name,exitPage,420)
        local owner=mask
        local function ready()
            return owner==mask and not alert and not opt.root.heroItemDetail and not opt.root.heroItemAccess and not Award.isOpen(opt.root)
        end
        local function exchange()
            local box
            alert,box=window("确认兑换",546,402,"seven_confirm",dismiss,460)
            local dialog=alert
            return box,function()
                if alert~=dialog or owner~=mask then return false end
                dismiss()
                return true
            end
        end
        sevenUpdate=require("hero_seven_ui").open(p,opt,ready,exchange,function(req,redraw)
            req.day=openedDay
            if req.kind==event.prefix.."Exchange" then pay(owner,req,redraw,event);return false end
            local ok,result=submit(req)
            if not ok then opt.notify(result);return false end
            if result.duplicate then return false end
            if not event.visible(state()) then exitPage() end
            Award.enqueue(opt.root,true,result)
            return owner==mask
        end,event,giftDay)
    elseif name=="manual" then
        if not Activity.manualVisible(state().manual) then return end
        local p
        mask,p=window("封神秘典",610,864,"manual",exitPage,420)
        local owner=mask
        manualUpdate=require("hero_manual_ui").open(p,opt,submitManual,function()return owner==mask end)
        M.refreshManual()
    elseif name=="forecast" then
        if Activity.forecastVisible(state()) then forecast(offset) end
    else attendance() end
end
return M
