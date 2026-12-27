-- 游戏界面入口。外部仍使用 gameui，子模块只在这里装配一次。
-- M 保留对外调用，ctx 保存私有状态和模块间接口。活动战斗会切换 view、battle 和 gameSpeed，
-- 这些值必须在使用时读取，不能在模块加载时缓存。功能内部的状态留在各自模块中。
local UI = require("urhox-libs/UI")
local HeroHome = require("hero_home")
local GD = require("gamedata")
local CloudSave = require("cloudsave")
local AttrFlash = require("attr_flash")
local TipStyle = require('tips_style')
local A = GD.cfg.assets
local SPEED_RULES = GD.cfg.speedRules
local GEO = require("gameui_layout")
local W = GEO.W

local ctx = {}
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
local ArenaDuel = require("arena_duel")
local ArenaSnapshot = require("arena_snapshot")
]====]

local M = {Evolution=require("evolution"),EvolutionUI=require("evolution_ui"),TrialBackground=require("trial_background"),Pets=require("pets"),PetUI=require("pet_ui")}
M.RealtimeHitFeedback = require('realtime_hit_feedback')
function M.InitializeEquipment()
    local equipment = GD.Equipment
    if type(equipment) ~= "table" or equipment.enabled ~= true then return false end
    if type(GD.ChangeEquipment) ~= "function" or type(GD.ChangeEquipmentLayer) ~= "function"
        or type(equipment.rules) ~= "table" or type(equipment.rules.meditationSeconds) ~= "number" then
        print("[gameui] 装备后端接口不完整，暂不加载装备界面")
        return false
    end
    local ok, modules = pcall(function()
        return {
            detail = require("equipment_detail_ui"),
            inventory = require("equipment_ui"),
        }
    end)
    if not ok then
        M.equipmentLoadError = tostring(modules)
        print("[gameui] 装备界面依赖加载失败，已禁用装备界面: " .. M.equipmentLoadError)
        return false
    end
    M.EquipmentDetail, M.EquipmentUI = modules.detail, modules.inventory
    M.equipmentEnabled = true
    return true
end
function M.EquipmentEnabled()
    return M.equipmentEnabled == true
end
M.InitializeEquipment()
M.MonsterAtlasUI = require("monster_atlas_ui")
M.SkillTreeUI = require("skill_tree_ui")
M.SkillPointFly = require("skill_point_fly")
M.SkillDetailText = require("skill_detail_text")
M.CombatFloaters = require("combat_floaters")
M.CombatPowerBanner = require("combat_power_banner")
M.SkillCombatPower = require("skill_combat_power")
M.ShieldEffect = require("shield_effect")
M.HpFrame = require("ui_hp_frame")
M.SkillEffects = require("skill_effects")
M.SkillPerf = require("skill_perf")
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
M.ArenaRules = require("arena_rules")
]====]
M.Realtime = require("battle_realtime")
-- 即时制引擎实例（仅 battleMode=="realtime" 且战斗运行期存在）。
M.rt = nil
-- 本机战斗表现模式：turn=回合制 | realtime=即时制（默认，横版推图）。
function M.realtimeMode() return GD.main.battleMode == "realtime" end
M.RealtimeMode = M.realtimeMode

-- 界面随机（合成/排序，独立于战斗随机）
local uiS = 7777777
local function urandF() uiS = (uiS * 1103515245 + 12345) & 0x7FFFFFFF; return uiS / 0x7FFFFFFF end
local function urand(a, b) uiS = (uiS * 1103515245 + 12345) & 0x7FFFFFFF; return a + (uiS % (b - a + 1)) end

ctx.view = {}

---@type any
ctx.battle = nil
ctx.autoWaveDamage = 0
ctx.autoWaveDamagePerRound = GD.main and GD.main.autoPushStats
    and GD.main.autoPushStats.lastWaveDamagePerRound or 0

ctx.battleTestActive = false
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
local arenaTestActive = false
local arenaFinishDelay = nil
local arenaCountdown = nil
]====]

-- 合成随机源（与 gamedata 的 rng:range / rng:float 调用约定兼容）
ctx.synthRng = {
    range = function(_, a, b) return urand(a, b) end,
    float = function() return urandF() end,
}

-- ============================================================================
-- 自适应布局：顶部UI顶部对齐 / 底部UI底部对齐 / 中间战斗区按剩余高度分配
-- 设计分辨率 1080x1920；实际可用设计尺寸由 UI.GetWidth/GetHeight 给出（竖长屏时高>1920）
-- ============================================================================

