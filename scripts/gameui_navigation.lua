-- 首页入口、洞府、底栏和页面切换。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local HeroHome = require("hero_home")
local Loading = require("page_loading")
local GD = require("gamedata")
local CloudSave = require("cloudsave")
local RankCounters = require("rank_counters")
local TipStyle = require('tips_style')
local A = GD.cfg.assets
local GEO = require("gameui_layout")
local W = GEO.W

return function(M, ctx)
    local api = {}
    ctx.navigation = api

    local buildPage={
        rank=ctx.ranking.buildRankPage,
    }
    function api.resetPages()
        ctx.pageShown=nil
        ctx.view.camp,ctx.view.town=nil,nil
        ctx.view.page_attr,ctx.view.heroPage,ctx.view.attrRows=nil,nil,nil
        for id in pairs(buildPage) do ctx.view["page_"..id]=nil end
    end
    local function ensurePage(id)
        local create=buildPage[id]
        if not create or ctx.view["page_"..id] then return end
        local page=create()
        page:SetVisible(false)
        ctx.view["page_"..id]=page
        ctx.view.stage:AddChild(page)
    end

    -- UI.Update 也递归更新不可见控件。战斗期间仅暂离相互独立的整页，
    -- 不销毁实例，不摘除可随时弹出的属性层、提示层或任何战斗控件。
    local parked
    local function parkPages(battle)
        local view=ctx.view
        local stage=view.stage
        if not stage or not GetPlatform or GetPlatform()~="Web" then return end
        if parked and parked.stage~=stage then parked=nil end
        if not battle then
            if parked then
                for i=#parked,1,-1 do
                    local entry=parked[i]
                    if not entry.page.parent then stage:InsertChild(entry.page,entry.index) end
                end
                parked=nil
            end
            return
        end
        if parked then return end
        parked={stage=stage}
        local pages={}
        for _,id in ipairs({"pet","rank"}) do
            local page=view["page_"..id]
            if page then pages[page]=true end
        end
        for i=#stage.children,1,-1 do
            local page=stage.children[i]
            if pages[page] and not page:IsVisible() then
                parked[#parked+1]={index=i,page=page}
                stage:RemoveChild(page)
            end
        end
    end

    -- ============================================================================
    -- 底部页签
    -- ============================================================================
    function M.UsesHeroGear()
        return GD.session.mode=="main" and GD.main and GD.main.heroResources
            and GD.main.heroResources.gear~=nil and M.realtimeMode()
    end

    function M.EquipmentFlightVisual(item)
        local icon=require("equipment_icons").Item(item)
        if M.UsesHeroGear() then
            local style=require("hero_art").frame(item.slot,item.quality)
            if style then return {frame=style.backgroundImage,icon=icon} end
        end
        local quality=GD.qById["q"..item.quality] or assert(GD.qById.q1)
        return {frame=quality.frame,icon=icon}
    end

    local function refreshSlots()
        ctx.view.refreshHome(require("hero_gear_view").state(),true)
    end
    function M.RefreshHeroHome()
        local state=GD.main and GD.main.equipmentState
        if ctx.view.refreshHome and state and ctx.pageShown=="battle" then
            if M.DeferBattleView("slots",refreshSlots) then return end
            ctx.view.refreshHome(M.UsesHeroGear() and require("hero_gear_view").state() or state)
        end
    end

    function M.HeroEquipmentOptions()
        local equipmentOptions={root=ctx.view.root,sw=ctx.width,sh=ctx.height,pageLeft=GEO.OX,pageTop=GEO.pageTop,modalTop=M.EquipmentModalTop,
            refreshAuto=M.RefreshHeroHome,
            playWorldVideo=ctx.speed.gameShowAd,
            bindPressFeedback=ctx.common.bindPressFeedback,
            playRiftVideo=function(done,entry) ctx.speed.gameShowAd(done,entry or "rift_ticket") end,
            go=function(route)
                if route.page=="pendingGear" then M.OpenHeroDestination(route.page)
                elseif route.page=="battle" and ctx.pageShown~="battle" then M.ShowPage("battle") end
            end,
            pageHeight=GEO.PAGE_H,renderSlices=M.RenderPageSlices,
            setupScroll=function(scroll)ctx.common.enableMousePanScroll(scroll);ctx.common.enableScrollInertia(scroll)end,
            notify=function(text,kind)M.ShowTips(text,TipStyle.Color(kind or 'warning'),nil,true)end,
            getState=function() return GD.main and GD.main.equipmentState end,
            change=function(...) return GD.ChangeEquipment(...) end,
            layerInfo=function() return GD.session.run.layer,GD.session.run.bestLayer end,
            changeLayer=function(layer)
                local run=GD.session.run
                local attempt=ctx.battle and ctx.battle.run==run and ctx.battle.petAttempt
                ---@type any
                local petState=run.petState
                local oldFree,oldRemainder,oldSettled=run.free,petState and petState.growthRemainder,attempt and attempt.settled
                if attempt and not attempt.settled then ctx.battle:settlePetAttempt() end
                local ok,message=GD.ChangeEquipmentLayer(layer)
                if not ok then
                    run.free=oldFree
                    if petState then petState.growthRemainder=oldRemainder end
                    if attempt then attempt.settled=oldSettled end
                    return false,message
                end
                M.NewBattle();M.InitScene();ctx.actors.rebuildMonsters();M.RefreshAll()
                ctx.common.gameToast(message,{duration=1.8})
                return true,message
            end,
            changed=function()
                if ctx.battle and M.rt and ctx.battle.player then
                    ctx.battle.evolvedSkills = {}
                    ctx.battle:applyPassives()
                end
                M.RefreshHeroHome()
            end}
        equipmentOptions.hero=M.UsesHeroGear()
        equipmentOptions.confirm=M.ShowChoice
        if equipmentOptions.hero then
            equipmentOptions.modalTop=nil
            equipmentOptions.changed=function(action)
                if ctx.battle and M.rt and ctx.battle.player and action~="dismantle" then
                    ctx.battle.evolvedSkills={}
                    ctx.battle:applyPassives()
                end
                M.RefreshHeroHome()
                M.RefreshTop()
            end
        end
        return equipmentOptions
    end

    function M.CampPetUnlocked()
        if GD.session.mode~="main" or not M.Pets.Unlocked(GD.main and GD.main.bestLayer) then return false end
        return not M.UsesHeroGear() or require("hero_pet_roster").available(GD.main.pets,GD.main.heroResources)
    end

    function api.campOpenState()
        return {warehouse=true,mail=true,pet=M.CampPetUnlocked(),mount=M.UsesHeroGear()==true,
            juling=M.UsesHeroGear() and require("hero_juling").unlocked(GD.main.heroResources.gear) or false,
            gem=M.UsesHeroGear() and require("hero_gems").open(GD.main.heroResources) or false,
            relic=require("hero_relic").open(GD.main.heroResources),
            mark=require("hero_rift").seasonOpen(GD.main.heroResources,require("hero_gear_battle").day()),
            power=require("hero_main_task").claimed(GD.main.heroResources,1206)
                and require("hero_spirit").open(GD.main.heroResources)}
    end

    local function openJuling(farm,onClose)
        local array=require("hero_juling")
        if not array.unlocked(GD.main.heroResources.gear) then
            require("hero_item_access_ui").guide(array.lockHint(),"battle")
            return
        end
        local J=require("hero_juling_ui")
        local page=ctx.pageShown
        local function enter()
            if ctx.pageShown~=page or not M.UsesHeroGear() then return end
            J.open(M.HeroEquipmentOptions(),function()
                if ctx.view.camp then ctx.view.camp.select(nil) end
                M.RefreshPetRedDot()
                M.RefreshHeroHome()
                if onClose then onClose() end
            end,farm)
        end
        if not Loading.wait(ctx.view.root,farm and "灵田" or "五行聚灵阵",{"hero_juling"},enter,
            {J.bg,"image/ui_bg/lingtian.jpg"}) then enter() end
    end

    local function closeCampMail()
        if ctx.view.camp then ctx.view.camp.select(nil) end
    end

    function M.ShowCamp()
        local open=api.campOpenState()
        if not ctx.view.camp then
            ctx.view.camp=require("hero_camp_ui").create(open,function(id)
                if ctx.pageShown~="camp" then return end
                if id=="mail" then
                    M.MailUI=require("hero_mail_ui")
                    M.MailUI.open(M.HeroEquipmentOptions(),closeCampMail,function() M.RefreshCampDot("mail") end)
                elseif id=="warehouse" then
                    M.WarehouseUI=require("hero_warehouse_ui")
                    M.WarehouseUI.open(M.HeroEquipmentOptions(),function()
                        ctx.view.camp.select(nil)
                        M.RefreshPetRedDot()
                    end,M.RefreshPetRedDot)
                elseif id=="mount" then
                    require("hero_mount_ui").open(M.HeroEquipmentOptions(),function()
                        ctx.view.camp.select(nil)
                        M.RefreshPetRedDot()
                    end)
                elseif id=="juling" then
                    openJuling(false)
                elseif id=="power" then
                    M.SpiritUI=require("hero_spirit_ui")
                    M.SpiritUI.open(M.HeroEquipmentOptions(),function()
                        ctx.view.camp.select(nil)
                        if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
                        M.RefreshHeroHome()
                    end)
                elseif id=="relic" then
                    require("hero_relic_ui").open(M.HeroEquipmentOptions(),function()
                        ctx.view.camp.select(nil)
                        M.RefreshPetRedDot()
                        M.RefreshHeroHome()
                    end)
                elseif id=="gem" then M.OpenHeroDestination("equipmentGems")
                elseif id=="mark" then M.OpenHeroDestination("marks")
                elseif id=="pet" then M.OpenHeroDestination(id) end
            end,function(id)
                if id=="juling" then return openJuling(false) end
                if id=="gem" and M.UsesHeroGear() then
                    require("hero_item_access_ui").guideLocked("equipmentGems")
                    return
                end
                if id=="relic" then
                    require("hero_item_access_ui").guideLocked("seek")
                    return
                end
                if id=="mark" or id=="power" then
                    require("hero_item_access_ui").guideLocked(id=="mark" and "marks" or "powerTrain")
                    return
                end
                if id=="pet" then
                    require("hero_item_access_ui").guide("征战达到 "..require("hero_campaign").label(M.Pets.config.unlockLayer).." 后开启灵宠","battle")
                    return
                end
                M.ShowWarning("暂未开放",nil,nil,true)
            end,ctx.common.bindPressFeedback,ctx.common.enableMousePanScroll,ctx.height,GEO.tabsTop)
            ctx.view.page_camp:AddChild(ctx.view.camp.root)
        end
        ctx.view.camp.select(nil)
        ctx.view.camp.setUnlocked("pet",open.pet)
        ctx.view.camp.setUnlocked("mount",open.mount)
        ctx.view.camp.setUnlocked("gem",open.gem)
        ctx.view.camp.setUnlocked("power",open.power)
        ctx.view.camp.setUnlocked("juling",open.juling)
        ctx.view.camp.setUnlocked("mark",open.mark)
        ctx.view.camp.setUnlocked("relic",open.relic)
        M.RefreshPetRedDot()
    end

    local function townRemaining()
        return require("hero_coupon_shop").remaining(GD.main.heroResources)
    end

    local function refreshTown()
        local town=ctx.view.town
        if not town then return end
        local shop=require("hero_coupon_shop")
        local available=townRemaining()==0
        if town.open.treasure~=available then town.setUnlocked("treasure",available) end
        town.dots.treasure:SetVisible(shop.canClaim(GD.main.heroResources,require("hero_gear_battle").day()))
        local st=GD.main.heroResources
        local _,_,open=require("hero_skill").artifact(st)
        if town.open.relic~=open then town.setUnlocked("relic",open) end
        local treasures,parts,formation=require("hero_duobao").dots(st)
        town.dots.relic:SetVisible(treasures or parts or formation)
        local tower=require("hero_tower")
        local ready=tower.unlocked(st)
        if town.open.tower~=ready then town.setUnlocked("tower",ready) end
        town.dots.tower:SetVisible(ready and tower.pending(st))
        local palace=require("hero_yuxu")
        local enabled=palace.unlocked(st)
        if town.open.palace~=enabled then town.setUnlocked("palace",enabled) end
        town.dots.palace:SetVisible(enabled and palace.dot(st))
        local library=require("hero_library")
        local available=library.unlocked(st)
        if town.open.library~=available then town.setUnlocked("library",available) end
        town.dots.library:SetVisible(available and library.dot(st))
    end

    local function placeTownTabs(left,geo)
        ctx.view.tabBar:SetStyle{left=left,top=geo.tabsTop,height=GEO.TABS_H+geo.bottomInset,
            paddingBottom=geo.bottomInset}
    end

    local function layoutTown(w,h,geo)
        local panel=ctx.view.page_town
        panel:SetStyle{width=w,height=h}
        placeTownTabs(math.floor((w-W)/2)-GEO.OX,geo)
        if ctx.view.town and panel.townW==w and panel.townH==h then return end
        panel.townW,panel.townH=w,h
        panel:ClearChildren()
        local function locked(key)
            if key=="tower" then M.ShowWarning(require("hero_tower").hint(),nil,nil,true);return end
            if key=="library" then M.ShowWarning(require("hero_library").lockHint(),nil,nil,true);return end
            if key=="palace" then M.ShowWarning(require("hero_yuxu").lockHint(),nil,nil,true);return end
            if key=="relic" then M.ShowWarning(require("hero_arrival").hint(GD.main.heroResources),nil,nil,true);return end
            local left=key=="treasure" and townRemaining()
            local hint=left and ("再完成 "..left.." 条主线任务后开放") or "暂未开放"
            M.ShowWarning(hint,nil,nil,true)
        end
        local _,_,open=require("hero_skill").artifact(GD.main.heroResources)
        ctx.view.town=require("hero_town_ui").create(w,h,geo,{treasure=townRemaining()==0,relic=open,
            library=require("hero_library").unlocked(GD.main.heroResources),
            tower=require("hero_tower").unlocked(GD.main.heroResources),palace=require("hero_yuxu").unlocked(GD.main.heroResources)},
            function(key)if ctx.pageShown=="town" then M.OpenHeroDestination(key=="relic" and "duobao" or key) end end,
            locked,ctx.common.bindPressFeedback)
        panel:AddChild(ctx.view.town.root)
        refreshTown()
    end

    local function showTown()
        local panel=ctx.view.page_town
        if not panel.watchTown then
            panel.watchTown=GEO.watchViewport(layoutTown)
            local elapsed=0
            function panel:Update(dt)
                if ctx.pageShown~="town" then return end
                self.watchTown()
                elapsed=elapsed+dt
                if elapsed>=1 then elapsed=0;refreshTown() end
            end
        end
        panel.watchTown(true)
        ctx.view.town.select(nil)
        refreshTown()
    end

    -- 秘境选层整页覆盖原舞台。仅 SetVisible(false) 仍会让 UI.Update 遍历后台滚动列表。
    local function parkRiftBackground(opt)
        local root,stage=opt.root,ctx.view.stage
        if not stage or stage.parent~=root then return end
        for index,child in ipairs(root.children) do
            if child==stage then
                local onClose=opt.onClose
                opt.onClose=function()
                    opt.onClose=onClose
                    if ctx.view.root==root and ctx.view.stage==stage and not stage.parent then
                        root:InsertChild(stage,index)
                    end
                    if onClose then onClose() end
                end
                root:RemoveChild(stage)
                return
            end
        end
    end

    function M.OpenHeroDestination(id,key,anchor,onClose)
        local function optionsForPage()
            local opt=M.HeroEquipmentOptions()
            opt.sourceBack=onClose
            return opt
        end
        if id=="adventure" and M.UsesHeroGear() and Loading.wait(ctx.view.root,"历练",
            {"hero_camp","monster_icon","hero_skills"},function() M.OpenHeroDestination(id,key,anchor) end) then return end
        if id=="town" then
            if ctx.pageShown=="town" then return end
            if not M.UsesHeroGear() then M.ShowWarning("请在主线实时战斗中使用");return end
            M.ShowPage("town")
            return
        end
        if id=="camp" and not M.UsesHeroGear() then id="legacyCamp" end
        local adventure=id=="adventure" and M.UsesHeroGear()
            and require("hero_rift_ui").menu(M,ctx.common.bindPressFeedback)
        if HeroHome.menu(ctx.view.stage,id,M.OpenHeroDestination,GEO.tabsTop,adventure,ctx.view.focusTab) then return end
        local active=GD.session.mode=="main" and M.realtimeMode() and M.EquipmentEnabled()
        if id=="profile" and active and M.UsesHeroGear() then
            M.ProfileUI=require("hero_profile_ui")
            local opt=optionsForPage()
            opt.syncPortrait=ctx.view.syncHome
            opt.readIdentity=ctx.view.readIdentity
            opt.titleChanged=function()
                if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
                M.RefreshHeroHome()
            end
            opt.mountSettings=ctx.settings.mountSettings
            opt.copyId=ctx.settings.copyId
            M.ProfileUI.open(opt,key)
        elseif id=="equipmentGems" and M.UsesHeroGear() then
            local opt=M.HeroEquipmentOptions()
            opt.gemSlot=key
            opt.topInset,opt.bottomInset=GEO.sysTopInset,GEO.bottomInset
            opt.gemChanged=function()
                M.RefreshPetRedDot()
                if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
            end
            require("hero_gem_ui").open(opt,function()
                if ctx.view.camp then ctx.view.camp.select(nil) end
                M.RefreshPetRedDot()
                M.RefreshHeroHome()
                if onClose then onClose() end
            end)
        elseif id=="tower" and M.UsesHeroGear() then
            if M.RiftUI and M.RiftUI.active() then return end
            local opt=M.HeroEquipmentOptions()
            opt.topInset,opt.bottomInset=GEO.sysTopInset,GEO.bottomInset
            opt.onClose=function()
                if ctx.view.town then ctx.view.town.select(nil);refreshTown() end
                if onClose then onClose() end
            end
            M.RiftUI=require("hero_tower_ui")
            M.RiftUI.open(opt,M)
        elseif (id=="farm" or id=="juling") and M.UsesHeroGear() then
            openJuling(id=="farm",onClose)
        elseif id=="arena" and M.UsesHeroGear() then
            if not active then M.ShowWarning("请在主线实时战斗中使用");return end
            if M.RiftUI and M.RiftUI.active() then return end
            local arena=require("hero_arena")
            if arena.unlocked(GD.main.heroResources) and Loading.wait(ctx.view.root,"封神擂台",{"hero_juling"},
                function() M.OpenHeroDestination(id,key,anchor,onClose) end,nil,"arena") then return end
            local opt=M.HeroEquipmentOptions()
            local name=opt.root:FindById("home_nickname")
            local api,hint=arena.mainSession(GD,name and name.props.text)
            if not api then opt.notify(hint);return end
            -- 与牧场共用历练弹窗的暂停、关页和消息层级。
            M.RiftUI=require("hero_arena_ui")
            opt.arenaClosed=function()
                M.RefreshHeroHome();M.RefreshTop()
                if onClose then onClose() end
            end
            M.RiftUI.open(opt,api)
        elseif (id=="rift" or id=="pasture" or id=="marks" or id=="abyss" or id=="invasion" or id=="crusade") and M.UsesHeroGear() then
            M.RiftUI=id=="crusade" and require("hero_crusade_ui") or id=="invasion" and require("hero_invasion_ui") or
                id=="pasture" and require("hero_pasture_ui") or require("hero_rift_ui")
            local opt=optionsForPage()
            if id=="rift" or id=="abyss" then opt.onClose=onClose end
            opt.topInset,opt.bottomInset=GEO.sysTopInset,GEO.bottomInset
            opt.onMarksChanged=function()
                if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
            end
            if id=="marks" then
                opt.markPage=key=="markMastery" and "mastery" or key=="rebuild" and "rebuild" or nil
                opt.onClose=function()
                    if ctx.view.camp then ctx.view.camp.select(nil) end
                    if onClose then onClose() end
                end
            end
            if id=="abyss" then opt.sourcePage=key end
            if id=="rift" then
                if key=="normal" or key=="riftShop" then opt.normalRift=true end
                opt.sourcePage=key
                if key=="exchange" then opt.huntSelection=anchor end
            end
            local openingRift=id=="rift" and not M.RiftUI.active()
            M.RiftUI.open(opt,M,(id=="marks" or id=="abyss") and id or nil)
            if openingRift and M.RiftUI.active() then parkRiftBackground(opt) end
        elseif (id=="palace" or id=="library") and M.UsesHeroGear() then
            local page=id=="library" and require("hero_library_ui") or require("hero_yuxu_ui")
            page.open(M.HeroEquipmentOptions(),M,function(changed,destination)
                if changed then
                    if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
                    M.RefreshAll()
                end
                if ctx.view.town then ctx.view.town.select(nil);refreshTown() end
                if destination then M.OpenHeroDestination("rift",destination,anchor,onClose)
                elseif onClose then onClose() end
            end,id=="library" and key or nil)
        elseif id=="duobao" and M.UsesHeroGear() then
            require("hero_duobao_ui").open(M.HeroEquipmentOptions(),function(changed)
                if changed then
                    if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
                    M.RefreshAll()
                end
                if ctx.view.town then ctx.view.town.select(nil);refreshTown() end
                if onClose then onClose() end
            end,nil,key=="parts" and 2 or key=="array" and 3 or key=="duobao" and 1 or nil)
        elseif id=="treasure" and M.UsesHeroGear() then
            require("hero_coupon_ui").open(M.HeroEquipmentOptions(),function()
                if ctx.view.town then ctx.view.town.select(nil);refreshTown() end
                if onClose then onClose() end
            end,tonumber(key))
        elseif id=="currency_tip" and active and M.UsesHeroGear() then
            require("hero_item_access_ui").detail(ctx.view.root,key,anchor)
        elseif id=="currency" and active and M.UsesHeroGear() then
            require("hero_item_access_ui").open(M.HeroEquipmentOptions(),key)
        elseif id=="task" then
            local row=ctx.view.taskRows[1]
            if row and row.item then row.activate() end
        elseif id=="auto" then
            if not active or not M.UsesHeroGear() then M.ShowWarning("请在主线实时战斗中使用");return end
            M.AutoUI=require("hero_auto_ui")
            M.AutoUI.open(optionsForPage())
        elseif id=="world" and active and M.UsesHeroGear() then
            M.EquipmentUI.World.open(optionsForPage())
        elseif id=="advance" and active and M.UsesHeroGear() then
            M.RealmUI=require("hero_realm_ui")
            M.RealmUI.open(optionsForPage())
        elseif id=="wing" and active and M.UsesHeroGear() then
            M.WingUI=require("hero_wing_ui")
            M.WingUI.open(optionsForPage())
        elseif id=="advance" or id=="world" or id=="wing" then
            M.ShowWarning(({advance="进阶",world="天命等级",wing="羽翼"})[id].."暂未开放",nil,nil,true)
        elseif id=="pendingGear" or id=="slot" or id=="layer" then
            if not active or (id~="layer" and not M.UsesHeroGear()) then
                M.ShowWarning("请在主线实时战斗中使用",nil,nil,true)
                return
            end
            local options=M.HeroEquipmentOptions()
            if id=="layer" then
                M.EquipmentUI.OpenLayerSelect(options)
                return
            end
            if ctx.pageShown~="battle" then M.ShowPage("battle") end
            local compare=require("hero_compare")
            local model=require("hero_gear_view").state()
            local slot=id=="slot" and key or nil
            local item=compare.nextPending(model.pending,slot)
            if item then
                options.sourceBack=onClose
                compare.tick(options,nil,item.id)
            elseif not slot then
                options.notify("暂无待处理装备，继续征战可获得装备","info")
                if onClose then M.ActivityUI.returnToAssistant(onClose) end
            elseif model.equipped[slot] then compare.tick(options,nil,model.equipped[slot],true)
            else options.notify("尚未获得"..ctx.view.homeSlots[slot].label,"info") end
        else
            M.ShowPage(id)
        end
    end

    local function switchTab(key)
        if key=="battle" and ctx.pageShown=="battle" and M.rt and M.rt.command and M.UsesHeroGear() then
            if not M.CanShowDrops() or M.EquipmentUI.ComparingDrop() or ctx.view.manualEquipFlight then return end
            local action=require("hero_battle_key").press(M.rt,GD.main.heroResources)
            if action=="short" then
                M.rt.energyPrompted=nil
            elseif action=="boss" then
                ctx.view.roomProgress.open()
            elseif action=="wait" then
                ctx.common.gameToast("接敌后可攻击",{duration=1})
            end
            return
        end
        local skill=ctx.view.page_shentong
        if ctx.pageShown=="shentong" then
            if key=="skill" or skill:FindById("shentong_modal") then return end
            if key~="adventure" then
                skill.leaveSkill(function() M.OpenHeroDestination(key) end)
                return
            end
        end
        M.OpenHeroDestination(key)
    end

    function api.buildBottomTabs()
        local bar=UI.Row{id="home_tabs",position="absolute",left=0,top=GEO.tabsTop,width=W,zIndex=2,
            height=GEO.TABS_H+GEO.bottomInset,paddingBottom=GEO.bottomInset,
            backgroundColor={255,239,205,255},
            justifyContent="space-around",alignItems="center"}
        local marker
        ctx.view.tabBtns,ctx.view.selectTab,ctx.view.focusTab,marker=HeroHome.navigation(bar,switchTab,ctx.common.bindPressFeedback,A.ui_red_dot)
        ctx.view.syncBattleKey=require("hero_battle_key_view").attach(bar,ctx.view.tabBtns.battle,marker,ctx.view.syncAutoSpin)
        ctx.view.skillRedDot=ctx.view.tabBtns.skill.dot --[[@as Panel]]
        ctx.view.petRedDot=ctx.view.tabBtns.camp.dot --[[@as Panel]]
        ctx.view.tabBar=bar
        bar:SetVisible(ctx.pageShown~="pet")
        return bar
    end

    function M.GMAddEquipmentFixture()
        if not CloudSave.IsLocalPreview() or not CloudSave.IsGM() or not GD.main
            or GD.session.mode~='main' then return false end
        local previous=GD.main.equipmentState
        local fixture,reason=require('local_equipment_fixture').Create(previous)
        if not fixture then ctx.common.gameToast(reason or '生成测试装备失败',{variant='warning'});return false end
        GD.main.equipmentState=fixture
        if not GD.SaveNow() then
            GD.main.equipmentState=previous
            ctx.common.gameToast('保存失败，未生成测试装备',{variant='warning'});return false
        end
        if ctx.battle and M.rt and ctx.battle.player then
            ctx.battle.evolvedSkills={}
            ctx.battle:applyPassives()
        end
        M.RefreshAttr();M.RefreshTop()
        ctx.common.gameToast('已生成八件测试装备、八种 1 级符文各 20 个和 1000 符文精华');return true
    end

    -- GM：给英雄资源账本加灵晶（测试期入口）。
    function M.GMAddCrystals(amount)
        if not CloudSave.IsGM() or GD.session.mode~='main' then return false end
        local save=require("hero_resource_save")
        local rules=require("hero_resources_config").rules
        local ok,newSection=pcall(function()
            local st=GD.main
            local state=save.read(st)
            if not state then return nil end
            local key=tostring(math.tointeger(rules.crystalItemId))
            state.items[key]=(state.items[key] or 0)+amount
            return save.stage(st,state).heroResources
        end)
        if not ok or not newSection then
            ctx.common.gameToast('灵晶增加失败（需已初始化战斗资源段）',{variant='warning'});return false
        end
        local previous=GD.main.heroResources
        GD.main.heroResources=newSection
        if not GD.SaveNow() then
            GD.main.heroResources=previous
            ctx.common.gameToast('保存失败，未增加灵晶',{variant='warning'});return false
        end
        print("[gm] 灵晶 +"..amount)
        M.RefreshHeroHome()
        ctx.common.gameToast('灵晶 +'..GD.fmtNum(amount))
        return true
    end

    function buildPage.shentong()
        local page=require("hero_fullscreen").mount(UI.Panel{id="hero_shentong",position="absolute",
            top=0,left=0,width=W,height=ctx.height,onClick=function()end})
        page.skillBottom=GEO.tabsTop
        page.skillTop=math.max(GEO.sysTopInset,GEO.menuBottomInset-125,0)
        return page
    end
    local function cityPage(id,color)
        return UI.Panel{id=id,position="absolute",left=-GEO.OX,top=0,width=ctx.width,height=ctx.height,
            alignItems="center",backgroundColor=color,coversScreen=true}
    end
    function buildPage.camp() return cityPage("camp_page","#B9EAF5") end
    function buildPage.town() return cityPage("town_page","#b9e5ff") end
    function buildPage.pet()
        M.PetUI=require("pet_ui")
        return M.PetUI.Build{
            root=ctx.view.root,sw=ctx.width,sh=ctx.height,
            back=function() M.ShowPage(M.UsesHeroGear() and "camp" or "battle") end,
            bindPressFeedback=ctx.common.bindPressFeedback,
            setupScroll=function(scroll)ctx.common.enableMousePanScroll(scroll);ctx.common.enableScrollInertia(scroll)end,
            notify=function(message,kind)M.ShowTips(message,TipStyle.Color(kind or 'warning'),nil,true)end,
            changed=function(formation)
                M.RefreshPetRedDot()
                if formation then M.RefreshPetMascot() end
            end}
    end

    function M.ShowPage(id,openSummon,preparingHome,sourceBack)
        -- 历史页名仍可能来自返回路径，统一回到可用页面。
        if id=="skill_tree" or id=="evolution" then id="skill" end
        if id~="battle" and id~="attr" and id~="skill" and not buildPage[id] then id="battle" end
        -- 首次排版发生在加载遮罩下，只有玩家主动切页时才取消等待。
        if not preparingHome then Loading.cancel() end
        if M.WarehouseUI then M.WarehouseUI.close() end
        if M.MailUI then M.MailUI.close() end
        if M.RiftUI then M.RiftUI.close() end
        if M.SpiritUI then M.SpiritUI.close() end
        if M.ActivityUI then M.ActivityUI.close();M.ActivityUI.tick(false) end
        if M.AutoUI then M.AutoUI.close() end
        if M.RealmUI then M.RealmUI.close() end
        if M.WingUI then M.WingUI.close() end
        if M.ProfileUI then M.ProfileUI.close() end
        require("hero_coupon_ui").close()
        require("hero_duobao_ui").close()
        require("hero_yuxu_ui").close()
        require("hero_library_ui").close()
        if ctx.view.root then require("hero_item_access_ui").close(ctx.view.root) end
        if M.EquipmentUI then M.EquipmentUI.World.close() end
        if id=="battle" and (GD.session.mode~="main" or not M.EquipmentEnabled() or not M.realtimeMode()) then id="attr" end
        if id=="skill" or id=="shentong" then
            local actor=M.UsesHeroGear() and GD.main.heroResources.actor
            local c=require("hero_skill_config")
            if actor and tonumber(actor.profession)==c.job then
                if tonumber(actor.level)<c.level then
                    M.ShowWarning("角色达到"..c.level.."级解锁神通",nil,nil,true)
                    return
                end
                id="shentong"
            else
                M.ShowWarning("请在主线征战中使用神通",nil,nil,true)
                return
            end
        end
        if id=='pet' and not M.CampPetUnlocked() then
            M.ShowWarning("通关 2-3 并领取主线首宠后开放",nil,nil,true);return
        end
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        if id == "arena" then
            local need = assert(GD.cfg.arena.unlockLayer, "竞技场缺少解锁层数")
            if (GD.main and GD.main.bestLayer or 0) < need then
                M.ShowWarning("主线达到 "..require("hero_campaign").label(need).." 后解锁竞技场。", nil, nil, true)
                return
            end
        end
    ]====]
        if id == "rank" and not RankCounters.Unlocked(GD.main and GD.main.bestLayer) then
            M.ShowWarning("主线达到 "..require("hero_campaign").label(RankCounters.unlockLayer).." 后解锁排行榜。", nil, nil, true)
            return
        end
        -- 解锁检查通过后才下载，保留原页面，取消/重试时不提前改选中页或清空内容。
        local title,groups
        if id=="camp" then title,groups="洞府",require("hero_camp_ui").atlases
        elseif id=="town" then title,groups="主城",require("hero_town_ui").atlases
        elseif id=="shentong" then title,groups="神通",{"hero_skills"} end
        if groups and Loading.wait(ctx.view.root,title,groups,function() M.ShowPage(id,openSummon,nil,sourceBack) end) then return end
        local function backToSource()
            M.ShowPage("battle")
            sourceBack()
        end
        local pt0 = time:GetElapsedTime()
        if id ~= ctx.pageShown then
            M.CloseSkillTip()
            if ctx.pageShown=="battle" then M.ClearDropFlights() end
        end
        if id ~= "attr" then
            for _, row in pairs(ctx.view.attrRows or {}) do row.flash:Stop() end
        end
        if id=="shentong" and ctx.pageShown~="shentong" then
            ctx.view.shentongReturnPage=ctx.pageShown
        end
        if ctx.pageShown=="pet" and id~="pet" then M.PetUI.StopEntry();M.PetUI.roster.sourceBack=nil end
        if ctx.pageShown=="town" and id~="town" then placeTownTabs(0,GEO) end
        if id~="battle" then parkPages(false) end
        ensurePage(id)
        ctx.pageShown = id
        if ctx.view.tabBar then ctx.view.tabBar:SetVisible(id~="pet") end
        if ctx.view.page_camp then
            ctx.view.page_camp:SetVisible(id=="camp")
            if id=="camp" then M.ShowCamp() end
        end
        if ctx.view.page_town then ctx.view.page_town:SetVisible(id=="town") end
        if id=="town" then showTown() end
        if ctx.view.page_shentong then
            ctx.view.page_shentong:SetVisible(id=="shentong")
            if id=="shentong" then
                local skillView=require("hero_skill_ui").show(ctx.view.page_shentong,{
                    planReady=function()
                        if ctx.pageShown~="shentong" or GD.session.mode~="main"
                            or M.RiftUI and M.RiftUI.active and M.RiftUI.active() then return false end
                        return not M.rt or M.rt.state=="advance" or M.rt.state=="stageClear" or M.rt.state=="bossReady"
                    end,
                    back=sourceBack and backToSource or function() M.ShowPage(ctx.view.shentongReturnPage or "battle") end,
                    bindPressFeedback=ctx.common.bindPressFeedback,
                    access=M.HeroEquipmentOptions(),
                    tip=function(s) M.ShowWarning(s,nil,nil,true) end,
                    confirm=M.ShowChoice,refresh=function()
                        if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
                        M.RefreshAll()
                    end},openSummon=="peak")
                if sourceBack then skillView.sourcePage=openSummon end
                if openSummon=="runeSummon" and skillView.view.runeOpen then require("hero_rune_ui").summon(skillView,nil,nil,sourceBack and backToSource) end
                if openSummon=="resonance" and skillView.view.runeOpen then require("hero_rune_ui").book(skillView) end
                if openSummon=="plans" or openSummon=="recommend" then
                    require("hero_skill_plans_ui").open(skillView,nil,openSummon=="recommend")
                end
            else
                ctx.view.page_shentong.leaveSkill=nil
                ctx.view.page_shentong:ClearChildren()
            end
        end
        if ctx.view.equipArea then M.LayoutHome(id) end
        for _,pid in ipairs({"battle","attr","pet","rank"}) do
            if ctx.view["page_" .. pid] then
                ctx.view["page_" .. pid]:SetVisible(pid == id)
            end
        end
        if id=="battle" then parkPages(true) end
        if id=="attr" then M.RefreshAttrImmediate() else M.RefreshHeroPanel() end
        local pt1 = time:GetElapsedTime()
        local group={camp="camp",pet="camp",shentong="skill",town="town",rank="town"}
        ctx.view.selectTab(group[id] or "battle")
        M.RefreshHeroHome()
        M.RefreshTasks()
        local pt2 = time:GetElapsedTime()
        if id == "rank" then M.RefreshRank() end
        if id=='pet' then
            M.PetUI.roster.sourceBack=sourceBack and backToSource or nil
            M.PetUI.OnShown()
            if openSummon=="pet" or openSummon=="petBook" then
                require("hero_pet_ui").openTab(M.PetUI.roster,openSummon=="pet" and 2 or 3)
            end
        end
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        if id == "arena" then M.RefreshArena() end
    ]====]
        print(string.format("[perf] ShowPage(%s) visible=%.1fms tabs=%.1fms refresh=%.1fms total=%.1fms",
            id, (pt1 - pt0) * 1000, (pt2 - pt1) * 1000,
            (time:GetElapsedTime() - pt2) * 1000, (time:GetElapsedTime() - pt0) * 1000))
    end
end
