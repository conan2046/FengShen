-- 通用物品途径浮层。只展示和导航，不处理消耗或发奖。
local UI=require("urhox-libs/UI")
local Theme=require("urhox-libs/UI/Core/Theme")
local routes=require("hero_item_access")
local save=require("hero_resource_save")
local GD=require("gamedata")
local Resources=require("hero_resources")
local View=require("hero_reward_view")
local M={}
local warm={112,72,38,255}
local rust={151,55,21,255}
local jade={16,106,81,255}

-- 窗口和子弹窗各自维护选中状态。只通知仍挂在当前根上的最近一层。
local shopHosts=setmetatable({},{__mode="k"})
local serial=0
function M.bindShopReturn(host,refresh)
    serial=serial+1
    shopHosts[host]=serial
    host.refreshAfterShop=refresh
end
local function mounted(host,root)
    while host and host~=root do
        if not host.props or host.props.visible==false then return false end
        host=host.parent
    end
    return host==root
end
local function shopBack(root)
    local owner,last=nil,0
    for host,order in pairs(shopHosts) do
        if order>last and mounted(host,root) then owner,last=host,order end
    end
    return function(changed)
        if not changed then return end
        if owner and mounted(owner,root) then owner.refreshAfterShop() end
        local game=require("gameui")
        game.RefreshHeroHome()
        game.RefreshPetRedDot()
    end
end

-- 只有本地预览配置能提供样稿，正式包和未安装样稿的窗口都走通用详情。
function M.detailPreview()
    local loadPreview=GD.previewProfile and require("preview_profile").detailPreview
    if loadPreview then return loadPreview() end
end

function M.closeDetail(root)
    local overlay=root.heroItemDetail
    if not overlay then return end
    root.heroItemDetail=nil
    overlay:Destroy()
    if overlay.afterClose then overlay.afterClose() end
end

function M.close(root)
    M.closeDetail(root)
    local overlay=root.heroItemAccess
    if overlay then
        root.heroItemAccess=nil
        overlay:Destroy()
        if overlay.afterClose then overlay.afterClose() end
    end
end

-- 两种提示共用锚点定位，靠近顶栏时向下展开。
local function tipPosition(root,anchor,w,h,gap)
    local origin=root:GetAbsoluteLayout()
    local pos=anchor and anchor:GetAbsoluteLayoutForHitTest() or origin
    local cx=pos.x-origin.x+pos.w/2
    local x=math.max(18,math.min(origin.w-w-18,cx-w/2))
    local y=pos.y-origin.y-h-gap
    local above=y>=18
    if not above then y=math.min(origin.h-h-18,pos.y-origin.y+pos.h+gap) end
    if not anchor then y=(origin.h-h)/2 end
    return x,y,cx,above
end

function M.tipPanel(root,anchor,id,w,h,gap)
    local x,y,cx,above=tipPosition(root,anchor,w,h,gap)
    local panel=UI.Panel{id=id,position="absolute",left=x,top=y,width=w,height=h,
        borderWidth=3,borderRadius=12,borderColor={186,138,79,255},backgroundColor={52,32,17,249},
        pointerEvents="box-none"}
    return panel,math.max(x+24,math.min(x+w-24,cx)),above
end