ctx.width, ctx.height = W, 1920

M.HERO_HP_WIDTH = math.floor(GEO.HERO_W * 2 / 3 + 0.5)
M.HERO_HP_Y_OFFSET = 50

function M.ComputeGeometry()
    ctx.width, ctx.height = GEO.compute()
end

require("gameui_common")(M, ctx)
require("gameui_speed")(M, ctx)
require("gameui_hud")(M, ctx)
require("gameui_attributes")(M, ctx)
require("gameui_inventory")(M, ctx)
require("gameui_skill_tips")(M, ctx)
require("gameui_skill_slots")(M, ctx)
require("gameui_settings")(M, ctx)
require("gameui_simulation")(M, ctx)
require("gameui_ranking")(M, ctx)
require("gameui_navigation")(M, ctx)
require("gameui_battlefield")(M, ctx)
require("gameui_actors")(M, ctx)
require("gameui_feedback")(M, ctx)
require("gameui_battle_events")(M, ctx)
require("gameui_dialogs")(M, ctx)
require("gameui_session")(M, ctx)
require("gameui_update")(M, ctx)

local function refreshPanels()
    M.RefreshAttr(); M.RefreshEquip(); M.RefreshBag(); M.RefreshGemBag()
end

function M.RefreshAll()
    M.RefreshHeroHome()
    M.RefreshTop(); refreshPanels(); M.RefreshTasks()
    if ctx.pageShown == "rank" then M.RefreshRank() end
end

function M.SaveCheck() if GD.session.mode == "main" then GD.RequestCombatSave(GD.session.run) end end

-- ============================================================================
-- 构建根
-- ============================================================================
function M.Build(rootPanel)
    rootPanel:AddChild(M.PrepareLayer())
    return M.StartBattlePage()
end

local function tuneCollector()
    -- 放在战斗更新前的独立加载帧，避免堆初始化与首次绘制叠加。
    local platform=GetPlatform and GetPlatform()
    if (platform=="Web" or platform=="Windows") and collectgarbage then
        pcall(collectgarbage,"generational",8,100)
    end
end

