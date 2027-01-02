-- 游戏界面入口。外部仍使用 gameui，子模块只在这里装配一次。
-- M 保留对外调用，ctx 保存私有状态和模块间接口。活动战斗会切换 view、battle 和 gameSpeed，
-- 这些值必须在使用时读取，不能在模块加载时缓存。功能内部的状态留在各自模块中。
local UI = require("urhox-libs/UI")
local HeroHome = require("hero_home")
local GD = require("gamedata")
local CloudSave = require("cloudsave")
local SPEED_RULES = GD.cfg.speedRules
local GEO = require("gameui_layout")
local Fullscreen = require("hero_fullscreen")
local W = GEO.W

local ctx = {}
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
local ArenaDuel = require("arena_duel")
local ArenaSnapshot = require("arena_snapshot")
]====]

local M = {TrialBackground=require("trial_background"),Pets=require("pets")}
M.RealtimeHitFeedback = require('realtime_hit_feedback')
function M.InitializeEquipment()
    local equipment = GD.Equipment
    if type(equipment) ~= "table" or equipment.enabled ~= true then return false end
    if type(GD.ChangeEquipment) ~= "function" or type(GD.ChangeEquipmentLayer) ~= "function"
        or type(equipment.rules) ~= "table" or type(equipment.rules.meditationSeconds) ~= "number" then
        print("[gameui] 装备后端接口不完整，暂不加载装备界面")
        return false
    end
    local ok, inventory = pcall(require,"equipment_ui")
    if not ok then
        M.equipmentLoadError = tostring(inventory)
        print("[gameui] 装备界面依赖加载失败，已禁用装备界面: " .. M.equipmentLoadError)
        return false
    end
    M.EquipmentUI = inventory
    M.equipmentEnabled = true
    return true
end
function M.EquipmentEnabled()
    return M.equipmentEnabled == true
end
M.InitializeEquipment()
M.SkillPointFly = require("skill_point_fly")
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
require("gameui_skill_tips")(M, ctx)
require("gameui_skill_slots")(M, ctx)
require("gameui_settings")(M, ctx)
require("gameui_ranking")(M, ctx)
require("gameui_navigation")(M, ctx)
require("gameui_battlefield")(M, ctx)
require("gameui_actors")(M, ctx)
require("gameui_feedback")(M, ctx)
require("gameui_battle_events")(M, ctx)
require("gameui_dialogs")(M, ctx)
require("gameui_session")(M, ctx)
require("gameui_update")(M, ctx)

function M.RefreshAll()
    M.RefreshHeroHome()
    M.RefreshTop(); M.RefreshAttr(); M.RefreshEquip(); M.RefreshTasks()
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
    -- 容器整体低于宿主默认0层，页面和提示不能越过SDK全屏界面。
    local rootPanel = UI.Panel { id = "game_ui_layer", position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%", zIndex = -1, pointerEvents = "box-none" }
    Fullscreen.bindLayers(rootPanel)
    ctx.view.root = rootPanel
    M.powerBanner = M.CombatPowerBanner.New(UI,rootPanel,ctx.width,ctx.height,GD.fmtNum)
    M.powerBattle=nil; M.powerRun=nil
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
    -- 自适应几何：先按实际屏高算出上/下UI预留与战斗区中心，再据此搭建
    M.ComputeGeometry()

    -- 舞台居中，各页面自行绘制背景，舞台外沿用根节点底色。
    local stage = UI.Panel { position = "absolute", left = GEO.OX, top = 0, width = W, height = ctx.height, zIndex = 10, pointerEvents = "box-none" }
    Fullscreen.bindLayers(stage)
    ctx.view.stage = stage
    ctx.bindBattleStage(stage)
    stage:AddChild(ctx.hud.buildTopBattle())
    GD.onSkillBookGranted = function(run, equippedSlot)
        if run ~= GD.session.run then return end
        if equippedSlot and ctx.battle then
            ctx.battle:applyPassives()
            ctx.battle:syncUnlockedSkillStates()
            M.RefreshEquip()
            M.RefreshAttr()
        end
    end
    -- 设置列表与个人信息共用。先读取帧率开关，首次使用时再创建列表。
    ctx.settings.fpsEnabled = GD.main and GD.main.showFps == true or false
    ctx.view.page_battle=UI.Panel{position="absolute",left=0,top=GEO.pageTop,width=W,
        height=ctx.height-GEO.pageTop,pointerEvents="box-none"}
    local summary=UI.Panel{id="home_summary",position="absolute",left=0,top=GEO.HOME_SUMMARY_OFFSET,width=W,
        height=ctx.height-GEO.pageTop-GEO.HOME_SUMMARY_OFFSET,backgroundColor={255,245,221,255},pointerEvents="box-none"}
    ctx.view.homeProfile,ctx.view.syncHome,ctx.view.readIdentity=require("hero_home_hud").build(
        stage,summary,M.OpenHeroDestination,ctx.common.bindPressFeedback)
    ctx.view.refreshHome,ctx.view.homeSlots,ctx.view.updateHomeTask,ctx.view.homeIndicator,ctx.view.syncAutoSpin=
        HeroHome.home(ctx.view.page_battle,M.OpenHeroDestination,ctx.common.bindPressFeedback,ctx.common.makePageFrame,summary)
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
            elseif route=="petRecruit" then M.ShowPage("pet","pet")
            elseif route=="pet" then M.ShowPage("pet")
            elseif route=="sage" then M.OpenHeroDestination("library","sage")
            elseif route=="library" or route=="pasture" or route=="invasion" or route=="crusade" or route=="rift" then
                M.OpenHeroDestination(route)
            elseif route=="skill" then M.ShowPage("skill","runeSummon")
            elseif route=="wing" then M.OpenHeroDestination("wing")
            elseif route=="pendingGear" then M.OpenHeroDestination(route)
            else opt.notify(title.." · 在征战中施法斩妖即可推进功课") end
        end
        return opt
    end)
    ctx.navigation.resetPages()
    stage:AddChild(ctx.navigation.buildBottomTabs())
    rootPanel:AddChild(stage)
    -- 让初始场景和首页控件分帧准备。没有加载页时仍在返回前建好战斗。
    local function prepareScene()
        M.NewBattle()
        M.InitScene(); ctx.actors.rebuildMonsters()
    end
    local loading=require("page_loading")
    if not loading.active(UI.GetRoot()) then
        prepareScene()
        return rootPanel
    end
    -- 征战页仍未挂载。ShowPage 已同步首页与任务，避免再走一次 RefreshAll。
    loading.beforeEnter(UI.GetRoot(),{
        prepareScene,
        function() M.ShowPage("battle",nil,true) end,
        M.RefreshTop,
        M.RefreshEquip,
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
        M.RefreshAttr()
        M.RefreshEquip()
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