-- 途径窗和只读提示共用无标题底框。hero_dialog 的奖励格也会引用本模块，按需加载。
local function descriptionLines(description)
    local lines={}
    local face=Theme.FontFace("sans","normal")
    local layout=require("hero_skill_text").layout
    for paragraph in (description.."\n"):gmatch("(.-)\n") do
        local width=349*1.5
        local rows=layout(paragraph,width,24,true,face)
        -- 掉落说明优先在引号前换行，避免拆开品质和物品名。
        local prefix,quoted=paragraph:match("^(.+)(“.-”.*)$")
        if #rows==2 and prefix and UI.MeasureTextWidth(prefix,Theme.FontSize(24),face)<=width-6
            and UI.MeasureTextWidth(quoted,Theme.FontSize(24),face)<=width-6 then
            lines[#lines+1]=prefix
            lines[#lines+1]=quoted
        else
            for _,line in ipairs(rows) do
                local parts={}
                for _,span in ipairs(line) do parts[#parts+1]=span.text end
                lines[#lines+1]=table.concat(parts)
            end
        end
    end
    return lines
end

-- 短内容直接放置，超出可见行数才启用无滚动条的拖动区域。
local function content(D,opt,box,x,top,w,h,total)
    local body=UI.Panel{width=w*1.5,height=total*1.5,flexShrink=0,pointerEvents="box-none"}
    if total<=h then return D.put(box,body,x,top+h/2,w,h) end
    local sc=D.put(box,UI.ScrollView{scrollY=true,showScrollbar=false},x,top+h/2,w,h)
    if opt.setupScroll then opt.setupScroll(sc) end
    sc:AddChild(body)
    return body
end

local function itemHeader(D,opt,box,item,lines,extra,needText)
    local style={}
    if not item.spirit then
        style=item.quality and not item.pet and require("hero_art").frame("helmet",item.quality)
            or {borderColor=item.border,borderWidth=4,borderRadius=11,backgroundColor=item.base}
    end
    style.pointerEvents="none"
    local frame=D.put(box,UI.Panel(style),88,85,98,98)
    local center,size=item.spirit and 49 or 47,item.spirit and 98 or 84
    if item.drawIcon then
        item.drawIcon(frame,center,center,size)
    else
        D.put(frame,require("hero_reward_ui").itemIcon(item,size*1.5,98),center,center,size,size)
    end
    local quantity=item.hideCount and "" or tostring(item.amount)
    local size=26
    local face=Theme.FontFace(nil,"bold")
    while size>10 and UI.MeasureTextWidth(quantity,Theme.FontSize(size),face)>129 do size=size-1 end
    frame:AddChild(UI.Label{text=quantity,fontSize=size,fontColor={255,255,255,255},fontWeight="bold",
        position="absolute",bottom=2,right=6,textStroke={width=4,color="#1d0a06"},pointerEvents="none"})
    D.word(box,item.name,315,57,311,48,math.min(36,math.floor(309/math.max(1,utf8.len(item.name)))),D.ink,nil,"left")
    D.rect(box,334,84,348,1,{193,136,71,119})
    local desc=content(D,opt,box,334,94,349,32+extra,#lines*32)
    for i,line in ipairs(lines) do D.word(desc,line,174.5,16+(i-1)*32,349,32,24,warm,nil,"left") end
    if needText then
        local x=UI.MeasureTextWidth(lines[1],Theme.FontSize(24),Theme.FontFace("sans","normal"))/1.5
        D.word(desc,needText,(349+x)/2,16,349-x,32,24,item.needColor,nil,"left")
    end
end

local function sourceTitle(D,box,extra)
    require("hero_realm_skin").ornament(box,274,169+extra,466,20,function(line)
        for _,d in ipairs({-1,1}) do
            line({233+72*d,10,233+231*d,10},nil,0xc68b4d,1.3)
            local x=233+70*d
            line({x-6,10,x,5,x+6,10,x,15},0xc68b4d)
        end
    end)
    D.word(box,"获得途径",274,169+extra,127,41,28,rust)
end
local function detailOverlay(root,kind,afterClose)
    -- 器灵等全屏页在 9800 层，玩法指引与获得途径同层，普通物品详情保持原层级。
    local overlay=UI.Panel{id="hero_item_tip",position="absolute",left=0,top=0,width="100%",height="100%",
        backgroundColor={9,5,2,80},zIndex=kind=="guide" and 12000 or root.heroShopRaised and 11200 or 650}
    overlay.props.onClick=function()if root.heroItemDetail==overlay then M.closeDetail(root) end end
    overlay.afterClose=afterClose
    overlay.detailKind=kind
    root.heroItemDetail=overlay
    root:AddChild(overlay)
    return overlay
end

local itemPages={[116]="normal",[2000001]="season",[248]="riftShop",[360]="abyss",[361]="greed"}
local resolve
local function equipmentOptions()
    return require("gameui").HeroEquipmentOptions()
end
local function renderItemTip(root,overlay,anchor,item,target,onLeave)
    local D=require("hero_dialog")
    local opt=equipmentOptions()
    local lines=descriptionLines(item.description)
    local extra=math.min(6,#lines-1)*32
    local w,h=548,170+extra+(target and 52 or 0)
    local x,y=tipPosition(root,anchor,w*1.5,h*1.5,12)
    local box=require("hero_scroll_skin").card(overlay,x/1.5+w/2,y/1.5+h/2,w,h,"hero_item_tip_panel","qc_bg_02")
    itemHeader(D,opt,box,item,lines,extra)
    if target then
        local label=target=="normal" and "前往【器灵秘境－普通模式】" or M.linkText(target)
        D.link(box,"hero_item_tip_go",label,274,h-49,468,56,24,function()
            if root.heroItemDetail~=overlay then return end
            M.closeDetail(root)
            if onLeave then onLeave() end
            M.go(target)
        end)
    end
    require("hero_realm_skin").closeButton(box,"hero_item_tip_close",overlay.props.onClick,opt.bindPressFeedback)
end

-- 独立库存的材料由调用处提供展示数据和实际持有量。
function M.itemTip(root,anchor,item)
    if root.heroItemDetail then return end
    local overlay=detailOverlay(root,"item")
    renderItemTip(root,overlay,anchor,item)
end

-- 只读道具提示。
function M.detail(root,id,anchor,afterClose,powerUid,markUid,onLeave)
    if root.heroItemDetail then return end
    if id==require("hero_coupon_config").id then
        local overlay=M.coupon()
        if overlay then overlay.afterClose,overlay.onLeave=afterClose,onLeave
        elseif afterClose then afterClose() end
        return
    end
    local item=View.describe(id)
    if markUid then
        local marks=require("hero_rift_marks")
        local mark=marks.find(save.read(GD.main).gear.rift,markUid)
        if mark and mark.id==id then
            local score=0
            for _,e in ipairs(mark.entries) do score=score+e.score end
            item.description="评分 "..score.."   ·   "..mark.level.."级\n秘境灵韵 +"..marks.level(mark).attrs[1][2]..
                "\n洞府 -> 铭印  或  器灵秘境 -> 说明 -> 铭印背包"
        end
    end
    if powerUid and item.spirit then
        local st=save.read(GD.main)
        local spirits=require("hero_spirit")
        local worn,_,instances=spirits.index(st)
        local piece=instances[powerUid]
        if piece and piece.id==id and spirits.cfg.items[id] then
            local overlay=detailOverlay(root,"power",afterClose)
            return require("hero_spirit_ui").rewardDetail(equipmentOptions(),overlay,st,worn,piece)
        end
    end
    local kind=View.detailKind(id)
    local overlay=detailOverlay(root,kind,afterClose)
    -- 未定稿的详情仅在本地测试档展示，未接入的类型保留基础信息。
    local preview=not markUid and not powerUid and kind~="item" and M.detailPreview()
    if preview and preview.show(overlay,kind,item) then return end
    local amount=Resources.balance(GD.main.heroResources,id)
    if markUid then
        for _,m in ipairs(GD.main.heroResources.gear.rift.marks or {}) do
            if tonumber(m.id)==id then amount=amount+1 end
        end
    end
    if item.spirit then
        local bag=GD.main.heroResources.powers
        amount=0
        for _,v in ipairs(bag and bag.list or {})do
            if tonumber(v.id)==id then amount=amount+1 end
        end
    end
    item.amount=amount
    local gift=require("hero_rift_config").gifts[id]
    local page=gift and (gift.season==1 and "season" or "normal") or itemPages[id]
    local target,reason=resolve(page)
    if reason and not (id==248 and target=="normal") then
        item.description=item.description.."\n"..reason
    end
    renderItemTip(root,overlay,anchor,item,target,onLeave)
end

-- 只在实际点击时取当前账号与窗口，避免列表复用后拿到旧余额。
function M.show(id,need,override)
    local game=require("gameui")
    return M.open(game.HeroEquipmentOptions(),id,nil,nil,need,override)
end

function M.coupon(need)
    return M.show(require("hero_coupon_config").id,need)
end

function M.hit(parent,id,x,y,w,h,need,fn)
    return require("hero_dialog").put(parent,UI.Panel{id="item_source_"..id,
        onClick=fn or function() M.show(id,need) end},x,y,w,h)
end

local daily={daily=1,weekly=2,story=3,challenge=4}
local activities={attendance=true,online=true,seven=true,arrival=true,encounter=true,manual=true,alchemy=true,fund=true}
local gates={arena="arena",pasture="pasture",crusade="crusade",invasion="invasion",tower="tower",
    palace="yuxu",library="library",sage="library",rift="rift",normal="rift",riftAuto="rift",riftTicket="rift"}
local petPages={pet=true,petBook=true,petTrain=true}
local function locked(page,st)
    if not st or not st.gear then return "请先进入征战" end
    if daily[page] and not require("hero_progress").unlocked(st) then return "每日功课尚未开放" end
    if page=="challenge" then
        local tasks=require("hero_milestones")
        if not tasks.open(st,tasks.rift) then return "秘境挑战尚未开放" end
    elseif activities[page] then
        local p=require("hero_progress")
        if not p.activityUnlocked(st) then return "活动尚未开放" end
        if page=="alchemy" then return p.drawLock(st) end
        if page=="fund" and not require("hero_activity").fund.open(st) then return "成长基金尚未开放" end
        if page=="seven" and not require("hero_seven").visible(st) then return "七日目标当前不可用" end
        if page=="arrival" and not require("hero_arrival").visible(st) then return "神器降临当前不可用" end
        if page=="encounter" and not require("hero_encounter").visible(st) then return "请先开放封神灵宝" end
    elseif gates[page] then
        local q=require("hero_"..gates[page])
        if not q.unlocked(st) then
            if q.lockHint then return (q.lockHint(st)) end
            if q.hint then return (q.hint(st)) end
            return "还需完成 "..require("hero_main_task").remaining(st,q.rule.tasks).." 条主线任务"
        end
    elseif page=="equipmentGems" then
        local gems=require("hero_gems")
        if not gems.open(st) then return (gems.hint(st)) end
    elseif page=="riftShop" then
        local rift=require("hero_rift")
        if not rift.unlocked(st) then return (rift.lockHint(st)) end
        local floor=require("hero_forge").rule.floor
        if (tonumber(st.gear.rift and st.gear.rift.normal) or 0)<floor then
            return "器灵秘境普通模式通关第"..floor.."层后开放商店"
        end
    elseif page=="huntRewards" then
        local ok,hint=require("hero_scrolls").huntOpen(st)
        if not ok then return hint end
    elseif page=="season" or page=="abyss" or page=="greed" or page=="marks" or page=="vault" or page=="hunt" then
        local feature=({abyss="归墟深渊",greed="归墟深渊",marks="铭印",vault="乾坤宝阁",hunt="狩猎"})[page]
        local ok,hint=require("hero_rift").seasonOpen(st,require("hero_gear_battle").day(),feature)
        if not ok then return hint end
    elseif page=="summon" then
        local r=require("hero_rune")
        if not r.open(st) then return "再完成 "..r.tasksRemaining(st).." 条主线任务开放符文召唤" end
    elseif petPages[page] then
        if not require("gameui").CampPetUnlocked() then return "灵宠尚未开放" end
    elseif page=="power" or page=="powerTrain" then
        local q=require("hero_spirit")
        if not q.open(st) then
            local _,hint=require("hero_rift").entryTask(st)
            return hint or q.lockHint(st)
        end
    elseif page=="duobao" and not require("hero_duobao").open(st) then
        return require("hero_arrival").hint(st)
    elseif page=="seek" and not require("hero_relic").open(st) then
        return require("hero_relic").lockText(st)
    elseif page=="mount" then
        local ok,hint=require("hero_mount").open(st,require("hero_gear_battle").day())
        if not ok then return hint end
    elseif page=="treasure" then
        local left=require("hero_coupon_shop").remaining(st)
        if left>0 then return "再完成 "..left.." 条主线任务开放藏宝阁" end
    end
end

-- 统一关闭来源所属页面，再走原玩法入口。专属操作（选材、快捷购买、返回本页）优先。
local function follow(route,id,opt,selectRoute)
    if route.run then return route.run() end
    local page=route.page
    if not page or not route.shared then
        local fn=selectRoute or opt.go
        if fn then fn(route,id) end
        return
    end
    if page=="treasure" then
        local back
        if route.shopReturn then back=route.shopReturn() else back=shopBack(opt.root) end
        if back then require("hero_coupon_ui").open(opt,back,route.shopItem or id,true,route.shopGold) end
        return
    end
    local game=require("gameui")
    local options=game.HeroEquipmentOptions()
    local back=route.back
    local function refresh() game.RefreshHeroHome();game.RefreshPetRedDot() end
    local function open(page,key) game.OpenHeroDestination(page,key,nil,back) end
    -- 背包暂时离开时保留原来的底层页和返回链。
    if route.leave then route.leave();return open(page) end
    -- 讨伐是独立全屏战斗。保留原灵宠和批量升级选择，回到详情时重读精魄。
    if page=="crusade" and id==107 and opt.root:FindById("detail_mask") then
        local refreshPet=shopBack(opt.root)
        back=back or function() refreshPet(true) end
        return open(page)
    end
    -- 以实际挂载的页面为准。仅查 package.loaded 可能漏掉来源弹窗，返回时会露出旧页面。
    if options.root:FindById("mount_screen") then require("hero_mount_ui").closeForSource() end
    if options.root:FindById("relic_main") then require("hero_relic_ui").closeForSource() end
    if options.root:FindById("hero_gems") then require("hero_gem_ui").closeForSource() end
    if options.root:FindById("spirit_main") then require("hero_spirit_ui").close() end
    game.ShowPage("battle")
    if page=="battle" then
        if back then game.ActivityUI.returnToAssistant(back)
        elseif not route.stage then options.go(route) end
    elseif page=="buffs" then game.OnAdBtn()
    elseif page=="speed" then options.notify("点击征战加速按钮，选择视频加速档","info")
    elseif page=="summon" then game.ShowPage("skill","runeSummon",nil,back)
    elseif petPages[page] then game.ShowPage("pet",page,nil,back)
    elseif page=="seek" then require("hero_relic_ui").open(options,refresh,2)
    elseif page=="mount" then
        require("hero_mount_ui").open(options,function(leaving)
            refresh()
            if back and not leaving then back() end
        end)
    elseif page=="power" or page=="powerTrain" then
        game.SpiritUI=require("hero_spirit_ui")
        game.SpiritUI.open(options,refresh,page=="power" and "salvage" or nil)
    elseif page=="compose" or page=="gift" then
        game.WarehouseUI=require("hero_warehouse_ui")
        game.WarehouseUI.open(options,refresh,refresh,nil,page=="compose" and id or nil,route.gift)
    elseif daily[page] then require("hero_daily_ui").open(daily[page],back)
    elseif activities[page] then game.ActivityUI.fromSource(page,back,route.giftDay)
    elseif page=="equipmentGems" then open(page,"merge")
    elseif page=="normal" then open("rift","normal")
    elseif page=="season" then open("rift","season")
    elseif page=="greed" then open("abyss","greed")
    elseif page=="huntRewards" then open("library","huntRewards")
    elseif page=="sage" then open("library","sage")
    elseif page=="rift" and route.video then open("rift","ticket")
    elseif page=="vault" or page=="hunt" or page=="riftAuto" or page=="riftShop" then
        open("rift",page)
    else open(page) end
end

-- 条件链接沿用道具途径的关页顺序。点击时重新判断，不把查看链接变成领取或挑战。
local seasonal={season=true,abyss=true,greed=true,marks=true,vault=true,hunt=true,huntRewards=true}
local function prerequisite(page,st)
    if seasonal[page] then
        local _,_,nextPage=require("hero_rift").seasonOpen(st,require("hero_gear_battle").day())
        return nextPage
    end
    if page=="riftShop" then return require("hero_rift").unlocked(st) and "normal" or "battle" end
    if page=="mount" and require("hero_main_task").remaining(st,require("hero_mount").cfg.rules.tasks)>0 then return "battle" end
    if page=="power" or page=="powerTrain" then return require("hero_rift").entryTask(st) or "battle" end
    if gates[page] or petPages[page] or page=="equipmentGems" or page=="seek"
        or page=="summon" or page=="duobao" or page=="challenge" then return "battle" end
end

resolve=function(page)
    if not page then return end
    local st=save.read(GD.main)
    if not st then return end
    local reason=locked(page,st)
    if reason then return prerequisite(page,st),reason end
    return page
end

function M.go(page,back)
    local target,reason=resolve(page)
    if target then follow({page=target,shared=true,stage=true,back=back})
    elseif back then back() end
    if reason then require("gameui").ShowWarning(reason,nil,nil,true) end
end

function M.guideLocked(page)
    local target,reason=resolve(page)
    if not reason then return false end
    M.guide(reason,target)
    return true
end

-- 空背包只临时离开当前页面。锁定时保留原页，返回时重新读取库存。
function M.visitBagSource(page,leave,resume)
    if M.guideLocked(page) then return end
    follow({page=page,shared=true,leave=leave,back=resume})
end

local destinations={normal="历练－器灵秘境",battle="征战",season="器灵秘境－蚀梦模式",world="天命等级",abyss="历练－归墟深渊",
    powerTrain="洞府－器灵",riftShop="器灵秘境－秘境商店",marks="洞府－铭印",greed="归墟深渊－贪婪深渊"}
function M.linkText(page) return "前往【"..assert(destinations[page]).."】" end

-- 原来只弹一条瞬时提示的入口，改用现有提示层；点空白关闭，不影响下层草稿。
function M.guide(reason,page)
    local opt=require("gameui").HeroEquipmentOptions()
    if not page then return opt.notify(reason) end
    local root=opt.root
    if root.heroItemDetail then return end
    local D=require("hero_dialog")
    local overlay=detailOverlay(root,"guide")
    local card=require("hero_scroll_skin").card(overlay,opt.sw/3,opt.sh/3,610,180,"play_guide","qc_bg_02")
    D.word(card,reason,305,60,526,51,24,D.ink)
    D.link(card,"play_guide_go",M.linkText(page),305,119,500,65,26,function()
        if root.heroItemDetail==overlay then M.closeDetail(root);M.go(page) end
    end)
    require("hero_realm_skin").closeButton(card,"play_guide_close",overlay.props.onClick,opt.bindPressFeedback)
end

-- 只限制获得途径，不影响玩法助手和解锁引导返回征战。
function M.sourceLock(page,state)
    if not page then return end
    local reason=locked(page,state)
    if reason then return reason end
    if page=="crusade" then
        if require("hero_crusade").view(state,require("hero_gear_battle").day()).left==0 then return "今日挑战次数已用完" end
    elseif page=="invasion" then
        local v=require("hero_invasion").view(state,require("hero_gear_battle").day())
        if v.locked then return v.choice.level.."级解锁挑战" end
        if v.left==0 and not v.claimable then return "今日挑战次数已用完" end
    end
    if (page=="battle" or page=="pendingGear") and state and state.gear then
        local auto=require("hero_auto")
        local rules=require("hero_resources_config").rules
        local cost=auto.enabled(state.gear) and auto.energyCost(state.gear) or rules.costPerSkill
        if tonumber(Resources.balance(state,rules.energyItemId))<cost then return "封神石不足，无法继续战斗！" end
    end
end

-- 专属回调只改变前往方式，补充渠道和通用渠道共用开放条件。
local function visibleRoutes(state,shared,extraRoutes)
    local list,seen={},{}
    local function available(route)
        return not route.locked and not M.sourceLock(route.page,state)
    end
    for _,route in ipairs(extraRoutes or {}) do
        if available(route) then list[#list+1]=route end
        if route.page then seen[route.page]=true end
    end
    for _,route in ipairs(shared or {}) do
        if not seen[route.page] and available(route) then
            route.shared=true
            -- 特殊玩法只提供返回路径，货架、开放条件与跳转目标均取自物品的真实来源。
            if route.page=="treasure" and extraRoutes then route.shopReturn=extraRoutes.shopReturn end
            list[#list+1]=route
        end
    end
    return list
end

function M.open(opt,id,selectRoute,extraRoutes,need,override)
    local root=opt.root
    local state=save.read(GD.main)
    if not state then return end
    local item=type(id)=="table" and id or routes.get(state,id,GD.main.bestLayer)
    if override then for k,v in pairs(override) do item[k]=v end end
    local list=visibleRoutes(state,item.routes,extraRoutes)
    local needText
    if need and need>0 then
        local held="持有 "..GD.fmtNum(item.amount).." / "
        local required="需要 "..GD.fmtNum(need)
        if item.needColor and item.amount<need then needText=required else held=held..required end
        item.description=held.."\n"..item.description
    end
    if item.description=="" then item.description="可在下方查看获得途径。" end
    M.close(root)
    local overlay
    local function close()
        if root.heroItemAccess==overlay then M.close(root) end
    end
    overlay=UI.Panel{id="hero_item_access",position="absolute",left=0,top=0,width=opt.sw,height=opt.sh,
        backgroundColor={8,11,20,165},zIndex=12000,onClick=close}
    local D=require("hero_dialog")
    local lines=descriptionLines(item.description)
    local extra=math.min(3,#lines-1)*32
    local rowHeight=84
    local total=math.max(1,#list)*rowHeight
    -- 可滚动时露出下一条的上半行，提示还有更多途径。
    local visible=math.min(total,8.5*rowHeight)
    local footerH=item.footer and 52 or 0
    local centerY=opt.sh/3-footerH/2
    local box=require("hero_scroll_skin").card(overlay,opt.sw/3,centerY,548,298+extra+visible-rowHeight,"hero_item_access_panel","qc_bg_02")
    local bottom=centerY+box.props.height/3
    if item.footer then
        D.put(overlay,D.label(item.footer,27,"#FFF2C9","#53200C","hero_item_access_footer"),
            opt.sw/3,bottom+32,672,48)
    end
    itemHeader(D,opt,box,item,lines,extra,needText)
    require("hero_realm_skin").closeButton(box,"hero_item_access_close",close,opt.bindPressFeedback)
    sourceTitle(D,box,extra)
    local body=content(D,opt,box,274,186+extra,496,visible,total)
    for i,route in ipairs(list) do
        local row=D.put(body,UI.Panel{id="hero_item_route_"..i,
            backgroundImage="image/fengshen_ui/adventure_activity.png",backgroundFit="sliced",
            backgroundSlice={19,19,19,19},onClick=function()
                if root.heroItemAccess~=overlay then return end
                local st=save.read(GD.main)
                -- 后台主线可在弹窗打开期间打满精魄。点击后复核，避免行在指下换位。
                if route.essenceDrop and not routes.essenceAvailable(st) then
                    M.open(opt,item.id,selectRoute,extraRoutes,need,override)
                    opt.notify("今日主线掉落的灵宠精魄已达上限","info")
                    return
                end
                local reason=M.sourceLock(route.page,st)
                if reason then
                    if overlay.notice then overlay.notice:Destroy() end
                    local target=prerequisite(route.page,st)
                    local notice=D.put(overlay,UI.Panel{pointerEvents="box-none"},opt.sw/3,bottom+footerH+57,700,114)
                    overlay.notice=notice
                    D.word(notice,reason,350,32,666,48,23,D.white,"#321E0B")
                    if target then
                        D.link(notice,"item_requirement_go",M.linkText(target),350,82,490,57,25,function()
                            if root.heroItemAccess~=overlay or overlay.notice~=notice then return end
                            local leave=overlay.onLeave
                            close()
                            if leave then leave() end
                            M.go(target)
                        end,"#8CEBFF","#102B46")
                    end
                    return
                end
                local leave=overlay.onLeave
                close()
                if leave then leave() end
                follow(route,id,opt,selectRoute)
            end},248,(i-0.5)*rowHeight,476,74)
        local name=route.page=="normal" and "器灵秘境·普通" or route.page=="season" and "器灵秘境·蚀梦"
            or route.page=="vault" and "乾坤宝阁" or route.name
        D.word(row,name,116,36,186,46,25,D.ink,nil,"left")
        if route.video then require("hero_entry_icons").video(row,235,36,35) end
        if route.giftDay then D.word(row,route.action,283,36,124,46,20,warm) end
        D.word(row,"前往",340,36,164,46,22,jade,nil,"right")
        require("hero_realm_skin").ornament(row,443,37,18,24,function(path)
            path({3,2,9,2,17,12,9,22,3,22,11,12},0x14745b,0x125a45,1)
        end)
        if opt.bindPressFeedback then opt.bindPressFeedback(row,row,1.025) end
    end
    if #list==0 then D.word(body,"暂无可用的获取途径",248,42,460,50,24,warm) end
    root.heroItemAccess=overlay
    root:AddChild(overlay)
    return overlay
end
return M