function M.PrepareLayer()
    -- UI.GetRoot() 同时由SDK宿主使用。所有游戏内层级只在此容器内排序，
    -- 容器整体低于宿主默认0层；进化、拖拽、提示等不能越过SDK全屏界面。
    local rootPanel = UI.Panel { id = "game_ui_layer", position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%", zIndex = -1, pointerEvents = "box-none" }
    ctx.view.root = rootPanel
    M.powerBanner = M.CombatPowerBanner.New(UI,rootPanel,ctx.width,ctx.height,GD.fmtNum)
    M.powerBattle=nil; M.powerRun=nil
    ctx.view.skillPointFlights = M.SkillPointFly.New()
    ctx.view.equipmentFlights = M.SkillPointFly.New()
    ctx.view.pendingEquipmentFlights = {}
    ctx.speed.localGmSpeed = nil
    ctx.speed.speedSel = math.max(1, math.min(#SPEED_RULES,
        math.floor(tonumber(GD.main and GD.main.battleSpeedIndex) or 1)))
    ctx.speed.gmSpeedOverride = CloudSave.IsGM() and GD.main and GD.main.gmSpeedOverride == true or false
    if SPEED_RULES[ctx.speed.speedSel].requiresAd and not ctx.speed.gmSpeedOverride
        and (GD.main.speed3End or 0) <= os.time() then
        ctx.speed.speedSel = ctx.speed.gameNormalSpeedIndex()
        GD.main.battleSpeedIndex = ctx.speed.speedSel
        GD.SaveSettingsNow()
    end
    M.ApplyModeSpeed()
    M.SetupDrag()

    -- 自适应几何：先按实际屏高算出上/下UI预留与战斗区中心，再据此搭建
    M.ComputeGeometry()

    ctx.inventory.dragCtx:SetZIndex(20)
    rootPanel:AddChild(ctx.inventory.dragCtx)

    -- 舞台居中，各页面自行绘制背景，舞台外沿用根节点底色。
    local stage = UI.Panel { position = "absolute", left = GEO.OX, top = 0, width = W, height = ctx.height, zIndex = 10, pointerEvents = "box-none" }
    ctx.view.stage = stage
    ctx.bindBattleStage(stage)
    stage:AddChild(ctx.hud.buildTopBattle())
    ctx.view.page_attr = ctx.attributes.buildAttrPage(); stage:AddChild(ctx.view.page_attr)
    ctx.view.page_skill = ctx.inventory.buildSkillPage(false); stage:AddChild(ctx.view.page_skill)
    ctx.view.page_gem = ctx.inventory.buildSkillPage(true)
    ctx.view.page_skill_tree = M.SkillTreeUI.Build { page=ctx.common.makePageFrame(), data=GD,renderSlices=M.RenderPageSlices,
        plusImage=A.ui_btn_plus,
        showPointTip=function(widget)
            local bounds=widget:GetAbsoluteLayoutForHitTest()
            M.ShowAttrDescription({desc='击败主线或试炼首领可获得 1 点技能点。技能点用于学习和升级技能树，重置技能树可返还已消耗的技能点。'},bounds)
        end,
        attachPointFlash=function(widget) return AttrFlash.Attach(widget,'skill_points') end,
        resetImage=A.ui_btn_reset,
        reset=function()
            M.ShowChoice('重置技能树','重置全部五个分页并返还已使用的技能点。\n由技能树学习并上阵的技能将卸下。','确认重置',function()
                local ok,result=GD.ResetSkillTree()
                if not ok then M.ShowWarning(result,nil,nil,true); return end
                M.OnEquipChanged()
                M.ShowTips('已返还技能点 ×'..tostring(result),nil,nil,true)
            end)
        end,
        setupScroll=function(scroll) ctx.common.enableMousePanScroll(scroll,function() return ctx.inventory.synthPickup or ctx.inventory.bagPressOnCell end); ctx.common.enableScrollInertia(scroll) end,
        bindDrag=function(button,skill) M.BindTreeSkillDrag(button,skill) end,
        notify=function(message,kind) M.ShowTips(message,TipStyle.Color(kind or 'warning'),nil,true) end,
        showSkill=function(id, x, y, h) M.ShowSkillTip(id, x, y, h,nil,nil,true) end }
    ctx.view.page_skill_tree:AddChild(ctx.view.page_gem)
    local function skillTab(id,text,left,target)
        local tab=UI.Panel{id=id,position='absolute',left=left,top=16,width=210,height=52,
            backgroundColor={248,230,201,255},borderWidth=2,borderColor={169,127,84,255},
            borderRadius=11,boxShadow={{x=0,y=3,blur=4,color={88,52,29,100}}},
            justifyContent='center',alignItems='center',
            onClick=function() M.ShowPage(target) end}
        local caption=UI.Label{text=text,fontSize=23,fontWeight='bold',fontColor=ctx.common.colors.ink,pointerEvents='none'}
        tab:AddChild(caption)
        ctx.common.bindPressFeedback(tab)
        ctx.view.page_skill_tree:AddChild(tab)
        return tab,caption
    end
    ctx.view.skillTreeTab,ctx.view.skillTreeTabLabel=skillTab('skill_tree_tab','技能树',316,'skill_tree')
    ctx.view.skillGemTab,ctx.view.skillGemTabLabel=skillTab('skill_tree_gem_bag','技能宝石',534,'gem')
    M.RefreshSkillGemAccess()
    ctx.view.skillGemBagRedDot=UI.Panel{position='absolute',right=3,top=2,width=20,height=20,
        backgroundImage=A.ui_red_dot,backgroundFit='contain',pointerEvents='none'}
    ctx.view.skillGemBagRedDot:SetVisible(false)
    ctx.view.skillGemTab:AddChild(ctx.view.skillGemBagRedDot)
    stage:AddChild(ctx.view.page_skill_tree)
    ctx.view.page_pet=M.PetUI.Build{page=UI.Panel{position="absolute",left=0,top=GEO.pageTop,width=W,height=GEO.PAGE_H},
        renderSlices=M.RenderPageSlices,
        pageTop=GEO.pageTop,root=rootPanel,sw=ctx.width,sh=ctx.height,
        back=function() M.ShowPage(M.UsesHeroGear() and "camp" or "battle") end,
        isRealtime=function() return M.realtimeMode() and GD.session.mode=='main' end,
        showPage=function(id)M.ShowPage(id)end,bindPressFeedback=ctx.common.bindPressFeedback,
        setupScroll=function(scroll)ctx.common.enableMousePanScroll(scroll);ctx.common.enableScrollInertia(scroll)end,
        notify=function(message,kind)M.ShowTips(message,TipStyle.Color(kind or 'warning'),nil,true)end,
        confirm=function(title,body,fn)M.ShowChoice(title,body,'重生',fn)end,
        changed=function(isTest,repeated,kind)
            M.RefreshPetRedDot()
            if kind=='equip' or kind=='unequip' or kind=='formation' then M.RefreshPetMascot() end
            if not isTest and not repeated and kind~='formation' then M.ShowTips('本层结束后生效',nil,nil,true) end
        end}
    stage:AddChild(ctx.view.page_pet)
    ctx.view.page_evolution=M.EvolutionUI.Build{page=ctx.common.makePageFrame(),root=rootPanel,sw=ctx.width,sh=ctx.height,
        guideEnabled=false, -- 技能页改为技能树后，暂不引导玩家点击已隐藏的进化入口。
        bindPressFeedback=ctx.common.bindPressFeedback,
        setupScroll=function(scroll)ctx.common.enableMousePanScroll(scroll);ctx.common.enableScrollInertia(scroll)end,
        notify=function(text,kind)M.ShowTips(text,TipStyle.Color(kind or 'warning'),nil,true)end,showPage=function(id)M.ShowPage(id)end,
        refreshTabs=function()M.RefreshEvolutionTabs()end,
        refreshDot=function()M.RefreshEvolutionRedDot()end,
        changed=function()M.RefreshBag();M.RefreshSkillRedDot()end}
    stage:AddChild(ctx.view.page_evolution)
    ctx.view.page_monster_atlas=M.MonsterAtlasUI.Build{page=ctx.common.makePageFrame(),
        bindPressFeedback=ctx.common.bindPressFeedback,
        setupScroll=function(scroll)ctx.common.enableMousePanScroll(scroll);ctx.common.enableScrollInertia(scroll)end,
        close=function()M.ShowPage(ctx.view.atlasReturnPage or 'attr')end,
        notify=function(text,kind)M.ShowTips(text,TipStyle.Color(kind or 'warning'),nil,true)end,
        changed=function()M.RefreshTop();M.RefreshAttr()end}
    stage:AddChild(ctx.view.page_monster_atlas)
    ctx.view.bagDropTarget = { props = { slotData = { kind = "bag" } } }
    ctx.view.page_rank = ctx.ranking.buildRankPage(); stage:AddChild(ctx.view.page_rank)
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    R.page_arena = M.BuildArenaPage(); R.page_arena:SetVisible(false); stage:AddChild(R.page_arena)
]====]
    GD.onSkillBookGranted = function(run, equippedSlot)
        if ctx.battleTestActive or run ~= GD.session.run then return end
        if equippedSlot and ctx.battle then
            ctx.battle:applyPassives()
            ctx.battle:syncUnlockedSkillStates()
            M.RefreshEquip()
            M.RefreshAttr()
        end
        M.RefreshSkillRedDot()
        if ctx.pageShown == "skill" then M.RefreshBag() end
        if ctx.pageShown == 'skill_tree' and not ctx.inventory.dragCtx:IsDragging() then M.SkillTreeUI.Refresh() end
    end
    GD.onPetMaterialGranted = function(run)
        if not ctx.battleTestActive and run == GD.session.run then M.RefreshPetRedDot() end
    end
    ctx.view.page_battle_test = ctx.simulation.buildBattleTestPage(); ctx.view.page_battle_test:SetVisible(false); stage:AddChild(ctx.view.page_battle_test)
    ctx.view.page_battle_test_scenarios = ctx.simulation.buildBattleTestScenarioPage(); ctx.view.page_battle_test_scenarios:SetVisible(false); stage:AddChild(ctx.view.page_battle_test_scenarios)
    ctx.view.page_battle_test_custom = ctx.simulation.buildBattleTestCustomPage(); ctx.view.page_battle_test_custom:SetVisible(false); stage:AddChild(ctx.view.page_battle_test_custom)
    -- 设置页勾选状态必须在创建控件前与实际帧率开关保持一致。
    ctx.settings.fpsEnabled = GD.main and GD.main.showFps == true or false
    ctx.view.page_auto_push_settings = ctx.settings.buildAutoPushSettingsPage(); ctx.view.page_auto_push_settings:SetVisible(false); stage:AddChild(ctx.view.page_auto_push_settings)
    ctx.view.page_battle=UI.Panel{position="absolute",left=0,top=GEO.pageTop,width=W,
        height=ctx.height-GEO.pageTop,pointerEvents="box-none"}
    local legacy=ctx.common.makePageFrame()
    legacy:SetStyle{top=0}
    local summary=UI.Panel{id="home_summary",position="absolute",left=0,top=50,width=W,
        height=ctx.height-GEO.pageTop-50,backgroundColor={255,245,221,255},pointerEvents="box-none"}
    ctx.view.homeProfile,ctx.view.syncHome=require("hero_home_hud").build(stage,summary,M.OpenHeroDestination,ctx.common.bindPressFeedback)
    ctx.view.refreshHome,ctx.view.homeSlots,ctx.view.updateHomeTask,ctx.view.homeIndicator=
        HeroHome.home(ctx.view.page_battle,M.OpenHeroDestination,ctx.common.bindPressFeedback,legacy,summary)
    stage:AddChild(ctx.view.page_battle)
    M.ActivityUI=require("hero_activity_ui")
    M.ActivityUI.bind(rootPanel,function()
        local opt=M.HeroEquipmentOptions()
        -- 先按旧的秘典等级处理已排队的施法和击杀。
        opt.flushBattle=function()
            local core=ctx.battle
            return not core or not core.heroGear or #core.heroGear.queue==0
                or require("hero_gear_battle").flush(core)
        end
        opt.goTask=function(route,title)
            if route=="campaign" then M.ShowPage("battle")
            elseif route=="normalRift" then M.OpenHeroDestination("rift","normal")
            elseif route=="skill" then M.ShowPage("skill","runeSummon")
            elseif route=="wing" then M.OpenHeroDestination("wing")
            elseif route=="bag" then M.OpenHeroDestination("bag")
            else opt.notify(title.." · 在征战中施法斩妖即可推进功课") end
        end
        return opt
    end,GEO.menuBottomInset)
    ctx.view.page_shentong=require("hero_fullscreen").mount(UI.Panel{id="hero_shentong",position="absolute",
        top=0,left=0,width=W,height=ctx.height,visible=false,onClick=function()end})
    ctx.view.page_shentong.skillBottom=GEO.tabsTop
    ctx.view.page_shentong.skillTop=math.max(GEO.sysTopInset,GEO.menuBottomInset-125,0)
    stage:AddChild(ctx.view.page_shentong)
    ctx.view.camp=nil
    ctx.view.page_camp=UI.Panel{id="camp_page",position="absolute",left=-GEO.OX,top=0,width=ctx.width,height=ctx.height,
        alignItems="center",backgroundColor="#B9EAF5",visible=false}
    stage:AddChild(ctx.view.page_camp)
    ctx.view.town=nil
    ctx.view.page_town=UI.Panel{id="town_page",position="absolute",left=-GEO.OX,top=0,width=ctx.width,height=ctx.height,
        alignItems="center",backgroundColor="#b9e5ff",visible=false}
    stage:AddChild(ctx.view.page_town)
    stage:AddChild(ctx.navigation.buildBottomTabs())
    rootPanel:AddChild(stage)
    -- 预建初始场景以并行请求人物贴图。显示页面后 main 才订阅战斗 Update。
    M.NewBattle()
    M.InitScene(); ctx.actors.rebuildMonsters()
    -- 征战页仍未挂载。ShowPage 已同步首页与任务，避免再走一次 RefreshAll。
    require("page_loading").beforeEnter(UI.GetRoot(),{
        function() M.ShowPage("battle",nil,true) end,
        M.RefreshTop,
        refreshPanels,
        function()
            tuneCollector()
            rootPanel.homePrepared=true
        end,
    })
    return rootPanel
end

function M.StartBattlePage()
    if not ctx.view.root.homePrepared then
        -- 无加载页的直接构建、无头运行仍同步初始化。
        M.ShowPage("battle")
        M.RefreshTop()
        refreshPanels()
        tuneCollector()
    end
    ctx.view.root.homePrepared=nil
    if not M.ShowNewPlayerGuide() then M.ShowOfflineReward() end
    -- 恢复帧率悬浮开关（写回 GD.main 无变化，这里只同步 UI 可见性）
    ctx.settings.fpsEnabled = GD.main and GD.main.showFps == true or false
    ctx.settings.fpsTimer = 0
    if ctx.view.fpsLabel then ctx.view.fpsLabel:SetVisible(ctx.settings.fpsEnabled) end
    return ctx.battle
end

function M.Battle() return ctx.battle end
return M
