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

    ctx.pageShown = "attr"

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
        for _,id in ipairs({"skill","skill_tree","pet","evolution","monster_atlas","rank",
            "battle_test","battle_test_scenarios","battle_test_custom","auto_push_settings"}) do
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
        return GD.session.mode=="main" and not ctx.battleTestActive and GD.main and GD.main.heroResources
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

    function M.FlyDropToBag(origin,visual)
        if not origin or not M.CanShowDrops() then return false end
        local tab=ctx.view.tabBtns and ctx.view.tabBtns.camp and ctx.view.tabBtns.camp.btn
        local to=tab and tab:GetAbsoluteLayoutForHitTest()
        if to and to.w>0 and to.h>0 then
            return M.SkillPointFly.Play(ctx.view.equipmentFlights,UI,ctx.view.root,origin.x,origin.y,
                to.x+to.w/2,to.y+to.h/2,nil,visual)
        end
        return false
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
                if route.page=="bag" then
                    if ctx.pageShown=="bag" then M.EquipmentUI.RefreshBag()
                    else M.OpenHeroDestination("bag") end
                elseif route.page=="battle" then
                    if ctx.pageShown~="battle" then M.ShowPage("battle") end
                    if not route.stage then ctx.common.gameToast("击败怪物获得装备后，可在行囊中分解。",{duration=2}) end
                end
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
                if ctx.pageShown=="bag" then M.EquipmentUI.RefreshBag() end
                M.RefreshTop()
            end
        end
        return equipmentOptions
    end

    function M.CampPetUnlocked()
        return GD.session.mode=="main" and (M.Pets.Unlocked(GD.main and GD.main.bestLayer)
            or (M.PetUI.testState and CloudSave.IsGM()))==true
    end

    function api.campOpenState()
        return {warehouse=true,pet=M.CampPetUnlocked(),mount=M.UsesHeroGear()==true,
            juling=M.UsesHeroGear() or false,
            gem=M.UsesHeroGear() and require("hero_gems").open(GD.main.heroResources) or false,
            relic=require("hero_relic").open(GD.main.heroResources),
            mark=require("hero_rift").seasonOpen(GD.main.heroResources,require("hero_gear_battle").day()),
            power=require("hero_main_task").claimed(GD.main.heroResources,1206)
                and require("hero_spirit").open(GD.main.heroResources)}
    end

    local function openJuling(farm)
        local J=require("hero_juling_ui")
        local page=ctx.pageShown
        local function enter()
            if ctx.pageShown~=page or not M.UsesHeroGear() then return end
            J.open(M.HeroEquipmentOptions(),function()
                if ctx.view.camp then ctx.view.camp.select(nil) end
                M.RefreshPetRedDot()
                M.RefreshHeroHome()
            end,farm)
        end
        if not Loading.wait(ctx.view.root,farm and "灵田" or "五行聚灵阵",{"hero_juling"},enter,
            {J.bg,"image/ui_bg/lingtian.jpg"}) then enter() end
    end

    function M.ShowCamp()
        local open=api.campOpenState()
        if not ctx.view.camp then
            ctx.view.camp=require("hero_camp_ui").create(open,function(id)
                if ctx.pageShown~="camp" then return end
                if id=="warehouse" then
                    M.WarehouseUI=require("hero_warehouse_ui")
                    M.WarehouseUI.open(M.HeroEquipmentOptions(),function()
                        ctx.view.camp.select(nil)
                        M.RefreshPetRedDot()
                    end,M.RefreshPetRedDot)
                elseif id=="mount" then
                    require("hero_mount_ui").open(M.HeroEquipmentOptions(),function()
                        ctx.view.camp.select(nil)
                        M.RefreshPetRedDot()
                    end,function()
                        M.OpenHeroDestination("library")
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
                    require("hero_item_access_ui").guide("征战达到第"..M.Pets.config.unlockLayer.."层后开启灵宠","battle")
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
            if key=="library" then M.ShowWarning("完成 "..require("hero_library").rule.tasks.." 条主线任务后开放",nil,nil,true);return end
            if key=="palace" then M.ShowWarning("完成 "..require("hero_yuxu").rule.tasks.." 条主线任务后开放",nil,nil,true);return end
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
            local opt=M.HeroEquipmentOptions()
            opt.syncPortrait=ctx.view.syncHome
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
            end)
        elseif id=="tower" and M.UsesHeroGear() then
            if M.RiftUI and M.RiftUI.active() then return end
            local opt=M.HeroEquipmentOptions()
            opt.topInset,opt.bottomInset=GEO.sysTopInset,GEO.bottomInset
            opt.onClose=function()
                if ctx.view.town then ctx.view.town.select(nil);refreshTown() end
            end
            M.RiftUI=require("hero_tower_ui")
            M.RiftUI.open(opt,M)
        elseif (id=="farm" or id=="juling") and M.UsesHeroGear() then
            openJuling(id=="farm")
        elseif id=="arena" and M.UsesHeroGear() then
            if not active then M.ShowWarning("请在主线实时战斗中使用");return end
            if M.RiftUI and M.RiftUI.active() then return end
            local arena=require("hero_arena")
            if arena.unlocked(GD.main.heroResources) and Loading.wait(ctx.view.root,"封神擂台",{},
                function() M.OpenHeroDestination(id,key,anchor) end,nil,"arena") then return end
            local opt=M.HeroEquipmentOptions()
            local name=opt.root:FindById("home_nickname")
            local api,hint=arena.mainSession(GD,name and name.props.text)
            if not api then opt.notify(hint);return end
            -- 与牧场共用历练弹窗的暂停、关页和消息层级。
            M.RiftUI=require("hero_arena_ui")
            opt.arenaClosed=function() M.RefreshHeroHome();M.RefreshTop() end
            M.RiftUI.open(opt,api)
        elseif (id=="rift" or id=="pasture" or id=="marks" or id=="abyss" or id=="invasion") and M.UsesHeroGear() then
            M.RiftUI=id=="invasion" and require("hero_invasion_ui") or
                id=="pasture" and require("hero_pasture_ui") or require("hero_rift_ui")
            local opt=M.HeroEquipmentOptions()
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
                if destination then M.OpenHeroDestination("rift",destination,anchor) end
            end,id=="library" and key or nil)
        elseif id=="duobao" and M.UsesHeroGear() then
            require("hero_duobao_ui").open(M.HeroEquipmentOptions(),function(changed)
                if changed then
                    if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
                    M.RefreshAll()
                end
                if ctx.view.town then ctx.view.town.select(nil);refreshTown() end
            end,nil,key=="parts" and 2 or key=="array" and 3 or key=="duobao" and 1 or nil)
        elseif id=="treasure" and M.UsesHeroGear() then
            require("hero_coupon_ui").open(M.HeroEquipmentOptions(),function()
                if ctx.view.town then ctx.view.town.select(nil);refreshTown() end
            end)
        elseif id=="currency_tip" and active and M.UsesHeroGear() then
            require("hero_item_access_ui").detail(ctx.view.root,key,anchor)
        elseif id=="currency" and active and M.UsesHeroGear() then
            require("hero_item_access_ui").open(M.HeroEquipmentOptions(),key)
        elseif id=="task" then
            local row=ctx.view.taskRows[1]
            if row and row.item then row.panel.props.onClick() end
        elseif id=="auto" then
            if not active or not M.UsesHeroGear() then M.ShowWarning("请在主线实时战斗中使用");return end
            M.AutoUI=require("hero_auto_ui")
            M.AutoUI.open(M.HeroEquipmentOptions())
        elseif id=="world" and active and M.UsesHeroGear() then
            M.EquipmentUI.World.open(M.HeroEquipmentOptions())
        elseif id=="advance" and active and M.UsesHeroGear() then
            M.RealmUI=require("hero_realm_ui")
            M.RealmUI.open(M.HeroEquipmentOptions())
        elseif id=="wing" and active and M.UsesHeroGear() then
            M.WingUI=require("hero_wing_ui")
            M.WingUI.open(M.HeroEquipmentOptions())
        elseif id=="advance" or id=="world" or id=="wing" then
            M.ShowWarning(({advance="进阶",world="天命等级",wing="羽翼"})[id].."暂未开放",nil,nil,true)
        elseif id=="bag" or id=="slot" or id=="layer" then
            if not active or (id~="layer" and not M.UsesHeroGear()) then
                M.ShowWarning("请在主线实时战斗中使用",nil,nil,true)
                return
            end
            local options=M.HeroEquipmentOptions()
            if id=="bag" then
                M.ShowPage(id)
                if ctx.view.page_bag then ctx.view.page_bag:Destroy() end
                options.pageWidth=W;options.bottomInset=GEO.bottomInset
                ctx.view.page_bag=M.EquipmentUI.BuildBag(options)
                ctx.view.stage:AddChild(ctx.view.page_bag)
                M.RefreshSkillRedDot()
            elseif id=="layer" then
                M.EquipmentUI.OpenLayerSelect(options)
            else
                local slot=ctx.view.homeSlots[key]
                local model=require("hero_gear_view").state()
                local compare=require("hero_compare")
                for _,item in ipairs(model.pending) do
                    if item.slot==key then compare.tick(options,nil,item.id);return end
                end
                local worn=model.equipped[key]
                if worn then compare.tick(options,nil,worn,true)
                else options.notify("尚未获得"..slot.label,"info") end
            end
        else
            if id=="monster_atlas" then ctx.view.atlasReturnPage="battle" end
            M.ShowPage(id)
            if id=="pet" and ctx.pageShown=="pet" and GD.main.petGuideState=="legacy"
                and not M.PetUI.testState and not M.PetUI.guide then M.PetUI.OpenGuide(false) end
        end
    end

    local function switchTab(key)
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
        ctx.view.tabBtns,ctx.view.selectTab,ctx.view.focusTab=HeroHome.navigation(bar,switchTab,ctx.common.bindPressFeedback,A.ui_red_dot)
        ctx.view.skillRedDot=ctx.view.tabBtns.skill.dot --[[@as Panel]]
        ctx.view.petRedDot=ctx.view.tabBtns.camp.dot --[[@as Panel]]
        ctx.view.tabBar=bar
        bar:SetVisible(ctx.pageShown~="pet")
        return bar
    end

    function M.RefreshEvolutionTabs()
        if not ctx.view.stage or not ctx.view.tabBar then return end
        ctx.view.tabBar:Destroy();ctx.view.stage:AddChild(api.buildBottomTabs())
        if ctx.pageShown=='evolution'and not M.Evolution.Unlocked(GD.session.run)then M.ShowPage('skill')
        else M.ShowPage(ctx.pageShown)end
        M.RefreshSkillRedDot()
    end

    function M.GMTestEvolutionGuide()
        if not CloudSave.IsGM()or GD.session.mode~='main'or ctx.battleTestActive then return false end
        M.EvolutionUI.OpenGuide(true)
        return true
    end

    function M.GMTestPet()
        if not CloudSave.IsGM() or GD.session.mode~='main' or ctx.battleTestActive then return false end
        M.ShowPage('skill')
        M.PetUI.BeginTest()
        if ctx.view.stage and ctx.view.tabBar then ctx.view.tabBar:Destroy();ctx.view.stage:AddChild(api.buildBottomTabs()) end
        M.ShowPage('pet')
        M.RefreshPetMascot()
        M.PetUI.OpenGuide(true)
        return true
    end

    function M.GMEndPetTest()
        if not CloudSave.IsGM() or not M.PetUI.testState then return false end
        M.PetUI.CloseGuide()
        if ctx.pageShown=='pet' then M.ShowPage('skill') end
        M.PetUI.EndTest()
        M.RefreshPetMascot()
        M.RefreshEvolutionTabs()
        return true
    end

    function M.GMAddEquipmentFixture()
        if not CloudSave.IsLocalPreview() or not CloudSave.IsGM() or not GD.main
            or GD.session.mode~='main' or ctx.battleTestActive then return false end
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

    function M.GMAddSkillBooks()
        if not CloudSave.IsGM()or GD.session.mode~='main'or ctx.battleTestActive then return false end
        local run=GD.session.run
        if #run.bag+10>GD.cfg.global.bagCapacity then ctx.common.gameToast('请先留出10个技能背包空位',{variant='warning'});return false end
        local pool,total={},0
        for _,entry in ipairs(GD.cfg.monsters.boxes[1001])do
            local item=entry.reward and GD.cfg.items[entry.reward[1]]
            if entry.type==GD.cfg.types.drop.single and item and item.type==GD.cfg.types.item.skill_book
                and GD.isDropEntryUnlocked(run,entry)and GD.itemQualityAllowed(run,entry.reward[1])then
                pool[#pool+1]={sid=GD.cfg.skills.byId[item.parameter],weight=entry.prob};total=total+entry.prob
            end
        end
        if total<=0 then return false end
        local oldUid,oldUnread,oldMainUnread,oldExchange=GD.nextUid,run.skillBagUnread,GD.main.skillBagUnread,GD.main.exchangeUnlocked
        local oldDex={};for k,v in pairs(run.dex)do oldDex[k]=v end
        local oldCount=#run.bag
        for _=1,10 do
            local roll=ctx.synthRng:range(1,total)
            for _,item in ipairs(pool)do roll=roll-item.weight;if roll<=0 then assert(GD.addSkillToBag(run,item.sid));break end end
        end
        run.skillBagUnread=true;GD.main.skillBagUnread=true
        if not GD.SaveNow()then
            for i=#run.bag,oldCount+1,-1 do table.remove(run.bag,i)end
            for k in pairs(run.dex)do run.dex[k]=nil end;for k,v in pairs(oldDex)do run.dex[k]=v end
            GD.nextUid=oldUid;run.skillBagUnread=oldUnread;GD.main.skillBagUnread=oldMainUnread;GD.main.exchangeUnlocked=oldExchange
            ctx.common.gameToast('保存失败，未增加技能书',{variant='warning'});return false
        end
        M.RefreshBag();M.RefreshSkillRedDot();M.EvolutionUI.Refresh()
        ctx.common.gameToast('已随机增加10本技能书（本次不触发自动合成）');return true
    end

    -- GM：给英雄资源账本加灵晶（测试期入口）。
    function M.GMAddCrystals(amount)
        if not CloudSave.IsGM() or GD.session.mode~='main' or ctx.battleTestActive then return false end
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

    function M.ShowPage(id,openSummon,preparingHome)
        -- 首次排版发生在加载遮罩下，只有玩家主动切页时才取消等待。
        if not preparingHome then Loading.cancel() end
        if M.WarehouseUI then M.WarehouseUI.close() end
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
        if id=="skill" or (id=="skill_tree" and M.UsesHeroGear()) then
            local actor=M.UsesHeroGear() and GD.main.heroResources.actor
            local c=require("hero_skill_config")
            if actor and tonumber(actor.profession)==c.job then
                if tonumber(actor.level)<c.level then
                    M.ShowWarning("角色达到"..c.level.."级解锁神通",nil,nil,true)
                    return
                end
                id="shentong"
            else id="skill_tree" end
        end
        if id=='gem' and not GD.SkillGemUnlocked(GD.session.run) then
            M.ShowWarning('通关第 '..tostring(GD.cfg.gems.settings.unlockLayer-1)..' 层后解锁技能宝石',nil,nil,true)
            return
        end
        if id=='skill_tree' and not GD.IsSkillTreeUnlocked(GD.session.run) then
            M.ShowWarning(GD.skillTreeUnlockHint,nil,nil,true)
            return
        end
        if id~='pet' then M.PetUI.CancelUpgradeHold() end
        if id=='evolution'and not M.Evolution.Unlocked(GD.session.run)then
            M.ShowWarning('主线达到第 '..tostring(M.Evolution.config.unlockLayer)..' 层后解锁进化',nil,nil,true)
            return
        end
        if id=='pet' and not M.CampPetUnlocked() then
            M.ShowWarning("灵宠尚未解锁",nil,nil,true);return
        end
        if id=='monster_atlas' and not M.MonsterAtlasUI.Unlocked(GD.main and GD.main.bestLayer) then
            M.ShowWarning("妖兽图鉴尚未解锁",nil,nil,true);return
        end
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        if id == "arena" then
            local need = assert(GD.cfg.arena.unlockLayer, "竞技场缺少解锁层数")
            if (GD.main and GD.main.bestLayer or 0) < need then
                M.ShowWarning("主线达到第 " .. tostring(need) .. " 层后解锁竞技场。", nil, nil, true)
                return
            end
        end
    ]====]
        if id == "rank" and not RankCounters.Unlocked(GD.main and GD.main.bestLayer) then
            M.ShowWarning("主线达到第 " .. tostring(RankCounters.unlockLayer) .. " 层后解锁排行榜。", nil, nil, true)
            return
        end
        -- 解锁检查通过后才下载，保留原页面，取消/重试时不提前改选中页或清空内容。
        local title,groups
        if id=="camp" then title,groups="洞府",require("hero_camp_ui").atlases
        elseif id=="town" then title,groups="主城",require("hero_town_ui").atlases
        elseif id=="shentong" or id=="skill_tree" then title,groups="神通",{"hero_skills"}
        elseif id=="monster_atlas" then title,groups="妖兽图鉴",{"monster_icon"} end
        if groups and Loading.wait(ctx.view.root,title,groups,function() M.ShowPage(id,openSummon) end) then return end
        if id~='pet' and M.PetUI.guide then M.PetUI.CloseGuide() end
        local pt0 = time:GetElapsedTime()
        if ctx.battleTestActive and id ~= "battle_test" then M.StopBattleTest() end
        if id ~= ctx.pageShown then
            ctx.inventory.cancelActiveDrag()
            M.CloseSkillTip()
            if ctx.pageShown=="battle" then M.ClearDropFlights() end
        end
        if id ~= "attr" then
            for _, row in pairs(ctx.view.attrRows or {}) do row.flash:Stop() end
        end
        if id ~= 'skill_tree' then
            M.SkillPointFly.Clear(ctx.view.skillPointFlights)
            ctx.view.pendingSkillPointFlights={}
            M.SkillTreeUI.CancelPendingPoints()
        end
        if id=="shentong" and ctx.pageShown~="shentong" then
            ctx.view.shentongReturnPage=ctx.pageShown
        end
        if ctx.pageShown=="pet" and id~="pet" then M.PetUI.StopEntry() end
        if ctx.pageShown=="town" and id~="town" then placeTownTabs(0,GEO) end
        if id~="battle" then parkPages(false) end
        ctx.pageShown = id
        if ctx.view.tabBar then ctx.view.tabBar:SetVisible(id~="pet") end
        if ctx.view.page_camp then
            ctx.view.page_camp:SetVisible(id=="camp")
            if id=="camp" then M.ShowCamp() end
        end
        ctx.view.page_town:SetVisible(id=="town")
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
                    back=function() M.ShowPage(ctx.view.shentongReturnPage or "battle") end,
                    bindPressFeedback=ctx.common.bindPressFeedback,
                    access=M.HeroEquipmentOptions(),
                    tip=function(s) M.ShowWarning(s,nil,nil,true) end,
                    confirm=M.ShowChoice,refresh=function()
                        if ctx.battle and ctx.battle.heroGear then require("hero_skill_battle").sync(ctx.battle) end
                        M.RefreshAll()
                    end},openSummon=="peak")
                if openSummon=="runeSummon" and skillView.view.runeOpen then require("hero_rune_ui").summon(skillView) end
                if openSummon=="resonance" and skillView.view.runeOpen then require("hero_rune_ui").book(skillView) end
                if openSummon=="plans" or openSummon=="recommend" then
                    require("hero_skill_plans_ui").open(skillView,nil,openSummon=="recommend")
                end
            else
                ctx.view.page_shentong.leaveSkill=nil
                ctx.view.page_shentong:ClearChildren()
            end
        end
        if ctx.view.atlasSceneDismiss then ctx.view.atlasSceneDismiss:SetVisible(id == "monster_atlas") end
        -- The evolution prototype is taller than the original pages. Keep the
        -- equipped combat slots above its frame instead of clipping their bottom.
        if ctx.view.equipArea then
            local tall=(id=='evolution' and ctx.view.page_evolution)
            M.LayoutHome(id,tall)
        end
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        for _, pid in ipairs({ "attr", "skill", "gem", "rank", "arena", "battle_test", "battle_test_scenarios", "battle_test_custom", "auto_push_settings" }) do
    ]====]
        for _, pid in ipairs({ "battle", "attr", "bag", "pet", "skill", "skill_tree", "gem", "rank", "evolution", "monster_atlas", "battle_test", "battle_test_scenarios", "battle_test_custom", "auto_push_settings" }) do
            if ctx.view["page_" .. pid] then
                ctx.view["page_" .. pid]:SetVisible(pid == id or (pid=='skill_tree' and id=='gem'))
            end
        end
        if id=="battle" then parkPages(true) end
        M.RefreshHeroPanel()
        M.SkillTreeUI.SetTreeContentVisible(id=='skill_tree')
        M.RefreshSkillGemAccess()
        if ctx.view.skillTreeTab and ctx.view.skillGemTab then
            ctx.view.skillTreeTab:SetStyle{backgroundColor=id=='skill_tree' and {195,66,42,255} or {248,230,201,255},
                borderColor=id=='skill_tree' and {135,50,27,255} or {169,127,84,255},
                backgroundGradient={type='linear',direction='to-bottom',
                    from=id=='skill_tree' and {232,107,75,255} or {255,247,230,255},
                    to=id=='skill_tree' and {173,47,31,255} or {231,201,160,255}}}
            ctx.view.skillGemTab:SetStyle{backgroundColor=id=='gem' and {195,66,42,255} or {248,230,201,255},
                borderColor=id=='gem' and {135,50,27,255} or {169,127,84,255},
                backgroundGradient={type='linear',direction='to-bottom',
                    from=id=='gem' and {232,107,75,255} or {255,247,230,255},
                    to=id=='gem' and {173,47,31,255} or {231,201,160,255}}}
            ctx.view.skillTreeTabLabel:SetStyle{fontColor=id=='skill_tree' and {255,255,255,255} or ctx.common.colors.ink}
            ctx.view.skillGemTabLabel:SetStyle{fontColor=id=='gem' and {255,255,255,255} or ctx.common.colors.ink}
        end
        local pt1 = time:GetElapsedTime()
        local group={camp="camp",bag="camp",pet="camp",skill_tree="skill",gem="skill",shentong="skill",
            town="town",rank="town",evolution="town",monster_atlas="adventure"}
        ctx.view.selectTab(group[id] or "battle")
        M.RefreshHeroHome()
        M.RefreshTasks()
        local pt2 = time:GetElapsedTime()
        if id == "rank" then M.RefreshRank() end
        if id=='evolution'then M.EvolutionUI.OnShown()end
        if id=='pet' then
            M.PetUI.OnShown()
            if openSummon=="pet" or openSummon=="petBook" then
                require("hero_pet_ui").openTab(M.PetUI.roster,openSummon=="pet" and 2 or 3)
            end
        end
        if id=='monster_atlas'then M.MonsterAtlasUI.OnShown()end
        if id=='skill_tree' then M.SkillTreeUI.OnShown()
        elseif id=='gem' then M.SkillTreeUI.RefreshPoints() end
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        if id == "arena" then M.RefreshArena() end
    ]====]
        if id == "gem" then
            local run = GD.session.run
            if run and run.gemBagUnread then
                run.gemBagUnread = false
                if GD.session.mode == "main" then GD.main.gemBagUnread = false; GD.SaveNow() end
            end
            M.RefreshSkillRedDot(); M.RefreshGemBag()
        end
        if id == "skill" then
            local run = GD.session.run
            if run and run.skillBagUnread then
                run.skillBagUnread = false
                if GD.session.mode == "main" then GD.main.skillBagUnread = false; GD.SaveNow() end
            end
            M.RefreshSkillRedDot(); M.RefreshBag()
        end
        if id == "battle_test" or id == "battle_test_scenarios" then M.RefreshBattleTest() end
        if id == "battle_test_custom" then M.RefreshBattleTestCustom() end
        -- 设置页可能停留很久，打开时先按最新累计刷一次，不必等下一秒的采样。
        if id == "auto_push_settings" then
            if ctx.view.refreshBuildSettings then ctx.view.refreshBuildSettings() end
            ctx.settings.refreshTelemetryLabels()
        end
        print(string.format("[perf] ShowPage(%s) visible=%.1fms tabs=%.1fms refresh=%.1fms total=%.1fms",
            id, (pt1 - pt0) * 1000, (pt2 - pt1) * 1000,
            (time:GetElapsedTime() - pt2) * 1000, (time:GetElapsedTime() - pt0) * 1000))
    end
end
