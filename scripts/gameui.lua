-- ============================================================================
-- gameui.lua  界面：顶部战斗区 + 属性页 + 技能页 + 榜单页 + 底部页签 + 拖拽合成
-- 1080x1920 竖屏设计分辨率；三页共用同一套顶部战斗区（不重复搭建）
-- ============================================================================
local UI = require("urhox-libs/UI")
local HeroHome = require("hero_home")
local IconRowAtlasBatch = require("ui_icon_row_atlas_batch")
local Widget = UI.Widget
local UIInput = require("urhox-libs/UI/Core/Input")
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")
local Battle = require("battle")
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
local ArenaDuel = require("arena_duel")
local ArenaSnapshot = require("arena_snapshot")
]====]
local BalanceSim = require("balance_sim")
local Audio = require("audio")
local CloudSave = require("cloudsave")
local CrazyTime = require("crazy_time")
local OfflineReward = require("offline_reward")
local RankCounters = require("rank_counters")
local AttrFlash = require("attr_flash")
local M = {Evolution=require("evolution"),EvolutionUI=require("evolution_ui"),TrialBackground=require("trial_background"),TrialRewards=require("trial_rewards"),Pets=require("pets"),PetUI=require("pet_ui")}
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
            page = require("equipment_page"),
        }
    end)
    if not ok then
        M.equipmentLoadError = tostring(modules)
        print("[gameui] 装备界面依赖加载失败，已禁用装备页: " .. M.equipmentLoadError)
        return false
    end
    M.EquipmentDetail, M.EquipmentUI, M.EquipmentPage = modules.detail, modules.inventory, modules.page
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
-- 装备规则与存档模块尚未接入；未启用时不加载不完整的装备界面模块。
-- M.EquipmentDetail / M.EquipmentUI / M.EquipmentPage 在功能完整接入后再注册。
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
M.ArenaRules = require("arena_rules")
]====]
M.Realtime = require("battle_realtime")
-- gameui.lua 主 chunk 局部变量已逼近 Lua 5.4 的 200 上限，新增状态一律挂到 M（模块字段）
-- 而非 local，否则运行时报 "too many local variables"、模块加载失败。
-- 即时制引擎实例（仅 battleMode=="realtime" 且战斗运行期存在）。
M.rt = nil
-- 本机战斗表现模式：turn=回合制 | realtime=即时制（默认，横版推图）。
function M.realtimeMode() return GD.main.battleMode == "realtime" end
M.RealtimeMode = M.realtimeMode

-- 仅本地预览显示 GM 设置页。
local function showGmSettings() return CloudSave.IsLocalPreview() end
-- 项目消息统一使用游戏 Tips，保留原消息的显示时长。
local TipStyle = require('tips_style')
local function gameToast(text, options)
    M.ShowTips(text, TipStyle.Color(options and options.variant), nil, true, options and options.duration, options and options.skillId, options and options.gemId)
end
local A = GD.cfg.assets

local C = {
    navy = { 24, 39, 53 }, navyDeep = { 16, 26, 36 }, panel = { 40, 55, 70 },
    row = { 55, 72, 88 }, gold = { 232, 184, 75 }, blue = { 62, 143, 216 },
    ink = { 42, 35, 24 }, white = { 245, 245, 245 },
}
local function rgba(c, a) return { c[1], c[2], c[3], a or 255 } end

-- 仅为显式接入的控件添加按压反馈，不改变点击或长按逻辑。
local function bindPressFeedback(widget, visual, pressScale)
    visual = visual or widget
    local baseScale = visual.props.scale or 1
    local down, up, cancel, leave = widget.OnPointerDown, widget.OnPointerUp,
        widget.OnPointerCancel, widget.OnPointerLeave
    local pressed = false
    local pressedScale = baseScale * (pressScale or 0.94)
    local function animate(target, completeTap)
        local current = (visual.renderProps_ and visual.renderProps_.scale) or visual.props.scale or baseScale
        local frames = { [0] = { scale = current }, [1] = { scale = target } }
        -- 快速轻点时也要呈现放大峰值。取消与滑出直接复位。
        if completeTap and pressedScale > baseScale and current < pressedScale then
            frames[0.4] = { scale = pressedScale }
        end
        visual:StopAnimation()
        visual:SetStyle({ scale = target })
        visual:Animate({ keyframes = frames,
            duration = 0.12, easing = "easeOut", fillMode = "backwards" })
    end
    local function release(completeTap)
        if pressed then pressed = false; animate(baseScale, completeTap) end
    end
    function widget:OnPointerDown(event)
        if down then down(self, event) end
        if event and event:IsPrimaryAction() and not self.props.disabled then
            pressed = true; animate(pressedScale)
        end
    end
    function widget:OnPointerUp(event)
        if up then up(self, event) end
        release(true)
    end
    function widget:OnPointerCancel(event)
        if cancel then cancel(self, event) end
        release()
    end
    function widget:OnPointerLeave(event)
        if leave then leave(self, event) end
        release()
    end
    return release
end

-- 界面随机（合成/排序，独立于战斗随机）
local uiS = 7777777
local function urandF() uiS = (uiS * 1103515245 + 12345) & 0x7FFFFFFF; return uiS / 0x7FFFFFFF end
local function urand(a, b) uiS = (uiS * 1103515245 + 12345) & 0x7FFFFFFF; return a + (uiS % (b - a + 1)) end

local R = {}
local rebuildMonsters
local refreshTelemetryLabels
local createBagCell   -- 定义在下方；buildSkillPage 先于它执行，需前向声明
---@type any
local battle = nil
local autoWaveDamage = 0
local autoWaveDamagePerRound = GD.main and GD.main.autoPushStats
    and GD.main.autoPushStats.lastWaveDamagePerRound or 0
-- 设置页「数据统计」的采样状态。字节累计的唯一真源是 GD.main.dailyTraffic，
-- 这里只保存两次刷屏之间的速率读数。
local telemetry = {
    sampleTimer = 0,
    inRate = 0, outRate = 0, connected = false,
}

-- 帧率悬浮显示：每 0.5 秒刷新一次数字（每帧刷会让读数抖动到没法看）
local fpsEnabled = false
local fpsTimer = 0
local offlineRewardOverlay = nil
local offlineRewardAmountLabel = nil
local newPlayerGuideOverlay = nil
local battleTestActive = false
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
local arenaTestActive = false
local arenaFinishDelay = nil
local arenaCountdown = nil
]====]
local taskRefreshTimer = 0
local battleTestResumeBattle = nil
local battleTestNextUid = nil
local battleTestNextGemUid = nil
local battleTestLayer = 1
local battleTestScenario = "preset:1"
local battleTestCustomRun = nil
local battleTestLog = {}
local copyTestRun
local appendBattleTestLog
local balanceJob = nil
local balanceBatchIndex = 1
local balanceBudgetIndex = 1
local balanceRunSerial = 0
---@type any
local dragCtx = nil
local pageShown = "attr"
local rankMode = "main"
local rankMetric = "layer"

local function enableMousePanScroll(scroll, shouldBlockPan)
    local basePanStart = scroll.OnPanStart
    function scroll:OnPanStart(event)
        if shouldBlockPan and shouldBlockPan(event) then return true end
        if event.pointerType ~= "mouse" then return basePanStart(self, event) end
        if not self.props.scrollX and not self.props.scrollY then return false end
        self:CancelSnap_()
        UI.CancelPointer(event.pointerId, event.pointerType)
        self.state.isDragging = true
        self.dragStartScrollX_ = self.state.scrollX
        self.dragStartScrollY_ = self.state.scrollY
        self.state.velocityX, self.state.velocityY = 0, 0
        return true
    end
end

-- 指定列表的滚动惯性与边缘回弹按秒计算，避免不同帧率下阻尼差异。
local function enableScrollInertia(scroll)
    local baseUpdate, baseStart, baseMove, baseEnd = scroll.Update, scroll.OnPanStart, scroll.OnPanMove, scroll.OnPanEnd
    local velocityY, lastDt = 0, 1 / 60
    local dragPointer
    function scroll:OnPanStart(event)
        local handled = baseStart(self, event)
        if self.state.isDragging then velocityY = 0; dragPointer = event.pointerId end
        return handled
    end
    function scroll:OnPanMove(event)
        baseMove(self, event)
        if self.state.isDragging then
            velocityY = math.max(-3000, math.min(3000, -event.deltaY / lastDt))
        end
    end
    function scroll:OnWheel(dx, dy)
        self:CancelSnap_()
        UI.CancelPointer(0, "mouse")
        local step = (GetPlatform and GetPlatform() == "Web") and 0.4 or 40
        velocityY = math.max(-2400, math.min(2400, velocityY - dy * step * 10))
    end
    function scroll:OnPanEnd(event)
        baseEnd(self, event)
        dragPointer = nil
    end
    function scroll:Update(dt)
        lastDt = math.max(1 / 240, math.min(0.05, dt))
        -- 起始格子被虚拟列表回收或松手落在窗口外时，PanEnd 可能无法冒泡到列表。
        -- 输入系统已注销指针则结束拖动，让越界内容仍能回弹。
        if self.state.isDragging and dragPointer ~= nil and not UIInput.GetPointer(dragPointer) then
            self.state.isDragging = false
            dragPointer = nil
        end
        -- 原 Update 保留尺寸、滚动条等逻辑；惯性和回弹由下方统一处理。
        local oldBounce = self.props.bounces
        self.props.bounces = false
        self.state.velocityX, self.state.velocityY = 0, 0
        baseUpdate(self, dt)
        self.props.bounces = oldBounce
        if self.state.isDragging or self.isDraggingScrollbarV_ or self.isDraggingScrollbarH_ then return end
        local maxY = math.max(0, self.contentHeight_ - self:GetLayout().h)
        local y = self.state.scrollY
        local edge = y < 0 and 0 or (y > maxY and maxY or nil)
        if edge then
            velocityY = 0
            local nextY = edge + (y - edge) * math.exp(-12 * lastDt)
            if math.abs(nextY - edge) < 0.1 then nextY = edge end
            self:SetScrollDirect(self.state.scrollX, nextY)
        elseif math.abs(velocityY) > 1 then
            local decay = math.exp(-8 * lastDt)
            self:SetScroll(self.state.scrollX, y + velocityY * (1 - decay) / 8)
            velocityY = velocityY * decay
        else
            velocityY = 0
        end
    end
end

local function refreshAutoStatsHud()
    if M.frameRefreshPending then M.frameRefreshPending.autoStats = true; return end
    if not R.autoStatsLabel then return end
    if not showGmSettings() or not CloudSave.IsGM() then
        R.autoStatsLabel:SetText("")
        R.autoStatsLabel:SetVisible(false)
        return
    end
    local parts = {}
    local opts = GD.main.autoPushSettings
    local saved = GD.main.autoPushStats or { deaths = 0, kills = 0 }
    if opts.recordDeaths then parts[#parts + 1] = "死亡次数：" .. tostring(saved.deaths or 0) end
    if opts.recordKills then parts[#parts + 1] = "击杀数：" .. tostring(saved.kills or 0) end
    if opts.recordDps then parts[#parts + 1] = "回合DPS：" .. GD.fmtNum(autoWaveDamagePerRound) end
    R.autoStatsLabel:SetText(table.concat(parts, "　"))
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    R.autoStatsLabel:SetVisible(not battleTestActive and not arenaTestActive and #parts > 0)
]====]
    R.autoStatsLabel:SetVisible(not battleTestActive and #parts > 0)
end

local function resetAutoPushStats()
    GD.main.autoPushStats = { deaths = 0, kills = 0, lastWaveDamagePerRound = 0 }
    autoWaveDamage, autoWaveDamagePerRound = 0, 0
    GD.SaveNow()
    refreshAutoStatsHud()
end

local function applyConfiguredAutoBuild(run, options)
    if battleTestActive or not run then return false end
    if GD.main and GD.main.newPlayerGuideDone == false then return false end
    local settings = GD.main and GD.main.autoBuildSettings
    if not settings or settings.userSelected ~= true then return false end
    local buildId = settings.selectedBuildId
    if not buildId or buildId == "" then return false end
    if M.EquipmentEnabled() and M.realtimeMode() and run.mode == 'main' then
        options = options or {}
        options.skipAttributes = true
    end
    local pointsChanged, skillsChanged = GD.ApplyAutoBuild(run, buildId, options)
    if not pointsChanged and not skillsChanged then return false end
    if battle and battle.run == run then
        battle:applyPassives()
        battle:syncUnlockedSkillStates()
    end
    GD.RequestCombatSave(run)
    if (pointsChanged or skillsChanged) and M.RefreshAttr then M.RefreshAttr() end
    if skillsChanged and M.RefreshEquip then M.RefreshEquip() end
    if skillsChanged and M.RefreshBag then M.RefreshBag() end
    if skillsChanged and pageShown == 'skill_tree' and M.SkillTreeUI then M.SkillTreeUI.Refresh() end
    if M.RefreshTop then M.RefreshTop() end
    return true
end

-- ============================================================================
-- UI 点击音效：补丁 Widget:OnClick，凡带 props.onClick 的控件点击即响一次
-- （无 handler 冒泡父级的不响，防一次点击多次触发）
-- ============================================================================
local rawOnClick = Widget.OnClick
function Widget:OnClick(event)
    if self.props.onClick then
        Audio.PlaySfx("ui_click")
        -- Web 自动播放策略：首次用户点击时解锁/重启 BGM
        Audio.UnlockBgm()
    end
    return rawOnClick(self, event)
end
-- 背包数据（排序后的扁平表）：VirtualList 的池化格子按全局索引回查它取数据。
-- 索引超出道具数时为 nil → 渲染成空槽。
local bagEntries = {}
local gemEntries = {}
-- 鼠标按下时落在背包「非空格」上：此时必须阻止 ScrollView 抢走 pan 手势。
-- 原因：手势系统 panMinDistance=5，而格子的拖拽阈值是 15px。鼠标一动（>5px）就会触发
-- PanStart → enableMousePanScroll 的鼠标分支调 UI.CancelPointer → 格子 pressed 被清成
-- false → 15px 阈值永远达不到，拖拽彻底失效（旧版 SimpleGrid 层级不同，没踩到这个）。
local bagPressOnCell = false
local dragIsMouse = true
local dragPointerId = nil -- 跟踪起拖指针，触摸丢失松手回调时也能清理浮层。
local synthPickup = false -- 背包格拾取拖拽态：ScrollView 吸收 pan 手势，避免 CancelPointer 断掉 pointerUp
local sortDesc = true

-- 战斗加速档位来自 SpeedRule：影响 battle 时钟 / Spine 动画 / 音效变调；BGM 不变
---@type any
local SPEED_RULES = GD.cfg.speedRules
local speedSel = GD.main and GD.main.battleSpeedIndex or 1
local GameSpeed = SPEED_RULES[1].multiplier
local gmSpeedOverride = CloudSave.IsGM() and GD.main and GD.main.gmSpeedOverride == true or false
local localGmSpeed = nil -- 本地预览临时倍率，不写入玩家存档
M.AdPolicy = {enabled = true, -- true 播放广告；false 直接发放对应奖励。
    notice = "因平台调整，广告无法观看，将直接给与奖励！希望给个五星好评"}
M.GMHitStop = { enabled = false,
    draft = tostring(math.floor(GD.cfg.global.combatFeedback.basicHitStopMs*60/1000+0.5)) } -- 本地覆盖值，新波次生效。
M.gmSwordDebugVisible = false -- 本次运行的 GM 调试开关，不写入玩家存档。
function M.SetGmSwordDebugVisible(enabled)
    M.gmSwordDebugVisible = enabled == true and showGmSettings() and CloudSave.IsGM()
    require('flying_sword_debug').SetVisible(R.swordDebug, M.gmSwordDebugVisible)
    require('jinzha_sword_effect').SetDebugVisible(R.jinzhaEffect, M.gmSwordDebugVisible)
end
local adInFlight = false  -- 激励视频请求进行中（防连点）
local adWatchT = 0        -- 前台剩余秒数；请求另存墙钟截止时间，覆盖熄屏暂停。
local pendingSpeedIndex = nil
local pendingAdAction = nil   -- 宝箱类型：skill / gem
local adRequestSerial = 0
local activeAdRequest = nil  -- 每次请求独立保留奖励快照；超时结束本次请求，不发奖。

-- 属性 +/- 按钮长按连发状态（同一时刻最多一个）：{ id, dir, t, fired, mouse }
local attrHold = nil
local attrHoldTick, attachAttrHold, attrBulkStep, clearAttrHold   -- 前置声明（buildAttrPage 早于定义处）

-- 合成随机源（与 gamedata 的 rng:range / rng:float 调用约定兼容）
local SynthRng = {
    range = function(_, a, b) return urand(a, b) end,
    float = function() return urandF() end,
}

-- ============================================================================
-- 自适应布局：顶部UI顶部对齐 / 底部UI底部对齐 / 中间战斗区按剩余高度分配
-- 设计分辨率 1080x1920；实际可用设计尺寸由 UI.GetWidth/GetHeight 给出（竖长屏时高>1920）
-- ============================================================================
local W = 1080
local SW, SH = 1080, 1920          -- 实际可用设计宽高（Build 时经 ComputeGeometry 刷新）
local OX = 0                       -- 内容水平居中偏移（SW>1080 时）

-- 各区块固定高度（设计像素）
local HUD_H        = 140           -- 顶部HUD（层/波/境界）
local SLOT_GEM_SPACE = 36         -- 为放大后的技能框上方宝石留高
local SLOTS_H      = 170 + SLOT_GEM_SPACE -- 技能槽区域（含上方宝石）
local PAGE_H       = 760           -- 三页内容（属性/技能/榜单）
local TABS_H       = 160           -- 底部页签栏
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
-- 五个页签复用 330x140 底图，以 fill 横向缩放适配底栏。
local TABS_BTN_W   = 204
]====]
-- 单个页签按钮尺寸 == 页签底图 Tabs_State_{Selected_Gold,Unselected_Dark}.png 的像素尺寸
-- （330x140）。底图走 backgroundFit="fill" 1:1 直贴，故这两个值必须与底图尺寸一致；
-- 一旦不等，fill 会把底图拉伸变形（改这里就要重新导出底图）。
local TABS_BTN_W   = 256
local TABS_BTN_H   = 140
local GAP_SUM_PAGE = 20            -- 技能槽→内容页 间隙
-- HUD 三块的顶部内边距（块顶 = hudTop + 该值）
local HUD_PAD_TOP  = 20

-- 主角尺寸（x 固定左侧；y 由战斗区居中计算）
local HERO_X, HERO_W, HERO_H = 180, 160, 300
M.HERO_HP_WIDTH = math.floor(HERO_W * 2 / 3 + 0.5)
M.HERO_HP_Y_OFFSET = 50 -- 主角血条贴近头顶；复用模块字段，避免增加文件级 local。

-- 七个技能槽共用一行；底框略大于点击区，图标和冷却遮罩保持同尺寸。
-- 品质底框间距 3，整排居中；可见宽度 1054，两端各留 13。
local SLOT_BORDER = 3
local SLOT_SIZE = 118
local SLOT_FRAME_SIZE = 148
local SLOT_ICON = 128
local CD_MASK_SIZE = 128
local SLOT_GAP = 33

-- 头顶血条：底框按档位宽度离线烘焙成 1:1 贴图（fill 单矩形），填充条纯色胶囊圆角；
-- 均不再使用九宫，避免引擎 sliced 在非整数缩放下出现切缝暗线（真机实测）

-- 页面共用紧凑九宫底框，四角外侧透明。
local PAGE_FRAME_IMG   = 'image/fengshen_ui/panel_sliced.png'
local PAGE_FRAME_PAD   = 64

-- 页内容左右内边距 = 主框烘焙贴图左右装饰带（64）→ 内容不压到四角装饰
local PAGE_PAD_H = PAGE_FRAME_PAD                     -- 64
local PAGE_CONTENT_W = 1032 - PAGE_PAD_H * 2          -- 904

-- 背包格：6 列。底框 150 满幅（见 SLOT_FRAME_SIZE 注释），中心距须 ≥157 才不贴边，
-- 故 gap 40：总宽 6*117 + 5*40 = 902 ≤ 904；纵向行距同为 157，框间隙 7px。
local BAG_COLS = 6
local BAG_GAP  = 40
local BAG_SIZE = math.floor((PAGE_CONTENT_W - (BAG_COLS - 1) * BAG_GAP - 1) / BAG_COLS)   -- 117
local BAG_FRAME_SIZE = 150
local BAG_ICON = 128   -- 背包保持原有图标尺寸；拖拽幻影按 1.2 倍自动跟随
-- 底框比格子每侧大出的量。ScrollView 按视口裁剪，首行上沿/两侧格子的框会被切，
-- 用负 margin 把列表视口向外扩这个量（见 buildSkillPage），行内容再居中保持对齐。
local BAG_OVERFLOW = (BAG_FRAME_SIZE - BAG_SIZE) / 2

-- 平台判定：取不到时返回 "Unknown"，供诊断及拖拽图标定位使用。
local function platformName()
    local ok, p = pcall(GetPlatform)
    if ok and type(p) == "string" then return p end
    return "Unknown"
end
-- 运行时几何（依实际屏高计算；sceneH 为主角/怪物活动区高度）
local geoLogged = false    -- ComputeGeometry 首次计算后打印一行诊断（真机排查用）

local GEO = {
    topInset = 0, bottomInset = 0, menuBottomInset = 0, -- 底部安全区和移动端胶囊菜单底
    platform  = "Unknown",                              -- GetPlatform() 结果，便于真机排查
    sysTopInset = 0,                                    -- 系统安全区上报的 top，仅用于诊断
    hudTop = 0,
    sceneTop = HUD_H, sceneH = 560, centerY = 280,
    heroY = 220, groundFront = 520, groundBack = 365, groundBottom = 640,
    slotsTop = 700, pageTop = 1000, tabsTop = 1760,
}

--- 依据实际可用设计尺寸，计算上/下UI预留高度与战斗区中心（上下对齐、中间自适应）
function M.ComputeGeometry()
    SW = math.floor(UI.GetWidth() or W)
    SH = math.floor(UI.GetHeight() or 1920)
    if SW < W then SW = W end
    OX = math.floor((SW - W) / 2)
    -- 安全区返回设计像素；顶部仅记录用于诊断，底部用于避让 Home 指示条。
    -- 老运行时无此 API 时 pcall 兜 0，退化为原满屏布局。
    GEO.topInset, GEO.bottomInset, GEO.menuBottomInset = 0, 0, 0
    local sysTop = 0
    local okSA, ins = pcall(UI.GetSafeAreaInsets)
    if okSA and type(ins) == "table" then
        sysTop          = math.max(0, math.floor(ins.top or 0))
        GEO.bottomInset = math.max(0, math.floor(ins.bottom or 0))
    end
    GEO.sysTopInset = sysTop
    -- 移动端原生胶囊菜单（右上角「…」/退出按钮）是 SDK 浮层，不体现在系统安全区里，
    -- 需单独取矩形底边并换算到设计像素，再合并进 top inset
    -- （引擎 urhox-libs/UI/Widgets/SafeAreaView.lua 的 nativeMenuInset 同款做法）。
    GEO.menuLeftInset, GEO.menuTopInset = nil, nil
    local nativeSdk = sdk --[[@as any]]
    if nativeSdk and type(nativeSdk.GetNativeExitMenuRect) == "function" then
        local okM, mr = pcall(function() return nativeSdk:GetNativeExitMenuRect() end)
        if okM and type(mr) == "table" and mr.bottom then
            local sc = UI.GetScale() or 1
            local gh = (graphics and graphics.height) or 0
            local gw = (graphics and graphics.width) or 0
            if gh > 0 and sc > 0 then
                GEO.menuBottomInset = math.floor(mr.bottom * gh / sc)
                if mr.top then GEO.menuTopInset = math.floor(mr.top * gh / sc) end
            end
            -- 胶囊左边缘（设计像素），保留用于布局诊断。
            if gw > 0 and sc > 0 and mr.left then
                GEO.menuLeftInset = math.floor(mr.left * gw / sc)
            end
        end
    end
    -- 顶部 HUD 固定贴顶，不因挖孔、安全区或 TapTap 胶囊下移。
    GEO.platform   = platformName()
    GEO.topInset   = 0
    GEO.hudTop     = 0
    GEO.tabsTop    = SH - TABS_H - GEO.bottomInset         -- 底部页签栏：整体抬到安全区之上
    GEO.pageTop    = GEO.tabsTop - PAGE_H
    -- 属性简表已移除：技能槽整体下移，占据原简表空间（间隙保留，再下探 20 贴近内容页）
    GEO.slotsTop   = GEO.pageTop - GAP_SUM_PAGE - SLOTS_H + 20
    GEO.sceneTop   = GEO.hudTop + HUD_H
    GEO.sceneH     = math.max(240, GEO.slotsTop - GEO.sceneTop)
    GEO.centerY    = math.floor(GEO.sceneH / 2)
    -- 我方与敌方共用的站位整体下移；短屏时保留脚底安全间距。
    GEO.heroY      = math.max(0, math.min(math.floor(GEO.centerY - HERO_H / 2 + 85), GEO.sceneH - HERO_H - 24))
    GEO.groundFront = GEO.heroY + HERO_H                    -- 前排脚底对齐主角脚底
    GEO.groundBack  = GEO.groundFront - 210                  -- 后排更远（行距扩大50%）
    -- 底排更靠近镜头（贴图更大），脚底线下移但限制在战斗区内
    GEO.groundBottom = math.min(GEO.groundFront + 195, GEO.sceneH)

    if not geoLogged then                                   -- 只在首次计算时打印一行，便于真机排查
        geoLogged = true
        print(string.format("[ui] platform=%s SH=%d topInset=%d (sys=%d menu=%d menuTop=%s menuLeft=%s) bottomInset=%d",
            GEO.platform, SH, GEO.topInset,
            GEO.sysTopInset, GEO.menuBottomInset, tostring(GEO.menuTopInset),
            tostring(GEO.menuLeftInset), GEO.bottomInset))
    end
end

local function waveTypeLabel(t)
    return GD.waveTypeLabel(t)
end

local function icon(path, w, h, fit)
    return UI.Panel {
        width = w, height = h or w, backgroundImage = path,
        backgroundFit = fit or "contain", pointerEvents = "none",
    }
end

-- 属性显示值（含软上限换算）
function M.dispAttr(a, val)
    if a.id == "crit" then return GD.fmtPct(GD.critRate(val))
    elseif a.id == "acc" then return GD.fmtPct(GD.hitRate(0, val))
    elseif a.id == "evasion" then return GD.fmtPct(GD.dodgeRate(val, 0))
    elseif a.id == "effectHit" then return GD.fmtPct(GD.effectRate(val))
    elseif a.id == "controlResist" then return GD.fmtPct(GD.controlResistRate(val))
    elseif a.id == "lifesteal" then return GD.fmtPct(GD.lifestealRate(val))
    elseif a.id == "combo" then return GD.fmtPct(GD.comboRate(val))
    elseif a.id == "counter" then return GD.fmtPct(GD.counterRate(val))
    else
        -- 属性分配页保留完整数字，超过一亿后才用万；不改动榜单等页面的通用格式。
        val = val or 0
        if val > 1e8 then return GD.TXT("number_wan_fmt", val / 1e4) end
        return string.format("%d", math.floor(val + 0.5))
    end
end

local function displayEquipmentRating(attr, value)
    local balance=GD.Equipment.rules.attributeBalance
    if attr.id=='crit' or attr.id=='lifesteal' then
        return GD.fmtNum(math.floor(value+0.5))..' · '..GD.fmtPct(balance.RatingChance(attr.id,value,0.30))
    end
    return GD.fmtNum(math.floor(value+0.5))
end

-- 怪物布局（战斗场景局部坐标，场景 1080x560，地面基线约 y=500）
-- 修复：脚底对齐地面基线（不再被底边裁切）；前后两排分开站位（不再互相压住显得残缺）
function M.monsterLayout(i, count, tier)
    local baseW = { normal = 150, elite = 200, strong = 220, boss = 300 }
    local big = (tier == "boss" or tier == "elite" or tier == "strong")
    local ratio = big and 1.5 or 1.0
    if count == 1 then
        local w = baseW[tier] or 200
        local h = math.floor(w * ratio)
        local y = GEO.groundFront - h
        if y + h > GEO.sceneH then y = GEO.sceneH - h end
        if y < 8 then y = 8 end
        return { x = math.floor(790 - w / 2), y = y, w = w, h = h }
    end
    -- 生成顺序（按设计标注 1-6）：右列 前→后→底，然后左列 前→后→底
    -- 两列对齐（左 cx=680 / 右 cx=940），三行纵深：上后下前
    -- 脚底统一对齐由战斗区中心线派生的地线（随屏幕高度自适应）
    local COL_L, COL_R = 680, 940
    ---@type table<string, number>[]
    local spots = {
        { cx = COL_R, ground = GEO.groundFront,  scale = 1.0 },    -- 1 前右
        { cx = COL_R, ground = GEO.groundBack,   scale = 1.0 },    -- 2 后右
        { cx = COL_R, ground = GEO.groundBottom, scale = 1.0 },    -- 3 底右
        { cx = COL_L, ground = GEO.groundFront,  scale = 1.0 },    -- 4 前左
        { cx = COL_L, ground = GEO.groundBack,   scale = 1.0 },    -- 5 后左
        { cx = COL_L, ground = GEO.groundBottom, scale = 1.0 },    -- 6 底左
    }
    local s = spots[((i - 1) % 6) + 1]
    local w = math.floor((baseW[tier] or 150) * s.scale)
    local h = math.floor(w * ratio)
    local x = math.floor(s.cx - w / 2)
    local y = math.floor(s.ground - h)
    if y + h > GEO.sceneH then y = GEO.sceneH - h end
    if y < 8 then y = 8 end
    if x < 560 then x = 560 end
    return { x = x, y = y, w = w, h = h }
end

-- ============================================================================
-- 即时制横版渲染：战斗时以固定坐标原点映射主角、怪物与飞剑。
-- 背景独立匀速滚动，角色移动和击退不会移动镜头。
-- 本区不新增文件级 local：常量全部内联到函数体，引擎实例与开关走 M.* 字段。
-- ============================================================================

-- 即时制怪物屏幕位置：rel = 怪在主角右前方的距离（可 <0 表示已贴身）。
-- 横版推图是单条地平线：怪物统一站在主角同一地线，只按 rel 左右铺位（不做纵深排，
-- 否则后排怪脚会悬在滚动地面上方）。尺寸沿用 widget 初算的 lay.w/lay.h。
-- 挂 M 字段而非 local：gameui 主 chunk 局部数贴着 Lua 5.4 的 200 上限。
function M.rtMonsterPos(mon, rel)
    local anchorCx = HERO_X + HERO_W / 2   -- 主角身体中心锚点（HERO_* 为固定设计常量）
    local lay = mon._lay
    local w, h = lay.w, lay.h
    -- 屏幕中心：随相对距离线性铺开。远处怪允许超出右屏（scene overflow=hidden 裁掉），
    -- 随主角推进 / 怪左移自然「走进」画面；同波多怪 rel 已按 MONSTER_STRIDE 错开，不会叠成一坨。
    local cx = anchorCx + M.Realtime.RULES.visualCenterOffset + rel
    if cx < anchorCx + 40 then cx = anchorCx + 40 end
    -- 脚底贴主角所在前排地线（滚动地面顶缘即在此线附近）。
    local y = math.floor(GEO.groundFront - h)
    if y + h > GEO.sceneH then y = GEO.sceneH - h end
    if y < 8 then y = 8 end
    return math.floor(cx - w / 2), y, cx, GEO.groundFront
end

--- 即时制并行攻击的车道排布：多只怪逼近/交战时，把横向重叠的怪依次推入更右的
--- 车道并提高前排层级，保证双方各自出手动画完整可见、互不遮挡。
--- 每帧重算写入 m._rtLaneX/_rtLaneY，渲染循环直接读取。挂 M 字段以避开主 chunk
--- 200 局部上限（函数自身 local 在其原型内，不占名额）。
function M.layoutRealtimeLanes(dt)
    if not (M.rt and battle) then return end
    for _, m in ipairs(battle.monsters) do
        if m.alive and m.rt and m._lay then
            local left, top = M.rtMonsterPos(m, m.rt.wx-M.rt:screenOrigin())
            top=top+(m.rt.laneGroundOffset or 0)
            if m.rt.laneRel then
                left = HERO_X+HERO_W/2+m.rt.laneRel-m._lay.w/2
            end
            m._rtLaneCurrentX = left
            m._rtVisualMoving = m.rt.laneMoving == true
            m._rtLaneX = math.floor(left)
            m._rtLaneY = top
        end
    end
end

--- 即时制出手前冲：推进所有计时（0.22s sin 半波），到期自动清除。
function M.advanceRealtimeLunge(dt)
    local tbl = R.rtLunge
    if not tbl then return end
    for u, t in pairs(tbl) do
        local nt = t + math.max(0, dt)
        tbl[u] = nt < 0.22 and nt or nil
    end
end

--- 飞剑由主角站定释放，只有怪物出手时附加前冲或后坐位移。
function M.rtLungeOff(u)
    if u.__isPlayer then return 0 end
    local tbl = R.rtLunge
    local t = tbl and tbl[u]
    if not t then return 0 end
    local mag = (u.rt and u.rt.ranged) and 14 or 30
    return -math.sin(t / 0.22 * math.pi) * mag
end

-- 云层作为 UI 特效绘制：上下边缘逐步降至零透明度，不改变底下的远山。
local CloudGround = Widget:Extend('CloudGround')
function CloudGround:Render(nvg)
    local l = self:GetAbsoluteLayout()
    M.RepeatAtlas=M.RepeatAtlas or require('ui_repeat_atlas')
    self.repeatFrame=self.repeatFrame or M.RepeatAtlas.Load('cloud')
    if not self.repeatFrame then return end
    local steps = 64
    local scale = math.max(0.01, UI.GetScale())
    local function boundary(i)
        return math.floor((l.y + l.h*i/steps)*scale + 0.5)/scale
    end
    for i = 0, steps-1 do
        local edge = math.min(1, math.max(0, math.min(i, steps-1-i) / 24))
        local alpha = edge*edge*(3-2*edge)
        -- 中段不分条，避免相邻透明条带重复混合造成横纹。
        if i == 24 then
            nvgSave(nvg)
            nvgIntersectScissor(nvg, l.x, boundary(24), l.w, boundary(40)-boundary(24))
            M.RepeatAtlas.Draw(nvg,self.repeatFrame,l,self.scrollTileWidth,self.scrollX,1)
            nvgRestore(nvg)
        elseif alpha > 0 and (i < 24 or i >= 40) then
            nvgSave(nvg)
            nvgIntersectScissor(nvg, l.x, boundary(i), l.w, boundary(i+1)-boundary(i))
            M.RepeatAtlas.Draw(nvg,self.repeatFrame,l,self.scrollTileWidth,self.scrollX,alpha)
            nvgRestore(nvg)
        end
    end
end

-- 用绘制偏移而非 Yoga 布局位置滚动，避免坐标被取整到物理像素。
M.ScrollingImage = Widget:Extend('RealtimeScrollingImage')
function M.ScrollingImage:Render(nvg)
    local l = self:GetAbsoluteLayout()
    M.RepeatAtlas=M.RepeatAtlas or require('ui_repeat_atlas')
    self.repeatFrame=self.repeatFrame or M.RepeatAtlas.Load(self.props.atlasKey or 'ocean')
    M.RepeatAtlas.Draw(nvg,self.repeatFrame,l,self.scrollTileWidth,self.scrollX,1)
end

-- 即时制云海：背景推进和云层自身的缓慢流动分别计算。
-- 图 1080x260 与控件等宽 → backgroundFit=fill 为 1:1，无缝循环（生成时左右镜像对齐）。
function M.buildRealtimeGround(scene)
    local TILE = 1080
    -- 背景起点独立于单位站位，移动角色时不把整片草地一起推下去。
    local originalTop = GEO.sceneTop + GEO.centerY + HERO_H / 2 - 74
    local originalHeight = math.max(260, GEO.slotsTop + SLOTS_H / 2 - originalTop)
    local height = originalHeight * 4 / 3
    -- 保留加高后的尺寸，向下移动，露出角色上方的海面。
    local top = originalTop - (height - originalHeight) + 100
    local band = UI.Panel { position = "absolute", left = 0, top = top, width = W, height = height,
        backgroundColor = { 0, 0, 0, 0 }, pointerEvents = "none", overflow = "hidden", zIndex = 0 }
    local a = CloudGround { position = "absolute", left = 0, top = 0, width = W, height = height, pointerEvents = "none" }
    a.scrollTileWidth = TILE
    band:AddChild(a)
    band:SetVisible(M.rt ~= nil)   -- 仅即时制可见，避免回合制首帧一闪
    scene:AddChild(band)
    R.rtGround = { band = band, a = a, tile = TILE }
end

-- 远山与前景以不同速度循环，关卡之间保持同一场景。
function M.buildRealtimeFar(scene)
    -- 同比缩小远山，将地平线抬高，让战斗发生在远山前上方的云海中。
    local farScale = 0.78
    local tile = 3240 * farScale
    local farHeight = (GEO.sceneTop + GEO.sceneH) * farScale
    local backdropHeight = GEO.slotsTop + SLOTS_H + 50
    local band = UI.Panel { position = 'absolute', left = 0, top = 0, width = W,
        height = backdropHeight, backgroundColor = { 139, 215, 244, 255 }, pointerEvents = 'none', overflow = 'hidden', zIndex = 0 }
    -- 海面铺在远山的透明渐变后方，云层和角色继续处于海面上方。
    local seaTop = farHeight * 0.68
    local seaHeight = backdropHeight - seaTop
    local seaTile = 1620
    local seaA = M.ScrollingImage { position = 'absolute', left = 0, top = seaTop, width = W, height = seaHeight,
        pointerEvents = 'none' }
    band:AddChild(seaA)
    local a = M.ScrollingImage { position = 'absolute', left = 0, top = 0, width = W, height = farHeight,
        atlasKey = 'mountain', pointerEvents = 'none' }
    a.scrollTileWidth, seaA.scrollTileWidth = tile, seaTile
    band:AddChild(a); band:SetVisible(false); scene:AddChild(band)
    R.rtFar = { band = band, a = a, tile = tile, seaA = seaA, seaTile = seaTile }
end

-- 每帧推进滚动：世界向右流动 → 贴图像左移；scroll ∈ [0, TILE)。
function M.updateRealtimeGround(dt)
    local g = R.rtGround
    if not g then return end
    if not M.rt then
        g.band:SetVisible(false)
        if R.rtFar then R.rtFar.band:SetVisible(false) end
        return
    end
    g.band:SetVisible(true)
    g.backgroundElapsed = (g.backgroundElapsed or 0) + math.max(0, dt or 0)
    local scroll = M.rt.rules.backgroundOffset(g.backgroundElapsed, g.tile)
    g.a.scrollX = -scroll
    local far = R.rtFar
    if far then
        far.band:SetVisible(true)
        local offset = M.rt.rules.backgroundOffset(g.backgroundElapsed, far.tile)
        far.a.scrollX = -offset
        local seaOffset = M.rt.rules.backgroundOffset(g.backgroundElapsed, far.seaTile)
        far.seaA.scrollX = -seaOffset
    end
end

-- ============================================================================
-- 技能冷却扇形遮罩（时钟逆时针扫描）
-- 黑色扇形从 12 点起逆时针铺展，覆盖角度 = 剩余冷却比例；冷却推进时
-- 亮/暗分界线逆时针旋转一周，转过的区域恢复可见（=已冷却完）。
-- 仅重写 Render 画扇形；数字文本作为子节点由框架渲染在最上层。
-- ============================================================================
local Sweep = Widget:Extend("CdSweep")
function Sweep:Init(props)
    Widget.Init(self, props or {})
    self.cdP = 1
end
function Sweep:Render(nvg)
    local p = self.cdP or 0
    if p <= 0 then return end
    if p > 1 then p = 1 end
    local l = self:GetAbsoluteLayout()
    local cx, cy = l.x + l.w / 2, l.y + l.h / 2
    local half = math.min(l.w, l.h) / 2
    local r = self.roundMask and half or math.sqrt((l.w / 2) ^ 2 + (l.h / 2) ^ 2) + 4
    local corner = self.skillRadius and half * 2 * self.skillRadius / self.props.width
    local a0 = -math.pi / 2                                   -- 起始：12 点
    local a1 = a0 - 2 * math.pi * p                           -- 逆时针（角度递减）
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx, cy)
    local N = corner and math.ceil(96*p) or 56
    local endX,endY
    for i = 0, N do
        local th = a0 + (a1 - a0) * i / N
        local dx,dy=math.cos(th),math.sin(th)
        if corner then
            -- overflow 只裁矩形。射线先与直边相交，进入角区则改取圆弧交点。
            local a,b=math.abs(dx),math.abs(dy)
            local d=half-corner
            r=half/math.max(a,b)
            if r*math.min(a,b)>d then
                r=d*(a+b)+math.sqrt(math.max(0,corner*corner-d*d*(a-b)^2))
            end
        end
        endX,endY=cx+r*dx,cy+r*dy
        nvgLineTo(nvg,endX,endY)
    end
    nvgClosePath(nvg)
    nvgFillColor(nvg, nvgRGBA(0, 0, 0, 165))
    nvgFill(nvg)
    -- 扫描边界亮线，指示冷却推进方向
    nvgBeginPath(nvg)
    nvgMoveTo(nvg, cx, cy)
    nvgLineTo(nvg,endX,endY)
    nvgStrokeColor(nvg, nvgRGBA(255, 255, 255, 90))
    nvgStrokeWidth(nvg, 2)
    nvgStroke(nvg)
end

-- ============================================================================
-- 战斗加速（X1/X2/X3 单槽循环）+ 激励视频（解锁 X3，60 分钟）
-- 倍率同时作用于：battle 逻辑时钟、Spine 动画播放速度、音效变调（BGM 不变）
-- ============================================================================
local function gameSpineSpeedOn(sp)
    if sp then pcall(function() sp:SetSpeed(R.hitStops and R.hitStops[sp] and 0 or GameSpeed) end) end
end
local function gameApplySpineSpeed()
    gameSpineSpeedOn(R.heroSpine)
    if battle then
        for _, m in ipairs(battle.monsters or {}) do gameSpineSpeedOn(m._spine) end
    end
end
function M.TrialSpeedIndex()
    local run = GD.session.run
    if run and SPEED_RULES[run.battleSpeedIndex] then return run.battleSpeedIndex end
    local code = assert(GD.cfg.modes.trial.defaultSpeedCode, "极限模式缺少默认倍速")
    for index, rule in ipairs(SPEED_RULES) do
        if rule.code == code then return index end
    end
    error("极限模式默认倍速不存在: " .. tostring(code))
end
local function refreshGmSpeedButtons()
    local inTrial = GD.session.mode == "trial"
    local activeIndex = inTrial and M.TrialSpeedIndex() or speedSel
    for index, button in ipairs(R.gmSpeedButtons or {}) do
        button:SetStyle({ backgroundColor = rgba((inTrial or not localGmSpeed) and activeIndex == index and C.blue or C.navy) })
    end
    for multiplier, button in pairs(R.localGmSpeedButtons or {}) do
        button:SetStyle({ backgroundColor = rgba(not inTrial and localGmSpeed == multiplier and C.blue or C.navy) })
    end
end
local function gameNormalSpeedIndex()
    -- 限时倍率到期后使用已解锁的最高常规倍率，不受旧存档或之前选择 X1 影响。
    local index = 1
    for candidate, rule in ipairs(SPEED_RULES) do
        if not rule.requiresAd and (GD.main.bestLayer or 1) >= rule.unlockLayer
            and rule.multiplier > SPEED_RULES[index].multiplier then
            index = candidate
        end
    end
    return index
end
local function gameRefreshSpeedBtn()
    local inTrial = GD.session.mode == "trial"
    local rule = assert(SPEED_RULES[inTrial and M.TrialSpeedIndex() or speedSel], "加速档位不存在: " .. tostring(speedSel))
    if R.speedValue then R.speedValue:SetText(string.format("×%g", rule.multiplier)) end
    if R.speedCd then R.speedCd:SetVisible(not inTrial and rule.requiresAd == true and not gmSpeedOverride) end
    if R.localGmSpeedLabel then
        R.localGmSpeedLabel:SetText(localGmSpeed and ("GM X" .. localGmSpeed) or "")
        R.localGmSpeedLabel:SetVisible(not inTrial and localGmSpeed ~= nil)
    end
end
function M.ApplyModeSpeed()
    -- speedSel和GM倍率仅属于主线；极限倍速只保存在本次挑战的run上。
    GameSpeed = GD.session.mode == "trial" and SPEED_RULES[M.TrialSpeedIndex()].multiplier
        or localGmSpeed or SPEED_RULES[speedSel].multiplier
    Audio.sfxRate = GameSpeed
    gameApplySpineSpeed()
    gameRefreshSpeedBtn()
    refreshGmSpeedButtons()
end
local function gameSetSpeed(index, isGmOverride, mainOnly)
    if isGmOverride and not CloudSave.IsGM() then return false end
    local rule = assert(SPEED_RULES[index], "加速档位不存在: " .. tostring(index))
    if GD.session.mode == "trial" and not mainOnly then
        GD.session.run.battleSpeedIndex = index
        M.ApplyModeSpeed()
        return true
    end
    localGmSpeed = nil
    speedSel = index
    gmSpeedOverride = isGmOverride == true
    GD.main.battleSpeedIndex = index
    GD.main.gmSpeedOverride = gmSpeedOverride
    -- X3 不覆盖玩家最近选择的常规档位，本地 GM 倍率也不写入该偏好。
    if not rule.requiresAd then GD.main.normalBattleSpeedIndex = index end
    M.ApplyModeSpeed()
    GD.SaveNow()
    GD.SaveSettingsNow()
end
local function gameSetLocalGmSpeed(multiplier)
    if GD.session.mode == "trial" then return end
    if not CloudSave.IsGM() or not CloudSave.IsLocalPreview() then return end
    if multiplier ~= 5 and multiplier ~= 10 then return end
    localGmSpeed = multiplier
    gmSpeedOverride = true
    GameSpeed = multiplier
    Audio.sfxRate = multiplier
    gameApplySpineSpeed()
    gameRefreshSpeedBtn()
    refreshGmSpeedButtons()
end
local function speedDurationSec(rule)
    if not rule.buffId then return 0 end
    local buff = assert(GD.cfg.buffs[rule.buffId], rule.code .. " 缺少时长 Buff")
    return assert(buff.time, rule.code .. " 的 Buff 缺少 BuffTime") / 1000
end
local function speedMultiplierText(rule)
    return string.format("%g", rule.multiplier)
end
local function showSpeedLocked(rule)
    if not rule.lockedText then return end
    if rule.requiresAd then
        M.ShowTips(GD.TXT(rule.lockedText, math.floor(speedDurationSec(rule) / 60), speedMultiplierText(rule)), nil, nil, true)
    else
        M.ShowTips(GD.TXT(rule.lockedText, rule.unlockLayer, speedMultiplierText(rule)), nil, nil, true)
    end
end
local gameAdFinish   -- 前向声明（广告 watchdog 会调用它）
function M.CheckAdWatchdog(dt)
    if not adInFlight or not activeAdRequest then return end
    adWatchT = adWatchT - math.max(0, dt or 0)
    if adWatchT > 0 and os.time() < activeAdRequest.expiresAt then return end
    local request = activeAdRequest
    request.timedOut = true
    -- 与正常回调共用一次性结算，迟到回调不能发奖或清掉新请求。
    gameAdFinish({ success = false, msg = "ad response timeout" }, request)
end
-- X3 时长到期 → 自动恢复最高常规倍率（当前为 X2，每秒检查，Update 驱动）
local expChkT = 0
local function gameTickSpeed(dt)
    expChkT = expChkT + dt
    if expChkT < GD.cfg.global.speedExpiryCheckSec then return end
    expChkT = 0
    local rule = assert(SPEED_RULES[speedSel], "加速档位不存在: " .. tostring(speedSel))
    if GD.session.mode ~= "trial" and rule.requiresAd and not gmSpeedOverride and (GD.main.speed3End or 0) <= os.time() then
        gameSetSpeed(gameNormalSpeedIndex())
        if rule.expiredText then
            M.ShowTips(GD.TXT(rule.expiredText, speedMultiplierText(rule),
                speedMultiplierText(SPEED_RULES[speedSel])), nil, nil, true)
        end
    elseif GD.session.mode ~= "trial" and rule.requiresAd and not gmSpeedOverride and R.speedCd then
        -- 剩余 >=1 小时显示 HH:MM:SS；不足 1 小时显示 MM:SS
        local s = math.max(0, (GD.main.speed3End or 0) - os.time())
        local text
        if s >= 3600 then
            text = string.format("%02d:%02d:%02d", s // 3600, (s % 3600) // 60, s % 60)
        else
            text = string.format("%02d:%02d", s // 60, s % 60)
        end
        -- Yoga 的宽度包含左右内边距；按最宽数字测量，避免每秒改变底框宽度。
        local sample = text:gsub("%d", "8")
        local fontSize, fontFace = Theme.FontSize(18), Theme.FontFace(nil, "bold")
        local measured = math.max(UI.MeasureTextWidth(sample, fontSize, fontFace), UI.MeasureTextWidth(text, fontSize, fontFace))
        local width = math.max(160, tonumber(R.speedCd.props.width) or 0, math.ceil(measured) + 32)
        if R.speedCd.props.width ~= width then
            R.speedCd:SetStyle({ width = width })
            if R.speedCdBox then R.speedCdBox:SetStyle({ width = width }) end
        end
        R.speedCd:SetText(text)
    end
end
-- 广告按钮奖励：1001 单抽箱，沿用主线最高层数的掉落解锁与品质规则。
local function grantAdSkillBook()
    local tempRun = { bag = GD.main.bag, dex = GD.main.dex, bestLayer = GD.main.bestLayer }
    local granted = GD.rollDropBox(SynthRng, tempRun, 1001, 0)
    applyConfiguredAutoBuild(GD.session.run)
    GD.SaveNow()
    M.RefreshBag()
    for _, g in ipairs(granted) do
        if g.skillId and GD.skillsById[g.skillId] then
            gameToast("获得技能书", { duration = 2.5, skillId = g.skillId })
        else
            gameToast(GD.TXT("drop_ok", g.name), { duration = 2.5 })
        end
    end
    return #granted > 0
end

local function grantAdGem()
    local total = 0
    for _, gem in ipairs(GD.cfg.gems.list) do total = total + gem.dropWeight end
    if total <= 0 then return false end
    local roll = SynthRng:range(1, total)
    for _, gem in ipairs(GD.cfg.gems.list) do
        roll = roll - gem.dropWeight
        if roll <= 0 then
            local ok, result = GD.addGemToBag(GD.main, gem.id)
            if not ok then M.ShowTips(result, nil, nil, true); return false end
            GD.main.gemBagUnread = true
            if GD.session.mode == "main" and GD.session.run then GD.session.run.gemBagUnread = true end
            GD.SaveNow()
            M.RefreshSkillRedDot()
            if pageShown == "gem" then M.RefreshGemBag() end
            gameToast("获得" .. gem.name, { duration = 2.5 })
            return true
        end
    end
    return false
end

-- 广告成功发奖：按 pending 来源分支（X3 时长 / 随机技能书），并计入每日次数
gameAdFinish = function(result, request)
    if not request or request.finished then return end
    request.finished = true
    -- 旧请求回调不能清掉新请求的等待、奖励来源或广告静音状态。
    if activeAdRequest == request then
        activeAdRequest = nil
        adInFlight = false
        adWatchT = -1
        pendingSpeedIndex, pendingAdAction = nil, nil
        Audio.SetAdMuted(false)
    end
    print("[ad] 请求结算 #" .. request.serial .. " success=" .. tostring(result and result.success == true)
        .. " delayed=" .. tostring(request.timedOut == true) .. " msg=" .. tostring(result and result.msg))
    local ok = result and result.success == true
    -- 世界等级只认本次完整播放，不能进入倍速的免广告或不可用补发分支。
    if request.worldResult then
        local expired = request.timedOut or os.time() >= request.expiresAt
        request.worldResult(ok and not expired, expired and "广告响应超时，未扣充能" or "广告未完成，未扣充能")
        return
    end
    if not ok then
        if request.action and request.action:match("^buff_") then
            M.ShowTips(GD.TXT("ad_fail"), nil, nil, true)
            return
        end
        if request.timedOut then
            -- 无回调超时只解锁并恢复声音，不走广告不可用的补发奖励策略。
            M.ShowTips(GD.TXT("ad_wait_timeout"), nil, nil, true)
            return
        end
        local msg = tostring(result and result.msg or "")
        local playedButIncomplete = msg:find("manual close", 1, true)
            or msg:find("跳过", 1, true) or msg:find("关闭", 1, true)
            or msg:find("未完成", 1, true) or msg:find("skip", 1, true)
        if playedButIncomplete then
            -- 广告已展示但玩家提前关闭：通道正常，不发奖、不弹补发提示
            print("[ad] 玩家未完整观看，不发奖: " .. msg)
            M.ShowTips(GD.TXT("ad_close_no_reward"), nil, nil, true)
            return
        end
        -- 广告未拉起/加载失败/平台不支持：视为不可用，直接补发奖励并提示
        print("[ad] 广告不可用，直接发放奖励: " .. msg)
        request.bypass = true
        ok = true
    end
    if ok then
        if request.entry and not request.bypass then GD.AdWatchRecordComplete(request.entry) end
        local granted = false
        if request.speedIndex then
            local index = request.speedIndex
            local rule = assert(SPEED_RULES[index], "加速档位不存在: " .. tostring(index))
            local durationSec = speedDurationSec(rule)
            local base = math.max(os.time(), GD.main.speed3End or 0)
            GD.main.speed3End = base + durationSec
            -- 若超时后已切到极限，奖励仍属于主线，不覆盖极限当前倍速。
            gameSetSpeed(index, false, true)
            if rule.grantedText then
                M.ShowTips(GD.TXT(rule.grantedText, speedMultiplierText(rule), math.floor(durationSec / 60)), nil, nil, true)
            end
            GD.AdConsumeDaily()   -- 完整观看成功 → 计入当日广告次数
            granted = true
        elseif request.action then
            local kind = request.action
            local buffKind = kind:match("^buff_(.+)$")
            if buffKind then
                granted = GD.AdBuffGrant(buffKind)
                M.ShowTips(granted and "增益时间增加60分钟" or "增益保存失败，请重试", nil, nil, true)
            else
                granted = kind == "skill" and grantAdSkillBook() or kind == "gem" and grantAdGem()
            end
            if granted and not buffKind then
                GD.AdChestConsumeDaily(kind)
            elseif not granted then
                print("[ad] 宝箱奖励发放失败，未计次: " .. tostring(kind))
            end
        end
        if request.bypass and granted then M.ShowModal("温馨提示", M.AdPolicy.notice, "continue") end
    else
        print("[ad] 广告未完成: " .. tostring(result and result.msg))
        M.ShowTips(GD.TXT("ad_fail"), nil, nil, true)
    end
end

function M.OnSpeedBtn()
    if adInFlight then return end
    if GD.session.mode == "trial" then
        gameSetSpeed(M.TrialSpeedIndex() % #SPEED_RULES + 1)
        return
    end
    if localGmSpeed then
        gameSetSpeed(1)
        return
    end
    if gmSpeedOverride then
        gmSpeedOverride = false
        gameRefreshSpeedBtn()
        refreshGmSpeedButtons()
    end
    -- 当前已是广告加速档时，点击直接续时，不切回普通倍率。
    if SPEED_RULES[speedSel].requiresAd then
        pendingSpeedIndex = speedSel
        M.gameShowAd()
        return
    end
    local nx = speedSel % #SPEED_RULES + 1
    local rule = assert(SPEED_RULES[nx], "加速档位不存在: " .. tostring(nx))
    if (GD.main.bestLayer or 1) < rule.unlockLayer then
        showSpeedLocked(rule)
        return
    end
    if rule.requiresAd and (GD.main.speed3End or 0) <= os.time() then
        if M.AdPolicy.enabled then showSpeedLocked(rule) end
        pendingSpeedIndex = nx
        M.gameShowAd()
        return
    end
    gameSetSpeed(nx)
end
-- 激励视频请求：防连点；无回调超时后结束请求、恢复操作。
local function gameShowAd(worldResult,rewardEntry)
    if adInFlight then
        if worldResult then worldResult(false, "已有广告正在播放") end
        return
    end
    local buffKind = pendingAdAction and pendingAdAction:match("^buff_(.+)$")
    if worldResult then
        if pendingAdAction or pendingSpeedIndex or not M.AdPolicy.enabled or not (sdk and sdk.ShowRewardVideoAd) then
            worldResult(false, "广告暂不可用，未扣充能")
            return
        end
    -- 世界等级有独立充能，其余入口沿用各自的每日次数。
    elseif buffKind and GD.AdBuffRemainingToday(buffKind) <= 0
        or pendingAdAction and not buffKind and GD.AdChestRemainingToday(pendingAdAction) <= 0
        or not pendingAdAction and GD.AdRemainingToday() <= 0 then
        M.ShowTips(GD.TXT("ad_limit_reached"), nil, nil, true)
        pendingAdAction, pendingSpeedIndex = nil, nil
        return
    end
    if not M.AdPolicy.enabled and not buffKind then
        adRequestSerial = adRequestSerial + 1
        local request = {serial = adRequestSerial, speedIndex = pendingSpeedIndex,
            action = pendingAdAction, bypass = true}
        activeAdRequest = request
        adInFlight = true
        gameAdFinish({success = true, msg = "ads disabled"}, request)
        return
    end
    if not (sdk and sdk.ShowRewardVideoAd) then
        pendingAdAction, pendingSpeedIndex = nil, nil
        M.ShowWarning(GD.TXT("tip_feature_locked"), nil, nil, true) return
    end
    adInFlight = true
    adWatchT = GD.cfg.global.adWatchdogSec
    adRequestSerial = adRequestSerial + 1
    local requestSerial = adRequestSerial
    local adEntry = worldResult and (rewardEntry or "world") or pendingSpeedIndex and "speed" or (pendingAdAction == "skill" and "chest_skill" or pendingAdAction == "gem" and "chest_gem" or pendingAdAction)
    local request = {serial = requestSerial, speedIndex = pendingSpeedIndex, action = pendingAdAction, entry = adEntry,
        expiresAt = os.time() + adWatchT, worldResult = worldResult}
    activeAdRequest = request
    GD.AdWatchRecordRequest(adEntry)
    Audio.SetAdMuted(true)
    -- 部分预览端可能同步回调，先等 SDK 确认接受，再结算第一条结果。
    local waiting, immediate = worldResult ~= nil, nil
    local called, accepted = pcall(function()
        return sdk:ShowRewardVideoAd(function(result)
            if waiting then
                immediate = immediate or result or {success = false}
                return
            end
            gameAdFinish(result, request)
        end)
    end)
    waiting = false
    if not called then
        print("[ad] 广告请求异常: " .. tostring(accepted))
        gameAdFinish({ success = false, msg = "request failed" }, request)
        return
    end
    if accepted == false or (worldResult and accepted ~= true) then
        gameAdFinish({ success = false, msg = "not accepted" }, request)
    elseif immediate then
        gameAdFinish(immediate, request)
    end
end
M.gameShowAd = gameShowAd
local function adWatchStatsText()
    local parts = {}
    for _, e in ipairs({ { key = "speed", name = "加速" }, { key = "chest_skill", name = "技能宝箱" }, { key = "chest_gem", name = "宝石宝箱" },
        { key = "buff_damage", name = "伤害增益" }, { key = "buff_defense", name = "防御增益" }, { key = "buff_health", name = "气血增益" } }) do
        local s = GD.AdWatchGet(e.key)
        parts[#parts + 1] = string.format("%s %d/%d", e.name, s and s.completed or 0, s and s.requests or 0)
    end
    return table.concat(parts, "  |  ")
end
function M.AdChestQualityText(kind)
    local first, last
    local function add(quality)
        local order = GD.qOrder[quality]
        if order then
            if not first or order < first.order then first = GD.qById[quality] end
            if not last or order > last.order then last = GD.qById[quality] end
        end
    end
    if kind == "skill" then
        local run = { bestLayer = GD.main.bestLayer or 1 }
        for _, entry in ipairs(GD.cfg.monsters.boxes[1001] or {}) do
            local item = entry.reward and GD.cfg.items[entry.reward[1]]
            if item and item.type == GD.cfg.types.item.skill_book and (entry.prob or 0) > 0
                and GD.isDropEntryUnlocked(run, entry) and GD.itemQualityAllowed(run, entry.reward[1]) then
                add(item.quality)
            end
        end
    else
        for _, gem in ipairs(GD.cfg.gems.list) do
            if (gem.dropWeight or 0) > 0 then add(gem.quality) end
        end
    end
    if not first then return "暂无可获得的" .. (kind == "skill" and "技能书" or "宝石") end
    local range = first == last and first.name or (first.name .. "至" .. last.name)
    return "随机获得" .. range .. "品质" .. (kind == "skill" and "技能书" or "宝石")
end

function M.OnAdBtn()
    if battleTestActive then return end
    if adInFlight then return end
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH,
        backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
    local card = UI.Panel { width = 920, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 28,
        alignItems = "center", gap = 12, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
    local close = UI.Panel { width = 60, height = 48, alignSelf = "flex-end", justifyContent = "center", alignItems = "center" }
    close:AddChild(UI.Label { text = "×", fontSize = 36, fontColor = C.ink, fontWeight = "bold" })
    close.props.onClick = function() overlay:Destroy() end
    card:AddChild(close)
    for index, entry in ipairs({
        { kind = "skill", title = "技能宝箱", description = M.AdChestQualityText("skill"), image = "image/book.png" },
        { kind = "gem", title = "宝石宝箱", description = M.AdChestQualityText("gem"), image = "image/gen.png" },
        { kind = "damage", title = "伤害1.5倍", description = "60分钟内伤害提升至1.5倍", image = "image/buff_damage_native_20261107.png", buff = true },
        { kind = "defense", title = "防御1.5倍", description = "60分钟内防御提升至1.5倍", image = "image/buff_defense_native_20261107.png", buff = true },
        { kind = "health", title = "气血1.5倍", description = "60分钟内气血上限提升至1.5倍", image = "image/buff_health_native_20261107.png", buff = true },
    }) do
        if index > 1 then
            card:AddChild(UI.Panel { width = 826, height = 2, backgroundColor = { 201, 183, 138, 180 }, pointerEvents = "none" })
        end
        local row = UI.Row { id = "ad_reward_row_" .. entry.kind, width = 840, height = 140, gap = 20,
            alignItems = "center", justifyContent = "center" }
        row:AddChild(UI.Panel { width = 124, height = 124, backgroundImage = entry.image, backgroundFit = "contain", pointerEvents = "none" })
        local description = UI.Panel { width = 414, gap = 4, justifyContent = "center", pointerEvents = "none" }
        description:AddChild(UI.Label { text = entry.title, fontSize = 33, fontColor = C.ink, fontWeight = "bold" })
        description:AddChild(UI.Label { text = entry.description, fontSize = 21, fontColor = C.ink })
        row:AddChild(description)
        local button = UI.Panel { id = "ad_reward_button_" .. entry.kind, width = 260, height = 80,
            backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill",
            justifyContent = "center", alignItems = "center" }
        local limit = entry.buff and 10 or GD.AdChestDailyLimit(entry.kind)
        local remaining = entry.buff and GD.AdBuffRemainingToday(entry.kind) or GD.AdChestRemainingToday(entry.kind)
        local buttonText = not entry.buff and not M.AdPolicy.enabled and "领取奖励" or "观看广告"
        button:AddChild(UI.Label { text = string.format("%s %d/%d", buttonText, limit - remaining, limit),
            fontSize = 24, fontColor = C.ink, fontWeight = "bold" })
        button.props.onClick = function()
            if entry.buff and GD.session.mode ~= "main" then M.ShowWarning("请在主线使用增益", nil, nil, true); return end
            local left = entry.buff and GD.AdBuffRemainingToday(entry.kind) or GD.AdChestRemainingToday(entry.kind)
            if left <= 0 then M.ShowTips(GD.TXT("ad_limit_reached"), nil, nil, true); return end
            if entry.kind == "gem" and #(GD.main.gemBag or {}) >= GD.cfg.gems.settings.bagCapacity then
                M.ShowWarning("宝石背包已满", nil, nil, true); return
            end
            pendingSpeedIndex, pendingAdAction = nil, entry.buff and "buff_" .. entry.kind or entry.kind
            overlay:Destroy()
            M.gameShowAd()
        end
        bindPressFeedback(button)
        row:AddChild(button)
        card:AddChild(row)
    end
    overlay:AddChild(card)
    R.root:AddChild(overlay)
end
local SIM_BUILD_LABELS = {
    boss_break = "破王构筑",
    sustain_kill = "击杀续航",
    attack_cycle = "攻击循环",
    starter_safe = "稳定生存",
    hp_tank = "生命坦克",
    crit_burst = "暴击爆发",
    speed_chain = "速度连击",
}
local SIM_PROFILE_LABELS = {
    starter = "初期档",
    mid = "中期档",
    late = "后期档",
}
local SIM_PROFILE_POINTS = {
    starter = "生命20 / 攻击20 / 防御5 / 速度5",
    mid = "生命45 / 攻击70 / 防御20 / 速度15",
    late = "生命80 / 攻击150 / 防御35 / 速度35 / 暴击10",
}

local function simSkillNames(build)
    local names = {}
    for sid in string.gmatch(build or "", "[^+]+") do
        local sk = GD.skillsById[sid]
        names[#names + 1] = sk and sk.name or sid
    end
    return table.concat(names, "、")
end

function M.simAllocText(alloc)
    if not alloc then return "未记录" end
    return string.format("生命%d / 攻击%d / 防御%d / 速度%d / 暴击%d",
        alloc.hp or 0, alloc.atk or 0, alloc.def or 0, alloc.spd or 0, alloc.crit or 0)
end

function M.showBalanceResults(buildResults, batchIndex, pointBudget)
    local rows = {}
    table.sort(buildResults, function(a, b)
        if a.layers ~= b.layers then return a.layers > b.layers end
        if a.wave ~= b.wave then return a.wave > b.wave end
        return a.seconds < b.seconds
    end)
    for i = 1, math.min(10, #buildResults) do
        local m = buildResults[i]
        local status = m.status == "达成属性点" and "属性点达成" or "保险上限"
        rows[#rows + 1] = {
            summary = string.format("%d. %s / %s    已清%d层 · 第%d波 · 属性点%d/%d · %s",
                i, SIM_BUILD_LABELS[m.buildName] or m.buildName,
                SIM_PROFILE_LABELS[m.profile] or m.profile,
                m.layers, m.wave, m.earnedPoints or 0, pointBudget or m.attributeBudget or 0, status),
            points = "加点比例：" .. (SIM_PROFILE_POINTS[m.profile] or "未配置") .. " · 最终分配：" .. M.simAllocText(m.alloc) .. " · 死亡重试：" .. (m.retries or 0) .. "次",
            skills = "技能配置：" .. simSkillNames(m.build),
            activeSkills = m.unlockedSlots > 0 and ("实际生效：" .. simSkillNames(m.activeBuild))
                or ("实际生效：无（当前仅解锁0/" .. GD.skillSlotCount() .. "个技能槽）"),
            unlockedSlots = m.unlockedSlots,
        }
    end
    local reached = 0
    for _, m in ipairs(buildResults) do if m.status == "达成属性点" then reached = reached + 1 end end
    print(string.format("[战斗诊断] 批次结算 批次=%d/7 属性点=%d 结果数=%d 达成=%d 未达成=%d",
        batchIndex or 1, pointBudget or 0, #buildResults, reached, #buildResults - reached))
    for _, m in ipairs(buildResults) do
        print(string.format("[战斗诊断] 批次结果 批次=%d/7 属性点=%d 构筑=%s 档位=%s 层=%d 波=%d 已获点=%d 状态=%s 重试=%d 技能槽=%d/%d",
            batchIndex or 1, pointBudget or 0, m.buildName or "未知", m.profile or "未知",
            m.layers or 0, m.wave or 0, m.earnedPoints or 0, m.status or "未知",
            m.retries or 0, m.unlockedSlots or 0, GD.skillSlotCount()))
    end
    M.ShowBalanceReport(string.format("战斗模拟器（属性点%d · 第%d/7批）", pointBudget or 0, batchIndex or 1), rows,
        string.format("共%d组：属性点达成%d · 未达成%d", #buildResults, reached, #buildResults - reached))
end

function M.OnSysBtn()
    if battleTestActive then return end
    -- 每批只测试一套技能构筑的三个加点档位，避免远程预览一次运行过长。
    if balanceJob then return end
    local batch = balanceBatchIndex
    local budgets = BalanceSim.AttributePointBudgets()
    local pointBudget = budgets[balanceBudgetIndex] or budgets[1]
    balanceBatchIndex = (balanceBatchIndex % 7) + 1
    if balanceBatchIndex == 1 then balanceBudgetIndex = (balanceBudgetIndex % #budgets) + 1 end
    local startIndex = (batch - 1) * 3 + 1
    balanceRunSerial = balanceRunSerial + 1
    balanceJob = { index = startIndex, endIndex = startIndex + 2, total = 3, results = {}, batch = batch, pointBudget = pointBudget, serial = balanceRunSerial }
    print(string.format("[战斗诊断] 模拟器开始 流水号=%d 属性点=%d 第%d/7批 索引=%d-%d 共3组",
        balanceRunSerial, pointBudget, batch, startIndex, startIndex + 2))
    M.ShowTips(string.format("战斗模拟器正在计算属性点%d，第%d/7批，请稍候", pointBudget, batch), nil, nil, true)
end

-- ============================================================================
-- 顶部战斗区
-- ============================================================================
function M.BuildRealtimeField(top)
    local topH = GEO.slotsTop + SLOTS_H + 50

    local scenery = UI.Panel { position = "absolute", left = 0, top = 0, width = W,
        height = topH, zIndex = 0, backgroundColor = { 0, 0, 0, 0 }, pointerEvents = "none", overflow = "hidden" }
    top:AddChild(scenery)
    M.buildRealtimeFar(scenery)
    M.buildRealtimeGround(scenery)
    local scene = UI.Panel {
        id = R.activity and "activity_combat_scene" or nil,
        position = "absolute", left = 0, top = GEO.sceneTop, width = W, height = GEO.sceneH,
        zIndex = 1, backgroundColor = { 0, 0, 0, 0 }, overflow = "hidden", pointerEvents = "box-none",
    }
    R.scene = scene
    top:AddChild(scene)
end

local function buildTopBattle()
    local topH = GEO.slotsTop + SLOTS_H + 50
    local top = UI.Panel { position = "absolute", left = 0, top = 0, width = W, height = topH, pointerEvents = "box-none" }
    M.BuildRealtimeField(top)
    local scene=R.scene

    -- 图鉴打开时点击战斗画面，返回进入图鉴前的页面。
    R.atlasSceneDismiss = UI.Panel {
        position = "absolute", left = 0, top = GEO.sceneTop, width = W, height = GEO.sceneH,
        backgroundColor = { 0, 0, 0, 0 }, pointerEvents = "auto",
    }
    R.atlasSceneDismiss.props.onClick = function()
        if pageShown == "monster_atlas" then M.ShowPage(R.atlasReturnPage or "attr") end
    end
    R.atlasSceneDismiss:SetVisible(false)
    top:AddChild(R.atlasSceneDismiss)

    -- 两端固定，中段横向伸缩；切线避开左侧剑饰和祥云。
    local waveBlock = UI.Panel { id = "wave_round_panel", position = "absolute", left = (W - 400) / 2, top = GEO.hudTop + HUD_PAD_TOP, width = 400, height = 72,
        alignItems = "center", justifyContent = "center", paddingLeft = 123, paddingRight = 50 }
    R.waveBlock = waveBlock
    local frame = UI.Panel { position='absolute', left=0, right=0, top=0, height=72, pointerEvents='none' }
    waveBlock:AddChild(frame)
    frame:AddChild(UI.Panel { position='absolute', left=122, right=87, top=0, height=72,
        backgroundImage='image/fengshen_ui/hud_stage_middle.png', backgroundFit='fill', pointerEvents='none' })
    frame:AddChild(UI.Panel { position='absolute', left=0, top=0, width=123, height=72,
        backgroundImage='image/fengshen_ui/hud_stage_left.png', backgroundFit='fill', pointerEvents='none' })
    frame:AddChild(UI.Panel { position='absolute', right=0, top=0, width=88, height=72,
        backgroundImage='image/fengshen_ui/hud_stage_right.png', backgroundFit='fill', pointerEvents='none' })
    R.waveLabel = UI.Label { text = "", width = "100%", fontSize = 27, fontColor = {255, 235, 196, 255}, fontWeight = "bold", textAlign = "center", whiteSpace = "nowrap" }
    waveBlock:AddChild(R.waveLabel)
    top:AddChild(waveBlock)
    R.roomProgress=require("hero_campaign_hud").create(waveBlock,function()
        if pageShown=="battle" then require("hero_campaign_ui").open() end
    end)

    -- 模式切换（底图 HUD_WavePanel.png）
    R.modeBtn = UI.Panel { id = "trial_mode_button", position = "absolute", left = 850, top = GEO.hudTop + HUD_PAD_TOP, width = 190, height = 72,
        backgroundImage = A.ui_hud_wave, backgroundFit = "fill", justifyContent = "center", alignItems = "center",
        paddingLeft = 50 }   -- 缩窄后为图标及文字同时留出空间。
    R.modeBtnLabel = UI.Label { text = "", fontSize = 18, fontColor = C.ink, fontWeight = "bold", whiteSpace = "nowrap" }
    R.modeBtn:AddChild(R.modeBtnLabel)
    R.modeBtn.props.onClick = function() M.ToggleMode() end
    bindPressFeedback(R.modeBtn)
    top:AddChild(R.modeBtn)

    -- 功能按钮与关卡牌顶部对齐；转盘入口暂不显示。
    local btnY = GEO.hudTop + HUD_PAD_TOP
    local btnSpec = {
        { img = 'image/fengshen_ui/hud_speed.png', fn = function() M.OnSpeedBtn() end, key = "speedBtn" },
        { img = A.ui_ad,     fn = function() M.OnAdBtn() end },
        { img = 'image/fengshen_ui/hud_settings.png', fn = function()
            if pageShown == "auto_push_settings" then
                local destination = R.settingsReturnPage or "attr"
                local equipment = R.settingsReturnEquipment
                R.settingsReturnEquipment = nil
                M.ShowPage(destination)
                if destination == 'equipment' and equipment then
                    M.EquipmentPage.Open(equipment.options, equipment.mode)
                    if equipment.slot and M.EquipmentPage.options then
                        M.EquipmentPage.selectedSlot = equipment.slot
                        M.EquipmentPage.Refresh()
                    end
                end
            else
                R.settingsReturnPage = pageShown
                R.settingsReturnEquipment = pageShown == 'equipment' and M.EquipmentPage.options and {
                    options = M.EquipmentPage.options, mode = M.EquipmentPage.mode, slot = M.EquipmentPage.selectedSlot,
                } or nil
                M.ShowPage("auto_push_settings")
            end
        end },
        { img = "image/crazy_time/entry_icon_84.png", key = "crazyTimeBtn", fn = function() M.OpenCrazyTime() end },
    }
    local buttonLeft, buttonSize, buttonStride = 12, 84, 92
    R.hudButtonBounds = { left = buttonLeft, top = btnY,
        width = buttonSize + 2 * buttonStride, height = buttonSize }
    R.combatButtons={}
    for i, b in ipairs(btnSpec) do
        local btn = UI.Panel { position = "absolute", left = buttonLeft + (i - 1) * buttonStride,
            top = btnY, width = buttonSize, height = buttonSize,
            backgroundImage = b.img, backgroundFit = "contain", pointerEvents = "auto" }
        btn.props.onClick = b.fn
        if i<=3 then R.combatButtons[i]=btn end
        if i ~= 2 then bindPressFeedback(btn) end
        if b.key then R[b.key] = btn end
        if b.key == "speedBtn" then
            R.speedValue = UI.Label { position='absolute', left=0, bottom=0, width=buttonSize, height=24,
                text='', fontSize=20, fontColor={255,255,255,255}, fontWeight='bold', textAlign='center',
                textStroke={width=2,color='#4b220e'}, pointerEvents='none' }
            btn:AddChild(R.speedValue)
        end
        if b.key == "crazyTimeBtn" then
            R.crazyTimeCount = UI.Label { position = "absolute", right = -6, top = -5, minWidth = 42, height = 30,
                paddingHorizontal = 8, text = "0", fontSize = 20, fontColor = C.white, fontWeight = "bold",
                backgroundColor = {190,55,35,255}, borderRadius = 14, textAlign = "center", pointerEvents = "none" }
            btn:AddChild(R.crazyTimeCount)
            btn:SetVisible(false)
        end
        top:AddChild(btn)
    end
    R.autoStatsLabel = UI.Label { position = "absolute", left = 420, top = btnY + 72 + 10 + 7, width = 638, height = 58,
        text = "", fontSize = 22, fontColor = C.white, fontWeight = "bold", whiteSpace = "nowrap",
        textAlign = "right", textStroke = { width = 2, color = "#17232e" }, pointerEvents = "none" }
    top:AddChild(R.autoStatsLabel)
    refreshAutoStatsHud()
    -- X3 剩余时长倒计时（仅 X3 档显示，贴在加速图标下方）
    -- 留足文字与内边距宽度，禁止倒计时在窄屏布局中折行。
    local cdBox = UI.Panel { position = "absolute", left = 0, top = btnY + 84, width = 160,
        alignItems = "center", pointerEvents = "none" }
    R.speedCd = UI.Label { text = "00:00", fontSize = 18, fontColor = C.white, fontWeight = "bold",
        width = 160, flexShrink = 0, whiteSpace = "nowrap",
        textAlign = "center", backgroundColor = { 0, 0, 0, 150 }, borderRadius = 10,
        paddingLeft = 12, paddingRight = 12, paddingTop = 3, paddingBottom = 3, pointerEvents = "none" }
    cdBox:AddChild(R.speedCd)
    R.localGmSpeedLabel = UI.Label { text = "", fontSize = 22, fontColor = C.white, fontWeight = "bold",
        textAlign = "center", backgroundColor = { 0, 0, 0, 150 }, borderRadius = 10,
        paddingLeft = 12, paddingRight = 12, paddingTop = 3, paddingBottom = 3, pointerEvents = "none" }
    cdBox:AddChild(R.localGmSpeedLabel)
    top:AddChild(cdBox)
    R.speedCdBox = cdBox
    gameRefreshSpeedBtn()   -- 按存档/当前档位初始化加速按钮贴图
    M.BuildGmHitStopControls(top)

    -- 帧率优先占用未显示的模式按钮位置，按钮显示后回到波次面板下方。
    -- 默认隐藏，由 M.SetFpsVisible 按存档开关切换。
    local fpsW, fpsH = 158, 60
    R.fpsLabel = UI.Label { id = "fps_display", position = "absolute",
        left = waveBlock.props.left + (waveBlock.props.width - fpsW) / 2,
        top = waveBlock.props.top + waveBlock.props.height + 32,
        width = fpsW, height = fpsH, text = "", fontSize = 26, fontColor = C.white, fontWeight = "bold",
        textAlign = "center", backgroundColor = { 0, 0, 0, 150 }, borderRadius = 12,
        pointerEvents = "none" }
    R.fpsLabel:SetVisible(false)
    top:AddChild(R.fpsLabel)
    R.adBuffIcons = {}
    for i, spec in ipairs({
        { kind = "damage", title = "伤害", image = "image/buff_damage_native_20261107.png" },
        { kind = "defense", title = "防御", image = "image/buff_defense_native_20261107.png" },
        { kind = "health", title = "气血", image = "image/buff_health_native_20261107.png" },
    }) do
        local icon = UI.Panel { id = "ad_buff_" .. spec.kind, position = "absolute", width = buttonSize, height = buttonSize,
            backgroundImage = spec.image, backgroundFit = "contain", pointerEvents = "auto" }
        local cdOverlay = UI.Panel { position = "absolute", left = 0, top = 0, width = buttonSize, height = buttonSize,
            pointerEvents = "none", overflow = "hidden", borderRadius = buttonSize / 2, justifyContent = "center", alignItems = "center" }
        local sweep = Sweep { position = "absolute", left = 0, top = 0, width = buttonSize, height = buttonSize, pointerEvents = "none" }
        sweep.roundMask = true
        cdOverlay:AddChild(sweep)
        icon:AddChild(cdOverlay)
        icon.props.onClick = function()
            local bounds = icon:GetAbsoluteLayout()
            M.ShowAdBuffTip(spec.kind, spec.title, spec.image, bounds)
        end
        icon:SetVisible(false)
        top:AddChild(icon)
        R.adBuffIcons[i] = { widget = icon, kind = spec.kind, sweep = sweep }
    end
    M.RefreshHudScreenLayout()

    -- 任务栏保留足够的触控高度；刷新时避让宿主胶囊和统计文字。
    local taskTop = GEO.hudTop + HUD_PAD_TOP + 4
    R.taskRows = {}
    for i = 1, 1 do
        local row = UI.Panel { id = "task_reward_" .. i, position = "absolute", right = 10, top = taskTop + (i - 1) * 72,
            width = 40, height = 64, backgroundColor={0,0,0,128}, borderRadius=12,
            alignItems = "center", justifyContent = "center", pointerEvents = "auto" }
        local label = UI.Label { text = "", width = "100%", fontSize = 22, fontColor = {255,255,255,255},
            textAlign = "center", fontWeight = "bold", whiteSpace = "nowrap", overflow = "hidden",
            textStroke = { width = 2, color = "#000000" },
            pointerEvents = "none" }
        row:AddChild(label)
        row.props.onClick = function(automatic)
            local item = R.taskRows[i] and R.taskRows[i].item
            if not item then return end
            if item.complete then
                local ok,receipt=GD.ClaimTask(item.task.code,automatic==true)
                if ok then
                    M.RefreshAttr(); M.RefreshTasks()
                    if item.task.kind=="hero" then
                        M.RefreshTop()
                        require("hero_reward_ui").enqueue(R.root,true,receipt)
                        return
                    end
                    local suffix = M.EquipmentEnabled() and M.realtimeMode() and '（可在回合制使用）' or ''
                    M.ShowTips("获得属性点×" .. item.task.reward .. suffix, nil, nil, true, nil, nil, nil, true)
                elseif receipt then
                    M.ShowTips(tostring(receipt),TipStyle.Color("warning"),nil,true)
                end
            elseif item.task.sourceId==1062 then M.OpenHeroDestination("pasture")
            elseif item.task.sourceId==1206 then M.OpenHeroDestination("rift")
            elseif item.task.sourceId==1207 then M.ShowPage("camp")
            elseif item.task.kind == "skill" then M.ShowPage("skill")
            elseif item.task.kind == "gem" then M.ShowPage("gem") end
        end
        top:AddChild(row)
        R.taskRows[i] = { panel = row, label = label, baseTop = taskTop + (i - 1) * 72 }
    end

    -- 七技能槽
    local slotsArea = UI.Panel { position = "absolute", left = 0, top = GEO.slotsTop, width = W, height = SLOTS_H,
        flexDirection = "row", justifyContent = "center", alignItems = "center", gap = SLOT_GAP,
        paddingTop = SLOT_GEM_SPACE }
    R.equipArea=slotsArea
    R.equipSlots = {}
    R.slotCd = {}   -- 每槽冷却遮罩引用 { overlay, mask, text }
    for i = 1, GD.skillSlotCount() do
        local slot = UI.Panel { id = "battle_skill_slot_"..i, width = SLOT_SIZE, height = SLOT_SIZE,
            borderRadius = 14, justifyContent = "center", alignItems = "center" }
        local slotFrame = UI.Panel {
            position = "absolute", left = (SLOT_SIZE - SLOT_FRAME_SIZE) / 2, top = (SLOT_SIZE - SLOT_FRAME_SIZE) / 2,
            width = SLOT_FRAME_SIZE, height = SLOT_FRAME_SIZE,
            backgroundImage = GD.qById["q1"].frame, backgroundFit = "fill", pointerEvents = "none",
        }
        slot:AddChild(slotFrame)
        -- 冷却遮罩：扇形逆时针扫描（CdSweep），仅动画表现；box-none 不挡拖拽
        local cdOverlay = UI.Panel {
            position = "absolute", left = (SLOT_SIZE - CD_MASK_SIZE) / 2, top = (SLOT_SIZE - CD_MASK_SIZE) / 2,
            width = CD_MASK_SIZE, height = CD_MASK_SIZE,
            pointerEvents = "box-none", justifyContent = "center", alignItems = "center",
            overflow = "hidden", borderRadius = 10 }
        local cdSweep = Sweep { position = "absolute", left = 0, top = 0,
            width = CD_MASK_SIZE, height = CD_MASK_SIZE, pointerEvents = "none" }
        cdOverlay:AddChild(cdSweep)
        -- 冷却剩余回合数（回合制 CD）
        local cdText = UI.Label { text = "", fontSize = 40, fontWeight = "bold",
            fontColor = { 255, 255, 255, 235 }, textStroke = { width = 3, color = "#000000" },
            pointerEvents = "none" }
        cdOverlay:AddChild(cdText)
        cdOverlay:SetVisible(false)
        slot:AddChild(cdOverlay)
        R.slotCd[i] = { overlay = cdOverlay, sweep = cdSweep, text = cdText }
        slot.props.slotData = { kind = "equip", idx = i }
        R.equipSlots[i] = slot
        dragCtx:RegisterDropTarget(slot)
        slotsArea:AddChild(slot)
    end
    top:AddChild(slotsArea)
    return top
end

-- ============================================================================
-- 页面主框（属性 / 技能 / 榜单 三页共用）
-- ============================================================================
-- 单图与图集共用同一套九宫切口规则。
M.RenderPageSlices=require("evolution_image_slices").Render

-- 共用浅色底框；四角外侧透明，内容文字使用深色。
local function makePageFrame()
    local page = UI.Panel { position = "absolute", left = 1, top = GEO.pageTop, width = W - 2, height = PAGE_H,
        backgroundColor = { 0, 0, 0, 0 },
        backgroundImage = PAGE_FRAME_IMG, backgroundFit = 'sliced',
        backgroundSlice = { 90, 112, 90, 112 },
        paddingVertical = 24, paddingHorizontal = PAGE_PAD_H, gap = 8 }   -- 左右 = 主框边框带 64，内容不压四角装饰
    page.RenderSlicedImage = M.RenderPageSlices
    return page
end

-- ============================================================================
-- 属性页
-- ============================================================================
-- 原属性页、迁移页和核对页共用手势。隐藏指示条和轨道，不占列表宽度。
function M.BuildAttrScroll(id)
    local scroll=UI.ScrollView{id=id,flexGrow=1,flexBasis=0,scrollY=true,
        showScrollbar=false,scrollbarInteractive=false}
    function scroll:OnPanStart(event)
        if not self.props.scrollY and not self.props.scrollX then return false end
        self:CancelSnap_()
        UI.CancelPointer(event.pointerId,event.pointerType)
        self.state.isDragging=true
        self.dragStartScrollX_=self.state.scrollX
        self.dragStartScrollY_=self.state.scrollY
        self.state.velocityX,self.state.velocityY=0,0
        return true
    end
    enableScrollInertia(scroll)
    return scroll
end

local function showHeroRewards(ok,receipt,preview)
    if not R.root or not ok or receipt.duplicate or not receipt.grants then return end
    require("hero_reward_ui").enqueue(R.root,ok,receipt,preview)
end

-- 由已验证领取资格的业务入口调用。显示异常也不能把已写盘的事务当成失败重试。
function M.SettleHeroRewards(kind,sequence,request)
    assert(kind=="reward" or kind=="progress","奖励频道无效")
    local ok,receipt=GD.ChangeHeroResources(kind,sequence,request)
    local shown,err=pcall(showHeroRewards,ok,receipt)
    if not shown then print("[hero] 奖励显示失败",err) end
    return ok,receipt
end

local function buildAttrPage()
    local page = makePageFrame()
    local head = UI.Row { height = 62, alignItems = "center", justifyContent = "space-between", paddingLeft = 24, paddingRight = 24 }
    -- 预留兑换按钮的位置，解锁前后标题区域保持稳定。
    -- 26pt的四字标题约139设计像素；为标题、间距和兑换按钮分别保留156、8、44，避免挤压换行。
    local heading = UI.Row { width = 208, padding = 0, borderWidth = 0, flexShrink = 0, gap = 8, alignItems = "center" }
    heading:AddChild(UI.Label { text = GD.TXT("attr_title"), width = 156, height = 44, padding = 0,
        flexShrink = 0, whiteSpace = "nowrap", fontSize = 26, fontColor = C.ink, fontWeight = "bold" })
    R.exchangeButton = UI.Panel { width = 44, height = 44, flexShrink = 0, backgroundImage = A.ui_btn_plus, backgroundFit = "contain" }
    R.exchangeButton.props.onClick = function() M.ShowExchange() end
    R.exchangeButton:SetVisible(false)
    bindPressFeedback(R.exchangeButton)
    heading:AddChild(R.exchangeButton)
    head:AddChild(heading)
    local right = UI.Row { gap = 10, alignItems = "center" }
    R.freeLabel = UI.Label { text = "", fontSize = 20, fontColor = { 152, 104, 22, 255 }, fontWeight = "bold" }
    right:AddChild(R.freeLabel)
    -- 洗点按钮：Btn_Reset 图标（蓝底循环箭头自带语义，故不叠文字）
    local resetBtn = UI.Panel { width = 56, height = 56, backgroundImage = A.ui_btn_reset,
        backgroundFit = "contain", justifyContent = "center", alignItems = "center" }
    resetBtn.props.onClick = function() M.ResetAttr() end
    bindPressFeedback(resetBtn)
    right:AddChild(resetBtn)
    head:AddChild(right)
    page:AddChild(head)

    -- 属性数量随新增属性扩展，固定高度页面容纳不下时在列表区域纵向滚动；标题保持固定。
    local attrScroll = M.BuildAttrScroll("attr_legacy_list")
    R.attrRows = {}
    for _, a in ipairs(GD.attrList) do
        -- 属性行沿用原有贴图。
        local row = UI.Row { height = 78, alignItems = "center", justifyContent = "space-between",
            backgroundImage = A.ui_attr_row_bg, backgroundFit = "fill",
            paddingLeft = 24, paddingRight = 24, gap = 8 }
        local flash = AttrFlash.Attach(row, a.id)
        row.props.onClick = function() flash:Play() end
        local leftBox = UI.Row { gap = 10, alignItems = "center", width = 240, height = 72 }
        leftBox:AddChild(icon(a.icon, 40, 40))
        leftBox:AddChild(UI.Label { text = a.name, fontSize = 26, fontColor = C.ink, fontWeight = "bold" })
        leftBox.props.onClick = function()
            flash:Play()
            local layout = leftBox:GetAbsoluteLayoutForHitTest()
            if layout then M.ShowAttrDescription(a, layout) end
        end
        row:AddChild(leftBox)
        local val = UI.Label { id='attr_value_'..a.id, text = "", width = 224, flexShrink = 0, whiteSpace = "nowrap",
            textAlign = "right", fontSize = 28, fontColor = C.ink, fontWeight = "bold" }
        row:AddChild(val)
        local minus = UI.Panel { width = 58, height = 58, backgroundImage = A.ui_btn_minus, backgroundFit = "contain", justifyContent = "center", alignItems = "center" }
        minus.props.onClick = function() M.ChangeAttr(a.id, -1) end
        attachAttrHold(minus, a.id, -1)
        bindPressFeedback(minus)
        row:AddChild(minus)
        local plus = UI.Panel { width = 58, height = 58, backgroundImage = A.ui_btn_plus, backgroundFit = "contain", justifyContent = "center", alignItems = "center" }
        plus.props.onClick = function() M.ChangeAttr(a.id, 1) end
        attachAttrHold(plus, a.id, 1)
        bindPressFeedback(plus)
        row:AddChild(plus)
        local plus10 = UI.Panel { width = 84, height = 46, borderRadius = 23, backgroundColor = rgba({ 90, 105, 120 }), justifyContent = "center", alignItems = "center" }
        local plus10Label = UI.Label { text = GD.TXT("btn_plus10"), fontSize = 22, fontColor = C.white }
        plus10:AddChild(plus10Label)
        plus10.props.onClick = function() M.ChangeAttr(a.id, attrBulkStep()) end
        attachAttrHold(plus10, a.id, 10)
        bindPressFeedback(plus10)
        row:AddChild(plus10)
        R.attrRows[a.id] = { val = val, minus = minus, plus = plus, bulk = plus10, bulkLabel = plus10Label, flash = flash }
        attrScroll:AddChild(row)
    end
    page:AddChild(attrScroll)
    return page
end

-- ============================================================================
-- 技能页
-- ============================================================================
local function buildSkillPage(isGem)
    local path = "ui/skill-page.ui.json"
    local file = assert(cache:GetFile(path), "加载技能页 UI 失败: " .. path)
    local content = file:ReadString()
    file:Close()
    local ok, document = pcall(cjson.decode, content)
    assert(ok and type(document) == "table", "技能页 UI JSON 解析失败: " .. tostring(document))
    local function findNode(node, id)
        if node.id == id then return node end
        for _, child in ipairs(node.children or {}) do
            local found = findNode(child, id)
            if found then return found end
        end
    end
    local pageNode = assert(findNode(document, "skill_page"), "技能页 UI 缺少 skill_page")
    pageNode.left = 1
    pageNode.width = W - 2
    pageNode.backgroundImage = PAGE_FRAME_IMG
    pageNode.backgroundFit = 'sliced'
    pageNode.backgroundSlice = { 90, 112, 90, 112 }
    pageNode.backgroundColor = { 0, 0, 0, 0 }
    local listNode = assert(findNode(pageNode, "bag_list"), "技能页 UI 缺少 bag_list")
    if isGem then
        local hint = pageNode.children and pageNode.children[3]
        if hint then hint.text = "点击上阵技能的空孔选择宝石，同槽类型不可重复" end
        -- 宝石内容嵌入技能树框体，保留共用的标题和页签。
        pageNode.top = 88
        pageNode.bottom = nil
        pageNode.height = 630
        pageNode.backgroundImage = nil
        pageNode.paddingVertical = 12
    end
    -- 预览屏幕不进入游戏树；底部安全区仍由当前设备决定。
    if type(pageNode.bottom) == "number" then pageNode.bottom = pageNode.bottom + GEO.bottomInset end
    listNode.createItem = function()
        ---@type any
        local row = UI.Row { width = PAGE_CONTENT_W + BAG_OVERFLOW * 2, height = BAG_FRAME_SIZE,
            gap = BAG_GAP, justifyContent = "center", alignItems = "center" }
        local iconBatch=IconRowAtlasBatch.Attach(UI,row,PAGE_CONTENT_W + BAG_OVERFLOW * 2,BAG_FRAME_SIZE)
        row.cells_ = {}
        for col = 1, BAG_COLS do
            local cell = createBagCell(isGem)
            row:AddChild(cell)
            iconBatch:AddIcon(cell.atlasIcon_,cell.atlasFrame_,cell)
            row.cells_[col] = cell
        end
        -- 格子尺寸由 JSON 决定；放大后收紧列间距，避免六列被布局压缩。
        local cellWidth = tonumber(row.cells_[1].props.width)
        if cellWidth and BAG_COLS > 1 then
            local available = PAGE_CONTENT_W + BAG_OVERFLOW * 2
            row:SetStyle({ gap = math.min(BAG_GAP, math.max(0, (available - BAG_COLS * cellWidth) / (BAG_COLS - 1))) })
        end
        return row
    end
    listNode.bindItem = function(row, rowData, rowIndex)
        for col = 1, BAG_COLS do row.cells_[col].bind_(rowData[col]) end
    end
    ---@type any
    local instance = UI.UILoader.Load(pageNode, path)
    local page = assert(instance:GetRoot(), "技能页 UI 缺少根节点")
    page.RenderSlicedImage = M.RenderPageSlices
    local title = assert(instance:Find("bag_title"), "技能页 UI 缺少 bag_title")
    if isGem then R.gemTitle = title else R.bagTitle = title end
    local synthBox = assert(instance:Find("synth_toggle"), "技能页 UI 缺少 synth_toggle")
    if isGem then synthBox:SetStyle({translateY=-4}) end
    local checkMark = assert(instance:Find("synth_box"), "技能页 UI 缺少 synth_box")
    local checkTick = assert(instance:Find("synth_tick"), "技能页 UI 缺少 synth_tick")
    local synthLabel = assert(instance:Find("synth_label"), "技能页 UI 缺少 synth_label")
    local synthKind = isGem and "gem" or "skill"
    local function refreshSynthBox()
        local enabled = GD.SynthesisEnabled(synthKind)
        synthLabel:SetText(GD.AutoSynthUnlocked() and "自动合成" or "批量合成")
        checkMark:SetStyle({
            backgroundColor = enabled and rgba(C.blue) or { 0, 0, 0, 0 },
            borderColor = enabled and rgba(C.blue) or { 90, 74, 48, 255 },
        })
        checkTick:SetVisible(enabled)
    end
    refreshSynthBox()
    synthBox.props.onClick = function()
        if not GD.SetSynthesisEnabled(synthKind, not GD.SynthesisEnabled(synthKind)) then
            M.ShowWarning("合成设置保存失败，请重试。", nil, nil, true)
            return
        end
        refreshSynthBox()
        if not battleTestActive then
            GD.TryAutoSynthesize(GD.session.run, synthKind, SynthRng)
            M.FlushAutoSynthesis()
        end
    end
    bindPressFeedback(synthBox, checkMark)
    if isGem then R.refreshGemSynthBox = refreshSynthBox else R.refreshSynthBox = refreshSynthBox end
    local list = assert(instance:Find("bag_list"), "技能页 UI 缺少 bag_list")
    if isGem then R.gemList = list else R.bagList = list end
    -- 提前准备下一行，避免页面首次显示时视口布局尚未更新而漏掉底部格子。
    local calculateVisibleRange = list.CalculateVisibleRange
    function list:CalculateVisibleRange()
        local first, last = calculateVisibleRange(self)
        if first == 0 then return first, last end
        return first, math.min(#self.props.data, last + 1)
    end
    -- 初次填充数据可能早于布局完成；尺寸变化后按真实视口重新计算可见行。
    local listUpdate = list.Update
    local lastViewportHeight = 0
    function list:Update(dt)
        listUpdate(self, dt)
        local height = self:GetLayout().h
        if height > 0 and height ~= lastViewportHeight then
            lastViewportHeight = height
            self:UpdateVisibleItems()
        end
    end
    if isGem then R.gemScroll = list.scrollView_ else R.bagScroll = list.scrollView_ end
    enableMousePanScroll(list.scrollView_, function() return synthPickup or bagPressOnCell end)
    enableScrollInertia(list.scrollView_)
    return page
end
-- ============================================================================
-- 系统设置：自动推图配置、声音开关和现有测试入口。
-- 自动推进和指标采集由后续战斗循环接入，本页先保存相应配置。
-- ============================================================================
local function centerInputText(field)
    local renderField = field.Render
    function field:Render(nvg)
        local layout = self:GetAbsoluteLayout()
        local props = self.props
        local oldPaddingLeft, oldPaddingRight = props.paddingLeft, props.paddingRight
        local displayText = props.value ~= "" and props.value or props.placeholder or ""
        if props.password and displayText ~= "" then
            displayText = string.rep("●", utf8.len(displayText) or #displayText)
        end
        nvgFontFace(nvg, Theme.FontFace(props.fontFamily, props.fontWeight))
        nvgFontSize(nvg, Theme.FontSize(props.fontSize))
        local textWidth = displayText ~= "" and nvgTextBounds(nvg, 0, 0, displayText) or 0
        local centeredPadding = math.max(0, (layout.w - textWidth) / 2)
        props.paddingLeft, props.paddingRight = centeredPadding, centeredPadding
        renderField(self, nvg)
        props.paddingLeft, props.paddingRight = oldPaddingLeft, oldPaddingRight
    end
end

local function buildAutoPushSettingsPage()
    local textStyle = {
        titleSize = 22, sectionSize = 20, bodySize = 18, dropdownSize = 18,
        hintSize = 14, iconSize = 20,
        ink = C.ink, muted = { 92, 76, 53, 255 },
        inverseHint = { 220, 228, 236, 255 },
    }
    local function setDropdownTextSize(dropdown, size)
        local renderDropdown = dropdown.Render
        function dropdown:Render(nvg)
            local fontSizes = Theme.GetFontSizes()
            local originalBodySize = fontSizes.body
            local originalQueue = self.props.queueOverlay
            local layout = self:GetAbsoluteLayout()
            local function drawCentered(draw)
                local originalTextAlign = nvgTextAlign
                local originalText = nvgText
                local centerNextText = false
                nvgTextAlign = function(context, alignment)
                    if alignment == NVG_ALIGN_LEFT + NVG_ALIGN_MIDDLE then
                        centerNextText = true
                        return originalTextAlign(context, NVG_ALIGN_CENTER + NVG_ALIGN_MIDDLE)
                    end
                    centerNextText = false
                    return originalTextAlign(context, alignment)
                end
                nvgText = function(context, x, y, ...)
                    if centerNextText then x = layout.x + layout.w / 2 end
                    centerNextText = false
                    return originalText(context, x, y, ...)
                end
                draw()
                nvgTextAlign = originalTextAlign
                nvgText = originalText
            end
            self.props.queueOverlay = function(drawOverlay)
                local queue = originalQueue or UI.QueueOverlay
                queue(function(overlayNvg)
                    local previousSize = fontSizes.body
                    fontSizes.body = size
                    drawCentered(function() drawOverlay(overlayNvg) end)
                    fontSizes.body = previousSize
                end)
            end
            fontSizes.body = size
            drawCentered(function() renderDropdown(self, nvg) end)
            fontSizes.body = originalBodySize
            self.props.queueOverlay = originalQueue
        end
    end
    local uid = CloudSave.GetUserId()
    local uidText = uid ~= nil and tostring(uid) or nil
    local settings = GD.main.autoPushSettings
    local audioSettings = GD.main.audioSettings
    local pendingSyncMode = GD.main.cloudSaveMode or "wave"
    local gm = showGmSettings() and CloudSave.IsGM()
    local path = gm and "ui/settings-gm.ui.json" or "ui/settings-page.ui.json"
    local file = assert(cache:GetFile(path), "加载设置页 UI 失败: " .. path)
    local raw = file:ReadString()
    file:Close()
    local ok, document = pcall(cjson.decode, raw)
    assert(ok and type(document) == "table", "设置页 UI JSON 解析失败: " .. tostring(document))
    local function findNode(node, id)
        if node.id == id then return node end
        for _, child in ipairs(node.children or {}) do
            local found = findNode(child, id)
            if found then return found end
        end
    end
    local pageId = gm and "gm_settings_page" or "settings_page"
    local pageNode = assert(findNode(document, pageId), "设置页 UI 缺少 " .. pageId)
    if type(pageNode.bottom) == "number" then pageNode.bottom = pageNode.bottom + GEO.bottomInset end
    local uidNode = assert(findNode(pageNode, "user_id"), "设置页 UI 缺少 user_id")
    if type(uidNode.text) == "string" and uidNode.text:sub(1, 8) == "$user_id" then
        uidNode.text = "我的ID: " .. (uidText or "未获取到")
    end
    local versionNode = assert(findNode(pageNode, "game_version"), "设置页 UI 缺少 game_version")
    local getProjectVersion = _G["GetProjectVersion"]
    local version = getProjectVersion and getProjectVersion() or nil
    if (not version or version == "") and GetArguments then
        local args = GetArguments() or {}
        for i, arg in ipairs(args) do
            if arg == "-game_version" or arg == "--game_version" then
                version = args[i + 1]
                break
            end
        end
    end
    if not version or version == "" then
        local okVersion, project = pcall(function()
            local projectFile = cache:GetFile(".project/project.json")
            if not projectFile then return nil end
            local rawProject = projectFile:ReadString()
            projectFile:Close()
            return cjson.decode(rawProject)
        end)
        if okVersion and type(project) == "table" then version = project.version end
    end
    versionNode.text = "当前版本：" .. (version and version ~= "" and tostring(version) or "未获取到")
    local syncNode = assert(findNode(pageNode, "sync_mode"), "设置页 UI 缺少 sync_mode")
    syncNode.value = pendingSyncMode
    syncNode.onChange = function(_, value) pendingSyncMode = value end
    local buildNode = assert(findNode(pageNode, "build_dropdown"), "设置页 UI 缺少 build_dropdown")
    local allocationHintNode = assert(findNode(pageNode, "auto_build_hint"), "设置页 UI 缺少 auto_build_hint")
    allocationHintNode.height, allocationHintNode.maxLines = nil, nil
    allocationHintNode.whiteSpace, allocationHintNode.fontSize, allocationHintNode.lineHeight = "normal", 22, 1.3
    local buildSettings = GD.main.autoBuildSettings
    local options = { { value = "__none__", label = "关闭自动构筑" } }
    local buildNames = { __none__ = "关闭自动构筑" }
    for _, build in ipairs(GD.autoBuilds) do
        options[#options + 1] = { value = build.id, label = build.name }
        buildNames[build.id] = build.name
    end
    local current = buildSettings.userSelected == true and buildSettings.selectedBuildId or ""
    local pendingBuildId = current ~= "" and current or "__none__"
    buildNode.options, buildNode.value = options, pendingBuildId
    local allocationHint
    local function refreshAllocationHint()
        if allocationHint then
            if M.EquipmentEnabled() and M.realtimeMode() then
                allocationHint:SetText('即时制流派只配置技能；属性通过装备和境界成长。')
            else
                allocationHint:SetText("切换流派时重新分配属性点，并选择是否替换上阵技能。\n" .. GD.AutoBuildAllocationText(GD.session.run or {layer=1}, pendingBuildId))
            end
        end
    end
    buildNode.onChange = function(_, value) pendingBuildId = value; refreshAllocationHint() end
    ---@type any
    local instance = UI.UILoader.Load(pageNode, path)
    local page = assert(instance:GetRoot(), "设置页 UI 缺少根节点")
    page.RenderSlicedImage = M.RenderPageSlices
    local scroll = assert(instance:Find("settings_scroll"), "设置页 UI 缺少 settings_scroll")
    do
        local basePanStart = scroll.OnPanStart
        function scroll:OnPanStart(event)
            if event.pointerType ~= "mouse" then return basePanStart(self, event) end
            if not self.props.scrollX and not self.props.scrollY then return false end
            self:CancelSnap_()
            UI.CancelPointer(event.pointerId, event.pointerType)
            self.state.isDragging = true
            self.dragStartScrollX_ = self.state.scrollX
            self.dragStartScrollY_ = self.state.scrollY
            self.state.velocityX, self.state.velocityY = 0, 0
            return true
        end
    end
    local content = assert(instance:Find("settings_content"), "设置页 UI 缺少 settings_content")
    allocationHint = assert(instance:Find("auto_build_hint"))
    refreshAllocationHint()
    local tipsButton = assert(instance:Find("gameplay_tips_icon"), "设置页 UI 缺少游戏说明按钮")
    tipsButton.props.onClick = function() M.ShowGameplayTips() end
    bindPressFeedback(tipsButton)
    local copyButton = assert(instance:Find("copy_user_id"), "设置页 UI 缺少复制按钮")
    copyButton.props.onClick = function()
        if not uidText then
            gameToast("当前未获取到登录用户 ID。", { duration = 1.8, variant = 'warning' })
            return
        end
        local copied, err = pcall(function()
            ui.useSystemClipboard = true
            ui:SetClipboardText(uidText)
        end)
        if copied then
            gameToast("用户 ID 已复制。", { duration = 1.5 })
        else
            print("[settings] 复制用户 ID 失败: " .. tostring(err))
            gameToast("复制失败，当前用户 ID：" .. uidText, { duration = 3, variant = 'warning' })
        end
    end
    bindPressFeedback(copyButton)
    local function bindToggle(id, readValue, writeValue)
        local row = type(id) == 'table' and id or assert(instance:Find(id), "设置页 UI 缺少 " .. id)
        local name = type(id) == 'string' and id or 'gm_sword_debug'
        local box = assert(row:GetChildAt(1), "设置页 UI 缺少 " .. name .. " 勾选框")
        local tick = assert(box:GetChildAt(1), "设置页 UI 缺少 " .. name .. " 勾选标记")
        local function refresh()
            local enabled = readValue()
            box:SetStyle({ backgroundColor = enabled and rgba(C.blue) or { 0, 0, 0, 0 },
                borderColor = enabled and rgba(C.blue) or { 130, 119, 101, 255 } })
            tick:SetVisible(enabled)
        end
        row.props.onClick = function() writeValue(not readValue()); refresh() end
        bindPressFeedback(row, box)
        refresh()
    end
    bindToggle("music", function() return audioSettings.musicEnabled == true end,
        function(enabled) audioSettings.musicEnabled = enabled; Audio.SetMusicEnabled(enabled) end)
    bindToggle("sfx", function() return audioSettings.sfxEnabled == true end,
        function(enabled) audioSettings.sfxEnabled = enabled; Audio.SetSfxEnabled(enabled) end)
    bindToggle("fps", function() return M.IsFpsVisible() end, M.SetFpsVisible)
    bindToggle("cutout_screen", function() return GD.main.cutoutScreenLayout == true end, M.SetCutoutScreenLayout)
    -- 新主线统一即时制，不能通过旧偏好切回原战斗、任务与技能树。
    if not (GD.main.heroResources and GD.main.heroResources.gear) then
        local modeRow = UI.Panel { id = "battle_mode_row", flexDirection = "row", alignItems = "center",
            gap = 12, width = "100%", height = 72, flexShrink = 0, pointerEvents = "box-none" }
        modeRow:AddChild(UI.Label { text = "战斗表现", height = 32, fontSize = 18, fontWeight = "bold",
            whiteSpace = "nowrap", verticalAlign = "middle", fontColor = rgba(C.ink) })
        -- BrawlForge HUD：直角、近黑 3D 外框（右/下更厚）、零模糊硬阴影、底部强调条、全 bold。
        local BF_BORDER = { 10, 16, 32, 255 }        -- $border
        local BF_SURFACE = { 33, 69, 138, 255 }      -- $surface（未选中）
        local BF_SURFACE_ACCENT = { 12, 44, 109, 255 }
        local BF_PRIMARY = { 31, 162, 255, 255 }     -- $primary（选中）
        local BF_PRIMARY_ACCENT = { 13, 126, 230, 255 }
        local BF_TEXT = { 255, 255, 255, 255 }
        local BF_TEXT_SEC = { 213, 226, 255, 255 }
        local modeButtons = {}
        local function refreshModeButtons()
            for mode, entry in pairs(modeButtons) do
                local active = (GD.main.battleMode or "turn") == mode
                entry.button:SetStyle({
                    backgroundColor = active and BF_PRIMARY or BF_SURFACE,
                    textColor = active and BF_TEXT or BF_TEXT_SEC,
                })
                entry.accent:SetStyle({ backgroundColor = active and BF_PRIMARY_ACCENT or BF_SURFACE_ACCENT })
            end
        end
        for _, spec in ipairs({ { "turn", "回合制" }, { "realtime", "即时制" } }) do
            local mode, label = spec[1], spec[2]
            local button = UI.Button { text = label, width = 150, height = 56, flexShrink = 0,
                borderRadius = 0, borderWidth = { 2, 4, 4, 2 }, borderColor = BF_BORDER,
                fontSize = 20, fontWeight = "bold", textTransform = "none",
                fontColor = BF_TEXT_SEC, backgroundColor = BF_SURFACE,
                hoverBackgroundColor = BF_SURFACE, pressedBackgroundColor = BF_PRIMARY,
                boxShadow = { { x = 6, y = 6, blur = 0, color = { 0, 0, 0, 51 } } },
                onClick = function()
                    if (GD.main.battleMode or "turn") == mode then return end
                    GD.main.battleMode = mode
                    GD.SaveSettingsNow()
                    refreshModeButtons()
                    gameToast(mode == "realtime" and "已切换为即时制（横版推图）。" or "已切换为回合制。", { duration = 2 })
                    -- 立即以新模式重建战斗；试炼/战斗测试等专用场景不在此处热重建。
                    if battle and not battleTestActive then
                        M.NewBattle(); M.InitScene(); rebuildMonsters(); M.RefreshAll()
                    end
                end }
            -- 底部强调条：绝对贴底，内缩避开右/下外框（2/4/4/2）。
            local accent = UI.Panel { position = "absolute", left = 2, right = 4, bottom = 4, height = 5,
                backgroundColor = BF_SURFACE_ACCENT, pointerEvents = "none" }
            button:AddChild(accent)
            bindPressFeedback(button, button)
            modeButtons[mode] = { button = button, accent = accent }
            modeRow:AddChild(button)
        end
        content:AddChild(modeRow)
        refreshModeButtons()
    end
    local syncModeDropdown = assert(instance:Find("sync_mode"), "设置页 UI 缺少 sync_mode")
    setDropdownTextSize(syncModeDropdown, textStyle.dropdownSize)
    local saveSyncModeButton = assert(instance:Find("save_sync"), "设置页 UI 缺少 save_sync")
    saveSyncModeButton.props.onClick = function()
        GD.main.cloudSaveMode = pendingSyncMode
        GD.SaveSettingsNow()
        gameToast("自动同步方式已保存。", { duration = 1.8 })
    end
    local cloudSyncButton = assert(instance:Find("manual_sync"), "设置页 UI 缺少 manual_sync")
    cloudSyncButton.props.onClick = function()
        CloudSave.Push("manual", function(success, message)
            if success then
                gameToast("云存档同步成功。", { duration = 1.8, variant = "success" })
            else
                gameToast("云存档同步失败：" .. tostring(message or "未知错误"), { duration = 2.5, variant = 'warning' })
            end
        end)
    end
    bindPressFeedback(saveSyncModeButton)
    bindPressFeedback(cloudSyncButton)

    local buildDropdown = assert(instance:Find("build_dropdown"))
    setDropdownTextSize(buildDropdown, textStyle.dropdownSize)
    -- 设置页早于新手引导创建；每次打开都从当前配置同步，清除过期的待保存值。
    R.refreshBuildSettings = function()
        local latest = GD.main.autoBuildSettings
        local selected = latest.userSelected == true and latest.selectedBuildId or ""
        pendingBuildId = selected ~= "" and selected or "__none__"
        buildDropdown:SetValue(pendingBuildId)
        refreshAllocationHint()
    end
    local saveBuildButton = assert(instance:Find(gm and "gm_save_build" or "save_build"),
        "设置页 UI 缺少流派保存按钮")
    saveBuildButton.props.onClick = function()
        local buildSettings = GD.main.autoBuildSettings
        local selectedBuildId = pendingBuildId == "__none__" and "" or pendingBuildId
        local changedBuild = selectedBuildId ~= "" and
            (buildSettings.userSelected ~= true or buildSettings.selectedBuildId ~= selectedBuildId)
        local function saveBuild(replaceSkills)
            local previousBuildId, previousUserSelected = buildSettings.selectedBuildId, buildSettings.userSelected
            buildSettings.selectedBuildId, buildSettings.userSelected = selectedBuildId, true
            if not GD.SaveSettingsNow() then
                buildSettings.selectedBuildId, buildSettings.userSelected = previousBuildId, previousUserSelected
                M.ShowWarning("流派保存失败，请重试", nil, nil, true)
                return
            end
            applyConfiguredAutoBuild(GD.session.run, { resetAttributes = changedBuild, replaceSkills = replaceSkills })
            M.RefreshAttr()
            M.ShowTips("保存成功：" .. (buildNames[selectedBuildId] or "关闭自动构筑"), nil, nil, true)
        end
        if changedBuild then
            local explanation = M.EquipmentEnabled() and M.realtimeMode()
                and ('切换为「'..buildNames[selectedBuildId]..'」。\n是否同时替换上阵技能？\n替换仅使用已拥有的技能，换下的技能返回背包。')
                or ("切换为「" .. buildNames[selectedBuildId] .. "」后，全部属性点将按新流派重新分配。\n是否同时替换上阵技能？\n替换仅使用已拥有的技能，换下的技能返回背包。")
            M.ShowChoice("切换流派", explanation,
                "替换上阵技能", function() saveBuild(true) end,
                { cancelLabel = "保留当前技能", onCancel = function() saveBuild(false) end })
        else
            saveBuild(false)
        end
    end
    bindPressFeedback(saveBuildButton)
    R.trafficLabel = assert(instance:Find("traffic"), "设置页 UI 缺少 traffic")
    R.updateRateLabel = assert(instance:Find("update_rate"), "设置页 UI 缺少 update_rate")

    if gm then
        local swordDebugRow = UI.Panel {id='gm_sword_debug',flexDirection='row',alignItems='center',
            width='100%',height=48,gap=8,flexShrink=0}
        local swordDebugBox = UI.Panel {width=28,height=28,borderRadius=5,borderWidth=2,
            borderColor={130,119,101,255},backgroundColor={0,0,0,0},justifyContent='center',alignItems='center'}
        swordDebugBox:AddChild(UI.Label {text='✓',visible=false,width=24,height=26,fontSize=15,
            fontColor={245,245,245,255},fontWeight='bold',textAlign='center'})
        swordDebugRow:AddChild(swordDebugBox)
        swordDebugRow:AddChild(UI.Label {text='显示飞剑调试按钮',fontSize=20,fontColor=rgba(C.ink),pointerEvents='none'})
        content:InsertChild(swordDebugRow,1)
        bindToggle(swordDebugRow,function() return M.gmSwordDebugVisible end,M.SetGmSwordDebugVisible)
        local feedbackTestButton = UI.Button { id = "gm_combat_feedback_test", text = "100层圣品暴击流 · 战斗测试",
            width = "100%", height = 52, fontSize = 22, flexShrink = 0,
            backgroundColor = rgba(C.navy), fontColor = rgba(C.white),
            onClick = function() M.ShowPage("battle_test"); M.StartCriticalFeedbackTest() end }
        bindPressFeedback(feedbackTestButton)
        content:InsertChild(feedbackTestButton, 1)
        local inspectStats = UI.Button { id = "gm_hero_stats", text = "统一属性核对 · 职业 2 模板",
            width = "100%", height = 52, fontSize = 22, flexShrink = 0,
            backgroundColor = rgba(C.navy), fontColor = rgba(C.white),
            onClick = function()
                if not showGmSettings() then return end
                local panel = require("hero_attributes").profession(2)
                require("hero_stats_inspector").show(R.root, panel, C, M.BuildAttrScroll, function(sample)
                    R.heroPreview=sample
                    M.ShowPage("attr")
                end)
            end }
        bindPressFeedback(inspectStats)
        content:InsertChild(inspectStats, 1)
        local inspectRewards=UI.Button{id="gm_hero_rewards",text="奖励预览 · 掉落组 73（不发放）",
            width="100%",height=52,fontSize=22,flexShrink=0,
            backgroundColor=rgba(C.navy),fontColor=rgba(C.white),onClick=function()
                if not showGmSettings() then return end
                showHeroRewards(true,{grants=require("hero_drops").fixed({73})},true)
            end}
        bindPressFeedback(inspectRewards)
        content:InsertChild(inspectRewards,2)
        local modeButtons = {
            main = assert(instance:Find("gm_main"), "GM 设置 UI 缺少 gm_main"),
            trial = assert(instance:Find("gm_trial"), "GM 设置 UI 缺少 gm_trial"),
        }
        local function refreshModeButtons()
            for mode, button in pairs(modeButtons) do
                button:SetStyle({ backgroundColor = rgba(settings.mode == mode and C.blue or C.navy) })
            end
        end
        for mode, button in pairs(modeButtons) do
            local selectedMode = mode
            button.props.onClick = function()
                local trialRule = GD.cfg.modes.trial
                if selectedMode == "trial" and (GD.main.bestLayer or 0) < trialRule.unlockLayer then
                    gameToast("试炼模式需主线达到第" .. trialRule.unlockLayer .. "层解锁", { duration = 2, variant = 'warning' })
                    return
                end
                if not CloudSave.IsGM() then return end
                settings.mode = selectedMode
                GD.SaveSettingsNow()
                refreshModeButtons()
                gameToast("设置已保存：" .. (selectedMode == "main" and "主线推图" or "试炼推图"), { duration = 1.5 })
            end
            bindPressFeedback(button)
        end
        refreshModeButtons()
        bindToggle("gm_hit_stop_adjust", function() return M.GMHitStop.enabled end, M.SetGmHitStopAdjust)
        for _, item in ipairs({
            { "gm_record_deaths", "recordDeaths" }, { "gm_record_kills", "recordKills" },
            { "gm_record_dps", "recordDps" },
        }) do
            local key = item[2]
            bindToggle(item[1], function() return settings[key] == true end, function(enabled)
                settings[key] = enabled
                GD.SaveSettingsNow()
                refreshAutoStatsHud()
            end)
        end
        local function bindInputAction(id, buttonId, initial, apply)
            local field = assert(instance:Find(id), "GM 设置 UI 缺少 " .. id)
            local button = assert(instance:Find(buttonId), "GM 设置 UI 缺少 " .. buttonId)
            field:SetValue(tostring(initial or ""))
            centerInputText(field)
            local function submit()
                local value = tonumber(field:GetValue())
                if not value or value < 1 or value % 1 ~= 0 then
                    gameToast("请输入大于 0 的整数。", { duration = 1.6, variant = 'warning' })
                    return
                end
                apply(value, field)
            end
            field.props.onSubmit = submit
            button.props.onClick = submit
            bindPressFeedback(button)
            return field
        end
        R.currentLayerField = bindInputAction("current_layer", "gm_change_layer", GD.session.run.layer, function(value, field)
        local run = GD.session.run
        local ok = pcall(GD.resolveLayer, run.mode or GD.session.mode, value)
        if not ok then gameToast("该层没有可用的关卡配置。", { duration = 1.6, variant = 'warning' }); return end
        if battleTestActive then M.StopBattleTest() end
        run.layer, run.startWave = value, 1
        if GD.session.mode == "main" then GD.main.curLayer = value end
        GD.SaveNow()
        field:SetValue(tostring(value))
        resetAutoPushStats()
        M.NewBattle(); M.InitScene(); rebuildMonsters(); M.RefreshAll()
        gameToast("已从第" .. tostring(value) .. "层第1波开始。", { duration = 1.8 })
    end)
        R.addAttrPointsField = bindInputAction("attr_points", "gm_add_attr", 1, function(value, field)
        local run = GD.session.run
        run.free = (run.free or 0) + value
        local autoApplied = applyConfiguredAutoBuild(run)
        GD.SaveNow()
        resetAutoPushStats()
        if battle then battle:applyPassives() end
        if GD.session.mode == "main" then GD.UploadRank("main") end
        M.RefreshAttr(); M.RefreshTop()
        field:SetValue("1")
        gameToast("已增加 " .. GD.fmtNum(value) .. " 点" ..
            (autoApplied and "，已按所选流派自动分配。" or "可用属性点。"), { duration = 1.8 })
    end)
        assert(instance:Find("gm_reset")).props.onClick = function()
            if not CloudSave.IsGM() then return end
            M.ShowChoice("确认重置进度", "将清除主线与试炼进度、境界、装备、属性分配、技能、宝石及主线击杀和死亡计数，此操作无法撤销。", "确认重置", function()
                if not CloudSave.IsGM() then return end
                if battleTestActive then M.StopBattleTest() end
                if M.PetUI.testState then M.GMEndPetTest() end
                local reset, reason = GD.ResetPlayerProgress()
                if not reset then gameToast(reason or '重置失败', {duration=2,variant='warning'}); return end
                resetAutoPushStats()
                M.NewBattle(); M.InitScene(); rebuildMonsters(); M.RefreshAll()
                R.currentLayerField:SetValue("1")
                gameToast("玩家进度已重置", { duration = 1.8 })
            end)
        end
        bindPressFeedback(assert(instance:Find("gm_reset")))
        local evolutionTests=UI.Row{height=64,gap=14,flexShrink=0}
        for _,test in ipairs({{'gm_evolution_guide','测试进化引导',function()M.GMTestEvolutionGuide()end},
            {'gm_skill_books_10','随机增加10本技能书',function()M.GMAddSkillBooks()end}})do
            local btn=UI.Button{id=test[1],text=test[2],width=430,height=58,fontSize=22,
                backgroundColor=rgba(C.navy),fontColor=rgba(C.white),onClick=test[3]}
            bindPressFeedback(btn);evolutionTests:AddChild(btn)
        end
        assert(instance:Find('settings_content')):AddChild(evolutionTests)
        local petTests=UI.Row{height=64,gap=14,flexShrink=0}
        local petTestButton=UI.Button{id='gm_pet_test',text='测试宠物',width=210,height=58,fontSize=22,
            backgroundColor=rgba(C.navy),fontColor=rgba(C.white),onClick=function()M.GMTestPet()end}
        bindPressFeedback(petTestButton);petTests:AddChild(petTestButton)
        local petTestEndButton=UI.Button{id='gm_pet_test_end',text='结束宠物测试',width=210,height=58,fontSize=22,
            backgroundColor=rgba(C.navy),fontColor=rgba(C.white),onClick=function()M.GMEndPetTest()end}
        bindPressFeedback(petTestEndButton);petTests:AddChild(petTestEndButton)
        assert(instance:Find('settings_content')):AddChild(petTests)
        local equipmentTests=UI.Row{height=64,gap=14,flexShrink=0}
        local equipmentTestButton=UI.Button{id='gm_equipment_test',text='生成装备符文测试套装',width=430,height=58,fontSize=22,
            backgroundColor=rgba(C.navy),fontColor=rgba(C.white),onClick=function()M.GMAddEquipmentFixture()end}
        bindPressFeedback(equipmentTestButton);equipmentTests:AddChild(equipmentTestButton)
        local crystalTestButton=UI.Button{id='gm_crystals_1m',text='灵晶 +100万',width=250,height=58,fontSize=22,
            backgroundColor=rgba(C.navy),fontColor=rgba(C.white),onClick=function()M.GMAddCrystals(1000000)end}
        bindPressFeedback(crystalTestButton);equipmentTests:AddChild(crystalTestButton)
        assert(instance:Find('settings_content')):AddChild(equipmentTests)
        R.gmSpeedButtons = {}
        for index, rule in ipairs(SPEED_RULES) do
            local speedIndex, speedLabel = index, speedMultiplierText(rule)
            local button = assert(instance:Find("gm_speed_" .. index), "GM 设置 UI 缺少速度按钮")
            button.props.onClick = function()
                gameSetSpeed(speedIndex, true)
                gameToast("GM战斗速度已设为 " .. speedLabel .. " 倍。", { duration = 1.6 })
            end
            R.gmSpeedButtons[speedIndex] = button
            bindPressFeedback(button)
        end
        R.localGmSpeedButtons = {}
        for _, multiplier in ipairs({ 5, 10 }) do
            local button = assert(instance:Find("gm_speed_" .. multiplier), "GM 设置 UI 缺少本地速度按钮")
            button:SetVisible(CloudSave.IsLocalPreview())
            button.props.onClick = function()
                gameSetLocalGmSpeed(multiplier)
                gameToast("GM战斗速度已设为 " .. multiplier .. " 倍。", { duration = 1.6 })
            end
            R.localGmSpeedButtons[multiplier] = button
            bindPressFeedback(button)
        end
        refreshGmSpeedButtons()
        R.adWatchLabel = UI.Label { text = "激励视频观看（完成/请求）：" .. adWatchStatsText(),
            fontSize = 18, fontColor = { 92, 76, 53, 255 }, whiteSpace = "normal", maxLines = 2 }
        content:AddChild(R.adWatchLabel)
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        if CloudSave.IsLocalPreview() then
            local arenaRow = UI.Row { height = 58, gap = 10, alignItems = "center" }
            local startArena = UI.Panel { flexGrow = 1, height = 52, backgroundColor = rgba(C.blue),
                borderRadius = 10, justifyContent = "center", alignItems = "center" }
            startArena:AddChild(UI.Label { text = "挑战自己的镜像", fontSize = 21,
                fontColor = C.white, fontWeight = "bold" })
            startArena.props.onClick = function() M.StartArenaTest() end
            bindPressFeedback(startArena)
            local exitArena = UI.Panel { width = 170, height = 52, backgroundColor = rgba(C.navy),
                borderRadius = 10, justifyContent = "center", alignItems = "center" }
            exitArena:AddChild(UI.Label { text = "退出竞技场", fontSize = 20, fontColor = C.white })
            exitArena.props.onClick = function() M.StopArenaTest() end
            bindPressFeedback(exitArena)
            arenaRow:AddChild(startArena); arenaRow:AddChild(exitArena); content:AddChild(arenaRow)
        end
]====]
    end
    -- GM 动态附加项也必须排在版本号和游戏说明之前。
    content:AddChild(assert(instance:Find("version_info_row"), "设置页 UI 缺少 version_info_row"))
    return page
end

-- ============================================================================
-- 单场战斗测试：独立战斗副本，不写入正式存档；支持63组方案与自定义构筑。
-- ============================================================================
local function buildBattleTestPage()
    local page = makePageFrame()
    local head = UI.Row { height = 56, alignItems = "center", justifyContent = "space-between" }
    local back = UI.Panel { width = 150, height = 54, backgroundImage = A.ui_dropdown_bg,
        backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
    back:AddChild(UI.Label { text = "返回设置", fontSize = 20, fontColor = C.ink, fontWeight = "bold" })
    back.props.onClick = function() M.ShowPage("auto_push_settings") end
    head:AddChild(back)
    head:AddChild(UI.Label { text = "单场战斗测试", fontSize = 27, fontColor = C.ink, fontWeight = "bold" })
    page:AddChild(head)
    page:AddChild(UI.Label { text = "选择构筑与层数，点击开始后播放本场战斗过程。测试不会修改正式存档。",
        height = 42, fontSize = 17, fontColor = { 92, 76, 53, 255 }, whiteSpace = "normal", maxLines = 2 })

    local scenarioRow = UI.Row { height = 56, alignItems = "center", gap = 10 }
    scenarioRow:AddChild(UI.Label { text = "测试构筑", fontSize = 20, fontColor = C.ink, fontWeight = "bold" })
    local scenarioButton = UI.Panel { flexGrow = 1, height = 52, backgroundColor = { 255, 255, 255, 245 },
        borderRadius = 9, borderWidth = 1, borderColor = { 180, 165, 140, 255 },
        justifyContent = "center", paddingLeft = 12, paddingRight = 12 }
    R.battleTestScenarioLabel = UI.Label { text = "", width = "100%", fontSize = 18,
        fontColor = C.ink, fontWeight = "bold", whiteSpace = "nowrap", overflow = "hidden" }
    scenarioButton:AddChild(R.battleTestScenarioLabel)
    scenarioButton.props.onClick = function() M.ShowPage("battle_test_scenarios") end
    scenarioRow:AddChild(scenarioButton)
    page:AddChild(scenarioRow)

    local layerRow = UI.Row { height = 54, alignItems = "center", justifyContent = "center", gap = 9 }
    layerRow:AddChild(UI.Label { text = "选择层数", fontSize = 21, fontColor = C.ink, fontWeight = "bold" })
    local layerValue = UI.TextField { value = "1", placeholder = "输入层数", width = 124, height = 46,
        maxLength = 8, fontSize = 21, textColor = C.ink, backgroundColor = { 255, 255, 255, 245 },
        borderRadius = 8, borderWidth = 1, borderColor = { 180, 165, 140, 255 },
        onSubmit = function(self, value)
            if battleTestActive then return end
            local parsed = tonumber(value)
            if not parsed or parsed < 1 or parsed % 1 ~= 0 then
                R.battleTestStatus:SetText("请输入正整数层数")
                self:SetValue(tostring(battleTestLayer))
                return
            end
            battleTestLayer = parsed
            self:SetValue(tostring(battleTestLayer))
            M.RefreshBattleTest()
        end }
    centerInputText(layerValue)
    R.battleTestLayerValue = layerValue
    local layerUnit = UI.Label { text = "层", fontSize = 20, fontColor = C.ink }
    local function applyLayerDelta(delta)
        if battleTestActive then return end
        battleTestLayer = math.max(1, battleTestLayer + delta)
        M.RefreshBattleTest()
    end
    local function layerButton(label, delta)
        local button = UI.Panel { width = 48, height = 46, borderRadius = 12, backgroundColor = rgba(C.blue),
            justifyContent = "center", alignItems = "center" }
        button:AddChild(UI.Label { text = label, fontSize = 28, fontColor = C.white, fontWeight = "bold" })
        button.props.onClick = function() applyLayerDelta(delta) end
        return button
    end
    local applyLayer = UI.Panel { width = 66, height = 46, borderRadius = 9, backgroundColor = rgba(C.navy),
        justifyContent = "center", alignItems = "center" }
    applyLayer:AddChild(UI.Label { text = "确定", fontSize = 18, fontColor = C.white, fontWeight = "bold" })
    applyLayer.props.onClick = function() layerValue.props.onSubmit(layerValue, layerValue:GetValue()) end
    layerRow:AddChild(layerButton("−", -1)); layerRow:AddChild(layerValue); layerRow:AddChild(layerUnit)
    layerRow:AddChild(applyLayer); layerRow:AddChild(layerButton("＋", 1))
    page:AddChild(layerRow)

    local attrPanel = UI.Panel { height = 158, flexDirection = "column", gap = 5, padding = 7,
        backgroundColor = { 255, 248, 230, 245 }, borderRadius = 9 }
    attrPanel:AddChild(UI.Label { text = "属性点数据", height = 22, fontSize = 17, fontColor = C.ink, fontWeight = "bold" })
    R.battleTestAttrLabels = {}
    for first = 1, #GD.attrList, 4 do
        local row = UI.Row { height = 36, gap = 5, alignItems = "center" }
        for i = first, math.min(first + 3, #GD.attrList) do
            local attr = GD.attrList[i]
            local cell = UI.Panel { flexGrow = 1, flexBasis = 0, height = 34,
                paddingLeft = 6, backgroundColor = { 255, 255, 255, 230 }, borderRadius = 6,
                justifyContent = "center" }
            local value = UI.Label { text = "", width = "100%", fontSize = 14,
                fontColor = C.ink, whiteSpace = "nowrap", overflow = "hidden" }
            R.battleTestAttrLabels[attr.id] = value
            cell:AddChild(value); row:AddChild(cell)
        end
        attrPanel:AddChild(row)
    end
    page:AddChild(attrPanel)

    local actionRow = UI.Row { height = 54, alignItems = "center", gap = 10 }
    local start = UI.Panel { flexGrow = 1, height = 52, backgroundColor = rgba(C.blue), borderRadius = 12,
        justifyContent = "center", alignItems = "center" }
    start:AddChild(UI.Label { text = "开始战斗", fontSize = 23, fontColor = C.white, fontWeight = "bold" })
    start.props.onClick = function() M.StartBattleTest() end
    actionRow:AddChild(start)
    local stop = UI.Panel { width = 126, height = 52, backgroundColor = rgba(C.navy), borderRadius = 12,
        justifyContent = "center", alignItems = "center" }
    stop:AddChild(UI.Label { text = "结束测试", fontSize = 20, fontColor = C.white, fontWeight = "bold" })
    stop.props.onClick = function() M.StopBattleTest(); M.ShowPage("auto_push_settings") end
    actionRow:AddChild(stop)
    page:AddChild(actionRow)
    if showGmSettings() then
        local feedbackTest = UI.Panel { height = 48, backgroundColor = rgba(C.gold), borderRadius = 10,
            justifyContent = "center", alignItems = "center" }
        feedbackTest:AddChild(UI.Label { text = "100层 · 圣品暴击流（7技能）", fontSize = 21,
            fontColor = C.ink, fontWeight = "bold" })
        feedbackTest.props.onClick = function() M.StartCriticalFeedbackTest() end
        page:AddChild(feedbackTest)
    end
    R.battleTestStatus = UI.Label { text = "等待开始", height = 28, fontSize = 16,
        fontColor = { 92, 76, 53, 255 }, whiteSpace = "nowrap" }
    page:AddChild(R.battleTestStatus)
    local logFrame = UI.Panel { flexGrow = 1, flexBasis = 0, backgroundColor = { 22, 31, 39, 245 },
        borderRadius = 10, padding = 9, flexDirection = "column" }
    local logScroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
    R.battleTestLogScroll = logScroll
    R.battleTestLogLabel = UI.Label { text = "战斗详情将在这里逐条显示。", fontSize = 15,
        fontColor = { 230, 235, 238, 255 }, whiteSpace = "normal", lineHeight = 1.3 }
    logScroll:AddChild(R.battleTestLogLabel); logFrame:AddChild(logScroll); page:AddChild(logFrame)
    return page
end

local function buildBattleTestScenarioPage()
    local page = makePageFrame()
    local head = UI.Row { height = 56, alignItems = "center", justifyContent = "space-between" }
    head:AddChild(UI.Label { text = "选择战斗构筑", fontSize = 27, fontColor = C.ink, fontWeight = "bold" })
    local back = UI.Panel { width = 150, height = 52, backgroundImage = A.ui_dropdown_bg,
        backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
    back:AddChild(UI.Label { text = "返回", fontSize = 22, fontColor = C.ink, fontWeight = "bold" })
    back.props.onClick = function() M.ShowPage("battle_test") end
    head:AddChild(back); page:AddChild(head)
    page:AddChild(UI.Label { text = "可选63组测试方案、当前配装或自定义模式。", height = 34,
        fontSize = 18, fontColor = { 92, 76, 53, 255 } })
    local scroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
    local list = UI.Panel { flexDirection = "column", gap = 5, paddingBottom = 10 }
    local function addOption(value, label)
        local button = UI.Panel { height = 56, backgroundColor = battleTestScenario == value and rgba(C.blue) or { 255, 255, 255, 245 },
            borderRadius = 8, borderWidth = 1, borderColor = { 190, 178, 155, 255 },
            justifyContent = "center", paddingLeft = 15, paddingRight = 12 }
        button:AddChild(UI.Label { text = label, width = "100%", fontSize = 19,
            fontColor = battleTestScenario == value and C.white or C.ink, fontWeight = "bold", whiteSpace = "nowrap" })
        button.props.onClick = function()
            battleTestScenario = value
            if value == "custom" then
                if not battleTestCustomRun then battleTestCustomRun = copyTestRun(GD.session.run) end
                M.ShowPage("battle_test_custom")
            else M.ShowPage("battle_test") end
        end
        list:AddChild(button)
    end
    addOption("custom", "自定义模式　·　编辑属性与技能")
    addOption("current", "沿用当前配装")
    for i = 1, BalanceSim.TestScenarioCount() do
        local scenario = BalanceSim.GetTestScenario(i)
        addOption("preset:" .. i, string.format("%02d　%s %s　·　%d点",
            i, SIM_BUILD_LABELS[scenario.buildName] or scenario.buildName,
            SIM_PROFILE_LABELS[scenario.profile] or scenario.profile, scenario.pointBudget))
    end
    scroll:AddChild(list); page:AddChild(scroll)
    return page
end

local function buildBattleTestCustomPage()
    local page = makePageFrame()
    local head = UI.Row { height = 54, alignItems = "center", justifyContent = "space-between" }
    head:AddChild(UI.Label { text = "自定义战斗构筑", fontSize = 26, fontColor = C.ink, fontWeight = "bold" })
    local done = UI.Panel { width = 150, height = 50, backgroundColor = rgba(C.blue), borderRadius = 11,
        justifyContent = "center", alignItems = "center" }
    done:AddChild(UI.Label { text = "完成设置", fontSize = 20, fontColor = C.white, fontWeight = "bold" })
    done.props.onClick = function() M.ShowPage("battle_test") end
    head:AddChild(done); page:AddChild(head)
    page:AddChild(UI.Label { text = "仅影响本场测试，不修改正式存档。", height = 30, fontSize = 17, fontColor = { 92, 76, 53, 255 } })
    local scroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
    local content = UI.Panel { flexDirection = "column", gap = 4, paddingBottom = 10 }
    content:AddChild(UI.Label { text = "属性分配（每次10点）", height = 30, fontSize = 18, fontColor = C.ink, fontWeight = "bold" })
    R.battleTestCustomAttrLabels = {}
    local function editButton(text, callback)
        local button = UI.Panel { width = 60, height = 40, backgroundColor = rgba(C.blue), borderRadius = 8,
            justifyContent = "center", alignItems = "center" }
        button:AddChild(UI.Label { text = text, fontSize = 19, fontColor = C.white, fontWeight = "bold" })
        button.props.onClick = callback
        return button
    end
    for _, attr in ipairs(GD.attrList) do
        local row = UI.Row { height = 44, alignItems = "center", gap = 8 }
        row:AddChild(UI.Label { text = attr.name, width = 190, fontSize = 17, fontColor = C.ink })
        row:AddChild(editButton("−10", function() M.ChangeBattleTestAttr(attr.id, -10) end))
        local value = UI.Label { text = "0", width = 100, textAlign = "center", fontSize = 18, fontColor = C.ink }
        R.battleTestCustomAttrLabels[attr.id] = value
        row:AddChild(value); row:AddChild(editButton("＋10", function() M.ChangeBattleTestAttr(attr.id, 10) end))
        content:AddChild(row)
    end
    content:AddChild(UI.Label { text = "技能槽（点击左右切换）", height = 32, fontSize = 18, fontColor = C.ink, fontWeight = "bold" })
    R.battleTestCustomSkillLabels = {}
    for slot = 1, GD.skillSlotCount() do
        local row = UI.Row { height = 48, alignItems = "center", gap = 8 }
        row:AddChild(UI.Label { text = "技能槽 " .. slot, width = 120, fontSize = 17, fontColor = C.ink })
        row:AddChild(editButton("‹", function() M.CycleBattleTestSkill(slot, -1) end))
        local value = UI.Label { text = "空槽", flexGrow = 1, fontSize = 17, fontColor = C.ink, whiteSpace = "nowrap", overflow = "hidden" }
        R.battleTestCustomSkillLabels[slot] = value
        row:AddChild(value); row:AddChild(editButton("›", function() M.CycleBattleTestSkill(slot, 1) end))
        content:AddChild(row)
    end
    scroll:AddChild(content); page:AddChild(scroll)
    return page
end

-- ============================================================================
-- 榜单页
-- ============================================================================
local function trialRankLocked()
    local need = assert(GD.cfg.modes.trial.unlockLayer, "trial 模式缺少 unlockLayer")
    return (GD.main.bestLayer or 0) < need, need
end

local function buildRankPage()
    local page = makePageFrame()
    page.id = "rank_page"
    -- 整体下移 30px：scroll 为 flexGrow，下方榜单区随之等高缩小 30px
    local tabRow = UI.Row { height = 52, gap = 10, alignItems = "center", marginTop = 30 }
    R.rankTabs = {}
    -- 按钮底框与技能页「品质排序/一键合成」一致：Dropdown_Bg 烘焙图 fill 直贴，
    -- 选中态用 imageTint 乘色（主线=金，试炼=深蓝灰），未选中保持底图原色
    for _, md in ipairs({ { "main", GD.TXT("mode_main") }, { "trial", GD.TXT("mode_trial") } }) do
        local btn = UI.Panel { id = "rank_mode_" .. md[1], width = 176, height = 60,
            backgroundImage = A.ui_dropdown_bg, backgroundFit = "fill",
            justifyContent = "center", alignItems = "center" }
        local lbl = UI.Label { text = md[2], fontSize = 22, fontColor = C.ink, fontWeight = "bold" }
        btn:AddChild(lbl)
        btn.props.onClick = function()
            local locked, need = trialRankLocked()
            if md[1] == "trial" and locked then
                M.ShowWarning(GD.TXT("trial_locked_body", need), nil, nil, true)
                return
            end
            rankMode = md[1]; M.RefreshRank()
        end
        bindPressFeedback(btn)
        R.rankTabs[md[1]] = { btn = btn, lbl = lbl }
        tabRow:AddChild(btn)
    end
    tabRow:AddChild(UI.Spacer(1))
    R.rankSummary = UI.Label { text = GD.TXT("rank_loading"), fontSize = 18, fontColor = C.ink }
    tabRow:AddChild(R.rankSummary)
    page:AddChild(tabRow)

    local metricRow = UI.Row { id = "rank_metric_row", height = 52, gap = 10, alignItems = "center" }
    R.rankMetricRow, R.rankMetricTabs = metricRow, {}
    for _, metric in ipairs({ { "layer", "层数榜" }, { "deaths", "死亡榜" }, { "kills", "杀怪榜" } }) do
        local id, title = metric[1], metric[2]
        local button = UI.Panel { id = "rank_metric_" .. id, width = 150, height = 48,
            backgroundImage = A.ui_dropdown_bg, backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
        local label = UI.Label { text = title, fontSize = 20, fontColor = C.ink, fontWeight = "bold" }
        button:AddChild(label)
        button.props.onClick = function() rankMetric = id; M.RefreshRank() end
        bindPressFeedback(button)
        R.rankMetricTabs[id] = { btn = button, lbl = label }
        metricRow:AddChild(button)
    end
    page:AddChild(metricRow)

    -- 层数榜为 12/40/24/24；死亡、杀怪榜为 12/60/28，姓名列扩大 50%。
    local HDR_COL = { 110, 96, 72, 255 }
    local hdr = UI.Row { height = 36, alignItems = "center", paddingLeft = 24, paddingRight = 24 }
    hdr:AddChild(UI.Label { text = GD.TXT("rank_col_rank"),  width = "12%", textAlign = "center", fontSize = 17, fontColor = HDR_COL })
    R.rankHeaderName = UI.Label { text = GD.TXT("rank_col_name"), width = "40%", textAlign = "center", fontSize = 17, fontColor = HDR_COL }
    hdr:AddChild(R.rankHeaderName)
    R.rankHeaderValue = UI.Label { text = GD.TXT("rank_col_prog"), width = "24%", textAlign = "center", fontSize = 17, fontColor = HDR_COL }
    R.rankHeaderPower = UI.Label { text = GD.TXT("rank_col_attrs"), width = "24%", textAlign = "center", fontSize = 17, fontColor = HDR_COL }
    hdr:AddChild(R.rankHeaderValue); hdr:AddChild(R.rankHeaderPower)
    page:AddChild(hdr)

    local scroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
    enableMousePanScroll(scroll)
    enableScrollInertia(scroll)
    R.rankList = UI.Column { gap = 8 }
    scroll:AddChild(R.rankList)
    page:AddChild(scroll)
    return page
end

--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
function M.BuildArenaPage()
    local page = makePageFrame()
    page.id = "arena_page"
    local title = UI.Row { height = 72, marginTop = 30, alignItems = "center" }
    title:AddChild(UI.Label { text = "竞技场", fontSize = 26, fontColor = C.ink, fontWeight = "bold" })
    title:AddChild(UI.Spacer(1))
    R.arenaSummary = UI.Label { text = "正在加载…", fontSize = 18, fontColor = C.ink }
    title:AddChild(R.arenaSummary)
    page:AddChild(title)
    local header = UI.Row { height = 36, alignItems = "center", paddingLeft = 24, paddingRight = 24 }
    for _, col in ipairs({ { "排名", "12%" }, { "姓名", "38%" }, { "战力", "25%" }, { "", "25%" } }) do
        header:AddChild(UI.Label { text = col[1], width = col[2], textAlign = "center", fontSize = 17,
            fontColor = { 110, 96, 72, 255 } })
    end
    page:AddChild(header)
    local scroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
    enableMousePanScroll(scroll)
    enableScrollInertia(scroll)
    R.arenaScroll = scroll
    local panStart, panEnd = scroll.OnPanStart, scroll.OnPanEnd
    function scroll:OnPanStart(event)
        local handled = panStart(self, event)
        if self.state.isDragging then R.arenaPanAt = time:GetElapsedTime() end
        return handled
    end
    function scroll:OnPanEnd(event)
        if self.state.isDragging then R.arenaPanAt = time:GetElapsedTime() end
        return panEnd(self, event)
    end
    R.arenaList = UI.Column { gap = 8 }
    scroll:AddChild(R.arenaList)
    page:AddChild(scroll)
    return page
end

]====]
-- ============================================================================
-- 底部页签
-- ============================================================================
function M.UsesHeroGear()
    return GD.session.mode=="main" and not battleTestActive and GD.main and GD.main.heroResources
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

function M.RefreshHeroHome()
    local state=GD.main and GD.main.equipmentState
    if R.refreshHome and state and pageShown=="battle" then
        R.refreshHome(M.UsesHeroGear() and require("hero_gear_view").state() or state)
    end
end

function M.HeroEquipmentOptions()
    local equipmentOptions={root=R.root,sw=SW,sh=SH,pageLeft=OX,pageTop=GEO.pageTop,modalTop=M.EquipmentModalTop,
        refreshAuto=M.RefreshHeroHome,
        playWorldVideo=gameShowAd,
        bindPressFeedback=bindPressFeedback,
        playRiftVideo=function(done) gameShowAd(done,"rift_ticket") end,
        go=function(route)
            if route.page=="bag" then
                if pageShown=="bag" then M.EquipmentUI.RefreshBag()
                else M.OpenHeroDestination("bag") end
            elseif route.page=="battle" then
                if pageShown~="battle" then M.ShowPage("battle") end
                if not route.stage then gameToast("击败怪物获得装备后，可在行囊中分解。",{duration=2}) end
            end
        end,
        pageHeight=PAGE_H,renderSlices=M.RenderPageSlices,
        setupScroll=function(scroll)enableMousePanScroll(scroll);enableScrollInertia(scroll)end,
        notify=function(text,kind)M.ShowTips(text,TipStyle.Color(kind or 'warning'),nil,true)end,
        getState=function() return GD.main and GD.main.equipmentState end,
        change=function(...) return GD.ChangeEquipment(...) end,
        layerInfo=function() return GD.session.run.layer,GD.session.run.bestLayer end,
        changeLayer=function(layer)
            local run=GD.session.run
            local attempt=battle and battle.run==run and battle.petAttempt
            ---@type any
            local petState=run.petState
            local oldFree,oldRemainder,oldSettled=run.free,petState and petState.growthRemainder,attempt and attempt.settled
            if attempt and not attempt.settled then battle:settlePetAttempt() end
            local ok,message=GD.ChangeEquipmentLayer(layer)
            if not ok then
                run.free=oldFree
                if petState then petState.growthRemainder=oldRemainder end
                if attempt then attempt.settled=oldSettled end
                return false,message
            end
            M.NewBattle();M.InitScene();rebuildMonsters();M.RefreshAll()
            gameToast(message,{duration=1.8})
            return true,message
        end,
        changed=function()
            if battle and M.rt and battle.player then
                battle.evolvedSkills = {}
                battle:applyPassives()
            end
            M.EquipmentPage.Refresh()
            M.RefreshHeroHome()
        end}
    equipmentOptions.hero=M.UsesHeroGear()
    equipmentOptions.confirm=M.ShowChoice
    if equipmentOptions.hero then
        equipmentOptions.modalTop=nil
        equipmentOptions.changed=function(action)
            if battle and M.rt and battle.player and action~="dismantle" then
                battle.evolvedSkills={}
                battle:applyPassives()
            end
            M.RefreshHeroHome()
            if pageShown=="bag" then M.EquipmentUI.RefreshBag() end
            M.RefreshTop()
        end
    end
    equipmentOptions.bagChanged=function() M.EquipmentUI.RefreshBag() end
    equipmentOptions.openItemUse=function(kind,id)
        if kind=='material' and id=='quality' then
            M.EquipmentUI.OpenDropUpgrade()
        elseif GD.session.mode=='main' and M.realtimeMode() then
            M.ShowPage('equipment')
            M.EquipmentPage.Open(equipmentOptions,id=='enhance' and 'enhance' or 'gem')
        else
            M.ShowWarning('请在主线实时战斗中使用',nil,nil,true)
        end
    end
    return equipmentOptions
end

function M.CampPetUnlocked()
    return GD.session.mode=="main" and (M.Pets.Unlocked(GD.main and GD.main.bestLayer)
        or (M.PetUI.testState and CloudSave.IsGM()))==true
end

local function campOpenState()
    return {warehouse=true,pet=M.CampPetUnlocked(),
        power=require("hero_main_task").claimed(GD.main.heroResources,1206)
            and require("hero_spirit").open(GD.main.heroResources)}
end

function M.ShowCamp()
    local open=campOpenState()
    if not R.camp then
        R.camp=require("hero_camp_ui").create(open,function(id)
            if pageShown~="camp" then return end
            if id=="warehouse" then
                M.WarehouseUI=require("hero_warehouse_ui")
                M.WarehouseUI.open(M.HeroEquipmentOptions(),function()
                    R.camp.select(nil)
                    M.RefreshPetRedDot()
                end,M.RefreshPetRedDot)
            elseif id=="power" then
                M.SpiritUI=require("hero_spirit_ui")
                M.SpiritUI.open(M.HeroEquipmentOptions(),function()
                    R.camp.select(nil)
                    if battle and battle.heroGear then require("hero_skill_battle").sync(battle) end
                    M.RefreshHeroHome()
                end)
            elseif id=="pet" then M.OpenHeroDestination(id) end
        end,function(id)
            M.ShowWarning(id=="pet" and "灵宠尚未解锁" or id=="power" and require("hero_spirit").lockHint(GD.main.heroResources) or "暂未开放",nil,nil,true)
        end,bindPressFeedback,enableMousePanScroll,SH,GEO.tabsTop)
        R.page_camp:AddChild(R.camp.root)
    end
    R.camp.select(nil)
    R.camp.setUnlocked("pet",open.pet)
    R.camp.setUnlocked("power",open.power)
    M.RefreshPetRedDot()
end

function M.OpenHeroDestination(id,key,anchor)
    if id=="camp" and not M.UsesHeroGear() then id="legacyCamp" end
    local adventure=id=="adventure" and M.UsesHeroGear()
        and require("hero_rift_ui").menu(M,bindPressFeedback)
    if HeroHome.menu(R.stage,id,M.OpenHeroDestination,GEO.tabsTop,adventure,R.focusTab) then return end
    local active=GD.session.mode=="main" and M.realtimeMode() and M.EquipmentEnabled()
    if (id=="rift" or id=="pasture") and M.UsesHeroGear() then
        M.RiftUI=id=="pasture" and require("hero_pasture_ui") or require("hero_rift_ui")
        local opt=M.HeroEquipmentOptions()
        opt.topInset,opt.bottomInset=GEO.sysTopInset,GEO.bottomInset
        M.RiftUI.open(opt,M)
    elseif id=="currency_tip" and active and M.UsesHeroGear() then
        require("hero_item_access_ui").detail(R.root,key,anchor)
    elseif id=="currency" and active and M.UsesHeroGear() then
        require("hero_item_access_ui").open(M.HeroEquipmentOptions(),key)
    elseif id=="task" then
        local row=R.taskRows[1]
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
    elseif id=="advance" or id=="world" or id=="wing" then
        M.ShowWarning(({advance="进阶",world="世界等级",wing="羽翼"})[id].."暂未开放",nil,nil,true)
    elseif id=="equipment" or id=="bag" or id=="slot" or id=="layer" then
        if not M.EquipmentEnabled() or (id~="bag" and not active) then
            M.ShowWarning("请在主线实时战斗中使用",nil,nil,true)
            return
        end
        local options=M.HeroEquipmentOptions()
        if id=="bag" then
            M.ShowPage(id)
            if R.page_bag then R.page_bag:Destroy() end
            options.pageWidth=W;options.bottomInset=GEO.bottomInset
            R.page_bag=M.EquipmentUI.BuildBag(options)
            R.stage:AddChild(R.page_bag)
            M.RefreshSkillRedDot()
        elseif id=="layer" then
            M.EquipmentUI.SetOptions(options)
            M.EquipmentUI.OpenLayerSelect()
        elseif id=="slot" then
            local slot=R.homeSlots[key]
            if options.hero then
                local model=require("hero_gear_view").state()
                local compare=require("hero_compare")
                for _,item in ipairs(model.pending) do
                    if item.slot==key then compare.tick(options,nil,item.id);return end
                end
                local worn=model.equipped[key]
                if worn then compare.tick(options,nil,worn,true)
                else options.notify("尚未获得"..slot.label,"info") end
                return
            end
            if slot.pending then M.ShowWarning(slot.label.."暂未开放",nil,nil,true);return end
            local state=options.getState()
            local equippedId=state and state.equipped[key]
            if not equippedId or not require("equipment").Find(state,equippedId) then
                M.EquipmentUI.OpenEmptySlot(key,options)
                return
            end
            M.EquipmentUI.ShowDetail(equippedId,options,function(mode,itemId)
                if options.getState().equipped[key]~=itemId then options.notify("装备状态已变化");return end
                M.EquipmentUI.Close()
                M.ShowPage("equipment")
                M.EquipmentPage.Open(options,mode)
                M.EquipmentPage.selectedSlot=key
                M.EquipmentPage.Refresh()
            end)
        else
            M.ShowPage(id)
            M.EquipmentPage.Open(options)
        end
    else
        if id=="monster_atlas" then R.atlasReturnPage="battle" end
        M.ShowPage(id)
        if id=="pet" and pageShown=="pet" and GD.main.petGuideState=="legacy"
            and not M.PetUI.testState and not M.PetUI.guide then M.PetUI.OpenGuide(false) end
    end
end

local function buildBottomTabs()
    local bar=UI.Row{position="absolute",left=0,top=GEO.tabsTop,width=W,zIndex=2,
        height=TABS_H+GEO.bottomInset,paddingBottom=GEO.bottomInset,
        justifyContent="space-around",alignItems="center"}
    R.tabBtns,R.selectTab,R.focusTab=HeroHome.navigation(bar,M.OpenHeroDestination,bindPressFeedback,A.ui_red_dot)
    R.skillRedDot=R.tabBtns.skill.dot --[[@as Panel]]
    R.petRedDot=R.tabBtns.camp.dot --[[@as Panel]]
    R.tabBar=bar
    return bar
end

function M.RefreshEvolutionTabs()
    if not R.stage or not R.tabBar then return end
    R.tabBar:Destroy();R.stage:AddChild(buildBottomTabs())
    if pageShown=='evolution'and not M.Evolution.Unlocked(GD.session.run)then M.ShowPage('skill')
    else M.ShowPage(pageShown)end
    M.RefreshSkillRedDot()
end

function M.GMTestEvolutionGuide()
    if not CloudSave.IsGM()or GD.session.mode~='main'or battleTestActive then return false end
    M.EvolutionUI.OpenGuide(true)
    return true
end

function M.GMTestPet()
    if not CloudSave.IsGM() or GD.session.mode~='main' or battleTestActive then return false end
    M.ShowPage('skill')
    M.PetUI.BeginTest()
    if R.stage and R.tabBar then R.tabBar:Destroy();R.stage:AddChild(buildBottomTabs()) end
    M.ShowPage('pet')
    M.RefreshPetMascot()
    M.PetUI.OpenGuide(true)
    return true
end

function M.GMEndPetTest()
    if not CloudSave.IsGM() or not M.PetUI.testState then return false end
    M.PetUI.CloseGuide()
    if pageShown=='pet' then M.ShowPage('skill') end
    M.PetUI.EndTest()
    M.RefreshPetMascot()
    M.RefreshEvolutionTabs()
    return true
end

function M.GMAddEquipmentFixture()
    if not CloudSave.IsLocalPreview() or not CloudSave.IsGM() or not GD.main
        or GD.session.mode~='main' or battleTestActive then return false end
    local previous=GD.main.equipmentState
    local fixture,reason=require('local_equipment_fixture').Create(previous)
    if not fixture then gameToast(reason or '生成测试装备失败',{variant='warning'});return false end
    GD.main.equipmentState=fixture
    if not GD.SaveNow() then
        GD.main.equipmentState=previous
        gameToast('保存失败，未生成测试装备',{variant='warning'});return false
    end
    if battle and M.rt and battle.player then
        battle.evolvedSkills={}
        battle:applyPassives()
    end
    M.RefreshAttr();M.RefreshTop()
    gameToast('已生成八件测试装备、八种 1 级符文各 20 个和 1000 符文精华');return true
end

function M.GMAddSkillBooks()
    if not CloudSave.IsGM()or GD.session.mode~='main'or battleTestActive then return false end
    local run=GD.session.run
    if #run.bag+10>GD.cfg.global.bagCapacity then gameToast('请先留出10个技能背包空位',{variant='warning'});return false end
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
        local roll=SynthRng:range(1,total)
        for _,item in ipairs(pool)do roll=roll-item.weight;if roll<=0 then assert(GD.addSkillToBag(run,item.sid));break end end
    end
    run.skillBagUnread=true;GD.main.skillBagUnread=true
    if not GD.SaveNow()then
        for i=#run.bag,oldCount+1,-1 do table.remove(run.bag,i)end
        for k in pairs(run.dex)do run.dex[k]=nil end;for k,v in pairs(oldDex)do run.dex[k]=v end
        GD.nextUid=oldUid;run.skillBagUnread=oldUnread;GD.main.skillBagUnread=oldMainUnread;GD.main.exchangeUnlocked=oldExchange
        gameToast('保存失败，未增加技能书',{variant='warning'});return false
    end
    M.RefreshBag();M.RefreshSkillRedDot();M.EvolutionUI.Refresh()
    gameToast('已随机增加10本技能书（本次不触发自动合成）');return true
end

-- GM：给英雄资源账本加灵晶（测试期入口）。
function M.GMAddCrystals(amount)
    if not CloudSave.IsGM() or GD.session.mode~='main' or battleTestActive then return false end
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
        gameToast('灵晶增加失败（需已初始化战斗资源段）',{variant='warning'});return false
    end
    local previous=GD.main.heroResources
    GD.main.heroResources=newSection
    if not GD.SaveNow() then
        GD.main.heroResources=previous
        gameToast('保存失败，未增加灵晶',{variant='warning'});return false
    end
    print("[gm] 灵晶 +"..amount)
    M.RefreshHeroHome()
    gameToast('灵晶 +'..GD.fmtNum(amount))
    return true
end

-- ============================================================================
-- 拖拽
-- ============================================================================
local function animateDragScale(widget, target)
    local current = (widget.renderProps_ and widget.renderProps_.scale) or widget.props.scale or 1
    widget:StopAnimation()
    widget:SetStyle({ scale = target })
    widget:Animate({ keyframes = { [0] = { scale = current }, [1] = { scale = target } },
        duration = 0.2, easing = "easeOut", fillMode = "backwards" })
end

-- 使用布局坐标跟随指针；渲染 translate 会被图标自身的缩放一起放大。
local function moveDragGhost(x, y, size, begin)
    local ghost = dragCtx.dragIcon_
    if begin then
        local platform = platformName()
        dragCtx.ghostOffsetPhysicalY_ = (platform == "Android" or platform == "iOS" or platform == "HarmonyOS") and 100 or 0
    end
    -- 触点上方固定 100 个物理像素；按当前缩放反算布局偏移，拖动中缩放变化也保持距离。
    local uiScale = UI.GetScale() or 1
    if uiScale <= 0 then uiScale = 1 end
    dragCtx.ghostOffsetY_ = (dragCtx.ghostOffsetPhysicalY_ or 0) / uiScale
    local layout = dragCtx:GetAbsoluteLayout()
    ghost:SetStyle({ left = x - layout.x - size / 2,
        top = y - layout.y - size / 2 - (dragCtx.ghostOffsetY_ or 0), translateX = 0, translateY = 0 })
    dragCtx.cursorX_, dragCtx.cursorY_ = x, y
end

local function cancelActiveDrag()
    if not dragCtx or not dragCtx:IsDragging() then return end
    local pointerId, pointerType = dragPointerId, dragIsMouse and "mouse" or "touch"
    local pointer = pointerId ~= nil and UIInput.GetPointer(pointerId) or nil
    dragCtx:EndDrag(nil) -- 无落点：只还原源格，绝不镶嵌、合成或卸下。
    if pointerId ~= nil then
        UI.CancelPointer(pointerId, pointerType)
        UI.Gesture.HandlePointerCancel(UI.PointerEvent.new(UI.PointerEvent.Types.PointerCancel, {
            pointerId = pointerId, pointerType = pointerType,
            x = pointer and pointer.x or 0, y = pointer and pointer.y or 0,
        }))
    end
end

function M.SetupDrag()
    dragCtx = UI.DragDropContext {
        canDrop = function(data, source, target)
            return target and target.props and target.props.slotData ~= nil
        end,
        onDragEnd = function(data, source, target, success)
            synthPickup, bagPressOnCell, dragPointerId = false, false, nil
            if source and source.props and source.props.finishPickup then source.props.finishPickup() end
            local ghost = dragCtx.dragIcon_
            local ghostScale = (ghost.renderProps_ and ghost.renderProps_.scale) or ghost.props.scale or 1
            local image, size = ghost.props.backgroundImage, ghost.props.width
            local x, y = dragCtx.cursorX_, dragCtx.cursorY_
            local offsetY = dragCtx.ghostOffsetY_ or 0
            local borderWidth, borderColor = ghost.props.borderWidth, ghost.props.borderColor
            local function animateDrop()
                if not R.root or not image or not size or not x or not y then return end
                local rootLayout = R.root:GetAbsoluteLayout()
                local visual = UI.Panel { position = "absolute", left = x - rootLayout.x - size / 2,
                    top = y - rootLayout.y - size / 2 - offsetY, width = size, height = size,
                    scale = ghostScale, backgroundImage = image, backgroundFit = "fill",
                    borderWidth = borderWidth, borderColor = borderColor, borderRadius = 8,
                    pointerEvents = "none", zIndex = 290 }
                R.root:AddChild(visual)
                visual:SetStyle({ scale = 1 })
                visual:Animate({ keyframes = { [0] = { scale = ghostScale }, [1] = { scale = 1 } },
                    duration = 0.2, easing = "easeOut", fillMode = "backwards",
                    onComplete = function() visual:Destroy() end })
            end
            -- 拖拽结束（无论成败）恢复源格图标
            if source and source.props and source.props.iconWidget then
                source.props.iconWidget:StopAnimation()
                source.props.iconWidget:SetStyle({ scale = 1 })
                source.props.iconWidget:SetVisible(true)
            end
            if source and source.props and source.props.lockMark then
                local slot = source.props.slotData
                source.props.lockMark:SetVisible(slot ~= nil and slot.locked == true)
            end
            if source and source.props then source.props.draggingSkill = false end
            if data and data.kind == "equip" and M.RefreshSkillCd then M.RefreshSkillCd() end
            -- 还原库默认幻影样式（SetStyle 合并会跳过 nil，backgroundImage 需直接清）
            ghost:StopAnimation()
            dragCtx.dragIcon_:SetStyle({
                width = 64, height = 64,
                scale = 1, translateX = 0, translateY = 0,
                backgroundColor = { 60, 60, 80, 200 }, borderWidth = 2, borderRadius = 8,
            })
            dragCtx.dragIcon_.props.backgroundImage = nil
            if not data or not success or not target then return end
            local td = target.props.slotData
            if not td then return end
            local run = GD.session.run
            if data.kind == "bag" and td.kind == "bag" then
                if data.locked or td.locked then M.ShowWarning("锁定物品不能合成", nil, nil, true); return end
                if data.quality == td.quality then
                    -- 拖拽同品质触发合成：未勾选一键=只合成一组，勾选=这种品质全合成；失败提示原因
                    local ok, n, _, reason = GD.batchSynthesize(run, data.quality, SynthRng, not GD.SynthesisEnabled("skill"))
                    if ok then
                        M.AfterSynth()
                        animateDrop()
                        M.ShowTips(GD.TXT("toast_synth", n, ""), nil, nil, true)
                    else
                        M.ShowWarning(reason or GD.TXT("toast_no_synth"), nil, nil, true)
                    end
                else
                    M.ShowWarning(GD.TXT("synth_fail_diff"), nil, nil, true)
                end
            elseif data.kind == "gem" and td.kind == "gem" and data.uid ~= td.uid then
                if data.locked or td.locked then M.ShowWarning("锁定物品不能合成", nil, nil, true); return end
                if data.quality ~= td.quality then
                    M.ShowWarning("只能合成同品质的宝石", nil, nil, true)
                else
                    local ok, result = GD.synthesizeGems(run, data.quality, SynthRng, not GD.SynthesisEnabled("gem"))
                    if ok then
                        M.CloseSkillTip()
                        if not battleTestActive then GD.TryAutoSynthesize(run, "gem", SynthRng) end
                        M.SaveCheck(); M.RefreshGemBag()
                        animateDrop()
                        M.ShowTips("宝石合成成功：" .. #result .. "颗", nil, nil, true)
                    else M.ShowWarning(result, nil, nil, true) end
                end
            elseif data.kind == "bag" and td.kind == "equip" then
                local ok, reason = GD.equipSkill(run, data.skillId, td.idx, data.uid)
                if ok then M.OnEquipChanged(); animateDrop()
                elseif reason then M.ShowWarning(reason, { 255, 210, 64, 255 }, nil, true) end
            elseif data.kind == 'tree_skill' and td.kind == 'equip' then
                local ok, reason = GD.equipTreeSkill(run,data.skillId,td.idx)
                if ok then M.OnEquipChanged(); animateDrop()
                elseif reason then M.ShowWarning(reason,{255,210,64,255},nil,true) end
            elseif data.kind == "tree_equipped" and td.kind == "equip" then
                local from, to = data.idx, td.idx
                if from ~= to and GD.isSlotUnlocked(run, to) and run.equip[from] == data.skillId then
                    run.equip[from], run.equip[to] = run.equip[to], run.equip[from]
                    run.equipLocks = run.equipLocks or {}
                    local fromKey, toKey = tostring(from), tostring(to)
                    local locks = run.equipLocks --[[@as table<string, any>]]
                    locks[fromKey], locks[toKey] = locks[toKey], locks[fromKey]
                    if run.treeEquipSlots then
                        local slots = run.treeEquipSlots --[[@as table<string, any>]]
                        slots[fromKey],slots[toKey]=slots[toKey],slots[fromKey]
                    end
                    if run.autoBuildHoldEmpty then
                        run.autoBuildHoldEmpty[fromKey] = not run.equip[from] or run.equip[from] == '' or nil
                        run.autoBuildHoldEmpty[toKey] = nil
                    end
                    M.OnEquipChanged(); animateDrop()
                end
            elseif data.kind == "equip" and td.kind == "bag" then
                if GD.unequipSkill(run, data.idx) then M.OnEquipChanged(); animateDrop() end
            end
        end,
    }
    -- 拖拽层的默认绘制直接调用 Render，不应用缩放变换；通过 UI 子树绘制保留动画。
    function dragCtx:Render(nvg)
        if self.isDragging_ and self.dragIcon_ then
            UI.QueueOverlay(function() UI.RenderWidgetSubtree(self.dragIcon_, nvg) end)
        end
    end
end

-- ============================================================================
-- 技能详情悬浮卡（点击技能槽/背包格弹出，点击任意处关闭）
-- ============================================================================
local activeSkillTip = nil

local SKILL_ROLE_COLORS = {
    damage = { 255, 174, 150, 255 }, passive = { 173, 197, 255, 255 },
    heal = { 144, 225, 176, 255 }, shield = { 132, 215, 238, 255 },
    reactive = { 220, 175, 255, 255 },
}

-- 技能说明中的数值统一用强调色显示；文案由 gamedata 按运行时配置生成。
-- desc 含中文长句 + 数字混排，需支持自动换行：UI.Row 内多个 nowrap Label 无法折行，
-- 故按 UTF-8 逐字累加宽度做流式排版——中文逐字断行，数字/百分号作为整体单元（放不下
-- 才整体挪到下一行，不在数字中间断裂）。返回竖向容器与行数，供卡片高度钳制使用。
local function buildSkillDescFlow(desc, maxW, options)
    options = options or {}
    local FS = options.fontSize or 22
    local LINE_H = math.ceil(Theme.FontSize(FS) * 1.4)
    local COL_TEXT, COL_NUM = options.fontColor or C.white, options.numberColor or { 255, 196, 86, 255 }
    desc = desc or ""
    -- 拆成文字段/数字段交替的 run（与强调色一一对应）
    local runs, cursor = {}, 1
    for startPos, value in string.gmatch(desc, "()([%d%.]+%%?)") do
        if startPos > cursor then runs[#runs + 1] = { s = string.sub(desc, cursor, startPos - 1), num = false } end
        runs[#runs + 1] = { s = value, num = true }
        cursor = startPos + #value
    end
    if cursor <= #desc then runs[#runs + 1] = { s = string.sub(desc, cursor), num = false } end

    local box = UI.Panel { width = maxW, flexDirection = "column", padding = 0, borderWidth = 0, gap = 0, flexShrink = 0 }
    local lineCount, curW, segs = 0, 0, {}
    local function segmentWidth(text, num)
        local weight = num and "bold" or "normal"
        -- 显式宽度的 Label 会裁剪文字；为字形边缘及布局取整留出余量。
        return math.ceil(UI.MeasureTextWidth(text, Theme.FontSize(FS), Theme.FontFace(nil, weight))) + (options.segmentPadding or 8)
    end
    local function pushSeg(text, num)
        local last = segs[#segs]
        if last and last.num == num then last.text = last.text .. text
        else segs[#segs + 1] = { text = text, num = num } end
    end
    local function flushLine()
        if #segs == 0 then return end
        local row = UI.Row { gap = 0, padding = 0, borderWidth = 0, alignItems = "center", height = LINE_H, flexShrink = 0 }
        for _, seg in ipairs(segs) do
            local weight = seg.num and "bold" or "normal"
            local width = segmentWidth(seg.text, seg.num)
            row:AddChild(UI.Label { text = seg.text, width = width, height = LINE_H, flexShrink = 0,
                fontSize = FS, whiteSpace = "nowrap", fontColor = seg.num and COL_NUM or COL_TEXT,
                fontWeight = weight })
        end
        box:AddChild(row)
        lineCount = lineCount + 1
        segs, curW = {}, 0
    end

    for _, r in ipairs(runs) do
        if r.num then
            local w = segmentWidth(r.s, true)
            if curW > 0 and curW + w > maxW then flushLine() end
            pushSeg(r.s, true); curW = curW + w
        else
            local i, len = 1, #r.s
            while i <= len do
                local b = string.byte(r.s, i)
                local step = (b < 0x80) and 1 or (b < 0xE0) and 2 or (b < 0xF0) and 3 or 4
                local ch = string.sub(r.s, i, i + step - 1)
                if ch == "\n" or ((ch == "；" or ch == ";") and options.breakOnSemicolon ~= false) then
                    flushLine()
                else
                    local last = segs[#segs]
                    local w = last and not last.num
                        and segmentWidth(last.text .. ch, false) - segmentWidth(last.text, false)
                        or segmentWidth(ch, false)
                    if curW > 0 and curW + w > maxW then
                        flushLine()
                        w = segmentWidth(ch, false)
                    end
                    pushSeg(ch, false); curW = curW + w
                end
                i = i + step
            end
        end
    end
    flushLine()
    box:SetStyle({ height = lineCount * LINE_H })
    return box, lineCount
end

local function gemEffectText(gem, skill)
    local text=GD.gemEffectText(gem, skill)
    if M.rt and GD.session.mode=='main' and GD.Equipment.enabled then
        text=text..'；镶嵌在适用的上阵技能时，按品质与境界提供技能模块常驻属性。'
    end
    return text
end

local function qualityDetailIcon(image, quality, size, imageSize)
    local frame = UI.Panel { width = size, height = size, flexShrink = 0,
        backgroundImage = quality.frame, backgroundFit = "fill", pointerEvents = "none",
        justifyContent = "center", alignItems = "center" }
    frame:AddChild(icon(image, imageSize, imageSize))
    return frame
end

function M.SkillGemSockets(run, slot, skill)
    local sockets=(run.gemSlots or {})[tostring(slot)] or {}
    local count=GD.gemSocketCount(run,slot)
    local settings=GD.cfg.gems.settings
    local unlockLayers={0,settings.secondSocketLayer,settings.thirdSocketLayer,settings.fourthSocketLayer}
    local row=UI.Row{id='skill_gem_sockets',height=96,gap=12,alignItems='center',flexShrink=0}
    row:AddChild(UI.Label{text='宝石孔',fontSize=22,fontColor=C.white,flexShrink=0})
    for index,layer in ipairs(unlockLayers) do
        local entry=sockets[index]
        local gem=GD.gemsById[GD.skillGemId(entry)]
        local unlocked=index<=count
        local frame=UI.Panel{id='skill_gem_socket_'..index,width=96,height=96,flexShrink=0,
            backgroundImage=GD.qById[gem and gem.quality or 'q1'].frame,backgroundFit='fill',
            justifyContent='center',alignItems='center'}
        local level=gem and (type(entry)=='table' and (entry.level or 1) or 1)
        M.EquipmentUI.RenderGemSocket(frame,index,gem and 'gem' or (unlocked and 'empty' or 'locked'),
            gem and gem.icon,level,gem and not GD.gemAppliesToSkill(gem,skill))
        frame.props.onClick=function()
            if gem then M.ShowSlottedSkillGem(run,slot,index,entry,skill)
            elseif not unlocked then M.ShowWarning('第'..layer..'层解锁此宝石孔',nil,nil,true)
            elseif skill then M.OpenSkillGemPicker(run,slot,index)
            else M.ShowWarning('上阵技能后可镶嵌',nil,nil,true) end
        end
        row:AddChild(frame)
    end
    return row
end

function M.SkillGemModalOptions()
    return {root=R.root,sw=SW,sh=SH,modalTop=M.EquipmentModalTop,renderSlices=M.RenderPageSlices,
        setupScroll=function(scroll) enableMousePanScroll(scroll);enableScrollInertia(scroll) end}
end

function M.OpenSkillGemPicker(run,slot,position)
    if run~=GD.session.run or not M.EquipmentUI then return end
    if run.mode~='main_sim' and not GD.SkillGemUnlocked(run) then
        M.ShowWarning('达到第'..GD.cfg.gems.settings.unlockLayer..'层后解锁技能宝石',nil,nil,true)
        return
    end
    local skillId=(run.equip or {})[slot]
    local skill=GD.skillsById[skillId]
    if not skill then return end
    local options=M.SkillGemModalOptions()
    local entries, groups={},{}
    for _,entry in ipairs(run.gemBag or {}) do
        if GD.canInsertSkillGem(run,entry,slot,position,skillId) then
            local gem=GD.gemsById[entry.gemId]
            local level=entry.level or 1
            local key=gem.id..':'..level
            local group=groups[key]
            if not group then
                group={kind='gem',id=key,uid=entry.uid,gem=gem,icon=gem.icon,
                    level=level,quality=GD.qOrder[gem.quality],count=0,locked=entry.locked}
                groups[key]=group
                entries[#entries+1]=group
            elseif group.locked and not entry.locked then
                group.uid,group.locked=entry.uid,entry.locked
            end
            group.count=group.count+1
            if group.count>1 then group.badge='×'..group.count end
        end
    end
    M.EquipmentUI.OpenGemPicker(options,entries,function(entry)
        local gem=entry.gem
        M.EquipmentUI.OpenSocketGemDetail({isItem=true,name=gem.name,quality=gem.quality,icon=gem.icon,
            gemLevel=entry.level,locked=entry.locked,mainText='拥有 '..entry.count,
            descriptionLines={GD.gemEffectText(gem,skill)}},options,'镶嵌',function()
            if GD.session.run~=run then return end
            local ok,reason=GD.ChangeSkillGem(run,slot,position,entry.uid,skillId)
            if not ok then
                M.EquipmentDetail.Close();M.EquipmentUI.CloseGemPicker()
                M.ShowWarning(reason,nil,nil,true)
                M.OpenSkillGemPicker(run,slot,position)
                return
            end
            M.RefreshGemBag();M.RefreshEquip();M.RefreshTasks()
            M.EquipmentDetail.Close();M.EquipmentUI.CloseGemPicker()
            M.ShowTips('已镶嵌'..gem.name,nil,nil,true)
            M.RefreshSkillGemTip(run,slot)
        end)
    end,'暂无可镶嵌的技能宝石','可镶嵌技能宝石')
end

function M.RefreshSkillGemTip(run,slot)
    local bounds=R.equipSlots[slot]:GetAbsoluteLayout()
    local x,y=bounds.x+bounds.w/2,bounds.y+bounds.h/2
    local skillId=run.equip[slot]
    if GD.skillsById[skillId] then M.ShowSkillTip(skillId,x,y,bounds.h,slot)
    else M.ShowEmptyGemSlotTip(slot,x,y) end
end

function M.ShowSlottedSkillGem(run,slot,position,entry,skill)
    if not M.EquipmentUI then return end
    local gem=GD.gemsById[GD.skillGemId(entry)]
    if not gem then return end
    local applicable=GD.gemAppliesToSkill(gem,skill)
    M.EquipmentUI.OpenSocketGemDetail({isItem=true,name=gem.name,quality=gem.quality,icon=gem.icon,
        gemLevel=type(entry)=='table' and (entry.level or 1) or 1,
        locked=type(entry)=='table' and entry.locked or nil,
        descriptionLines={applicable and GD.gemEffectText(gem,skill) or '当前技能下未生效。'}},
        M.SkillGemModalOptions(),'卸下',function()
            if GD.session.run~=run or (run.gemSlots[tostring(slot)] or {})[position]~=entry then return end
            local ok,reason=GD.ChangeSkillGem(run,slot,position)
            if not ok then M.ShowWarning(reason,nil,nil,true);return end
            M.RefreshEquip();M.RefreshGemBag();M.RefreshTasks()
            M.EquipmentDetail.Close()
            M.ShowTips('已卸下'..gem.name,nil,nil,true)
            M.RefreshSkillGemTip(run,slot)
        end)
end
function M.ShowSkillTip(sid, cx, cy, iconHeight, slotIndex, entry, fromTree)
    M.CloseSkillTip()
    local baseSkill = GD.skillsById[sid]
    if not baseSkill or not R.root then return end
    local run = GD.session.run
    local sourceSkill=(M.rt and battle and battle.data and battle.data.skillsById[sid]) or baseSkill
    local sk = M.Evolution.Effective(run, sourceSkill)
    sk = GD.SkillTree.ApplyMechanics(sk, GD.SkillTree.Snapshot(run.skillTree))
    local evolutionLevel = M.Evolution.Unlocked(run) and M.Evolution.Progress(run.skillEvolution, baseSkill).level or 1
    local treeSlots=run.treeEquipSlots --[[@as table<string, boolean>|nil]]
    local isTreeSkill=fromTree or (slotIndex and treeSlots and treeSlots[tostring(slotIndex)])
    local level=isTreeSkill and GD.SkillTree.Level(GD.main.skillTree,sid) or evolutionLevel
    ---@type any
    local q = GD.qById[sk.quality]
    if not q then return end
    local CARD_W = math.min(1000, SW - 24)
    -- 20内边距+3边框各占两侧；再给滚动条留12宽度，避免长句压到滚动条。
    local CONTENT_W = CARD_W - 46 - 12
    local description = M.SkillDetailText.Description(GD,sk,battle and battle:skillDescriptionContext(sk),M.rt~=nil)
    if M.rt and run.mode=='main' and GD.Equipment.enabled then
        description=description..'；上阵技能与适用的已镶嵌技能宝石，按品质与境界提供常驻生命、攻击、防御、命中、闪避和吸血点数。'
        if sk.familyId==4 then
            description=description..'；再次释放玄冰盾时，保留现有盾量与新盾量中的较高值并刷新持续时间。'
        end
    end
    if battle and battle.run == run and battle.skillTreeSnapshot
        and GD.SkillTree.Level(run.skillTree or {levels={}}, sid) > GD.SkillTree.Level(battle.skillTreeSnapshot, sid) then
        description = "技能树本次升级将在下一波生效。；" .. description
    end
    if battle and battle.run == run and evolutionLevel > M.Evolution.Progress(battle.evolutionSnapshot, baseSkill).level then
        description = "本次进化将在下一波生效。；" .. description
    end
    local descBox, lineCount = buildSkillDescFlow(description, CONTENT_W)
    local adviceBox, adviceLines = buildSkillDescFlow(GD.skillGemAdvice(sk), CONTENT_W)
    local triggerBox, triggerLines = buildSkillDescFlow("触发方式：" .. M.SkillDetailText.Trigger(GD,sk,M.rt~=nil), CONTENT_W)
    local lineHeight = math.ceil(Theme.FontSize(22) * 1.4)
    local socketRow = slotIndex and M.EquipmentUI and M.SkillGemSockets(run,slotIndex,sk)
    local socketHint
    if fromTree and not slotIndex then
        socketHint = '上阵技能后可镶嵌'
        for _, equippedId in ipairs(run.equip) do
            if equippedId == sid then socketHint = nil; break end
        end
    end
    local contentHeight = 64 + (triggerLines + lineCount + adviceLines) * lineHeight + 30
        + (socketRow and 106 or (socketHint and 42 or 0))
    local CARD_H = math.min(contentHeight + 46, SH - 24)
    local halfIcon, margin, gap = (iconHeight or 0) / 2, 12, 12
    local x = math.max(margin, math.min(cx - CARD_W / 2, SW - CARD_W - margin))
    local above = cy - halfIcon - gap - CARD_H
    local below = cy + halfIcon + gap
    local y
    if above >= margin then y = above
    elseif below + CARD_H <= SH - margin then y = below
    else y = math.max(margin, math.min(above, SH - CARD_H - margin)) end
    local frame = UI.Panel { position = "absolute", left = x, top = y, width = CARD_W, height = CARD_H,
        backgroundColor = rgba(C.navy, 248), borderRadius = 16, borderWidth = 3, borderColor = q.rgba,
        padding = 20 }
    local scroll = UI.ScrollView { width = CARD_W - 46, height = CARD_H - 46, padding = 0, borderWidth = 0,
        scrollY = true, showScrollbar = contentHeight > CARD_H - 46, flexShrink = 0 }
    local card = UI.Panel { width = CONTENT_W, height = contentHeight, padding = 0, borderWidth = 0, gap = 10, flexShrink = 0 }
    local headRow = UI.Row { gap = 12, alignItems = "center", height = 64, flexShrink = 0 }
    headRow:AddChild(qualityDetailIcon(sk.icon, q, 64, 54))
    headRow:AddChild(UI.Label { text = sk.name --[[@as string]], fontSize = 28, fontColor = q.rgba, fontWeight = "bold" })
    local typeColor = SKILL_ROLE_COLORS[GD.skillGemRole(sk)] or C.white
    local typeTag = UI.Panel { id = "skill_type_tag", height = 36, flexShrink = 0,
        paddingHorizontal = 10, borderRadius = 6, borderWidth = 1, borderColor = typeColor,
        backgroundColor = { 255, 255, 255, 20 }, justifyContent = "center" }
    typeTag:AddChild(UI.Label { text = GD.skillTypeText(sk), fontSize = 20, fontColor = typeColor,
        whiteSpace = "nowrap" })
    headRow:AddChild(typeTag)
    if not isTreeSkill or level>0 then
        headRow:AddChild(UI.Label { id = "skill_level_label", text = "Lv." .. level, fontSize = 20,
            fontColor = q.rgba, whiteSpace = "nowrap", flexShrink = 0 })
    elseif fromTree then
        headRow:AddChild(UI.Label { id='skill_unlock_requirement',text=GD.SkillTree.RequirementText(GD,sid),
            flexGrow=1,flexShrink=1,whiteSpace='normal',maxLines=2,fontSize=19,
            fontColor={255,205,110,255},textAlign='right' })
    end
    if entry then headRow:AddChild(M.MakeBagLockButton("skill", entry)) end
    card:AddChild(headRow)
    card:AddChild(triggerBox)
    -- desc 流式换行：可用宽 = 卡片宽 - 左右 padding(20*2)
    card:AddChild(descBox)
    card:AddChild(adviceBox)
    if socketRow then card:AddChild(socketRow)
    elseif socketHint then card:AddChild(UI.Label{text=socketHint,fontSize=20,fontColor=C.white,height=32}) end
    -- 全屏透明拦截层：点击卡片外任意处关闭（OnClick 冒泡：卡片空 onClick 阻止点穿）
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH, zIndex = 300 }
    overlay.props.onClick = function() M.CloseSkillTip() end
    card.props.onClick = function() end
    frame.props.onClick = function() end
    scroll:AddChild(card); frame:AddChild(scroll); overlay:AddChild(frame)
    activeSkillTip = overlay
    R.root:AddChild(overlay)
end

function M.ShowGemTip(id, cx, cy, iconHeight, entry)
    M.CloseSkillTip()
    local gem = GD.gemsById[id]
    if not gem or not R.root then return end
    ---@type any
    local quality = GD.qById[gem.quality]
    if not quality then return end
    local width = math.min(1000, SW - 24)
    local contentWidth = width - 46 - 12
    local card = UI.Panel { id = "gem_detail_content", width = contentWidth, padding = 0,
        borderWidth = 0, gap = 0, flexShrink = 0 }
    local contentHeight = 0
    local function add(node, height)
        card:AddChild(node); contentHeight = contentHeight + height
    end
    local function space(height) add(UI.Panel { height = height, flexShrink = 0 }, height) end
    local function divider()
        space(12)
        add(UI.Panel { width = contentWidth, height = 1, flexShrink = 0,
            backgroundColor = { 167, 190, 208, 65 } }, 1)
        space(12)
    end
    local function heading(text, color)
        add(UI.Label { text = text, width = contentWidth, height = 32, fontSize = 20,
            fontWeight = "bold", fontColor = color or C.white, whiteSpace = "nowrap", flexShrink = 0 }, 32)
        space(4)
    end
    local function flow(text, color, size, availableWidth)
        local body, lines = buildSkillDescFlow(text, availableWidth or contentWidth, {
            fontColor = color, fontSize = size or 20, breakOnSemicolon = false, segmentPadding = 2,
        })
        return body, lines * math.ceil(Theme.FontSize(size or 20) * 1.4)
    end
    local function paragraph(text, color, size)
        local body, height = flow(text, color, size)
        add(body, height)
    end
    local head = UI.Row { height = 64, gap = 12, alignItems = "center", flexShrink = 0 }
    head:AddChild(qualityDetailIcon(gem.icon, quality, 64, 54))
    head:AddChild(UI.Label { text = gem.name, fontSize = 28, fontColor = quality.rgba })
    if entry then
        head:AddChild(UI.Label { text = "Lv." .. (entry.level or 1), fontSize = 20, fontColor = quality.rgba })
        head:AddChild(M.MakeBagLockButton("gem", entry))
    end
    add(head, 64); space(8)
    paragraph("镶入技能槽后，仅按槽内技能类型对应的规则生效。", { 178, 196, 209, 255 }, 18)
    for _, section in ipairs(GD.gemEffectSections(gem)) do
        divider()
        local color = SKILL_ROLE_COLORS[section.role] or C.white
        paragraph("镶入" .. section.label .. "时：" .. section.text, color)
    end
    divider()
    heading("适用技能 · 按类型分类")
    for _, group in ipairs(GD.gemCompatibleSkillGroups(gem)) do
        local color = SKILL_ROLE_COLORS[group.role] or C.white
        paragraph(group.label .. "：" .. table.concat(group.names, "、"), color, 19)
        space(6)
    end
    local height = math.min(contentHeight + 46, SH - 24)
    local x = math.max(12, math.min(cx - width / 2, SW - width - 12))
    local y = math.max(12, math.min(cy - (iconHeight or 0) / 2 - height - 12, SH - height - 12))
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH, zIndex = 300 }
    local frame = UI.Panel { id = "gem_detail_frame", position = "absolute", left = x, top = y, width = width, height = height,
        backgroundColor = rgba(C.navy, 248), borderRadius = 16, borderWidth = 3, borderColor = quality.rgba,
        padding = 20 }
    local scroll = UI.ScrollView { width = width - 46, height = height - 46, padding = 0, borderWidth = 0,
        scrollY = true, showScrollbar = contentHeight > height - 46, flexShrink = 0 }
    card:SetStyle({ height = contentHeight })
    overlay.props.onClick = function() M.CloseSkillTip() end
    card.props.onClick = function() end
    frame.props.onClick = function() end
    scroll:AddChild(card); frame:AddChild(scroll); overlay:AddChild(frame)
    activeSkillTip = overlay; R.root:AddChild(overlay)
end

function M.MakeBagLockButton(kind, entry)
    local function lockImage()
        return entry.locked and "image/df_ys_21.png" or "image/df_ys_21_2.png"
    end
    local button = UI.Panel { width = 56, height = 56, flexShrink = 0,
        justifyContent = "center", alignItems = "center" }
    local image = UI.Panel { width = 56, height = 33.25, backgroundImage = lockImage(),
        backgroundFit = "fill", pointerEvents = "none" }
    button:AddChild(image)
    button.props.onClick = function()
        if GD.SetBagEntryLocked(GD.session.run, kind, entry.uid, not entry.locked) then
            image:SetStyle({ backgroundImage = lockImage() })
            if kind == "skill" then M.RefreshBag() else M.RefreshGemBag() end
        end
    end
    bindPressFeedback(button)
    return button
end

function M.ShowEmptyGemSlotTip(slotIndex, cx, cy)
    M.CloseSkillTip()
    local run = GD.session.run
    if not run or not R.root then return end
    local width, height = math.min(820, SW - 24), 172
    local x = math.max(12, math.min(cx - width / 2, SW - width - 12))
    local y = math.max(12, math.min(cy - height - 30, SH - height - 12))
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH, zIndex = 300 }
    local card = UI.Panel { position = "absolute", left = x, top = y, width = width, height = height,
        backgroundColor = rgba(C.navy, 248), borderRadius = 16, padding = 16, gap = 8 }
    card:AddChild(UI.Label{text='上阵技能后可镶嵌',fontSize=20,fontColor=C.white,height=28})
    if M.EquipmentUI then card:AddChild(M.SkillGemSockets(run,slotIndex)) end
    overlay.props.onClick = function() M.CloseSkillTip() end
    card.props.onClick = function() end
    overlay:AddChild(card); activeSkillTip = overlay; R.root:AddChild(overlay)
end

function M.CloseSkillTip()
    if activeSkillTip then activeSkillTip:Destroy(); activeSkillTip = nil end
    R.adBuffDetail = nil
end

function M.ShowAdBuffTip(kind, title, image, bounds)
    M.CloseSkillTip()
    if not R.root or not bounds then return end
    local width, margin = math.min(440, SW - 24), 12
    local height = GD.AdBuffRemainingToday(kind) > 0 and 280 or 200
    local x = math.max(margin, math.min(bounds.x + bounds.w / 2, SW - width - margin))
    local below = bounds.y + bounds.h + 12
    local y = below + height <= SH - margin and below or math.max(margin, bounds.y - height - 12)
    local overlay = UI.Panel { id = "ad_buff_detail_overlay", position = "absolute", left = 0, top = 0,
        width = SW, height = SH, zIndex = 300 }
    local card = UI.Panel { id = "ad_buff_detail", position = "absolute", left = x, top = y, width = width, height = height,
        backgroundColor = rgba(C.navy, 248), borderRadius = 16, borderWidth = 3,
        borderColor = {255,196,86,255}, padding = 20, gap = 8 }
    local head = UI.Row { height = 64, gap = 12, alignItems = "center", flexShrink = 0 }
    head:AddChild(UI.Panel { width = 64, height = 64, backgroundImage = image, backgroundFit = "contain", pointerEvents = "none" })
    head:AddChild(UI.Label { text = title .. "增益", fontSize = 28, fontColor = {255,196,86,255}, fontWeight = "bold" })
    card:AddChild(head)
    local effect = (kind == "health" and "气血上限" or title) .. "：150%"
    card:AddChild(UI.Label { id = "ad_buff_detail_effect", text = effect, fontSize = 23, fontColor = C.white })
    local timer = UI.Label { id = "ad_buff_detail_remaining", text = "", fontSize = 23, fontColor = C.white }
    card:AddChild(timer)
    local button = UI.Panel { id = "ad_buff_detail_watch", width = 260, height = 66, alignSelf = "center",
        backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill",
        justifyContent = "center", alignItems = "center" }
    local countLabel = UI.Label { id = "ad_buff_detail_watch_count", text = "", fontSize = 22,
        fontColor = C.ink, fontWeight = "bold", pointerEvents = "none" }
    button:AddChild(countLabel)
    button.props.onClick = function()
        if adInFlight or not R.adBuffDetail or R.adBuffDetail.button ~= button then return end
        if GD.session.mode ~= "main" then M.ShowWarning("请在主线使用增益", nil, nil, true); return end
        if GD.AdBuffRemainingToday(kind) <= 0 then
            M.ShowTips(GD.TXT("ad_limit_reached"), nil, nil, true)
            M.RefreshAdBuffDetail()
            return
        end
        pendingSpeedIndex, pendingAdAction = nil, "buff_" .. kind
        M.CloseSkillTip()
        M.gameShowAd()
    end
    bindPressFeedback(button)
    card:AddChild(button)
    overlay.props.onClick = function() M.CloseSkillTip() end
    card.props.onClick = function() end
    overlay:AddChild(card)
    activeSkillTip = overlay
    R.adBuffDetail = { kind = kind, timer = timer, button = button, countLabel = countLabel, card = card, bounds = bounds }
    R.root:AddChild(overlay)
    M.RefreshAdBuffDetail()
end

function M.RefreshAdBuffDetail()
    local detail = R.adBuffDetail
    if not detail then return end
    local sec = GD.AdBuffSeconds(detail.kind)
    detail.timer:SetText(string.format("剩余时间：%d小时%02d分%02d秒",
        math.floor(sec / 3600), math.floor(sec % 3600 / 60), math.floor(sec % 60)))
    local remaining = GD.AdBuffRemainingToday(detail.kind)
    if detail.lastRemaining ~= remaining then
        detail.lastRemaining = remaining
        local available = remaining > 0
        detail.button:SetVisible(available)
        detail.countLabel:SetText(string.format("观看广告 %d/10", 10 - remaining))
        local height, margin = available and 280 or 200, 12
        local below = detail.bounds.y + detail.bounds.h + 12
        local y = below + height <= SH - margin and below or math.max(margin, detail.bounds.y - height - 12)
        detail.card:SetStyle({height = height, top = y})
    end
end

function M.ShowPetTip(id, effect, level, cx, cy, iconHeight)
    M.CloseSkillTip()
    local def = M.Pets.byId[id]
    if not def or not R.root or not effect then return end
    local width = math.min(1000, SW - 24)
    local contentWidth = width - 70
    local effectText = M.PetUI.Description(id, level, effect):gsub('\n', '')
    local fontSize = 22
    while fontSize > 1 and UI.MeasureTextWidth(effectText, Theme.FontSize(fontSize), Theme.FontFace(nil, 'bold')) + 64 > contentWidth do
        fontSize = fontSize - 1
    end
    local description, lines = buildSkillDescFlow(effectText, contentWidth, {fontSize=fontSize})
    local activeText = M.PetUI.ActiveDescription(id, level)
    local activeDescription, activeLines
    if activeText ~= '' then
        activeDescription, activeLines = buildSkillDescFlow(activeText, contentWidth, {fontSize=22})
    end
    local warning, warningLines = buildSkillDescFlow('本层战斗中更换宠物，效果将在本层结束后生效。',
        contentWidth, {fontColor={255,196,86,255}})
    local lineHeight = math.ceil(Theme.FontSize(fontSize) * 1.4)
    local warningLineHeight = math.ceil(Theme.FontSize(22) * 1.4)
    local height = 46 + 64 + 30 + lines * lineHeight + (activeLines or 0) * warningLineHeight + 1 + warningLines * warningLineHeight + 12
    local x = math.max(12, math.min(cx - width / 2, SW - width - 12))
    local below = cy + iconHeight / 2 + 12
    local y = below + height <= SH - 12 and below or math.max(12, cy - iconHeight / 2 - height - 12)
    local overlay = UI.Panel {position='absolute',left=0,top=0,width=SW,height=SH,zIndex=300}
    overlay.props.onClick = function() M.CloseSkillTip() end
    local frame = UI.Panel {position='absolute',left=x,top=y,width=width,height=height,
        backgroundColor=rgba(C.navy,248),borderRadius=16,borderWidth=3,borderColor={255,196,86,255},padding=20,gap=10}
    frame.props.onClick = function() end
    local head = UI.Row {height=64,gap=12,alignItems='center',flexShrink=0}
    head:AddChild(UI.Panel {width=64,height=64,backgroundImage=def.icon,backgroundFit='contain',flexShrink=0,pointerEvents='none'})
    head:AddChild(UI.Label {text=def.name,fontSize=28,fontColor={255,196,86,255},fontWeight='bold'})
    if level then head:AddChild(UI.Label {text='Lv.'..level,fontSize=20,fontColor={255,196,86,255},whiteSpace='nowrap',flexShrink=0}) end
    frame:AddChild(head)
    frame:AddChild(description)
    if activeDescription then frame:AddChild(activeDescription) end
    frame:AddChild(UI.Panel {width=contentWidth,height=1,backgroundColor={255,196,86,110},flexShrink=0,pointerEvents='none'})
    frame:AddChild(warning)
    overlay:AddChild(frame)
    activeSkillTip=overlay
    R.root:AddChild(overlay)
end

-- 拖拽落点检测：不用库的 FindDropTargetAt——它取 GetAbsoluteLayout（不含 ScrollView 滚动
-- 偏移），背包下滑后落点永远判不中；这里用含滚动偏移的可视化布局做命中。
-- Widget:IsVisible() 只查自身、不查祖先；GetAbsoluteLayoutForHitTest 也不查可见性。
-- 背包改用 VirtualList 后，池化格子被回收时自身仍 visible=true（隐藏的是所属行），
-- 若只看自身就会把屏幕外/已回收的格子误判为落点。这里补上祖先链检查。
local function effectivelyVisible(w)
    local node = w
    while node do
        if node.props and node.props.visible == false then return false end
        node = node.parent
    end
    return true
end

local function pointInWidget(w, x, y)
    if not w or not effectivelyVisible(w) then return false end
    local l = w:GetAbsoluteLayoutForHitTest()
    return l ~= nil and x >= l.x and x <= l.x + l.w and y >= l.y and y <= l.y + l.h
end
-- 背包改用 VirtualList 后，格子是池化复用的：能接落点的格子随滚动/换行变化，
-- 所以不能像以前那样维护一份固定列表，改为遍历当前在用的行容器。
-- 用 slotData ~= nil 过滤空格，与 DragDropContext 的 canDrop 判定保持同一口径
-- （空格在旧实现里也不可放置，因为它是无 slotData 的裸 Panel）。
local function findDropTarget(x, y)
    local list = pageShown == "gem" and R.gemList or R.bagList
    local pool = list and list.pool_
    for _, row in pairs(pool and pool.inUse or {}) do
        for _, cell in ipairs(row.cells_ or {}) do
            if cell.props.slotData and pointInWidget(cell, x, y) then return cell end
        end
    end
    for _, slot in ipairs(R.equipSlots or {}) do
        if pointInWidget(slot, x, y) then
            return slot
        end
    end
    return nil
end

-- 技能树复用技能书上阵规则；已上阵的节点可以在技能槽之间移动。
function M.BindTreeSkillDrag(button, sk)
    local startX, startY, startTime, moved, dragging, pressed
    button.props.finishPickup = function() pressed, dragging = false, false end
    button.props.onPointerDown = function(ev)
        if dragCtx:IsDragging() then return end
        local run = GD.session.run
        local data
        for i, sid in pairs(run.equip or {}) do
            if sid == sk.id then data = {kind='tree_equipped',idx=i,skillId=sk.id,fromTree=true}; break end
        end
        if not data and GD.session.mode=='main' and GD.main
            and GD.SkillTree.Level(GD.main.skillTree,sk.id)>0 then
            data={kind='tree_skill',skillId=sk.id,fromTree=true}
        end
        if not data then
            for _, entry in ipairs(run.bag or {}) do
                if entry.skillId == sk.id then
                    data = {kind='bag',skillId=sk.id,uid=entry.uid,quality=sk.quality,locked=entry.locked==true,fromTree=true}
                    break
                end
            end
        end
        if not data then return end
        startX, startY, startTime = ev.x, ev.y, ev.timestamp
        moved, dragging, pressed = false, true, true
        dragPointerId, dragIsMouse = ev.pointerId, ev.pointerType == 'mouse'
        if dragIsMouse then bagPressOnCell = true else synthPickup = true end
        dragCtx:StartDrag(data,button,sk.name,ev.x,ev.y)
        dragCtx.dragIconLabel_:SetText('')
        dragCtx.dragIcon_:SetStyle {width=96,height=96,scale=1,backgroundColor={0,0,0,0},
            borderRadius=8,borderWidth=SLOT_BORDER,borderColor=GD.qById[sk.quality].rgba,
            backgroundImage=sk.icon,backgroundFit='fill'}
        animateDragScale(dragCtx.dragIcon_,1.3)
        moveDragGhost(ev.x,ev.y,96,true)
    end
    button.props.onPointerMove = function(ev)
        if not pressed then return end
        if (ev.x-startX)^2+(ev.y-startY)^2>225 then moved=true end
        if dragging then moveDragGhost(ev.x,ev.y,96) end
    end
    button.props.onPointerUp = function(ev)
        if not pressed then return end
        if (ev.x-startX)^2+(ev.y-startY)^2>225 then moved=true end
        local tapped=not moved and startTime and ev.timestamp-startTime<1000
        pressed, bagPressOnCell, synthPickup = false, false, false
        if dragging then
            dragging=false
            moveDragGhost(ev.x,ev.y,96)
            dragCtx:EndDrag(moved and findDropTarget(ev.x,ev.y) or nil)
        end
        if tapped then
            local l=button:GetAbsoluteLayoutForHitTest()
            if l then M.ShowSkillTip(sk.id,l.x+l.w/2,l.y+l.h/2,l.h,nil,nil,true) end
        end
    end
    button.props.onPointerCancel = function()
        if not pressed then return end
        pressed, bagPressOnCell, synthPickup = false, false, false
        if dragging then dragging=false; dragCtx:EndDrag(nil) end
    end
end

--- 背包格：按下立即拾取，移动后拖拽；未移动且短于 1000ms 松手显示详情。
--- 修复两个拖拽失效 bug：
--- ① 落点检测：库 FindDropTargetAt 用 GetAbsoluteLayout（不含 ScrollView 滚动偏移），
---    背包下滑后落点永远判不中 → EndDrag(nil) 静默失败。改用 findDropTarget（含滚动偏移）。
--- ② 非空格按下后阻止 ScrollView 抢占手势，空白区域仍可滚动。
--- 建一个空背包格（不含数据）。VirtualList 池化复用它，数据由 bindBagCell 按索引刷入。
createBagCell = function(isGem)
    -- 视觉结构由编辑器文档提供，数据、拖拽和点击仍由下方 Lua 绑定。
    local instance, loadError = UI.LoadJSON("ui/bag-cell.ui.json")
    assert(instance, "加载背包格 UI 失败: " .. tostring(loadError))
    local cell = assert(instance:GetRoot(), "背包格 UI 缺少根节点")
    local frame = assert(instance:Find("quality_frame"), "背包格 UI 缺少 quality_frame")
    local ic = assert(instance:Find("skill_icon"), "背包格 UI 缺少 skill_icon")
    cell.atlasFrame_,cell.atlasIcon_=frame,ic
    local lockMark = UI.Panel { position = "absolute", left = 0, top = 0, width = 40, height = 23.75,
        zIndex = 10, backgroundImage = "image/df_ys_21.png", backgroundFit = "fill", pointerEvents = "none" }
    cell:AddChild(lockMark)
    cell.props.lockMark = lockMark
    cell.props.iconWidget = ic   -- 起拖时隐藏，拖拽结束恢复
    dragCtx:RegisterDropTarget(cell)

    -- 幻影使用原尺寸，缩放由按下和拖放动画控制。
    local GHOST = BAG_ICON
    local function moveGhost(x, y, begin)
        moveDragGhost(x, y, GHOST, begin)
    end
    -- 当前绑定的数据索引（池化复用会变），所有取数都走它，避免闭包抓到旧 entry
    local cellIndex

    local function currentSkill()
        local entries = isGem and gemEntries or bagEntries
        local e = cellIndex and entries[cellIndex]
        return e and (isGem and GD.gemsById[e.gemId] or GD.skillsById[e.skillId]) or nil
    end

    local function showGhost(initialScale)
        local sk = currentSkill()
        if not sk then return end
        dragCtx.dragIconLabel_:SetText("")   -- 库默认会把传入文字画进幻影，清空
        dragCtx.dragIcon_:SetStyle({
            width = GHOST, height = GHOST, scale = initialScale,
            backgroundColor = { 0, 0, 0, 0 }, borderRadius = 8,
            borderWidth = isGem and 0 or SLOT_BORDER, borderColor = GD.qById[sk.quality].rgba,
            backgroundImage = sk.icon, backgroundFit = "fill",
        })
        animateDragScale(dragCtx.dragIcon_, 1.3)
    end

    local startX, startY, startTime, moved, dragging, pressed
    cell.props.finishPickup = function()
        pressed, dragging = false, false
    end

    local function beginPickup(gx, gy, isMouse)
        if dragging then return end
        local sk = currentSkill()
        if not sk then return end
        dragging = true
        dragIsMouse = isMouse   -- 供 M.Update 兜底：触摸拖拽时鼠标键恒不按下，不能误取消
        if not isMouse then synthPickup = true end   -- 触摸拾取态：ScrollView 吸收 pan（见 buildSkillPage）
        local initialScale = (ic.renderProps_ and ic.renderProps_.scale) or ic.props.scale or 1
        ic:StopAnimation(); ic:SetStyle({ scale = 1 }); ic:SetVisible(false)
        lockMark:SetVisible(false)
        local e = isGem and gemEntries[cellIndex] or bagEntries[cellIndex]
        local data = isGem and {kind = "gem", gemId = sk.id, uid = e.uid, quality = sk.quality, locked = e.locked == true}
            or {kind = "bag", skillId = sk.id, uid = e.uid, quality = sk.quality, locked = e.locked == true}
        dragCtx:StartDrag(data, cell, sk.name, gx, gy)
        showGhost(initialScale); moveGhost(gx, gy, true)
    end

    cell.props.onPointerDown = function(ev, w)
        if dragCtx:IsDragging() then return end
        startX = ev.x; startY = ev.y; startTime = ev.timestamp
        moved = false; dragging = false; pressed = true
        dragPointerId = ev.pointerId
        if ev.pointerType == "mouse" then bagPressOnCell = currentSkill() ~= nil end
        beginPickup(ev.x, ev.y, ev.pointerType == "mouse")
    end
    cell.props.onPointerMove = function(ev, w)
        if not pressed then return end   -- 仅按住时才可能起拖，避免鼠标滑过误触发拖拽幻影
        if startX and ((ev.x - startX) ^ 2 + (ev.y - startY) ^ 2) > 225 then moved = true end
        if dragging then moveGhost(ev.x, ev.y) end
    end
    cell.props.onPointerUp = function(ev, w)
        if not pressed then return end
        if startX and ((ev.x - startX) ^ 2 + (ev.y - startY) ^ 2) > 225 then moved = true end
        -- EndDrag 合成后会刷新、复用格子，并把 moved 重置；先保存这次抬手是否为点击。
        local tapped = not moved and startTime and ev.timestamp - startTime < 1000
        pressed = false
        bagPressOnCell = false
        if dragging then
            dragging = false; synthPickup = false
            moveGhost(ev.x, ev.y)
            dragCtx:EndDrag(moved and findDropTarget(ev.x, ev.y) or nil)
        end
        if tapped then
            local sk = currentSkill()
            if sk then
                local l = cell:GetAbsoluteLayoutForHitTest()
                if l then
                    local entry = isGem and gemEntries[cellIndex] or bagEntries[cellIndex]
                    if isGem then M.ShowGemTip(sk.id, l.x + l.w / 2, l.y + l.h / 2, l.h, entry)
                    else M.ShowSkillTip(sk.id, l.x + l.w / 2, l.y + l.h / 2, l.h, nil, entry) end
                end
            end
        end
    end
    cell.props.onPointerCancel = function(ev, w)
        if not pressed then return end
        pressed = false; synthPickup = false; bagPressOnCell = false
        if dragging then dragging = false; dragCtx:EndDrag(nil) else animateDragScale(ic, 1) end
    end

    --- 把第 index 个背包数据刷进这个格子（含空槽）。池化复用时重置全部瞬时状态。
    ---@param index integer|nil
    local function bindBagCell(index)
        -- 战斗掉落会刷新池化格子；先结束源格拖拽，再重置 pressed/dragging。
        -- 否则下一次 pointerUp 会提前返回，留下全局拖拽幻影。
        if dragCtx:IsDragging() and dragCtx:GetSourceSlot() == cell then cancelActiveDrag() end
        cellIndex = index
        if isGem then cell:SetVisible(index ~= nil) end
        -- 复用前清掉上一轮遗留的拖拽态，否则池化格子会带着旧图/旧描边回来
        pressed, dragging, moved = false, false, false
        synthPickup = false
        ic:StopAnimation(); ic:SetStyle({ scale = 1 })
        ic:SetVisible(true)

        local entries = isGem and gemEntries or bagEntries
        local e = index and entries[index]
        local sk = e and (isGem and GD.gemsById[e.gemId] or GD.skillsById[e.skillId])
        lockMark:SetVisible(sk ~= nil and e.locked == true)
        if sk then
            local q = GD.qById[sk.quality]
            frame:SetStyle({ backgroundImage = q.frame })
            ic:SetStyle({ backgroundImage = sk.icon })
            cell.props.slotData = isGem and {kind = "gem", gemId = sk.id, uid = e.uid, quality = sk.quality, locked = e.locked == true}
                or {kind = "bag", skillId = sk.id, uid = e.uid, quality = sk.quality, locked = e.locked == true}
        else
            -- 空槽统一回到凡品框；slotData 置空 → 既不作拖拽源也不接落点
            frame:SetStyle({ backgroundImage = GD.qById["q1"].frame })
            ic:SetStyle({ backgroundImage = "" })
            cell.props.slotData = nil
        end
    end

    cell.bind_ = bindBagCell
    return cell
end

-- ============================================================================
-- 战斗场景实体
-- ============================================================================
-- 按层数、波次和槽位轮换各分类的素材；Boss 按层数轮换。
local function pickSpineSrc(tier, slot, wave, layer)
    local sp = GD.cfg.monsters.spine
    layer = math.max(1, math.floor(tonumber(layer) or 1))
    wave = math.max(1, math.floor(tonumber(wave) or 1))
    if tier == "boss" then
        local bosses = sp.bossPool
        if bosses and #bosses > 0 then return bosses[((layer - 1) % #bosses) + 1] end
        return sp.boss
    end
    ---@type any[]
    local list = (tier == "elite" or tier == "strong") and sp.elite or sp.normal
    local offset = tier == "normal" and (layer + wave - 2) or ((layer - 1) * 3 + wave - 1)
    local idx = ((offset + slot - 1) % #list) + 1
    return list[idx]
end

-- ============================================================================
-- Spine 资源可用性：引擎仅支持 spine 3.8/4.x 二进制骨架。
-- Spine 资源启用判定：enabled=true 全量启用（当前素材均为引擎支持的 4.x）。
-- 可选 sp.ready 白名单：若某些资源仍是引擎不支持的旧版本，列一个白名单即可
-- 只渲染白名单内的骨骼（避免旧版解析崩溃）。默认无白名单 = 全启用。
-- ============================================================================
local function spineUsable(path)
    local sp = GD.cfg.monsters.spine
    if sp.enabled ~= true then return false end
    if not sp.ready or #sp.ready == 0 then return true end
    for _, p in ipairs(sp.ready) do if p == path then return true end end
    return false
end

-- 骨骼身体部件在命名皮肤里（default 皮肤只有阴影/轮廓 → 什么都不画）：
-- 自动应用第一个非 default 皮肤（皮肤名不固定：skin_2/skin_3/skin_id_xxx…）。
-- 标准流程：SetSkin → 重播动画，确保新皮肤附件生效。
local function applySpineSkin(spine, animName)
    pcall(function()
        local names = spine:GetSkinNames() or {}
        for _, n in ipairs(names) do
            if n ~= "default" then
                spine:SetSkin(n)
                if animName then spine:SetAnimation(animName, true) end
                break
            end
        end
    end)
end

-- 双色骨骼是原资源的派生版本，布局仍按原资源的包围盒读取。
M.whiteSpineSources = require("spine_white_sources")

-- 空容器与骨骼不需要重复计算背景形状；动态添加装饰时仍走完整路径。
local function renderBattleBackground(widget, nvg)
    local p, rp = widget.props, widget.renderProps_
    if p.backgroundColor or rp.backgroundColor or p.backgroundGradient or p.backgroundImage
        or p.boxShadow or (rp.shadowBlur or p.shadowBlur or 0) > 0
        or (p.backdropBlur or 0) > 0 or (rp.borderWidth or p.borderWidth or 0) > 0
        or (p.borderTopWidth or 0) > 0 or (p.borderBottomWidth or 0) > 0
        or (p.borderLeftWidth or 0) > 0 or (p.borderRightWidth or 0) > 0 then
        widget:RenderFullBackground(nvg)
    end
end

-- 新骨骼可能在 UI.Update 之后创建；首次绘制前先应用布局变换和动画姿势，
-- 避免 Spine 以未更新的世界坐标及原始尺寸闪出一帧。
local function guardSpineUntilSized(spine)
    local render = spine.Render
    local boundsBySource = require("spine_bounds")
    function spine:Render(nvg)
        local bounds = boundsBySource[self._boundsSrc or self.props.src]
        if not bounds then return render(self, nvg) end
        local inst = self.spineInstance_
        if not inst or not inst:IsLoaded() then return end
        local width, height = bounds.w, bounds.h
        local l = self:GetAbsoluteLayout()
        if not l or l.w <= 0 or l.h <= 0 then return end
        local scale = math.min(l.w / width, l.h / height)
        local dataX, dataY = bounds.x, bounds.y
        local flipX = self.props.flipX == true
        local cx = l.x + (l.w - width * scale) * 0.5
        local cy = l.y + (l.h - height * scale) * 0.5
        local hitX, hitY, recoil = M.RealtimeHitFeedback.Sample(self._realtimeHit, self == R.heroSpine and -1 or 1)
        local anchorX, anchorY = l.x + l.w * 0.5, l.y + l.h
        local x = cx + (flipX and (width + dataX) or -dataX) * scale
        local y = cy + (height + dataY) * scale
        inst:SetScale((flipX and -scale or scale) * hitX, -scale * hitY)
        inst:SetPosition(anchorX + (x - anchorX) * hitX + recoil,
            anchorY + (y - anchorY) * hitY)
        if not self._boundsPoseReady then inst:Update(0); self._boundsPoseReady = true end
        renderBattleBackground(self,nvg)
        nvgSpineRender(nvg, inst)
    end
    M.PrepareSpineFeedback(spine)
end

-- 战斗外的首领预览与战斗实体共用骨架包围盒、朝向与皮肤。
function M.CreateCombatPreview(tier,slot,wave,layer,override)
    local sp=GD.cfg.monsters.spine
    local hero=tier=="player"
    local src=override or (hero and sp.player or pickSpineSrc(tier,slot,wave,layer))
    local idle=(hero and sp.animPlayer or sp.animMonster).idle
    local model=UI.Spine{src=src,animation=idle,loop=true,objectFit="contain",
        flipX=not hero,pma=false,pointerEvents="none"}
    guardSpineUntilSized(model)
    if not hero then applySpineSkin(model,idle) end
    return model,src
end

function M.SyncFlyingMount(state,shieldCx,shieldFeetY,visualDt)
    local tune = M.heroSwordTune or require('flying_sword_debug').Reset({})
    local swordLeft = shieldCx - 62.5*tune.scale + tune.x*0.5
    local swordTop = shieldFeetY - 33*tune.scale + tune.y*0.5
    if state.heroSwordLeft ~= swordLeft or state.heroSwordTop ~= swordTop or state.heroSwordScale ~= tune.scale then
        local heroSword = state.heroSword --[[@as any]]
        heroSword:SetStyle({left = swordLeft, top = swordTop, width = 125*tune.scale, height = 45*tune.scale})
        state.heroSwordLeft, state.heroSwordTop, state.heroSwordScale = swordLeft, swordTop, tune.scale
    end
    state.heroSwordTime = (state.heroSwordTime or 0) + visualDt
    local swordFrame = 1 + math.floor(state.heroSwordTime * 10) % 8
    if swordFrame ~= state.heroSwordFrame then
        state.heroSword:GotoAndStop(string.format("sword_%02d", swordFrame))
        state.heroSwordFrame = swordFrame
    end
end

function M.CreateBossPreview(layer)
    return M.CreateCombatPreview("boss",1,1,layer)
end

-- 大小统一：contain 按包围盒适配，各资源包围盒差异巨大（Berton 3074x1729 vs
-- 怪物 ~900x700），导致同样框内身体大小不一。这里强制"渲染高度 = targetH"：
-- 控件框按数据宽高比放大到高度=targetH，包围盒水平中心对齐 cx、底部对齐 bottom；
-- offX 修正身体中心相对包围盒中心的水平偏移（武器/动作余量不对称时用）。
-- 返回框宽，供需要每帧重定位的调用方使用。须在 Load 完成后调用。
local function fitSpineSize(spine, targetH, cx, bottom, offX)
    local boxW = targetH
    pcall(function()
        local inst = spine.spineInstance_
        if not inst or not inst:IsLoaded() then return end
        local bounds = require("spine_bounds")[spine._boundsSrc or spine.props.src]
        local dw, dh = bounds and bounds.w or inst:GetDataWidth(), bounds and bounds.h or inst:GetDataHeight()
        if not dw or dw <= 0 or not dh or dh <= 0 then return end
        boxW = math.floor(dw * targetH / dh)
        spine:SetStyle({ width = boxW, height = targetH,
            left = cx - boxW / 2 + (offX or 0), top = bottom - targetH })
    end)
    return boxW
end

-- 阵营朝向（硬编码约定，按实测效果）：我方单位 flipX=false（与主角一致，面向右侧敌人）；
-- 敌方单位 flipX=true（翻向左侧，与我方对峙）。新增单位自动适用。
local HERO_FLIP = false
local MONSTER_FLIP = true

-- 提前分帧创建下一波的骨骼，避免 24 个 Spine 在刷波同一帧集中加载。
-- 只缓存未挂入场景的控件；波次或战斗切换时销毁未使用的实例。
function M.ClearMonsterWarmup()
    local warm = R.monsterWarmup
    if warm then
        for _, list in pairs(warm.ready) do
            for _, spine in ipairs(list) do spine:Destroy() end
        end
    end
    R.monsterWarmup = nil
end

function M.WarmNextMonsters()
    if not M.rt or not battle or not R.scene or not battle.run or battle.run.mode ~= 'main' then
        if R.monsterWarmup then M.ClearMonsterWarmup() end
        return
    end
    local nextWave = (battle.wave or 0) + 1
    local def = battle:waveDef(nextWave)
    if not def then
        if R.monsterWarmup then M.ClearMonsterWarmup() end
        return
    end
    local warm = R.monsterWarmup
    if not warm or warm.battle ~= battle or warm.layer ~= battle.layer or warm.wave ~= nextWave then
        M.ClearMonsterWarmup()
        warm = {battle=battle, layer=battle.layer, wave=nextWave, ready={}, pending={}, index=1}
        R.monsterWarmup = warm
        local original = 0
        for _, group in ipairs(def.mons or {}) do
            original = original + group.count
        end
        local target = battle.heroGear and battle.heroGear.plan.bossRoom and original
            or battle.data.WaveTargetCount and battle.data.WaveTargetCount(battle.layer) or original
        local total = original == 0 and 0 or (def.type == 'normal' and target or math.max(original,target))
        for slot = 1, total do
            local tier = slot <= original and def.type or 'normal'
            local src = pickSpineSrc(tier, slot, nextWave, battle.layer)
            if spineUsable(src) then warm.pending[#warm.pending+1] = src end
        end
    end
    local src = warm.pending[warm.index]
    if not src then return end
    warm.index = warm.index + 1
    local spine = UI.Spine {
        src=M.whiteSpineSources[src] or src, animation=GD.cfg.monsters.spine.animMonster.idle, loop=true,
        objectFit='contain', flipX=MONSTER_FLIP, pma=false, position='absolute',
        left=0, top=0, width=1, height=1, pointerEvents='none', speed=GameSpeed,
    }
    spine._boundsSrc = src
    guardSpineUntilSized(spine)
    applySpineSkin(spine, GD.cfg.monsters.spine.animMonster.idle)
    local list = warm.ready[src] or {}
    warm.ready[src] = list
    list[#list+1] = spine
end

function M.TakeWarmMonster(src)
    local warm = R.monsterWarmup
    if not warm or warm.battle ~= battle or warm.layer ~= battle.layer or warm.wave ~= battle.wave then return nil end
    local list = warm.ready[src]
    return list and table.remove(list) or nil
end

function M.makeMonsterWidget(m)
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    local lay = M.monsterLayout(m.slot, m.__arenaPlayer and 6 or #battle.monsters, m.tier)
]====]
    local lay = M.monsterLayout(m.slot, #battle.monsters, m.tier)
    m._lay = lay
    local w = UI.Panel { position = "absolute", left = lay.x, top = lay.y, width = lay.w, height = lay.h, pointerEvents = "none" }
    w.Render = renderBattleBackground
    -- 怪物本体：Spine 骨骼动画（idle/attack/get_hurt/die）；版本不支持则回退静态图
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    local src = m.__arenaPlayer and GD.cfg.monsters.spine.player or pickSpineSrc(m.tier, m.slot)
]====]
    local src = m.activitySpine or pickSpineSrc(m.tier, m.slot, battle.wave, battle.layer)
    local visualH = lay.h
    if spineUsable(src) then
        local spine = M.TakeWarmMonster(src)
        if spine then
            spine:SetStyle({left=0, top=0, width=lay.w, height=lay.h})
            spine:SetSpeed(GameSpeed)
        else
        spine = UI.Spine {
            src = M.whiteSpineSources[src] or src, animation = GD.cfg.monsters.spine.animMonster.idle, loop = true,
            objectFit = "contain", flipX = MONSTER_FLIP, pma = false,
            position = "absolute", left = 0, top = 0, width = lay.w, height = lay.h,
            pointerEvents = "none",
            speed = GameSpeed,   -- 按当前战斗档位初始化动画播放速度
        }
        spine._boundsSrc = src
        guardSpineUntilSized(spine)
        applySpineSkin(spine, GD.cfg.monsters.spine.animMonster.idle)
        end
        -- 包围盒高度归一到档位尺寸，消除各资源包围盒差异；
        -- bodyFracs 标定值修正身体中心相对包围盒的水平偏移，使模型与血条居中对齐
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        local targetH = m.__arenaPlayer and GD.cfg.monsters.spine.playerSize or lay.h
        local boxW = fitSpineSize(spine, targetH, lay.w / 2, lay.h)
        local bf = m.__arenaPlayer and (1 - GD.cfg.monsters.spine.playerBodyFrac)
            or (GD.cfg.monsters.spine.bodyFracs and GD.cfg.monsters.spine.bodyFracs[src])
]====]
        local sizeScale = (GD.cfg.monsters.spine.sizeScales or {})[src] or 1
        visualH = lay.h * sizeScale * 0.5
        local boxW = fitSpineSize(spine, visualH, lay.w / 2, lay.h)
        local bounds = require("spine_bounds")[src]
        local bf = bounds and (MONSTER_FLIP and (1 - bounds.rootFrac) or bounds.rootFrac)
            or (GD.cfg.monsters.spine.bodyFracs and GD.cfg.monsters.spine.bodyFracs[src])
        if bf then spine:SetStyle({ left = lay.w / 2 - boxW * bf }) end
        w:AddChild(spine)
        m._spine = spine
    else
        visualH = lay.h * 0.5
    end
    -- 底框：一张源图按左右端固定、中段横向伸缩，并共享同宽度的渲染结果；
    -- 填充条纯色胶囊圆角（绝对定位锁左端，掉血从右端消耗，不走图像九宫）；
    -- boss 等高个子怪 y 钳在 8，血条随 y 内收，避免越过场景顶边被 overflow=hidden 裁切
    local hpWidth = m.tier == 'boss' and lay.w * 0.5 or lay.w
    local hpOffsetX = (lay.w - hpWidth) * 0.5
    local hpInnerW = hpWidth - 16
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    local hpBarTop = m.__arenaPlayer and (GEO.heroY + M.HERO_HP_Y_OFFSET - lay.y)
        or -math.min(14, math.max(0, lay.y - 2))
    m._hpBarTop = hpBarTop
]====]
    m._visualH = visualH
    local hpBarTop = math.max(2 - lay.y,
        -math.min(14, math.max(0, lay.y - 2)) - (visualH - lay.h))
    m._hpBarTop = hpBarTop
    m._hpDisplayWidth, m._hpOffsetX = hpWidth, hpOffsetX
    m._renderHpLeft, m._renderHpTop = lay.x + hpOffsetX, lay.y + hpBarTop
    local hpTrack = UI.Panel { position = "absolute", left = hpOffsetX, top = hpBarTop, width = hpWidth, height = 26,
        backgroundImage = A.ui_hpbar_160, backgroundFit = "fill" }
    M.HpFrame.Attach(hpTrack,hpWidth)
    local hpFill = UI.Panel { position = "absolute", left = 8, top = 3, width = hpInnerW, height = 20,
        backgroundColor = { 244, 28, 18, 255 }, borderRadius = 10 }
    hpTrack:AddChild(hpFill); w:AddChild(hpTrack)
    m._bodyFit={height=visualH,width=m._spine and m._spine.props.width,
        left=m._spine and m._spine.props.left,scale=1,hpTrack=hpTrack,hpTop=hpBarTop}
    if m.tier == 'normal' then hpTrack:SetVisible(false) end
    w.props.hpFill = hpFill; w.props.hpW = hpInnerW
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    if m.__arenaPlayer then
        local label = UI.Label { text = "我的镜像", position = "absolute", left = -25,
            top = lay.h + 3, width = lay.w + 50, height = 36, textAlign = "center",
            fontSize = 28, fontColor = C.white, textStroke = {width = 3, color = {0, 0, 0, 255}},
            fontWeight = "bold", pointerEvents = "none" }
        w:AddChild(label)
        m._nameLabel = label
    end
]====]
    m._w = w
    return w
end

rebuildMonsters = function()
    if not R.scene or not battle then return end
    M.SkillEffects.Reset(R.skillEffects)
    if R.monWidgets then for _, w in ipairs(R.monWidgets) do w:Destroy() end end
    M.ShieldEffect.RemoveWhere(R.shieldEffect, function(entity) return entity.__isMonster end)   -- 旧怪的护盾特效随怪一起清掉
    R.monWidgets = {}
    for _, m in ipairs(battle.monsters or {}) do
        table.insert(R.monWidgets, M.makeMonsterWidget(m))
        R.scene:AddChild(m._w)
    end
end

function M.SpawnFloat(x, y, text, color, big, followPlayer, playerOffsetY, stationary)
    if not R.scene then return end
    if followPlayer then
        x = (R.heroHpLeft or HERO_X) + 30
        y = (R.heroHpTop or ((GEO.heroY or 0) + M.HERO_HP_Y_OFFSET)) + (playerOffsetY or -76)
    end
    local l = UI.Label { position = "absolute", left = x, top = y, text = text, fontSize = big and 42 or 30,
        fontColor = color or { 255, 80, 80, 255 }, fontWeight = "bold", pointerEvents = "none",
        textStroke = { width = 3, color = "#000000" } }
    R.scene:AddChild(l)
    R.floaters = R.floaters or {}
    R.floaters[#R.floaters + 1] = {
        widget = l, x = x, y = y, elapsed = 0, duration = 0.9,
        followPlayer = followPlayer == true and not stationary,
        stationary = stationary == true,
        playerOffsetX = followPlayer and 30 or nil,
        playerOffsetY = followPlayer and (playerOffsetY or -76) or nil,
    }
end

function M.ShowSkillShout(text, color)
    if not R.scene then return end
    if not R.skillShout then
        local widget = UI.Label { position = "absolute", left = 60, top = 60,
            width = SW - 120, height = 68, textAlign = "center", maxLines = 1,
            fontSize = 42, fontWeight = "bold", pointerEvents = "none", zIndex = 115,
            textStroke = {width = 3, color = "#17131B"} }
        R.scene:AddChild(widget)
        R.skillShout = {widget = widget}
    end
    R.skillShout.widget:SetText(text)
    R.skillShout.widget:SetStyle({fontColor = color, opacity = 1})
    R.skillShout.elapsed = 0
end

-- 战斗数字保留真实秒阅读时间，其余反馈继续跟随 Battle / Spine 倍速。
local function updateCombatFeedback(dt)
    local scaledDt = math.max(0, dt) * GameSpeed
    M.CombatFloaters.Update(R.combatFloaters, dt)
    if R.skillShout then
        local shout = R.skillShout
        shout.elapsed = shout.elapsed + math.max(0, dt)
        if shout.elapsed >= 1 then
            shout.widget:Destroy()
            R.skillShout = nil
        else
            shout.widget:SetStyle({opacity = 1 - math.max(0, (shout.elapsed - 0.75) / 0.25)})
        end
    end
    if R.floaters then
        for i = #R.floaters, 1, -1 do
            local f = R.floaters[i]
            f.elapsed = f.elapsed + scaledDt
            local t = math.min(1, f.elapsed / f.duration)
            local eased = 1 - (1 - t) * (1 - t)
            if t >= 1 then
                f.widget:Destroy()
                table.remove(R.floaters, i)
            else
                local left, top = f.x, f.y
                if f.followPlayer then
                    left = (R.heroHpLeft or HERO_X) + f.playerOffsetX
                    top = (R.heroHpTop or ((GEO.heroY or 0) + M.HERO_HP_Y_OFFSET)) + f.playerOffsetY
                end
                f.widget:SetStyle({ left = left, top = top - (f.stationary and 0 or 120 * eased), opacity = 1 - t })
            end
        end
    end
end

-- 装备比较及首领窗口只暂停战斗逻辑，已经触发的死亡表现仍须收尾。
function M.UpdateMonsterDeaths(dt)
    local scaledDt = math.max(0, dt) * GameSpeed
    for _, m in ipairs(battle and battle.monsters or {}) do
        local d = m._deathVisual
        if d and m._w then
            -- 致命一击停顿时，死亡动画和淡出计时一起等待。
            local deathDt = R.hitStops and R.hitStops[m._spine] and 0 or scaledDt
            d.elapsed = d.elapsed + deathDt
            local t = math.min(1, d.elapsed / d.duration)
            if t >= 1 then
                m._w:SetVisible(false)
                m._deathVisual = nil
            else
                local opacity = t <= d.hold and 1 or (1 - (t - d.hold) / (1 - d.hold))
                m._w:SetStyle({ opacity = opacity })
            end
        end
    end
end

function M.SpawnCombatFloat(target, amount, kind)
    if not R.scene then return end
    local player = target and target.__isPlayer
    local lay = target and target._lay
    if not player and not lay then return end
    -- 所有数字在命中/获得效果时取当前血条坐标；不再混用怪物初始站位。
    -- 数字生成后保留命中位置，不随角色回位移动。
    local hpLeft = player and (R.heroHpLeft or HERO_X) or (target._renderHpLeft or lay.x)
    local hpTop = player and (R.heroHpTop or (GEO.heroY + M.HERO_HP_Y_OFFSET))
        or (target._renderHpTop or (lay.y - math.min(14, math.max(0, lay.y - 2))))
    local x = hpLeft + (player and M.HERO_HP_WIDTH or (target._hpDisplayWidth or lay.w)) / 2
    local y = hpTop + 56
    local text = kind == "shield" and GD.TXT("float_shield", GD.fmtNum(amount))
        or ((kind == "heal" and "+" or "-") .. GD.fmtNum(amount))
    R.combatFloaters = R.combatFloaters or M.CombatFloaters.New()
    M.CombatFloaters.Spawn(R.combatFloaters, UI, R.scene, player and battle.player or target,
        x, y, text, kind, SW, GEO.sceneH)
end

-- 战斗图片字保留1秒真实阅读时间，同一角色的相同提示重复触发时续时。
local function showCombatIcon(unit, assetKey, action, dodge)
    if not R.scene or not unit or not A[assetKey] then return end
    R.combatIcons = R.combatIcons or {}
    for _, entry in ipairs(R.combatIcons) do
        if entry.unit == unit and entry.assetKey == assetKey then
            entry.time, entry.action, entry.dodge = 0, action, dodge
            entry.widget:SetStyle({opacity = 1})
            return
        end
    end
    local widget = UI.Panel {
        position = "absolute", left = 0, top = 0, width = 113, height = 62, zIndex = 100,
        backgroundImage = A[assetKey], backgroundFit = "contain", backgroundImageOpacity = 1, pointerEvents = "none",
    }
    R.scene:AddChild(widget)
    table.insert(R.combatIcons, { unit = unit, assetKey = assetKey, widget = widget,
        time = 0, action = action, dodge = dodge })
end

local function clearCombatIconsForAction(action)
    if not action or not R.combatIcons then return end
    for i = #R.combatIcons, 1, -1 do
        local entry = R.combatIcons[i] --[[@as table<string, any>]]
        if entry.action == action then
            -- 动作结束不缩短阅读时间，只解除动作关联。
            entry.action = nil
        end
    end
end

function M.UpdateCombatIcons(dt)
    if not R.combatIcons then return end
    for i = #R.combatIcons, 1, -1 do
        local entry = R.combatIcons[i] --[[@as table<string, any>]]
        entry.time = entry.time + math.max(0, dt)
        if entry.time >= 1 or (entry.unit.__isMonster and not entry.unit.alive) then
            entry.widget:Destroy()
            table.remove(R.combatIcons, i)
        end
    end
    local counts, indices = {}, {}
    for _, entry in ipairs(R.combatIcons) do counts[entry.unit] = (counts[entry.unit] or 0) + 1 end
    for i = #R.combatIcons, 1, -1 do
        local entry = R.combatIcons[i] --[[@as table<string, any>]]
        local unit = entry.unit
        local hpLeft, hpTop, hpWidth
        if unit.__isPlayer then
            hpLeft, hpTop, hpWidth = R.heroHpLeft or HERO_X,
                R.heroHpTop or (GEO.heroY + M.HERO_HP_Y_OFFSET), M.HERO_HP_WIDTH
        else
            hpLeft, hpTop, hpWidth = unit._renderHpLeft, unit._renderHpTop, unit._hpDisplayWidth or (unit._lay and unit._lay.w)
        end
        if not hpLeft or not hpTop or not hpWidth then
            entry.widget:Destroy()
            table.remove(R.combatIcons, i)
        else
            local index = indices[unit] or 0
            indices[unit] = index + 1
            -- 暴击、连击、闪避可以同时显示，横向排开，避免延长时长后互相覆盖。
            local width = counts[unit] * 121 - 8
            local left = math.max(8, math.min(SW - width - 8, hpLeft + (hpWidth - width) / 2))
            entry.widget:SetStyle({left = left + index * 121, top = hpTop - 60,
                opacity = 1 - math.max(0, (entry.time - 0.8) / 0.2)})
        end
    end
end

-- 非模态消息最多同时显示三条，其余按到达顺序等待。
local activeTips, pendingTips, recentTips = {}, {}, {}
local showNextTip
local function layoutTips()
    local offset = 0
    for i = #activeTips, 1, -1 do
        local item = activeTips[i] --[[@as table<string, any>]]
        if i < #activeTips then offset = offset + item.height + 16 end
        item.widget:SetStyle({ top = SH * 0.43 - 70 - offset })
    end
end
showNextTip = function()
    while R.root and #activeTips < 3 and #pendingTips > 0 do
        local item = table.remove(pendingTips, 1)
        local tip = UI.Panel {
            position = "absolute", left = 0, top = SH * 0.43 - 70, width = W,
            alignItems = "center", pointerEvents = "none",
            zIndex = M.RiftUI and M.RiftUI.active() and 660 or 500,
        }
        local function tipRow(parts, text, color, trailingIcon, uniform)
        local content = UI.Row {
            backgroundColor = { 0, 0, 0, 190 }, borderRadius = 30,
            paddingLeft = 36, paddingRight = 36, paddingTop = 16, paddingBottom = 16,
            gap = parts and 0 or 10, alignItems = "center", justifyContent = uniform and "center" or "flex-start",
        }
        if parts then
            for _,part in ipairs(parts) do
                content:AddChild(UI.Label { text=part.text, fontSize=24,
                    fontColor=part.color or TipStyle.Color('info'), fontWeight="bold" })
            end
        else
            content:AddChild(UI.Label { text = text, fontSize = 24,
                fontColor = color or TipStyle.Color('info'), fontWeight = "bold" })
        end
        if trailingIcon then
            if trailingIcon=='image/zl_ys_03.png' then
                content:AddChild(require('ui_up_arrow').Create(36,{marginLeft=8}))
            else
                content:AddChild(UI.Panel { width=24,height=24,marginLeft=8,backgroundImage=trailingIcon,
                    backgroundFit="contain",pointerEvents="none" })
            end
        end
        return content
        end
        local content
        if item.lines then
            -- 按最长一行确定组宽，再把每行底框拉伸到相同宽度。
            content=UI.Panel {alignItems='stretch',gap=8,pointerEvents='none'}
            for _,line in ipairs(item.lines) do content:AddChild(tipRow(line.parts,nil,nil,'image/zl_ys_03.png',true)) end
        else
            content=tipRow(item.parts,item.text,item.color,item.trailingIcon)
        end
        local reward = (item.skillId and GD.skillsById[item.skillId]) or (item.gemId and GD.gemsById[item.gemId])
        local quality = reward and GD.qById[reward.quality]
        if quality then content:AddChild(qualityDetailIcon(reward.icon, quality, 92, 78)) end
        item.height = item.lines and (#item.lines*56+(#item.lines-1)*8) or quality and 124 or 56
        tip:AddChild(content)
        item.widget = tip
        activeTips[#activeTips + 1] = item
        R.root:AddChild(tip)
        layoutTips()
        local duration = math.max(2, math.min(3, item.duration or 2.4))
        tip:Animate({ keyframes = { [0] = { opacity = 0, translateY = 0 },
            [0.15 / duration] = { opacity = 1, translateY = 0 },
            [(duration - 0.25) / duration] = { opacity = 1, translateY = 0 },
            [1] = { opacity = 0, translateY = -50 } }, duration = duration,
            onComplete = function()
                for i, active in ipairs(activeTips) do
                    if active == item then table.remove(activeTips, i); break end
                end
                tip:Destroy(); layoutTips(); showNextTip()
            end })
    end
end

function M.ShowTips(text, color, top, center, duration, skillId, gemId, allowRepeat, style)
    if not R.root then return end
    local key = skillId and (text .. "\0skill\0" .. skillId)
        or gemId and (text .. "\0gem\0" .. gemId) or text
    local now = time:GetElapsedTime()
    for message, stamp in pairs(recentTips) do
        if now - stamp >= 2 then recentTips[message] = nil end
    end
    if not allowRepeat then
        if recentTips[key] then return end
        for _, item in ipairs(pendingTips) do if item.key == key then return end end
    end
    recentTips[key] = now
    pendingTips[#pendingTips + 1] = { text = text, color = color, duration = duration,
        skillId = skillId, gemId = gemId, key = key,
        parts = style and style.parts, trailingIcon = style and style.trailingIcon, lines = style and style.lines }
    showNextTip()
end

function M.ShowWarning(text, color, top, center, duration, skillId, gemId, allowRepeat, style)
    M.ShowTips(text, TipStyle.Color('warning'), top, center, duration, skillId, gemId, allowRepeat, style)
end

-- 以常驻养成面板为口径，排除关卡临时 Buff。
function M.TrackCombatPower()
    if not R.root or not battle or not battle.run or not battle.player or battleTestActive then
        M.powerBattle=nil; M.powerRun=nil
        return
    end
    local stats=battle.data.computeBattleFinals(battle.run,battle.playerBuff,true)
    if battle.data.FinalizeEquipmentRatings then battle.data.FinalizeEquipmentRatings(stats) end
    local skillPower=M.SkillCombatPower.Calculate(battle,stats,GD.cfg.global.powerWeights,M.rt~=nil,require('battle_realtime_rules'))
    if stats.equipmentRatings then
        for attr,value in pairs(stats.equipmentRatings) do stats[attr]=value end
    end
    local power=GD.AttributeCombatPower(stats)+skillPower
    if M.powerBattle~=battle or M.powerRun~=battle.run or M.powerLayer~=battle.layer then
        M.powerBattle=battle; M.powerRun=battle.run; M.powerLayer=battle.layer
        M.powerBanner.target=nil
    end
    M.CombatPowerBanner.SetPower(M.powerBanner,power)
end

function M.RefreshPetMascot(activePet, fromBattle)
    if R.petMascot then R.petMascot:Destroy(); R.petMascot=nil end
    R.petHpFill,R.petHpLabel=nil,nil
    local state=M.PetUI.testState or (GD.main and GD.main.pets)
    if not fromBattle then activePet=M.rt and M.rt.activePet end
    local petId=(fromBattle or M.rt) and battle and battle.petId or (state and state.equipped)
    if activePet then petId=activePet.id end
    local def = M.Pets.byId[petId]
    if not R.scene or not def or GD.session.mode~='main' then return end
    local mascot=UI.Panel{id='pet_mascot',position='absolute',left=HERO_X-125,top=GEO.heroY-67.5,width=150,height=135,
        justifyContent='center',alignItems='center',pointerEvents='auto'}
    if def.mascot~='' then mascot:SetStyle{backgroundImage=def.mascot,backgroundFit='contain'}
    else mascot:AddChild(UI.Label{text=def.name,fontSize=18,fontColor={255,255,255,255},fontWeight='bold'}) end
    R.petMascot=mascot;R.scene:AddChild(mascot)
    if activePet then
        local track=UI.Panel{position='absolute',left=19,top=116,width=112,height=12,
            backgroundColor={55,37,31,230},borderRadius=6,pointerEvents='none'}
        R.petHpFill=UI.Panel{id='pet_active_hp_fill',position='absolute',left=1,top=1,width=110*activePet.hp/activePet.maxHp,height=10,
            backgroundColor={80,222,34,255},borderRadius=5,pointerEvents='none'}
        track:AddChild(R.petHpFill);mascot:AddChild(track)
        R.petHpLabel=UI.Label{id='pet_active_state',position='absolute',left=29,top=94,width=92,height=22,
            text=activePet.alive and '' or '复活中',fontSize=17,fontColor={255,224,190,255},pointerEvents='none'}
        mascot:AddChild(R.petHpLabel)
    end
    mascot.props.onClick=function()
        local effect=state and state.pets[petId] and M.Pets.Effect(petId,state.pets[petId].level)
            or (battle and battle.petId==petId and battle.petRate)
        local level=state and state.pets[petId] and state.pets[petId].level
            or (battle and battle.petId==petId and battle.petLevel)
        local bounds=mascot:GetAbsoluteLayout()
        M.ShowPetTip(petId,effect,level,bounds.x+bounds.w/2,bounds.y+bounds.h/2,bounds.h)
    end
    -- 所有宠物共用轻微浮动，保持在战场固定位置。
    mascot:Animate{keyframes={[0]={translateY=0},[1]={translateY=-8}},
        duration=1.2,easing='easeInOut',loop=true,direction='alternate'}
end

function M.SkillEffectPose(unit)
    if not unit then return end
    if unit.__isPlayer then
        local fit=R.heroFit
        local cx,feet=HERO_X+HERO_W/2,GEO.heroY+HERO_H
        if fit and R.heroSpine then
            local props=R.heroSpine.props
            cx=(props.left or 0)+fit.boxW*fit.frac
            feet=(props.top or 0)+fit.targetH
        end
        return {x=cx,feet=feet,h=(fit and fit.targetH or HERO_H*0.5),
            shield=M.ShieldEffect.Bounds(cx,feet,HERO_H,R.heroHpTop),
            heal=M.ShieldEffect.Bounds(cx,feet,HERO_H,R.heroHpTop,M.SkillEffects.healScale)}
    elseif unit._lay and unit._w then
        local lay,props=unit._lay,unit._w.props
        return {x=(props.left or lay.x)+lay.w/2,feet=(props.top or lay.y)+lay.h,h=unit._visualH or lay.h}
    end
end

function M.FireJinzhaSwords(target)
    if not R.jinzhaEffect or not battle then return end
    local from = M.SkillEffectPose(battle.player)
    if not from then return end
    target = target or (M.rt and M.rt:frontMonster())
    local to = target and M.SkillEffectPose(target)
    require('jinzha_sword_effect').Fire(R.jinzhaEffect,
        {x=from.x+25,y=from.feet-from.h*0.5},
        to and {x=to.x,y=to.feet-to.h*0.5} or {x=from.x+400,y=from.feet-from.h*0.5},
        {left=math.max(from.x+140,W*0.48),right=W-20,top=20,bottom=GEO.sceneH-20})
end

function M.InitScene()
    if not R.scene then return end
    require('jinzha_sword_effect').Destroy(R.jinzhaEffect)
    R.jinzhaEffect = nil
    M.SkillEffects.Clear(R.skillEffects)
    R.scene:ClearChildren()
    R.petMascot=nil
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    R.arenaMyName, R.arenaCountdownPanel, R.arenaCountdownLabel = nil, nil, nil
]====]
    R.combatIcons = {}
    R.floaters = {}
    R.skillShout = nil
    M.CombatFloaters.Destroy(R.combatFloaters)   -- 连池中控件一并销毁，避免旧场景节点泄漏
    R.combatFloaters = M.CombatFloaters.New()
    R.hitStops = {}
    -- 凤凰装饰（暂时隐藏）
    M.ShieldEffect.RemoveWhere(R.shieldEffect, function() return true end)   -- 场景重建，全部特效随旧 scene 作废
    R.shieldEffect = M.ShieldEffect.New(UI, R.scene)
    R.skillEffects = M.SkillEffects.New(UI,R.scene,M.SkillEffectPose)
    M.SkillEffects.Warm(R.skillEffects)   -- 排队预热：后续帧逐张解码特效图集，避免首次命中同步解码卡顿
    -- 远山和草地位于独立背景层，不随角色场景重建而清除。
    -- 主角：使用当前 Spine 骨骼动画。
    local psrc = GD.cfg.monsters.spine.player
    if spineUsable(psrc) then
        -- 先给一个占位大框（Load 后由 fitSpineSize 按包围盒归一化真实尺寸）
        R.heroSpine = UI.Spine {
            src = M.whiteSpineSources[psrc] or psrc, animation = GD.cfg.monsters.spine.animPlayer.idle, loop = true,
            objectFit = "contain", flipX = HERO_FLIP, pma = false,
            position = "absolute", left = HERO_X, top = GEO.heroY, width = HERO_W, height = HERO_H,
            pointerEvents = "none",
            speed = GameSpeed,   -- 按当前战斗档位初始化动画播放速度
        }
        R.heroSpine._boundsSrc = psrc
        guardSpineUntilSized(R.heroSpine)
        applySpineSkin(R.heroSpine, GD.cfg.monsters.spine.animPlayer.idle)
        local sp = GD.cfg.monsters.spine
        local targetH = (sp.playerSize or HERO_H) * 0.5
        -- 主角包围盒被武器撑大：身体贴包围盒左缘（playerBodyFrac 红框截图标定=0.025）；
        -- 阵营常量 HERO_FLIP=false 即主角不镜像，直接用标定值
        local boxW = fitSpineSize(R.heroSpine, targetH, 0, 0)
        local fracBody = assert(sp.playerBodyFrac, "Config.spine 缺少 playerBodyFrac")
        if HERO_FLIP then fracBody = 1 - fracBody end
        local restCx = HERO_X + HERO_W / 2
        local left0 = restCx - boxW * fracBody
        R.heroSpine:SetStyle({ left = left0, top = GEO.heroY + HERO_H - targetH })
        R.heroFit = { boxW = boxW, frac = fracBody, restCx = restCx,
            restBottom = GEO.heroY + HERO_H, targetH = targetH, hpTop = GEO.heroY + HERO_H - targetH - 30 }
        R.heroNode = R.heroSpine
    else
        R.heroNode = UI.Panel { position = "absolute", left = HERO_X+HERO_W*0.25, top = GEO.heroY+HERO_H*0.5, width = HERO_W*0.5, height = HERO_H*0.5 }
    end
    -- 御剑仅作为主角表现，不参与战斗判定；帧画布已按原 ANI 偏移对齐。
    local swordDebug = require('flying_sword_debug')
    M.heroSwordTune = M.heroSwordTune or swordDebug.Reset({})
    local swordTune = M.heroSwordTune
    R.heroSword = UI.Sprite {
        id = "hero_flying_sword", src = "image/ride/flying_sword.sprite.json",
        autoPlay = false, loop = true, position = "absolute",
        left = HERO_X + HERO_W / 2 - 62.5*swordTune.scale + swordTune.x*0.5,
        top = GEO.heroY + HERO_H - 33*swordTune.scale + swordTune.y*0.5,
        width = 125*swordTune.scale, height = 45*swordTune.scale,
        objectFit = "contain", pointerEvents = "none", zIndex = -1,
    }
    R.heroSword:GotoAndStop("sword_01")
    R.heroSwordTime, R.heroSwordFrame = 0, 1
    R.scene:AddChild(R.heroSword)
    R.scene:AddChild(R.heroNode)
    if R.activity then
        R.jinzhaEffect=require('jinzha_sword_effect').NewCombat(UI,R.scene)
    else
    R.swordDebug = swordDebug.Build(UI, R.scene, swordTune)
    R.jinzhaPendingTarget, R.jinzhaFireReady = nil, nil
    local hiddenForSwordEditor
    local function showSwordEditor()
        hiddenForSwordEditor = {}
        for key, widget in pairs(R) do
            if type(key)=='string' and (key:sub(1,5)=='page_' or key=='equipArea' or key=='tabBar') and widget and widget.IsVisible then
                hiddenForSwordEditor[#hiddenForSwordEditor+1] = {widget, widget:IsVisible()}
                widget:SetVisible(false)
            end
        end
    end
    local function closeSwordEditor()
        for _,entry in ipairs(hiddenForSwordEditor or {}) do entry[1]:SetVisible(entry[2]) end
        hiddenForSwordEditor = nil
    end
    R.jinzhaEffect = require('jinzha_sword_effect').New(UI, R.scene, R.stage,
        {top=GEO.slotsTop,width=W,height=SH-GEO.slotsTop},
        function() M.FireJinzhaSwords() end, showSwordEditor, closeSwordEditor)
    M.SetGmSwordDebugVisible(M.gmSwordDebugVisible)
    end
    R.heroSwordLeft, R.heroSwordTop, R.heroSwordScale = nil, nil, nil
    R.artAllies=nil
    if not R.activity then M.RefreshPetMascot() end
    -- 主角血条复用同一张底框图，填充条锁左端。
    local phpInnerW = M.HERO_HP_WIDTH - 16
    local heroHpLeft = HERO_X + (HERO_W - M.HERO_HP_WIDTH) / 2
    local hpTrack = UI.Panel { id = "player_hp_track", position = "absolute", left = heroHpLeft, top = GEO.heroY + M.HERO_HP_Y_OFFSET, width = M.HERO_HP_WIDTH, height = 26, zIndex = 5,
        backgroundImage = A.ui_hpbar_160, backgroundFit = "fill" }
    M.HpFrame.Attach(hpTrack,M.HERO_HP_WIDTH)
    R.playerHpFill = UI.Panel { position = "absolute", left = 8, top = 3, width = phpInnerW, height = 20,
        backgroundColor = { 80, 222, 34, 255 }, borderRadius = 10 }
    hpTrack:AddChild(R.playerHpFill); R.scene:AddChild(hpTrack)
    R.heroHpTrack = hpTrack   -- 主角攻击位移时血条需跟随（见 Update）
    R.heroHpLeft, R.heroHpTop = heroHpLeft, GEO.heroY + M.HERO_HP_Y_OFFSET
    R.playerHpW = phpInnerW
    R.monWidgets = {}
    M.ShieldEffect.Update(R.shieldEffect, battle and battle.player, battle and battle.round,
        HERO_X + HERO_W / 2, GEO.heroY + HERO_H, HERO_H, GameSpeed, R.heroHpTop)
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    if arenaTestActive then
        R.arenaMyName = UI.Label { text = "我方", position = "absolute", left = HERO_X - 25,
            top = GEO.heroY + HERO_H + 3, width = HERO_W + 50, height = 36,
            textAlign = "center", fontSize = 28, fontColor = C.white,
            textStroke = {width = 3, color = {0, 0, 0, 255}}, fontWeight = "bold", pointerEvents = "none" }
        R.scene:AddChild(R.arenaMyName)
    end
]====]
end

-- ============================================================================
-- 刷新
-- ============================================================================
function M.RefreshSkillRedDot()
    M.RefreshExchangeEntry()
    M.RefreshEvolutionRedDot()
    M.RefreshPetRedDot()
    local newSkillGem = not battleTestActive and GD.SkillGemUnlocked(GD.session.run)
        and GD.session.run.gemBagUnread == true
    if R.skillRedDot then
        local st=M.UsesHeroGear() and GD.main.heroResources
        if st and tonumber(st.actor.profession)==require("hero_skill_config").job then
            R.skillRedDot:SetVisible(require("hero_rune").dots(st,require("hero_gear_battle").day()).any==true)
        else
            R.skillRedDot:SetVisible(newSkillGem == true or (not battleTestActive and GD.session.run and GD.session.run.skillBagUnread == true))
        end
    end
    if R.bagRedDot then R.bagRedDot:SetVisible(false) end
    if R.skillGemBagRedDot then R.skillGemBagRedDot:SetVisible(newSkillGem == true) end
end

function M.RefreshPetRedDot()
    if not R.petRedDot then return end
    local state=M.PetUI.testState or (GD.main and GD.main.pets)
    local ready=false
    if not battleTestActive and GD.session.mode=='main' and state then
        -- 页签红点只提示已上阵宠物可升级，未上阵宠物不参与判定。
        local pet=(state.pets or {})[state.equipped]
        local cost=pet and pet.owned and M.Pets.UpgradeCost(pet.level)
        if cost and state.essence>=cost then ready=true end
    end
    local warehouse=M.UsesHeroGear() and require("hero_warehouse").red(GD.main.heroResources)
    if R.camp then
        R.camp.dots.pet:SetVisible(ready and R.camp.open.pet)
        R.camp.dots.warehouse:SetVisible(warehouse==true)
    end
    R.petRedDot:SetVisible(ready or warehouse==true)
end

function M.RefreshEvolutionRedDot()
    if not R.evolutionRedDot then return end
    local r=GD.session.mode=='main'and GD.session.run
    local ready=false
    if not battleTestActive and M.Evolution.Unlocked(r)then
        for _,id in ipairs(r.equip or{})do
            local skill=GD.skillsById[id]
            if skill then
                local progress=M.Evolution.Progress(r.skillEvolution,skill)
                if progress.level<M.Evolution.config.maxLevel and progress.exp>=M.Evolution.Need(progress.level)then ready=true;break end
            end
        end
    end
    R.evolutionRedDot:SetVisible(ready)
end

function M.RefreshExchangeEntry()
    if R.exchangeButton then
        R.exchangeButton:SetVisible(not battleTestActive and GD.main and GD.main.exchangeUnlocked == true
            and not (M.EquipmentEnabled() and M.realtimeMode()))
    end
end

function M.RefreshCrazyTimeEntry()
    local count = GD.CrazyTimeChanceCount()
    if R.crazyTimeBtn then
        local visible = false -- 转盘入口暂时隐藏，保留原功能以便后续恢复。
        if R.crazyTimeEntryVisible ~= visible then
            R.crazyTimeEntryVisible = visible
            R.crazyTimeBtn:SetVisible(visible)
        end
        if R.crazyTimeEntryCount ~= count then
            R.crazyTimeEntryCount = count
            R.crazyTimeCount:SetText(tostring(count))
        end
    end
end

function M.OpenCrazyTime()
    if battleTestActive or GD.session.mode ~= "main" then return false end
    cancelActiveDrag()
    return CrazyTime.Open(R.root, SW, SH, GD.session.run,
        function()
            applyConfiguredAutoBuild(GD.session.run)
            M.RefreshAttr()
            M.RefreshTop()
        end,
        function() M.RefreshTop() end)
end

function M.RefreshTop()
    if M.frameRefreshPending then M.frameRefreshPending.top = true; return end
    return M.RefreshTopImmediate()
end

function M.RefreshTopImmediate()
    if R.roomProgress then R.roomProgress:sync(M.rt) end
    M.RefreshCrazyTimeEntry()
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    local run = ((battleTestActive or arenaTestActive) and battle and battle.run) or GD.session.run
]====]
    local run = (battleTestActive and battle and battle.run) or GD.session.run
    if not run or not battle then return end
    M.RefreshSkillRedDot()
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    local showHelp = not battleTestActive and not arenaTestActive and GD.session.mode == "main"
]====]
    local hideTrialButton = M.rt ~= nil or (not battleTestActive and GD.session.mode == "main"
        and (GD.main.bestLayer or 0) < assert(GD.cfg.modes.trial.unlockLayer, "trial 模式缺少 unlockLayer"))
    if R.modeBtn then R.modeBtn:SetVisible(not hideTrialButton) end
    M.RefreshFpsLayout()
    local clearedLayer = battle.state == "crazyTime" and run.crazyTimePendingLayer or nil
    local displayLayer = clearedLayer or run.layer
    local stats = GD.computeFinals(run.alloc, battle.playerBuff)
    -- 本层总波数 = Layer.waveIds 数组长度（同一层内固定，不读全局常量）
    local waveCount = assert((battle.heroGear and battle:theme() or battle.data.resolveLayer(run.mode, displayLayer)).waveCount, "Layer 缺少 waveIds")
    local displayWave = clearedLayer and waveCount or battle.wave
    local displayWaveType = clearedLayer and "boss" or battle.waveType
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    R.waveLabel:SetText(arenaTestActive and string.format("竞技场　·　第%d回合", battle.waveRound or 0)
        or string.format("%s　·　第%d回合",
            GD.TXT("wave_fmt", displayWave, waveCount, waveTypeLabel(displayWaveType)), battle.waveRound or 0))
    R.waveFill:SetStyle({ width = arenaTestActive and 396 or math.max(6, math.floor(396 * displayWave / waveCount)) })
]====]
    local title = string.format("第%d关  %d/%d波", displayLayer, displayWave, waveCount)
    R.waveLabel:SetText(title)
    local titleSize = M.IsCutoutScreenLayout() and 24 or 27
    local textWidth = UI.MeasureTextWidth(title, Theme.FontSize(titleSize), Theme.FontFace(nil, "bold"))
    if textWidth > 0 then
        local titleWidth = math.max(320, math.min(W - 40, math.ceil(textWidth) + 205))
        if R.waveBlock.props.width ~= titleWidth then
            R.waveBlock:SetStyle({width=titleWidth, left=math.floor((W-titleWidth)/2)})
            M.RefreshFpsLayout()
            if R.taskRows then M.RefreshTasks() end
        end
    end
    -- 底图 HUD_WavePanel.png 内部为深色，文字必须用浅色（C.ink 深棕会不可见）
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    if arenaTestActive then
        R.modeBtnLabel:SetText("竞技场测试"); R.modeBtnLabel:SetStyle({ fontColor = C.white })
    elseif battleTestActive then
]====]
    if battleTestActive then
        R.modeBtnLabel:SetText("战斗测试"); R.modeBtnLabel:SetStyle({ fontColor = C.white })
    elseif GD.session.mode == "main" then
        R.modeBtnLabel:SetText(GD.TXT("mode_trial")); R.modeBtnLabel:SetStyle({ fontColor = C.white })
    else
        R.modeBtnLabel:SetText(GD.TXT("mode_main_push")); R.modeBtnLabel:SetStyle({ fontColor = C.white })
    end
end

-- 胶囊可能晚于首帧就绪。返回和系统安全区相同的设计坐标。
function M.NativeMenuBottom()
    local menuBottom = GEO.menuBottomInset
    local nativeSdk = sdk --[[@as any]]
    if nativeSdk and type(nativeSdk.GetNativeExitMenuRect) == "function" then
        local ok, rect = pcall(function() return nativeSdk:GetNativeExitMenuRect() end)
        if ok then
            local scale = UI.GetScale() or 1
            menuBottom = type(rect) == "table" and type(rect.bottom) == "number" and scale > 0
                and math.max(0, math.ceil(rect.bottom * graphics:GetHeight() / scale)) or 0
        end
    end
    return menuBottom
end

function M.RefreshTasks()
    if not R.taskRows then return end
    local menuBottom = M.NativeMenuBottom()
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    local visible = GD.session.mode == "main" and not battleTestActive and not arenaTestActive and GD.TaskVisible() or {}
]====]
    local visible = GD.session.mode == "main" and not battleTestActive and GD.TaskVisible() or {}
    if pageShown=="battle" and R.updateHomeTask then
        R.updateHomeTask(visible[1])
        if M.UsesHeroGear() and R.lastRealmSection~=GD.main.heroResources then
            R.lastRealmSection=GD.main.heroResources
            M.RefreshHeroHome()
        end
    end
    for i, row in ipairs(R.taskRows) do
        local item = visible[i]
        row.item = item
        row.panel:SetVisible(item ~= nil and pageShown~="battle")
        if item then
            local top = math.max(row.baseTop, menuBottom + 16)
            local text
            if item.task.kind == "kill" then
                text = string.format("击杀%d/%d只怪物", item.current, item.total)
            elseif item.task.kind == "layer" and item.total == M.Evolution.config.unlockLayer then
                text = string.format("%d/%d层解锁进化功能", item.current, item.total)
            elseif item.task.code == 'MAIN_028' then
                text = string.format("%d/%d层解锁宠物系统", item.current, item.total)
            else
                text = string.format("%s %d/%d", item.task.description, item.current, item.total)
            end
            local wave = R.waveBlock and R.waveBlock.props
            local available = math.max(80, W - 10 - (wave and (wave.left + wave.width * 1.1 + 10) or 0))
            if row.lastText ~= text or row.lastAvailable ~= available then
                local width = UI.MeasureTextWidth(text, Theme.FontSize(22), Theme.FontFace(nil, "bold"))
                if width > 0 then
                    local fontSize = math.max(14, math.min(22, math.floor(22 * (available - 24) / width)))
                    row.panel:SetStyle({width = math.min(available, math.ceil(width * fontSize / 22) + 24)})
                    row.label:SetStyle({fontSize = fontSize})
                    row.lastText = text
                    row.lastAvailable = available
                end
                row.label:SetText(text)
            end
            local taskLeft = W - 10 - (row.panel.props.width or 40)
            for _, widget in ipairs({R.autoStatsLabel, R.modeBtn}) do
                if widget and widget:IsVisible() then
                    local b = widget.props
                    if b.left + b.width > taskLeft and b.left < W - 10
                        and b.top < top + 64 and b.top + b.height > top then
                        top = b.top + b.height + 8
                    end
                end
            end
            -- Buff 图标有可能与右对齐的长任务文本相交；仅相交时将任务移到图标下方。
            local taskHeight = row.panel.props.height or 64
            for _, buff in ipairs(R.adBuffIcons or {}) do
                if buff.widget:IsVisible() then
                    local b = buff.widget.props
                    if b.left + b.width > taskLeft and b.left < W - 10
                        and b.top < top + taskHeight and b.top + b.height > top then
                        top = b.top + b.height + 8
                    end
                end
            end
            if row.lastTop ~= top then row.panel:SetStyle({top=top});row.lastTop=top end
            if row.lastComplete ~= item.complete then
                row.label:SetStyle({fontColor = item.complete and {100, 240, 100, 255} or {255,255,255,255}})
                row.lastComplete = item.complete
            end
        end
    end
    M.RefreshFpsLayout()
end

function M.RefreshAttr()
    if M.frameRefreshPending then M.frameRefreshPending.attr = true; return end
    return M.RefreshAttrImmediate()
end

-- 旧档保留原页。已迁入的主线角色使用资源段，同一份快照同时驱动三维、战力和各分页。
function M.RefreshHeroPanel()
    if pageShown~="attr" then
        R.heroPreview=nil
        if R.heroPage then R.heroPage:SetVisible(false) end
        return false
    end
    local section=GD.main and GD.main.heroResources
    local panel=R.heroPreview
    if not panel and section and section.version=="2" and not battleTestActive
        and GD.session.run and GD.session.run.mode=="main" then
        if R.heroSnapshot~=section then
            local state=require("hero_resource_save").read(GD.main)
            R.heroPanel=state.gear and require("hero_gear").panel(state) or require("hero_origin").panel(state.actor)
            R.heroSnapshot=section
        end
        panel=R.heroPanel
    end
    if not panel then
        if R.heroPage then
            R.heroPage:SetVisible(false)
            R.page_attr:SetVisible(true)
        end
        return false
    end
    if not R.heroPage then
        R.heroPage=makePageFrame()
        R.updateHeroPage=require("hero_panel_ui").build(R.heroPage,
            {attributes=GD.attrList,row=A.ui_attr_row_bg,createScroll=M.BuildAttrScroll})
        R.stage:AddChild(R.heroPage)
    end
    R.page_attr:SetVisible(false)
    R.heroPage:SetVisible(true)
    R.updateHeroPage(panel,R.heroPreview~=nil)
    return true
end

function M.RefreshAttrImmediate()
    if M.RefreshHeroPanel() then return end
    M.RefreshExchangeEntry()
    local run = (battleTestActive and battle and battle.run) or GD.session.run
    if not run then return end
    local buildSettings = GD.main and GD.main.autoBuildSettings
    local autoBuildEnabled = not battleTestActive and buildSettings ~= nil
        and buildSettings.userSelected == true
        and buildSettings.selectedBuildId ~= nil and buildSettings.selectedBuildId ~= ""
    local realtimeEquipment = M.EquipmentEnabled() and M.rt ~= nil and run.mode == 'main'
    R.freeLabel:SetText(realtimeEquipment and '属性由装备、境界和技能提升' or autoBuildEnabled and "自动构建属性分配中..."
        or GD.TXT("attr_remaining", GD.fmtNum(run.free)))
    local stats
    if realtimeEquipment and battle and battle.run==run then
        stats=battle:playerStats()
    else
        stats=GD.computeFinals(run.alloc, battle and battle.run == run and battle.playerBuff or nil)
        if run.mode == "main" and not battleTestActive then
            if GD.AdBuffSeconds("health") > 0 then stats.hp = (stats.hp or 0) * 1.5 end
            if GD.AdBuffSeconds("defense") > 0 then stats.def = (stats.def or 0) * 1.5 end
        end
    end
    -- 批量加点按钮随剩余点数切换档位，显示和点击共用同一计算。
    local bulk = GD.cfg.monsters.bulkAdd
    local showBulk = run.free > bulk.showAbove
    local step = attrBulkStep(run.free)
    for _, a in ipairs(GD.attrList) do
        local row = R.attrRows[a.id]
        if row then
            local allocated = run.alloc[a.id] or 0
            local sameRun = row.lastAllocRun == run
            local animate = sameRun and allocated ~= (row.lastAllocated or 0) and pageShown == "attr"
            if not sameRun then row.flash:Stop() end
            if animate then row.flash:Play() end
            row.lastAllocRun, row.lastAllocated = run, allocated
            local rating=stats.equipmentRatings and stats.equipmentRatings[a.id]
            row.flash:UpdateValue(row.val, rating and displayEquipmentRating(a,rating) or M.dispAttr(a, stats[a.id]), animate)
            row.plus:SetVisible(not realtimeEquipment)
            row.minus:SetVisible(not realtimeEquipment)
            row.plus:SetStyle({ imageTint = run.free <= 0 and { 120, 130, 145, 255 } or { 255, 255, 255, 255 } })
            if row.bulk then
                row.bulk:SetVisible(showBulk and not realtimeEquipment)
                if showBulk then
                    row.bulk:SetStyle({ width = step >= 10000 and 128 or step >= 1000 and 112 or step >= 100 and 96 or 84 })
                    row.bulkLabel:SetText("+" .. step)
                end
            end
        end
    end
end

function M.RefreshEquip()
    if M.frameRefreshPending then M.frameRefreshPending.equip = true; return end
    local run = (battleTestActive and battle and battle.run) or GD.session.run
    if not run then return end
    if dragCtx and dragCtx:IsDragging() and dragCtx:GetDragData().kind == "equip" then dragCtx:EndDrag(nil) end
    local st=M.UsesHeroGear() and GD.main.heroResources
    R.shentongBar=not not st
    if R.shentongBar then
        local skills=require("hero_skill_ui")
        skills.battleSlots(R.equipSlots,R.slotCd,R.compactHome and 90 or SLOT_SIZE,st,function(slot,s)
            if not R.compactHome then return M.ShowPage("skill") end
            M.CloseSkillTip()
            activeSkillTip=skills.battleTip(R.root,slot,s,M.CloseSkillTip)
        end)
        return
    end
    for i = 1, GD.skillSlotCount() do
        local slot = R.equipSlots[i]
        slot:SetVisible(true)
        local cd = R.slotCd[i]
        slot:ClearChildren()
        local frameWidget = UI.Panel {
            position = "absolute", left = (SLOT_SIZE - SLOT_FRAME_SIZE) / 2, top = (SLOT_SIZE - SLOT_FRAME_SIZE) / 2,
            width = SLOT_FRAME_SIZE, height = SLOT_FRAME_SIZE,
            backgroundImage = GD.qById["q1"].frame, backgroundFit = "fill", pointerEvents = "none",
        }
        slot:AddChild(frameWidget)
        local sid = run.equip[i]
        local frame = GD.qById["q1"].frame
        slot.props.onPointerDown = nil; slot.props.onPointerMove = nil; slot.props.onPointerUp = nil
        slot.props.onPointerCancel = nil; slot.props.onLongPressStart = nil; slot.props.iconWidget = nil
        slot.props.onClick = nil; slot.props.finishPickup = nil
        local unlocked = GD.isSlotUnlocked(run, i)
        if not unlocked then
            -- 未解锁：显示锁链图，点击提示解锁条件；摘除拖拽落点（canDrop 依赖 slotData）
            slot.props.slotData = nil
            frame = 'image/fengshen_ui/locked_skill_slot.png'
            slot.props.onClick = function()
                -- 提示贴着技能槽上方居中显示
                local message=i==1 and GD.skillTreeUnlockHint or GD.TXT("slot_locked_tip", GD.slotUnlockLayer(i))
                M.ShowWarning(message, { 255, 90, 90, 255 }, GEO.slotsTop - 80)
            end
        else
            slot.props.slotData = { kind = "equip", idx = i }
            if not sid or sid == "" then
                slot.props.onClick = function()
                    local l = slot:GetAbsoluteLayout()
                    M.ShowEmptyGemSlotTip(i, l.x + l.w / 2, l.y + l.h / 2)
                end
            end
        end
        if unlocked and sid and sid ~= "" and GD.skillsById[sid] then
            local sk = GD.skillsById[sid]
            local skillIcon = icon(sk.icon, SLOT_ICON, SLOT_ICON, "fill") --[[@as any]]
            slot:AddChild(skillIcon)
            slot.props.iconWidget = skillIcon
            frame = GD.qById[sk.quality].frame
            -- 拖拽起点（阈值区分点击）：按住拖动=拖出卸下，未拖=点击弹详情
            local startX, startY, startTime, moved, dragging, pressed
            slot.props.finishPickup = function()
                pressed, dragging = false, false
            end
            local ghostSize = SLOT_ICON
            local function moveGhost(x, y, begin)
                moveDragGhost(x, y, ghostSize, begin)
            end
            local function beginPickup(x, y, isMouse)
                if dragging or not pressed then return end
                dragging, dragIsMouse = true, isMouse
                slot.props.draggingSkill = true
                local initialScale = (skillIcon.renderProps_ and skillIcon.renderProps_.scale) or skillIcon.props.scale or 1
                skillIcon:StopAnimation(); skillIcon:SetStyle({ scale = 1 })
                skillIcon:SetVisible(false)
                if cd then cd.overlay:SetVisible(false) end
                dragCtx:StartDrag({ kind = "equip", idx = i, skillId = sid }, slot, sk.name, x, y)
                dragCtx.dragIconLabel_:SetText("")
                dragCtx.dragIcon_:SetStyle({ width = ghostSize, height = ghostSize, scale = initialScale,
                    backgroundColor = { 0, 0, 0, 0 }, borderRadius = 8, borderWidth = SLOT_BORDER,
                    borderColor = GD.qById[sk.quality].rgba, backgroundImage = sk.icon, backgroundFit = "fill" })
                animateDragScale(dragCtx.dragIcon_, 1.3)
                moveGhost(x, y, true)
            end
            slot.props.onPointerDown = function(ev, w)
                if dragCtx:IsDragging() then return end
                startX = ev.x; startY = ev.y; startTime = ev.timestamp
                moved = false; dragging = false; pressed = true
                dragPointerId = ev.pointerId
                beginPickup(ev.x, ev.y, ev.pointerType == "mouse")
            end
            slot.props.onPointerMove = function(ev, w)
                if not pressed then return end
                if startX and ((ev.x - startX) ^ 2 + (ev.y - startY) ^ 2) > 225 then moved = true end
                if dragging then moveGhost(ev.x, ev.y) end
            end
            slot.props.onPointerUp = function(ev, w)
                if not pressed then return end
                if startX and ((ev.x - startX) ^ 2 + (ev.y - startY) ^ 2) > 225 then moved = true end
                pressed = false
                if dragging then
                    moveGhost(ev.x, ev.y)
                    local target = moved and (pointInWidget(R.page_skill, ev.x, ev.y)
                        or pointInWidget(R.page_skill_tree, ev.x, ev.y)) and R.bagDropTarget or nil
                    dragCtx:EndDrag(target); dragging = false
                end
                if not moved and startTime and ev.timestamp - startTime < 1000 then
                    local l = slot:GetAbsoluteLayout()
                    M.ShowSkillTip(sid, l.x + l.w / 2, l.y + l.h / 2, l.h, i)
                end
            end
            slot.props.onPointerCancel = function()
                if not pressed then return end
                pressed = false
                if dragging then dragging = false; dragCtx:EndDrag(nil) else animateDragScale(skillIcon, 1) end
            end
        end
        if battleTestActive then
            slot.props.slotData = nil
            slot.props.onPointerDown = nil; slot.props.onPointerMove = nil; slot.props.onPointerUp = nil
            slot.props.onPointerCancel = nil; slot.props.onLongPressStart = nil
            slot.props.onClick = nil
        end
        frameWidget:SetStyle({ backgroundImage = frame })
        if cd then slot:AddChild(cd.overlay) end   -- 遮罩最后挂载，保证盖在图标上
        local sockets = (run.gemSlots or {})[tostring(i)] or {}
        -- 技能框宽度四等分：每颗宝石为一份正方形，复用背包品质底框，不额外描边。
        local gemSize = SLOT_FRAME_SIZE / 4
        local gemTray
        if #sockets > 0 then
            gemTray = UI.Panel { position = "absolute", left = (SLOT_SIZE - SLOT_FRAME_SIZE) / 2,
                top = (SLOT_SIZE - SLOT_FRAME_SIZE) / 2 - gemSize - 6, width = SLOT_FRAME_SIZE, height = gemSize,
                backgroundColor = { 0, 0, 0, 0 }, pointerEvents = "none" }
            slot:AddChild(gemTray)
        end
        for j, entry in ipairs(sockets) do
            local gem = GD.gemsById[GD.skillGemId(entry)]
            if gem then
                local gemCell = UI.Panel { position = "absolute", left = (j - 1) * gemSize, top = 0,
                    width = gemSize, height = gemSize, backgroundImage = GD.qById[gem.quality].frame,
                    backgroundFit = "fill", pointerEvents = "none" }
                local gemIconSize = gemSize * BAG_ICON / BAG_FRAME_SIZE
                gemCell:AddChild(UI.Panel { position = "absolute", left = (gemSize - gemIconSize) / 2,
                    top = (gemSize - gemIconSize) / 2, width = gemIconSize, height = gemIconSize,
                    backgroundImage = gem.icon, backgroundFit = "fill", pointerEvents = "none",
                    imageTint=GD.gemAppliesToSkill(gem,GD.skillsById[sid]) and {255,255,255,255} or {125,125,125,255} })
                gemTray:AddChild(gemCell)
            end
        end
    end
end

-- 技能冷却遮罩：每帧按 battle.skillState 刷新（扇形逆时针扫描 + 剩余秒数）
function M.RefreshSkillCd()
    if not R.slotCd then return end
    local states = battle and battle.skillState
    for i = 1, GD.skillSlotCount() do
        local cd = R.slotCd[i] --[[@as table<string, any>]]
        local st = states and states[i]
        local left = st and st.cdLeft or 0
        local max = st and st.cdMax or 0
        local run = GD.session.run
        local skill = not R.shentongBar and run and GD.skillsById[run.equip[i]]
        local delay = battle and skill and battle:skillWaveDelayLeft(skill) or 0
        if M.rt then
            -- 即时制：冷却读引擎独立通道（rules.realtimeCdSec 精确秒数 → 到期时刻），
            -- 剩余随 core.time 逐帧连续递减 → 扇形丝滑、时长精确（2 回合=5 秒）。
            local cdSec, cdMaxSec = M.rt:cdDisplay(i)
            -- 波内延迟仍走 round 域：用 (round+delay)*spr − time 的到期时刻公式保持连续
            local delaySec = 0
            if delay > 0 then
                local core = M.rt.core
                delaySec = math.max(0, (core.round + delay) * (M.Realtime.RULES.secondPerRound or 1) - core.time)
            end
            left = math.max(cdSec, delaySec)
            max = math.max(cdMaxSec, delaySec)
        else
            left, max = math.max(left, delay), math.max(max, delay)
        end
        if R.equipSlots[i].props.draggingSkill then
            cd.overlay:SetVisible(false)
        elseif left > 0 and max > 0 then
            if not cd.overlay:IsVisible() then cd.overlay:SetVisible(true) end
            -- 扇形随剩余冷却推进 + 中央显示剩余：回合制=回合数，即时制=真实秒数
            cd.sweep.cdP = math.min(1, left / max)
            if M.rt then
                cd.text:SetText(tostring(math.ceil(left)) .. "s")
            else
                cd.text:SetText(tostring(math.ceil(left)))
            end
        elseif cd.overlay:IsVisible() then
            cd.overlay:SetVisible(false)
        end
    end
end

function M.RefreshBag()
    if M.frameRefreshPending then M.frameRefreshPending.bag = true; return end
    if not R.bagList then return end
    if R.refreshSynthBox then R.refreshSynthBox() end
    M.RefreshSkillRedDot()
    local t0 = time:GetElapsedTime()
    local run = GD.session.run
    -- 取消堆叠：每件技能独立一格，格数 = 道具数（上限 200）
    local entries = {}
    for _, e in ipairs(run.bag) do entries[#entries + 1] = e end
    table.sort(entries, function(a, b)
        local qa = GD.qOrder[GD.skillsById[a.skillId].quality] or 0
        local qb = GD.qOrder[GD.skillsById[b.skillId].quality] or 0
        if qa ~= qb then return qa > qb end
        return a.skillId < b.skillId
    end)
    -- 按配置容量切成每行 BAG_COLS 个交给 VirtualList；超出道具数的索引自然取到 nil，
    -- 由 bindBagCell 渲染成空槽，从而保留「容量可视化」的效果。
    local bagCapacity = GD.cfg.global.bagCapacity
    bagEntries = entries
    local rows = {}
    for i = 1, bagCapacity, BAG_COLS do
        local row = {}
        for col = 0, BAG_COLS - 1 do row[col + 1] = i + col end   -- 行内存全局索引
        rows[#rows + 1] = row
    end
    local t1 = time:GetElapsedTime()
    R.bagList:SetData(rows)
    local t2 = time:GetElapsedTime()
    R.bagTitle:SetText(GD.TXT("bag_title", #run.bag, bagCapacity))
    print(string.format("[perf] RefreshBag items=%d build=%.1fms setData=%.1fms total=%.1fms",
        #run.bag, (t1 - t0) * 1000, (t2 - t1) * 1000, (time:GetElapsedTime() - t0) * 1000))
end

function M.RefreshGemBag()
    if M.frameRefreshPending then M.frameRefreshPending.gemBag = true; return end
    if not R.gemList or not GD.session.run then return end
    if R.refreshGemSynthBox then R.refreshGemSynthBox() end
    local run = GD.session.run
    local entries = {}
    for _, entry in ipairs(run.gemBag or {}) do
        if GD.gemsById[entry.gemId] then entries[#entries + 1] = entry end
    end
    table.sort(entries, function(a, b)
        local ga, gb = GD.gemsById[a.gemId], GD.gemsById[b.gemId]
        local qa, qb = GD.qOrder[ga.quality], GD.qOrder[gb.quality]
        if qa ~= qb then return qa > qb end
        if ga.id ~= gb.id then return ga.id < gb.id end
        return a.uid < b.uid
    end)
    gemEntries = entries
    local capacity = GD.cfg.gems.settings.bagCapacity
    local rows = {}
    for i = 1, capacity, BAG_COLS do
        local row = {}
        for col = 0, BAG_COLS - 1 do
            local index = i + col
            if index <= capacity then row[col + 1] = index end
        end
        rows[#rows + 1] = row
    end
    R.gemList:SetData(rows)
    R.gemTitle:SetText("宝石背包 " .. #(run.gemBag or {}) .. "/" .. capacity)
end

-- 榜单行渲染（rows: {name, avatar, layer, power, self}；myRank/myLayer/myPower 摘要行）
local function renderRankRows(rows, myRank, myLayer, myPower, metric, localOnly, destination)
    local counterRule = destination or metric and RankCounters.metrics[metric]
    if destination then
        -- 秘境有独立的三列表头和本人固定栏，共用头像、奖牌、字宽适配和行配色。
    elseif counterRule then
        local rankText = localOnly and "离线" or (myRank and tostring(myRank) or "未上榜")
        R.rankSummary:SetText("我的排名：" .. rankText .. "  " .. counterRule.label .. "：" .. GD.fmtNum(myLayer or 0))
    else
        R.rankSummary:SetText(GD.TXT("my_rank_fmt", myRank or 0, myLayer or 0, GD.fmtNum(myPower or 0)))
    end
    local list=destination or R.rankList
    list:ClearChildren()
    for i, r in ipairs(rows) do
        local bg = rgba(C.row)
        if i == 1 then bg = { 232, 184, 75, 220 } elseif i == 2 then bg = { 160, 180, 200, 210 } elseif i == 3 then bg = { 200, 140, 90, 210 } end
        if r.self then bg = rgba(C.blue, 230) end
        ---@type any
        local txtCol = r.self and C.white or (i <= 3 and { 60, 45, 20, 255 } or { 235, 235, 235, 255 })
        -- 计数榜不占用空战力列，把空间留给姓名与次数。
        local row = UI.Row { height = 68, alignItems = "center", backgroundColor = bg, borderRadius = 10, paddingLeft = 24, paddingRight = 24 }
        local rankImages = { "image/ui_common_diyi.png", "image/ui_common_dier.png", "image/ui_common_disan.png" }
        if not localOnly and rankImages[i] then
            local rankCell = UI.Row { width = "12%", alignItems = "center", justifyContent = "center" }
            rankCell:AddChild(icon(rankImages[i], 56, 56))
            row:AddChild(rankCell)
        else
            row:AddChild(UI.Label { text = destination and localOnly and "—" or tostring(i), width = "12%", textAlign = "center", fontSize = 24, fontColor = txtCol, fontWeight = "bold" })
        end
        local nameRatio = counterRule and 0.6 or 0.4
        local nameBox = UI.Row { width = counterRule and "60%" or "40%", gap = 8, alignItems = "center", justifyContent = "center" }
        nameBox:AddChild(icon(r.avatar or A.rank_self_avatar, 40, 40, "cover"))
        local name = r.name or GD.TXT("player_fallback", tostring(r.userId or ""))
        -- 按真实字宽缩小，显式限制 Label 宽度，避免自动宽度触发换行。
        local maxNameWidth = math.floor(((destination and 825 or PAGE_CONTENT_W) - 48) * nameRatio - 40 - 8 - 4)
        local fontSize, fontFace = 21, Theme.FontFace(nil, "bold")
        local function measureName(text)
            return UI.MeasureTextWidth(text, Theme.FontSize(fontSize), fontFace)
        end
        local nameWidth = measureName(name)
        while nameWidth > maxNameWidth and fontSize > 12 do
            fontSize = fontSize - 1
            nameWidth = measureName(name)
        end
        -- 极长姓名在最小字号下仍放不下时，以省略号收尾，保持可读。
        if nameWidth > maxNameWidth then
            local prefix, fitted = "", "…"
            for _, code in utf8.codes(name) do
                prefix = prefix .. utf8.char(code)
                if measureName(prefix .. "…") > maxNameWidth then break end
                fitted = prefix .. "…"
            end
            name = fitted
            nameWidth = measureName(name)
        end
        nameBox:AddChild(UI.Label { text = name, width = math.min(maxNameWidth, math.ceil(nameWidth) + 2), height = 40,
            fontSize = fontSize, fontColor = txtCol, fontWeight = "bold", whiteSpace = "nowrap", overflow = "hidden" })
        row:AddChild(nameBox)
        row:AddChild(UI.Label { text = counterRule and GD.fmtNum(r.value or 0) or GD.TXT("layer_fmt", r.layer or 0), width = counterRule and "28%" or "24%", textAlign = "center", fontSize = 19, fontColor = txtCol })
        if not counterRule then
            row:AddChild(UI.Label { text = GD.TXT("rank_power_fmt", GD.fmtNum(r.power or 0)), width = "24%", textAlign = "center", fontSize = 19, fontColor = txtCol, fontWeight = "bold" })
        end
        list:AddChild(row)
    end
end

function M.RenderRiftRank(list,rows,offline)
    for _,row in ipairs(rows) do row.value=row.layer end
    renderRankRows(rows,nil,nil,nil,nil,offline,list)
end

-- 打开榜单时刷新（按当前页签）：先上传我的最新成绩，再拉云端真实榜；云不可用时回退本地榜
function M.RefreshRank()
    if not RankCounters.Unlocked(GD.main and GD.main.bestLayer) then return end
    -- 选中态：底框图染成该页签配色（主线=金，试炼=深蓝灰）；未选中用白色乘色还原底图原色
    -- （SetStyle 的 pairs 合并不会清除 nil 键，必须显式重置）
    local TINT = { main = rgba(C.gold), trial = rgba(C.row) }
    local trialLocked = trialRankLocked()
    if trialLocked and rankMode == "trial" then rankMode = "main" end
    for id, t in pairs(R.rankTabs or {}) do
        local sel = id == rankMode
        local locked = id == "trial" and trialLocked
        t.btn:SetStyle({ imageTint = locked and { 135, 135, 135, 255 }
            or (sel and TINT[id] or { 255, 255, 255, 255 }) })
        t.lbl:SetStyle({ fontColor = locked and { 105, 105, 105, 255 }
            or ((sel and id == "trial") and C.white or C.ink) })
    end
    R.rankMetricRow:SetVisible(rankMode == "main")
    for id, tab in pairs(R.rankMetricTabs or {}) do
        tab.btn:SetStyle({ imageTint = id == rankMetric and rgba(C.gold) or { 255, 255, 255, 255 } })
    end
    local mode = rankMode
    local metric = mode == "main" and rankMetric or "layer"
    local counterRule = RankCounters.metrics[metric]
    R.rankHeaderName:SetStyle({ width = counterRule and "60%" or "40%" })
    R.rankHeaderValue:SetStyle({ width = counterRule and "28%" or "24%" })
    R.rankHeaderPower:SetVisible(not counterRule)
    R.rankHeaderValue:SetText(counterRule and counterRule.label or GD.TXT("rank_col_prog"))
    R.rankHeaderPower:SetText(counterRule and "" or GD.TXT("rank_col_attrs"))
    if counterRule then
        GD.UploadCounterRank(metric)
        GD.FetchCounterRank(metric, function(rows, myRank)
            if rankMode ~= mode or rankMetric ~= metric then return end
            local myValue = GD.main[counterRule.field] or 0
            if not rows then
                renderRankRows({ { name = GD.TXT("me"), value = myValue, self = true } }, nil, myValue, 0, metric, true)
            else
                renderRankRows(rows, myRank, myValue, 0, metric, false)
            end
        end)
        return
    end
    GD.UploadRank(mode)
    GD.FetchRank(mode, nil, function(rows, myRank)
        if rankMode ~= mode or (mode == "main" and rankMetric ~= "layer") then return end
        if not rows then
            local r2, myRank2, layer2, power2 = GD.buildRank(mode)
            renderRankRows(r2, myRank2, layer2, power2)
        else
            local myLayer, myPower = GD.myRankScore(mode)
            if not myRank then myRank = 0 end   -- 0=未上榜
            renderRankRows(rows, myRank, myLayer, myPower)
        end
    end)
end

--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
function M.RenderArenaRows(rows, message, myRank)
    R.arenaList:ClearChildren()
    R.arenaSummary:SetText(message or ("共 " .. tostring(#rows) .. " 名玩家"))
    for i, entry in ipairs(rows) do
        local bg = rgba(C.row)
        local rank = entry.rank or i
        if rank == 1 then bg = { 232, 184, 75, 220 }
        elseif rank == 2 then bg = { 160, 180, 200, 210 }
        elseif rank == 3 then bg = { 200, 140, 90, 210 } end
        if entry.self then bg = rgba(C.blue, 230) end
        local color = entry.self and C.white or (rank <= 3 and { 60, 45, 20, 255 } or { 235, 235, 235, 255 })
        local row = UI.Row { height = 96, alignItems = "center", backgroundColor = bg,
            borderRadius = 10, paddingLeft = 24, paddingRight = 24 }
        row:AddChild(UI.Label { text = tostring(rank), width = "12%", textAlign = "center", fontSize = 24, fontColor = color, fontWeight = "bold" })
        row:AddChild(UI.Label { text = entry.name or GD.TXT("player_fallback", tostring(entry.userId or "")),
            width = "38%", textAlign = "center", fontSize = 21, fontColor = color })
        row:AddChild(UI.Label { text = GD.fmtNum(entry.power or 0), width = "25%", textAlign = "center", fontSize = 20, fontColor = color })
        local cell = UI.Row { width = "25%", justifyContent = "center", alignItems = "center" }
        if entry.canChallenge and myRank and M.ArenaRules.showChallengeButton(myRank, rank, GD.cfg.arena) then
            local button = UI.Panel { width = 176, height = 60, backgroundImage = A.ui_dropdown_bg,
                backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
            button:AddChild(UI.Label { text = "挑战", fontSize = 22, fontColor = C.ink, fontWeight = "bold", pointerEvents = "none" })
            button.props.onClick = function()
                if (R.arenaScroll and R.arenaScroll.state.isDragging)
                    or (R.arenaPanAt and time:GetElapsedTime() - R.arenaPanAt < 0.2) then return end
                M.StartArenaChallenge(entry)
            end
            bindPressFeedback(button)
            cell:AddChild(button)
        end
        row:AddChild(cell)
        R.arenaList:AddChild(row)
    end
end

function M.RefreshArena()
    if not R.arenaList or not GD.main then return end
    M.RenderArenaRows({}, "竞技场服务尚未接入")
end

]====]
function M.RefreshAll()
    M.RefreshHeroHome()
    M.RefreshTop(); M.RefreshAttr(); M.RefreshEquip(); M.RefreshBag(); M.RefreshGemBag(); M.RefreshTasks()
    if pageShown == "rank" then M.RefreshRank() end
end

-- ============================================================================
-- 帧率显示
-- ============================================================================
function M.IsCutoutScreenLayout()
    -- 仅由玩家手动开启，不根据设备安全区自动切换。
    return GD.main ~= nil and GD.main.cutoutScreenLayout == true
end

function M.RefreshFpsLayout()
    if not R.fpsLabel or not R.waveBlock or not R.modeBtn then return end
    local fps = R.fpsLabel.props
    local task = R.taskRows and R.taskRows[1] and R.taskRows[1].panel.props
    R.fpsLabel:SetStyle({ left = W - 10 - fps.width,
        top = task and task.top + task.height + 8 or R.hudButtonBounds.top + R.hudButtonBounds.height + 8,
        textAlign = "center" })
end

function M.RefreshAdBuffIcons()
    if not R.adBuffIcons or not R.waveBlock then return end
    local wave = R.waveBlock.props
    local n = 0
    local state = ""
    local size = R.hudButtonBounds.height
    local stride, groupWidth = size + 8, size * 3 + 16
    for _, entry in ipairs(R.adBuffIcons) do
        local sec = GD.AdBuffSeconds(entry.kind)
        local visible = GD.session.mode == "main" and not battleTestActive and sec > 0
        state = state .. (visible and "1" or "0")
        entry.widget:SetVisible(visible)
        if visible then
            entry.widget:SetStyle({ left = wave.left + (wave.width - groupWidth) / 2 + n * stride, top = wave.top + wave.height + 8 })
            entry.sweep.cdP = GD.AdBuffCoverProgress(entry.kind)
            n = n + 1
        end
    end
    M.RefreshAdBuffDetail()
    if R.adBuffState ~= state then
        R.adBuffState = state
        if R.attrRows then M.RefreshAttr() end
        if R.taskRows then M.RefreshTasks() end
    end
end

function M.RefreshHudScreenLayout()
    if not R.waveBlock or not R.fpsLabel or not R.hudButtonBounds then return end
    local cutout = M.IsCutoutScreenLayout()
    local buttons = R.hudButtonBounds
    local width = R.waveBlock.props.width or 400
    local left = math.floor((W - width) / 2)
    local top = cutout and math.max(buttons.top + buttons.height + 10, GEO.sysTopInset + 10)
        or GEO.hudTop + HUD_PAD_TOP
    R.waveBlock:SetStyle({ left = left, top = top, width = width })
    R.waveLabel:SetStyle({ fontSize = cutout and 24 or 27 })
    M.RefreshFpsLayout()
    M.RefreshAdBuffIcons()
    if R.taskRows then M.RefreshTasks() end
    if R.speedCdBox then
        -- X3/GM 速度提示挪到窄面板右侧，避免压住移下来的回合信息。
        local cdTop=buttons.top+buttons.height
        R.speedCdBox:SetStyle({ left = cutout and left + width + 12 or 0, top = cdTop })
    end
    M.RefreshGmHitStopControls()
    M.RefreshTop()
end

function M.SetCutoutScreenLayout(enabled)
    if not GD.main then return false end
    local previous = GD.main.cutoutScreenLayout
    GD.main.cutoutScreenLayout = enabled == true
    if not GD.SaveSettingsNow() then
        GD.main.cutoutScreenLayout = previous
        M.ShowWarning("屏幕适配设置保存失败，请重试。", nil, nil, true)
        return false
    end
    M.RefreshHudScreenLayout()
    return true
end

--- 开/关帧率悬浮，并写入本机偏好（showFps 只存本地设置，不进云存档）
function M.SetFpsVisible(enabled)
    fpsEnabled = enabled == true
    fpsTimer = 0
    if R.fpsLabel then
        R.fpsLabel:SetVisible(fpsEnabled)
        if not fpsEnabled then R.fpsLabel:SetText("") end
    end
    if GD.main then
        GD.main.showFps = fpsEnabled
        GD.SaveSettingsNow()
    end
end

function M.IsFpsVisible() return fpsEnabled end

--- 每帧调用；实际只在 0.5 秒边界刷新数字。
--- time:GetFramesPerSecond() 是引擎平滑后的读数，比自己按 dt 计数稳。
local function updateFps(dt)
    if not fpsEnabled or not R.fpsLabel then return end
    fpsTimer = fpsTimer + math.max(0, dt)
    if fpsTimer < 0.5 then return end
    fpsTimer = fpsTimer % 0.5
    local ok, value = pcall(function() return time:GetFramesPerSecond() end)
    R.fpsLabel:SetText("FPS " .. tostring(math.floor(ok and tonumber(value) or 0)))
end

-- ============================================================================
-- 交互
-- ============================================================================
function M.ChangeAttr(id, delta)
    if M.rt and M.EquipmentEnabled() then gameToast('即时制不使用属性加点', {duration=1,variant='warning'}); return end
    local run = GD.session.run
    if delta > 0 then
        delta = math.min(delta, run.free)
        if delta <= 0 then gameToast(GD.TXT("toast_no_point"), { duration = 1, variant = 'warning' }) return end
    else
        if (run.alloc[id] or 0) + delta < 0 then return end
    end
    run.alloc[id] = (run.alloc[id] or 0) + delta
    run.free = run.free - delta
    GD.SaveNow()
    if battle then battle:applyPassives() end
    if GD.session.mode == "main" then GD.UploadRank("main") end   -- 加点影响战力 → 刷新主线榜
    M.RefreshAttr(); M.RefreshTop()
end

--- 批量加步长：点击时按当前剩余点数取（与按钮显示同步）
attrBulkStep = function(free)
    local bulk = GD.cfg.monsters.bulkAdd
    free = free or GD.session.run.free
    if free > 100000 then return 10000 end
    if free > 10000 then return 1000 end
    return (free > bulk.bigAbove) and bulk.bigStep or bulk.step
end

-- 属性 +/- 按钮长按连发：按住超过阈值后按节奏步进，松手/触点移出/点数耗尽即停
-- 长按结束后 onClick 延迟一帧恢复：同帧 click 派发早于 Update，恢复前 click 已被抑制跳过
local attrHoldPendingRestore = nil

clearAttrHold = function()
    local h = attrHold
    if not h then return end
    attrHold = nil
    if h.fired then attrHoldPendingRestore = h end   -- onClick 保持 nil，下一帧恢复
end

attrHoldTick = function(dt)
    if attrHoldPendingRestore then
        local r = attrHoldPendingRestore
        attrHoldPendingRestore = nil
        r.btn.props.onClick = r.click
    end
    if not attrHold then return end
    local h = attrHold
    -- 鼠标：按键松开即停（UI 层对移出按钮的 pointerUp 不保证送达，按下状态兜底）
    if h.mouse and input and not input:GetMouseButtonDown(MOUSEB_LEFT) then clearAttrHold() return end
    h.t = h.t + dt
    if h.t < GD.cfg.global.attrHoldDelaySec then return end
    if not h.fired then
        h.fired = true
        h.btn.props.onClick = nil   -- 抑制抬手后的 click，避免连发结束再重复 +1/-1
    end
    h.acc = (h.acc or 0) + dt
    if h.acc < GD.cfg.global.attrHoldRepeatSec then return end
    h.acc = 0
    local run = GD.session.run
    if h.dir > 0 then
        if run.free <= 0 then clearAttrHold() return end   -- 无可用点数，停止连发
    elseif (run.alloc[h.id] or 0) <= 0 then
        clearAttrHold() return                            -- 该属性已为 0，停止连发
    end
    M.ChangeAttr(h.id, h.dir == 10 and attrBulkStep() or h.dir)
end

--- 给 +/-/批量 按钮挂长按连发（dir=10 表示批量步长按剩余点数动态取）
attachAttrHold = function(btn, id, dir)
    btn.props.onPointerDown = function(ev)
        clearAttrHold()   -- 先结算上一个残留（含跨按钮场景）
        if attrHoldPendingRestore and attrHoldPendingRestore.btn == btn then
            btn.props.onClick = attrHoldPendingRestore.click
            attrHoldPendingRestore = nil
        end
        attrHold = { id = id, dir = dir, t = 0, acc = 0, fired = false, btn = btn,
                     click = btn.props.onClick,
                     mouse = (ev and ev.pointerType == "mouse") or false }
    end
    local function release()
        if attrHold and attrHold.btn == btn then clearAttrHold() end
    end
    btn.props.onPointerUp = release
    btn.props.onPointerCancel = release
end

function M.ResetAttr()
    if M.rt and M.EquipmentEnabled() then gameToast('即时制不使用属性加点', {duration=1,variant='warning'}); return end
    local run = GD.session.run
    local used = GD.allocUsed(run)
    for _, a in ipairs(GD.attrList) do run.alloc[a.id] = 0 end
    run.free = run.free + used
    GD.SaveNow()
    if battle then battle:applyPassives() end
    M.RefreshAttr(); M.RefreshTop()
    gameToast(GD.TXT("reset_confirm"), { duration = 1.4 })
end

function M.AutoSynth()
    local run = GD.session.run
    local consumed, produced = GD.autoSynthesize(run, SynthRng)
    if consumed == 0 then
        gameToast(GD.TXT("toast_no_synth"), { duration = 1.4, variant = 'warning' })
    else
        M.AfterSynth()
        gameToast(GD.TXT("toast_synth", consumed, #produced), { duration = 2 })
    end
end

function M.OnEquipChanged()
    GD.SaveNow()
    if battle then
        if M.rt and M.rt.core == battle then M.rt:syncEquippedSkillStates() end
        battle:applyPassives(); battle:syncUnlockedSkillStates()
    end
    M.RefreshEquip(); M.RefreshBag(); M.RefreshAttr(); M.RefreshTop()
    if pageShown == 'skill_tree' then M.SkillTreeUI.Refresh() end
    local run = GD.session.run
    ---@cast run any
    for slot = 1, GD.skillSlotCount() do
        local skill = GD.skillsById[(run.equip or {})[slot]]
        for _, entry in ipairs((run.gemSlots or {})[tostring(slot)] or {}) do
            local gem = GD.gemsById[GD.skillGemId(entry)]
            if gem and not GD.gemAppliesToSkill(gem, skill) then
                M.ShowWarning("第" .. slot .. "槽的" .. gem.name .. "暂不生效，点击该技能槽可查看并卸下", nil, nil, true)
                return
            end
        end
    end
end
function M.AfterSynth()
    M.CloseSkillTip()
    local run = GD.session.run
    if not battleTestActive then
        GD.TryAutoSynthesize(run, "skill", SynthRng)
        GD.TryAutoSynthesize(run, "gem", SynthRng)
    end
    run.autoSynthDirty = nil
    applyConfiguredAutoBuild(GD.session.run)
    GD.RequestCombatSave(run)
    if GD.session.mode == "trial" then GD.SaveTrial() end
    if battle then battle:applyPassives(); battle:syncUnlockedSkillStates() end
    M.RefreshEquip(); M.RefreshBag(); M.RefreshGemBag(); M.RefreshAttr(); M.RefreshTop()
end

function M.FlushAutoSynthesis()
    local run = GD.session.run
    if battleTestActive or not run or not run.autoSynthDirty then return end
    cancelActiveDrag()
    M.AfterSynth()
end

function M.ToggleMode()
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    if battleTestActive or arenaTestActive then return end
]====]
    -- 即时制主线没有极限试炼入口，也不执行该入口的模式切换。
    if M.rt or battleTestActive or adInFlight then return end
    if GD.session.mode == "main" then
        -- 解锁条件：主线最高层达到配置层数
        local need = assert(GD.cfg.modes.trial.unlockLayer, "trial 模式缺少 unlockLayer")
        if (GD.main.bestLayer or 0) < need then
            M.ShowWarning(GD.TXT("trial_locked_body", need), nil, nil, true)
            return
        end
        GD.SaveNow()
        local function enter()
            if M.PetUI.testState then M.GMEndPetTest() end
            if pageShown=='monster_atlas' then M.ShowPage('attr') end
            local resumed = M.TrialBackground.Take()
            if resumed then
                GD.session.mode, GD.session.run = "trial", resumed.run
                battle = resumed
                M.ApplyModeSpeed()
                M.BindBattleEvents()
            else
                GD.StartTrialRun()
                M.NewBattle()
            end
            M.InitScene(); rebuildMonsters(); M.RefreshAll()
        end
        -- 首次进入 → 玩法说明弹窗（确认后持久化 ack，不再提示）
        if not GD.trial.tipAck then
            M.ShowGameplayTips(nil, { trialIntro = true, onConfirm = function()
                GD.trial.tipAck = true
                GD.SaveTrial()
                enter()
            end })
        else
            enter()
        end
    else
        M.TrialBackground.Park(battle)
        GD.session.mode = "main"
        GD.session.run = GD.BuildMainRun()
        M.NewBattle(); M.InitScene(); rebuildMonsters(); M.RefreshAll()
    end
end

function M.EquipmentModalTop()
    for _,slot in ipairs(R.equipSlots or {}) do
        if slot:IsVisible() then
            local bounds=slot:GetAbsoluteLayoutForHitTest()
            if bounds and bounds.h>0 then return bounds.y+(SLOT_SIZE-SLOT_FRAME_SIZE)/2 end
        end
    end
    return GEO.slotsTop+SLOT_GEM_SPACE
end

function M.RefreshSkillGemAccess()
    if not R.skillTreeTab or not R.skillGemTab then return end
    local unlocked=GD.SkillGemUnlocked(GD.session.run)
    R.skillGemTab:SetVisible(unlocked)
    R.skillTreeTab:SetStyle({left=unlocked and 316 or 435})
end

-- 仅征战页重排共用控件，切页时还原布局与冷却遮罩，战斗状态不变。
function M.LayoutHome(id,tall)
    local home=id=="battle" and not not M.UsesHeroGear()
    if not R.homeProfile then return end
    R.homeProfile:SetVisible(home)
    local changed=R.compactHome~=home
    R.compactHome=home
    R.roomProgress.homeTop=home and require("hero_campaign_hud").homeTop*1.5 or nil
    R.roomProgress:SetStyle{left=home and 216 or 285}
    R.roomProgress:sync(M.rt)
    local bounds=R.hudButtonBounds
    for i,b in ipairs(R.combatButtons) do
        b:SetStyle{left=(home and 811 or bounds.left)+(i-1)*92,
            top=home and GEO.pageTop-48 or bounds.top}
    end
    R.speedCdBox:SetStyle{left=home and 620 or 0,top=home and GEO.pageTop-30 or bounds.top+bounds.height}
    R.autoStatsLabel:SetStyle{top=home and 269 or bounds.top+89}
    local regular=GEO.slotsTop+(tall and (tall.props.top-GEO.pageTop) or 0)
    R.equipArea:SetStyle{left=home and 18 or 0,top=home and GEO.pageTop-68 or regular,
        width=home and 770 or W,height=home and 110 or SLOTS_H,paddingTop=home and 0 or SLOT_GEM_SPACE,
        justifyContent=home and "flex-start" or "center",gap=home and 25 or SLOT_GAP}
    if not changed then return end
    local side=home and 90 or SLOT_SIZE
    local mask=home and 100 or CD_MASK_SIZE
    for i,slot in ipairs(R.equipSlots) do
        slot:SetStyle{width=side,height=side}
        local cd=R.slotCd[i]
        cd.overlay:SetStyle{left=(side-mask)/2,top=(side-mask)/2,width=mask,height=mask}
        cd.sweep:SetStyle{width=mask,height=mask}
        cd.text:SetStyle{fontSize=home and 32 or 40}
    end
    if M.UsesHeroGear() or R.shentongBar then M.RefreshEquip() end
end

function M.ShowPage(id,openSummon)
    if M.WarehouseUI then M.WarehouseUI.close() end
    if M.RiftUI then M.RiftUI.close() end
    if M.SpiritUI then M.SpiritUI.close() end
    if M.ActivityUI then M.ActivityUI.close();M.ActivityUI.tick(false) end
    if M.AutoUI then M.AutoUI.close() end
    if M.RealmUI then M.RealmUI.close() end
    require("hero_campaign_ui").clear()
    if R.root then require("hero_item_access_ui").close(R.root) end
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
    if id~='pet' and M.PetUI.guide then M.PetUI.CloseGuide() end
    local pt0 = time:GetElapsedTime()
    if battleTestActive and id ~= "battle_test" then M.StopBattleTest() end
    if id ~= pageShown then cancelActiveDrag(); M.CloseSkillTip() end
    if id ~= "attr" then
        for _, row in pairs(R.attrRows or {}) do row.flash:Stop() end
    end
    if M.EquipmentEnabled() and id~='equipment' then M.EquipmentPage.Close() end
    if M.EquipmentUI and id~='bag' then M.EquipmentUI.CloseBagDialogs() end
    if id ~= 'skill_tree' then
        M.SkillPointFly.Clear(R.skillPointFlights)
        R.pendingSkillPointFlights={}
        M.SkillTreeUI.CancelPendingPoints()
    end
    pageShown = id
    if R.page_camp then
        R.page_camp:SetVisible(id=="camp")
        if id=="camp" then M.ShowCamp() end
    end
    if R.page_shentong then
        R.page_shentong:SetVisible(id=="shentong")
        if id=="shentong" then
            local ctx=require("hero_skill_ui").show(R.page_shentong,{
                access=M.HeroEquipmentOptions(),
                tip=function(s) M.ShowWarning(s,nil,nil,true) end,
                confirm=M.ShowChoice,refresh=function()
                    if battle and battle.heroGear then require("hero_skill_battle").sync(battle) end
                    M.RefreshAll()
                end,renderSlices=M.RenderPageSlices})
            if openSummon=="runeSummon" and ctx.view.runeOpen then require("hero_rune_ui").summon(ctx) end
        else R.page_shentong:ClearChildren() end
    end
    if R.atlasSceneDismiss then R.atlasSceneDismiss:SetVisible(id == "monster_atlas") end
    -- The evolution prototype is taller than the original pages. Keep the
    -- equipped combat slots above its frame instead of clipping their bottom.
    if R.equipArea then
        local tall=(id=='evolution' and R.page_evolution)
        M.LayoutHome(id,tall)
    end
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    for _, pid in ipairs({ "attr", "skill", "gem", "rank", "arena", "battle_test", "battle_test_scenarios", "battle_test_custom", "auto_push_settings" }) do
]====]
    for _, pid in ipairs({ "battle", "attr", "bag", "pet", "skill", "skill_tree", "gem", "rank", "evolution", "monster_atlas", "battle_test", "battle_test_scenarios", "battle_test_custom", "auto_push_settings" }) do
        if R["page_" .. pid] then
            R["page_" .. pid]:SetVisible(pid == id or (pid=='skill_tree' and id=='gem'))
        end
    end
    M.RefreshHeroPanel()
    M.SkillTreeUI.SetTreeContentVisible(id=='skill_tree')
    M.RefreshSkillGemAccess()
    if R.skillTreeTab and R.skillGemTab then
        R.skillTreeTab:SetStyle{backgroundColor=id=='skill_tree' and {195,66,42,255} or {248,230,201,255},
            borderColor=id=='skill_tree' and {135,50,27,255} or {169,127,84,255},
            backgroundGradient={type='linear',direction='to-bottom',
                from=id=='skill_tree' and {232,107,75,255} or {255,247,230,255},
                to=id=='skill_tree' and {173,47,31,255} or {231,201,160,255}}}
        R.skillGemTab:SetStyle{backgroundColor=id=='gem' and {195,66,42,255} or {248,230,201,255},
            borderColor=id=='gem' and {135,50,27,255} or {169,127,84,255},
            backgroundGradient={type='linear',direction='to-bottom',
                from=id=='gem' and {232,107,75,255} or {255,247,230,255},
                to=id=='gem' and {173,47,31,255} or {231,201,160,255}}}
        R.skillTreeTabLabel:SetStyle{fontColor=id=='skill_tree' and {255,255,255,255} or C.ink}
        R.skillGemTabLabel:SetStyle{fontColor=id=='gem' and {255,255,255,255} or C.ink}
    end
    local pt1 = time:GetElapsedTime()
    local group={camp="camp",bag="camp",equipment="camp",pet="camp",skill_tree="skill",gem="skill",shentong="skill",
        rank="town",evolution="town",monster_atlas="adventure"}
    R.selectTab(group[id] or "battle")
    M.RefreshHeroHome()
    M.RefreshTasks()
    local pt2 = time:GetElapsedTime()
    if id == "rank" then M.RefreshRank() end
    if id=='evolution'then M.EvolutionUI.OnShown()end
    if id=='pet'then M.PetUI.OnShown()end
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
        if R.refreshBuildSettings then R.refreshBuildSettings() end
        refreshTelemetryLabels()
    end
    print(string.format("[perf] ShowPage(%s) visible=%.1fms tabs=%.1fms refresh=%.1fms total=%.1fms",
        id, (pt1 - pt0) * 1000, (pt2 - pt1) * 1000,
        (time:GetElapsedTime() - pt2) * 1000, (time:GetElapsedTime() - pt0) * 1000))
end

-- ============================================================================
-- 战斗事件
-- ============================================================================

-- 单位 → Spine 控件映射（主角 + 怪物），动画播放统一从这里取
-- who.__isPlayer 时用 R.heroSpine，否则用 who._spine
local function unitSpine(who)
    if who and who.__isPlayer then return R.heroSpine end
    return who and who._spine
end

function M.BuildGmHitStopControls(top)
    if not showGmSettings() or not CloudSave.IsGM() then return end
    local panel = UI.Panel {id="gm_hit_stop_controls",position="absolute",left=36,top=196,
        width=274,height=78,gap=4,pointerEvents="box-none"}
    local row = UI.Row {width=274,height=50,gap=8,alignItems="center"}
    local field = UI.TextField {id="gm_hit_stop_frames",value=M.GMHitStop.draft,placeholder="0–60",maxLength=2,
        width=136,height=50,fontSize=24,textColor={0,0,0,255},cursorColor={0,0,0,255},
        placeholderColor={110,100,80,255},backgroundColor={255,246,220,245},
        borderColor=rgba(C.gold),borderWidth=2,borderRadius=7,paddingHorizontal=10,
        onChange=function(_,value) M.GMHitStop.draft=value end,
        onSubmit=function() M.ConfirmGmHitStop() end}
    row:AddChild(field)
    row:AddChild(UI.Label {text="帧",width=26,height=40,fontSize=22,fontColor=rgba(C.white),
        textAlign="center",textStroke={width=2,color="#17232e"}})
    local confirm = UI.Button {id="gm_hit_stop_confirm",text="确认",width=96,height=50,fontSize=22,
        backgroundColor=rgba(C.blue),fontColor=rgba(C.white),borderRadius=7,onClick=M.ConfirmGmHitStop}
    bindPressFeedback(confirm)
    row:AddChild(confirm);panel:AddChild(row)
    local status = UI.Label {id="gm_hit_stop_status",text="",width=274,height=24,fontSize=18,
        fontColor=rgba(C.white),backgroundColor={0,0,0,150},borderRadius=5,
        textAlign="center",whiteSpace="nowrap",pointerEvents="none"}
    panel:AddChild(status);panel:SetVisible(false);top:AddChild(panel)
    R.gmHitStopPanel,R.gmHitStopField,R.gmHitStopStatus=panel,field,status
end

function M.RefreshGmHitStopControls()
    if not R.gmHitStopPanel then return end
    local visible=showGmSettings() and CloudSave.IsGM() and M.GMHitStop.enabled
    R.gmHitStopPanel:SetVisible(visible)
    if not visible then return end
    local bounds=R.hudButtonBounds
    local top=bounds.top+bounds.height+10
    if M.IsCutoutScreenLayout() and R.waveBlock then
        top=math.max(top,R.waveBlock.props.top+R.waveBlock.props.height+10)
    end
    R.gmHitStopPanel:SetStyle({left=bounds.left+24,top=top})
    if R.speedCdBox and not M.IsCutoutScreenLayout() then
        R.speedCdBox:SetStyle({left=bounds.left+310,top=top})
    end
    local active=battle and battle.hitStopFrames
    local cfg=GD.cfg.global.combatFeedback
    local text=active~=nil and ("当前"..active.."帧")
        or string.format("普%g / 暴%g帧",cfg.basicHitStopMs*60/1000,cfg.criticalHitStopMs*60/1000)
    local pending=M.GMHitStop.confirmed
    if pending~=nil and pending~=active then text=text.." · 下场"..pending.."帧" end
    R.gmHitStopStatus:SetText(text)
end

function M.SetGmHitStopAdjust(enabled)
    if not showGmSettings() or not CloudSave.IsGM() then return false end
    M.GMHitStop.enabled=enabled==true
    M.RefreshHudScreenLayout()
    return true
end

function M.ConfirmGmHitStop()
    if not showGmSettings() or not CloudSave.IsGM() or not M.GMHitStop.enabled then return false end
    local raw=R.gmHitStopField and R.gmHitStopField:GetValue() or M.GMHitStop.draft
    local digits=tostring(raw or ""):match("^%s*(%d+)%s*$")
    local frames=digits and tonumber(digits)
    if not frames or frames>60 then
        gameToast("请输入0–60的整数帧数，0为关闭顿帧。",{duration=2,variant='warning'})
        return false
    end
    M.GMHitStop.confirmed=frames
    M.GMHitStop.draft=tostring(frames)
    if R.gmHitStopField then R.gmHitStopField:SetValue(M.GMHitStop.draft) end
    M.RefreshGmHitStopControls()
    gameToast("顿帧"..frames.."帧，下一波战斗生效。",{duration=1.8})
    return true
end

function M.ApplyGmHitStopForWave()
    if not battle then return end
    battle.hitStopFrames=showGmSettings() and CloudSave.IsGM() and M.GMHitStop.enabled
        and M.GMHitStop.confirmed or nil
    M.RefreshGmHitStopControls()
end

-- 停顿只作用于碰撞双方，按实际时间保留，避免高倍速下短于一个显示帧。
function M.PauseImpact(who, target, critical, action)
    -- 远程施法及技能演示保留受击/白闪，不继承普攻或反击的碰撞顿帧。
    if M.skillEffectDemo or (not M.rt and battle and battle.pendingCast) then return end
    local cfg = GD.cfg.global.combatFeedback
    local frames=battle and battle.hitStopFrames
    if not cfg.enabled and frames==nil then return end
    local seconds=frames~=nil and frames/60 or (critical and cfg.criticalHitStopMs or cfg.basicHitStopMs)/1000
    if seconds <= 0 then return end
    R.hitStops = R.hitStops or {}
    local paused = false
    -- 即时制只停受击者骨骼，战斗时钟、飞剑、背景和其他角色继续运行。
    for _, unit in ipairs(M.rt and {target} or {who, target}) do
        local sp = unitSpine(unit)
        if sp then
            R.hitStops[sp] = math.max(R.hitStops[sp] or 0, seconds)
            sp:SetSpeed(0)
            paused = true
        end
    end
    local active = action or (battle and battle.action)
    if paused and active then
        active.hitStopRemaining = math.max(active.hitStopRemaining or 0, seconds * GameSpeed)
        active.hitStopSpeed = GameSpeed
    end
end

function M.UpdateHitStops(dt)
    local active = battle and battle.action
    if active and active.hitStopSpeed and (active.hitStopRemaining or 0) > 0 then
        active.hitStopRemaining = active.hitStopRemaining * GameSpeed / active.hitStopSpeed
        active.hitStopSpeed = GameSpeed
    end
    for sp, remaining in pairs(R.hitStops or {}) do
        remaining = remaining - math.max(0, dt)
        if remaining <= 0 then
            R.hitStops[sp] = nil
            gameSpineSpeedOn(sp)
        else
            R.hitStops[sp] = remaining
        end
    end
end

-- TEMP 渲染阶段闪白探针（诊断完删）：分别累计槽位表构建、槽位染色、Spine 实际绘制耗时。
-- 只用已验证可用的 time:GetElapsedTime；白闪成本在渲染阶段，逻辑阶段探针测不到。
M.flashProbe = {spines = 0, buildMs = 0, tintMs = 0, drawMs = 0, restoreMs = 0, reportAt = 0}

-- 普通颜色是乘法染色，白色不会提亮贴图；双色 dark tint 才能填白不透明轮廓。
-- 插槽覆盖保留到渲染队列消费完毕，下次动画更新前还原；受击轨道清除内置红染。
function M.PrepareSpineFeedback(spine)
    if spine._feedbackRender then return end
    spine._feedbackRender = true
    local render, update = spine.Render, spine.Update
    function spine:RestoreFlashColors()
        if not self._whiteFlashNeedsRestore then return end
        local probeStarted = time:GetElapsedTime()
        for _, entry in ipairs(self._whiteFlashSlots or {}) do
            if entry.saved then
                -- 与染色侧对称：普通色未被改写的槽位不必写回。
                if not entry.neutralColor then
                    entry.slot:SetColor(entry.r, entry.g, entry.b, entry.a)
                end
                entry.slot:SetDarkColor(entry.dr, entry.dg, entry.db)
                entry.saved = false
            end
        end
        M.flashProbe.restoreMs = M.flashProbe.restoreMs + (time:GetElapsedTime() - probeStarted) * 1000
        self._whiteFlashNeedsRestore = false
    end
    function spine:Update(dt)
        self:RestoreFlashColors()
        self._realtimeHit = M.RealtimeHitFeedback.Update(self._realtimeHit, dt, R.hitStops and R.hitStops[self])
        local before = not self._whiteFlashIndependent and self._whiteFlashRemaining
            and self:GetTrackTime(self._whiteFlashTrack or 0)
        update(self, dt)
        if self._whiteFlashIndependent and self._whiteFlashRemaining then
            local advanced = math.max(0, dt) * math.max(0, self.props.speed or 1)
            self._whiteFlashRemaining = math.max(0, self._whiteFlashRemaining - advanced)
            self._hitFlashStrength = self._whiteFlashRemaining / (self._whiteFlashDuration or GD.cfg.global.hitFlashSec)
            if self._whiteFlashRemaining <= 0 then self._whiteFlashIndependent = false end
        elseif before and self._whiteFlashRemaining then
            local advanced = math.max(0, self:GetTrackTime(self._whiteFlashTrack or 0) - before)
            self._whiteFlashRemaining = math.max(0, self._whiteFlashRemaining - advanced)
            self._hitFlashStrength = self._whiteFlashRemaining / GD.cfg.global.hitFlashSec
        end
    end
    spine:SetStartListener(function(track, animation)
        if track == 1 and animation == GD.cfg.monsters.spine.animPlayer.hurt then
            spine._overlayHurt = true
            spine._neutralHurt = true
            spine._whiteFlashTrack = 1
            spine._whiteFlashRemaining = GD.cfg.global.hitFlashSec
            spine._hitFlashStrength = 1
            return
        end
        if track ~= 0 then return end
        spine._currentAnimation = animation
        spine._completedAnimation = nil
        spine._neutralHurt = spine._overlayHurt or animation == GD.cfg.monsters.spine.animMonster.hurt or animation == GD.cfg.monsters.spine.animPlayer.hurt
        if spine._neutralHurt then
            if not spine._overlayHurt then
                spine._whiteFlashTrack = 0
                spine._whiteFlashRemaining = GD.cfg.global.hitFlashSec
                spine._hitFlashStrength = 1
            end
        elseif animation ~= GD.cfg.monsters.spine.animMonster.die and not spine._whiteFlashIndependent then
            spine._whiteFlashRemaining = nil
            spine._hitFlashStrength = 0
        end
    end)
    spine:SetEndListener(function(track, animation)
        if track == 1 and animation == GD.cfg.monsters.spine.animPlayer.hurt and not spine._whiteFlashIndependent then
            spine._overlayHurt = false
            spine._neutralHurt = false
            spine._whiteFlashRemaining = nil
            spine._hitFlashStrength = 0
        end
    end)
    spine:SetCompleteListener(function(track, animation)
        if track == 0 and spine._currentAnimation == animation then
            spine._completedAnimation = animation
            if not M.rt and spine == R.heroSpine and animation == GD.cfg.monsters.spine.animPlayer.attack and R.jinzhaPendingTarget then
                R.jinzhaFireReady, R.jinzhaPendingTarget = R.jinzhaPendingTarget, nil
            end
        end
    end)
    local function draw(self,nvg)
        local slot = self == R.heroSpine and self.spineInstance_:FindSlot('wuqi01') or nil
        local pc = self == R.heroSpine and M.rt and battle and battle.pendingCast --[[@as any]]
        local skill = pc and pc.sk --[[@as any]]
        local tint = pc and not pc.struck and require('jinzha_sword_effect').SkillTint(skill.familyId)
        local weapon = tint and self.spineInstance_:FindSlot('wuqi00') or nil
        local wr,wg,wb,wa
        if weapon and weapon:IsValid() then
            wr,wg,wb,wa=weapon:GetColor()
            weapon:SetColor(wr*tint[1]/255,wg*tint[2]/255,wb*tint[3]/255,wa)
        end
        if slot and slot:IsValid() then
            local r,g,b,a=slot:GetColor()
            slot:SetColor(r,g,b,0); render(self,nvg); slot:SetColor(r,g,b,a)
        else render(self,nvg) end
        if weapon and weapon:IsValid() then weapon:SetColor(wr,wg,wb,wa) end
    end
    function spine:Render(nvg)
        self:RestoreFlashColors()
        local strength = self._hitFlashStrength or 0
        if strength <= 0 and not self._neutralHurt then draw(self,nvg); return end
        local probe = M.flashProbe
        local probeStarted = time:GetElapsedTime()
        probe.spines = probe.spines + 1
        local slots = self._whiteFlashSlots
        if not slots then
            slots = {}
            for _, name in ipairs(self:GetSlotNames() or {}) do
                if not name:lower():find("shadow", 1, true) then
                    local slot = self.spineInstance_:FindSlot(name)
                    if slot and slot:IsValid() then slots[#slots + 1] = {slot = slot} end
                end
            end
            self._whiteFlashSlots = slots
            probe.buildMs = probe.buildMs + (time:GetElapsedTime() - probeStarted) * 1000
            probeStarted = time:GetElapsedTime()
        end
        for _, entry in ipairs(slots) do
            local slot = entry.slot
            entry.r, entry.g, entry.b, entry.a = slot:GetColor()
            entry.dr, entry.dg, entry.db = slot:GetDarkColor()
            entry.dr, entry.dg, entry.db = entry.dr or 0, entry.dg or 0, entry.db or 0
            entry.saved = true
            -- 底色为纯白时向白插值仍是纯白，普通色通道可整条跳过（含还原）。
            -- _neutralHurt 需强制覆盖为纯白，不可跳过。
            entry.neutralColor = not self._neutralHurt
                and entry.r == 1 and entry.g == 1 and entry.b == 1
            if not entry.neutralColor then
                local r, g, b = entry.r, entry.g, entry.b
                if self._neutralHurt then r, g, b = 1, 1, 1 end
                slot:SetColor(r + (1 - r) * strength, g + (1 - g) * strength,
                    b + (1 - b) * strength, entry.a)
            end
            slot:SetDarkColor(entry.dr + (1 - entry.dr) * strength,
                entry.dg + (1 - entry.dg) * strength, entry.db + (1 - entry.db) * strength)
        end
        probe.tintMs = probe.tintMs + (time:GetElapsedTime() - probeStarted) * 1000
        self._whiteFlashNeedsRestore = true
        probeStarted = time:GetElapsedTime()
        draw(self,nvg)
        probe.drawMs = probe.drawMs + (time:GetElapsedTime() - probeStarted) * 1000
    end
end

function M.StartRealtimeHitFeedback(unit, critical)
    if not M.rt then return end
    local sp = unitSpine(unit)
    M.FlashCombatSpine(sp,critical)
end

function M.FlashCombatSpine(sp,critical)
    if not sp then return end
    sp._realtimeHit = M.RealtimeHitFeedback.Start(critical)
    sp._whiteFlashIndependent = true
    sp._whiteFlashDuration = M.RealtimeHitFeedback.flashDuration
    sp._whiteFlashRemaining = sp._whiteFlashDuration
    sp._hitFlashStrength = 1
end

function M.ResetImpactFeedback()
    local stops = R.hitStops or {}
    R.hitStops = {}
    for sp in pairs(stops) do gameSpineSpeedOn(sp) end
    R.rtLunge = {}   -- 清掉未完成的前冲，避免重建/切模式后残留位移
end

local function locomotionAnimation(who)
    local config = who.__isPlayer and GD.cfg.monsters.spine.animPlayer or GD.cfg.monsters.spine.animMonster
    -- 即时制御剑推进时保持站姿；怪物仍按自身移动状态切换动作。
    if who.__isPlayer and M.rt and R.heroSword then return config.idle end
    local moving = M.rt and ((who.__isPlayer and M.rt._playerMoving)
        or (not who.__isPlayer and who.rt and who._rtVisualMoving and who.alive))
    return moving and config.move or config.idle
end

-- 一次性动作结束后回到当前移动或待机状态。
local function playAnim(who, animName)
    local sp = unitSpine(who)
    if not sp or not animName or animName == "" then return end
    pcall(function()
        local playerAnim = GD.cfg.monsters.spine.animPlayer
        local hurt = animName == GD.cfg.monsters.spine.animMonster.hurt or animName == playerAnim.hurt
        -- 即时制我方受击只触发独立白闪，不改变任何动作轨道。
        if M.rt and who.__isPlayer and hurt then
            sp._whiteFlashIndependent = true
            sp._whiteFlashRemaining = GD.cfg.global.hitFlashSec
            sp._hitFlashStrength = 1
            return
        end
        if hurt then
            local names = sp._animNamesCache
            if not names then names = sp:GetAnimationNames() or {}; sp._animNamesCache = names end
            for _, previous in ipairs(names) do sp:SetMix(previous, animName, 0) end
        end
        local realtimePlayerAttack = M.rt and who.__isPlayer and animName == playerAnim.attack
        local fastAttack = realtimePlayerAttack and GameSpeed > 1
        if realtimePlayerAttack then
            local previous = sp._currentAnimation or playerAnim.idle
            if previous == playerAnim.idle or previous == playerAnim.move or previous == playerAnim.attack then
                -- 倍速下默认混合可能只剩一帧，把上一动作的持枪姿势叠在攻击起手上。
                sp:SetMix(previous, animName, fastAttack and 0 or sp.props.defaultMix)
            end
        end
        sp:SetAnimation(animName, false)
        -- 即时制主角动作结束后由当前位移决定后续动画，避免提前排入过期的待机。
        if not (M.rt and who.__isPlayer) then
            sp:AddAnimation(locomotionAnimation(who), true)
        end
        -- 立即应用切入后的姿势，避免本帧继续渲染上一动作。
        if hurt or fastAttack then sp:Update(0) end
    end)
end

-- 按"语义动作"（attack/hurt）从对应动画表取动画名播放（主角/怪物表分开配置）
-- 攻击/施法动画：把真实时长回填给 battle（驱动状态机等动画播完再收招回位）
-- 返回动画时长（秒），资源缺失返回 nil
local function playAct(who, kind)
    local sp = GD.cfg.monsters.spine
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    local anim = ((who.__isPlayer or who.__arenaPlayer) and sp.animPlayer or sp.animMonster)[kind]
]====]
    local anim = (who.__isPlayer and sp.animPlayer or sp.animMonster)[kind]
    playAnim(who, anim)
    local dur = nil
    local w = unitSpine(who)
    if w then
        pcall(function() dur = w:GetAnimationDuration(0) end)
        if not dur or dur <= 0 then dur = nil end
    end
    if kind == "attack" then
        -- 碰撞声由 onAttackImpact 在成功命中时播放；起手与闪避不提前播放。
        local act = battle and battle.action
        if act and act.who == who and dur then act.atkDur = dur end
    elseif kind == "skill" then
        -- 施法攻击音效（技能仅主角释放）
        Audio.PlaySfx("skill_cast")
        local pc = battle and battle.pendingCast
        if pc and not pc.struck and dur then pc.dur = dur end
    elseif kind == "hurt" and who.__isPlayer then
        -- 受击音效：仅主角（怪物受击/死亡只有动画，不出声）
        Audio.PlaySfx("player_hit")
    end
    return dur
end

local retryCountdown = nil

function M.BindBattleEvents()
    battle.events.onAttackImpact = function(who, target, critical, action)
        -- 主角受击已有 player_hit，避免同一次碰撞叠两条相近的声音。
        if not target.__isPlayer then Audio.PlaySfx("attack_basic") end
        M.PauseImpact(who, target, critical, action)
    end
    battle.events.onWave = function(w, tier, mons)
        M.ApplyGmHitStopForWave() -- 只在新波次读取已确认的值，当前波不受编辑影响。
        if not battleTestActive then
            autoWaveDamage = 0
        end
        rebuildMonsters(); M.RefreshTop()
        if battleTestActive then
            local names = {}
            for _, mon in ipairs(mons or {}) do names[#names + 1] = string.format("%s 生命%s 攻击%s 防御%s",
                mon.name, GD.fmtNum(mon.maxHp), GD.fmtNum(mon.atk), GD.fmtNum(mon.def)) end
            appendBattleTestLog(string.format("第%d波开始（%s）：%s", w, GD.waveTypeLabel(tier), table.concat(names, "；")))
        end
    end
    battle.events.onMonsterHurt = function(m, dmg, sourceName, critical)
        if battleTestActive then
            appendBattleTestLog(string.format("%s 对 %s 造成 %s 点伤害，剩余生命 %s/%s",
                sourceName or "我方", m.name, GD.fmtNum(dmg), GD.fmtNum(math.max(0, m.hp)), GD.fmtNum(m.maxHp)))
        end
        if m._w and m._w:IsVisible() then
            playAct(m, "hurt")   -- 受击动画（若同帧死亡，onKill 的 die 会覆盖轨道）
            M.StartRealtimeHitFeedback(m, critical)
            m._w.props.hpFill:SetStyle({ width = math.max(0, math.floor((m.hp / m.maxHp) * m._w.props.hpW)) })
            M.SpawnCombatFloat(m, dmg, critical and "critical" or "damage")
        end
    end
    battle.events.onDamage = function(m, dmg, sourceName, fromPlayer)
        if not battleTestActive and fromPlayer then
            autoWaveDamage = autoWaveDamage + math.max(0, dmg or 0)
        end
    end
    battle.events.onSkillPoint = function(count,monster,firstUnlock)
        local from=monster and monster._w and monster._w:GetAbsoluteLayoutForHitTest()
        local switchToSkills=firstUnlock and not M.UsesHeroGear()
        local animate=(switchToSkills or pageShown=='skill_tree') and from and from.w>0 and from.h>0
        if animate then M.SkillTreeUI.BeginPendingPoints(count) end
        if firstUnlock then
            local tab=R.tabBtns and R.tabBtns.skill
            if tab then
                if tab.ic then tab.ic:SetStyle{opacity=1,imageTint={255,255,255,255}} end
            end
            M.RefreshEquip()
            if battle then battle:applyPassives(); battle:syncUnlockedSkillStates() end
            -- 新主线留在征战页，避免解锁技能树后挡住首通奖励及后续掉落。
            if switchToSkills then M.ShowPage('skill_tree') else M.RefreshSkillRedDot() end
        else
            M.SkillTreeUI.RefreshPoints()
            if pageShown=='skill_tree' and not dragCtx:IsDragging() then M.SkillTreeUI.Refresh() end
        end
        if animate then
            R.pendingSkillPointFlights=R.pendingSkillPointFlights or {}
            R.pendingSkillPointFlights[#R.pendingSkillPointFlights+1]={
                x=from.x+from.w/2,y=from.y+from.h/2,count=count,elapsed=0,layoutFrames=0}
        end
        if not battleTestActive then gameToast('获得技能点 ×'..tostring(count),{duration=2}) end
    end
    battle.events.onKill = function(m)
        if not battleTestActive and not R.activity then
            GD.RecordMainRankEvent("kills")
            applyConfiguredAutoBuild(battle.run)
            local stats = GD.main.autoPushStats or { deaths = 0, kills = 0 }
            GD.main.autoPushStats = stats
            stats.kills = (stats.kills or 0) + 1
            GD.RequestCombatSave(battle.run)
            if GD.main.cloudSaveMode == "kill" then CloudSave.Push("auto") end
            refreshAutoStatsHud()
        end
        appendBattleTestLog("击败 " .. m.name)
        -- 击杀反馈：尸体淡出隐藏（不再残留挡画面）
        -- 属性点奖励已加到 run.free 并即时刷新面板数字，不额外做绿色飘字（易与治疗/伤害混淆）
        if m._w and m._w:IsVisible() then
            m._w.props.hpFill:SetStyle({ width = 0 })
            -- 死亡：播 die 动画（不循环），按动画真实时长播完再淡出隐藏
            local die = GD.cfg.monsters.spine.animMonster.die
            local dieDur = 0.9
            if m._spine and die then
                pcall(function() m._spine:SetAnimation(die, false) end)
                local d = nil
                pcall(function() d = m._spine:GetAnimationDuration(0) end)
                if d and d > 0 then dieDur = d end
            end
            -- 前 60% 保持完全显示（die 动画本体），后 40% 淡出；由逻辑时钟驱动，与 Spine 倍速同步。
            m._deathVisual = { elapsed = 0, duration = dieDur, hold = 0.6 }
        end
        -- 每杀一只怪立即刷新属性点显示（剩余点数 + 顶部汇总）
        if R.activity then return end
        M.RefreshAttr()
        M.RefreshTop()
    end
    battle.events.onMonsterAtlasDrop = function()
        if pageShown=='monster_atlas' then M.MonsterAtlasUI.Refresh(false) end
    end
    battle.events.onWaveClear = function(w)
        if not battleTestActive then
            local rounds = math.max(1, math.floor(tonumber(battle.waveRound) or 0))
            autoWaveDamagePerRound = math.floor(autoWaveDamage / rounds)
            local stats = GD.main.autoPushStats or { deaths = 0, kills = 0 }
            GD.main.autoPushStats = stats
            stats.lastWaveDamagePerRound = autoWaveDamagePerRound
            GD.RequestCombatSave(battle.run)
            if GD.session.mode == "main" then GD.UploadCounterRank("kills") end
            if GD.main.cloudSaveMode == "wave" then CloudSave.Push("auto") end
            refreshAutoStatsHud()
        end
        appendBattleTestLog("清理完第" .. w .. "波")
    end
    battle.events.onUnitAttackStart = function(who)
        if who.__isPlayer then
            R.jinzhaPendingTarget = (M.rt and M.rt:frontMonster()) or (battle.action and battle.action.target)
        end
        if battleTestActive then
            local target = battle.action and battle.action.target
            appendBattleTestLog((who.__isPlayer and "玩家" or who.name) .. " 对 " ..
                (target and (target.__isPlayer and "玩家" or target.name) or "目标") .. " 发动普攻")
        end
        playAct(who, "attack")
        -- 即时制：出手瞬间给攻击者一段短前冲（sin 半波），让双方各自独立 CD
        -- 的并行出手在画面上「同时看得见」，而不是只靠骨骼动画区分。
        if M.rt then
            R.rtLunge = R.rtLunge or {}
            R.rtLunge[who] = 0
        end
    end
    battle.events.onComboAttackStart = function(who, action)
        showCombatIcon(who, "combotext", action)
    end
    battle.events.onAttackAnimationEnd = function(who, action)
        clearCombatIconsForAction(action)
        if not action.struck then
            if who and who.__isPlayer and battle.state == "dead" then return end
            local spine = unitSpine(who)
            if spine then spine:SetAnimation(locomotionAnimation(who), true) end
        end
    end
    battle.events.onCounter = function(counterer, target)
        if battleTestActive then appendBattleTestLog((counterer.__isPlayer and "玩家" or counterer.name) ..
            " 反击 " .. (target and (target.__isPlayer and "玩家" or target.name) or "攻击者")) end
        if counterer then playAct(counterer, "attack") end
    end
    battle.events.onCombo = function(who)
        local message = (who and who.__isPlayer and "玩家" or "单位") .. "触发连击（追加普攻）"
        appendBattleTestLog(message)
        if not battleTestActive and R.logLabel then R.logLabel:SetText(message) end
    end
    battle.events.onCritical = function(who, target, dmg, action)
        showCombatIcon(who, "crittext", action)
        local attacker = who and (who.__isPlayer and "玩家" or who.name) or "单位"
        local victim = target and (target.__isPlayer and "玩家" or target.name) or "目标"
        appendBattleTestLog(string.format("%s 暴击命中 %s，造成 %s 点伤害", attacker, victim, GD.fmtNum(dmg)))
    end
    -- 闪避表现：目标快速后移并归位（Spine 无 dodge 轨道，纯位移驱动；t 在 Update 推进）
    battle.events.onUnitDodge = function(target)
        appendBattleTestLog((target and (target.__isPlayer and "玩家" or target.name) or "目标") .. "触发闪避")
        if target and target ~= battle.player and not (target._w and target._w:IsVisible()) then return end
        showCombatIcon(target, "dodgetext", nil, true)
        R.dodges = R.dodges or {}
        R.dodges[target] = 0
    end
    battle.events.onPlayerHurt = function(dmg, sourceName, critical)
        appendBattleTestLog(string.format("%s 对玩家造成 %s 点伤害，剩余生命 %s/%s",
            sourceName or "敌方", GD.fmtNum(dmg), GD.fmtNum(math.max(0, battle.player.hp)), GD.fmtNum(battle.player.maxHp)))
        playAct({ __isPlayer = true }, "hurt")
        M.StartRealtimeHitFeedback(battle.player, critical)
        M.SpawnCombatFloat(battle.player, dmg, critical and "hurtCritical" or "hurt")
    end
    battle.events.onPlayerHeal = function(h)
        appendBattleTestLog("玩家恢复 " .. GD.fmtNum(h) .. " 点生命")
        M.SpawnCombatFloat(battle.player, h, "heal")
    end
    battle.events.onShield = function(s)
        appendBattleTestLog("玩家获得护盾 " .. GD.fmtNum(s))
        M.SpawnCombatFloat(battle.player, s, "shield")
    end
    battle.events.onSkillCast = function(slot, sk)
        appendBattleTestLog("玩家释放技能槽" .. slot .. "：" .. sk.name)
        if battleTestActive then
            local damaging = false
            for _, effect in ipairs(sk.effects or {}) do
                if effect.type == "direct_damage" or effect.type == "lifesteal_damage" then damaging = true; break end
            end
            if not damaging then appendBattleTestLog(sk.name .. "为辅助技能，本次施法不直接造成伤害") end
        end
        local q = GD.qById[GD.skillsById[sk.id].quality]
        M.ShowSkillShout(sk.name, q.rgba)
    end
    battle.events.onControlApplied = function(control, target, duration)
        local names = { stun = "眩晕", silence = "沉默", bleed = "流血" }
        appendBattleTestLog((target and target.name or "目标") .. "受到" .. (names[control] or tostring(control)) ..
            "效果，持续" .. tostring(duration or 1))
    end
    battle.events.onAccuracyDown = function(target, value, duration)
        appendBattleTestLog((target and target.name or "目标") .. "命中下降" .. GD.fmtNum(value) ..
            "，持续" .. tostring(duration or 1))
    end
    -- 施法演出：播主角 skill 动画（playAct 回填动画时长，命中帧结算伤害）
    battle.events.onUnitCastStart = function(who)
        if not M.rt then M.ResetImpactFeedback() end
        local pc=battle.pendingCast
        if M.rt and who.__isPlayer then
            -- 即时制技能与普攻共用 Atk，技能飞剑在该动作末端接续。
            local duration=playAct(who,"attack")
            Audio.PlaySfx("skill_cast")
            if pc then
                pc.dur=duration or M.rt.rules.swordAttack.windup
                if pc.sk.familyId==1 or pc.sk.familyId==5 then pc.releasePct=1 end
            end
        else
            playAct(who,"skill")
        end
        if pc and not (M.rt and (pc.sk.familyId==1 or pc.sk.familyId==5)) then M.SkillEffects.Cast(R.skillEffects,pc.sk,pc,who,
            battle:pickTargets(pc.sk.target,pc.ctx),battle.g.battleHitFramePct) end
    end
    battle.events.onSkillImpact=function(sk,target)
        M.SkillEffects.Impact(R.skillEffects,sk,target)
        if M.rt then M.PauseImpact(battle.player,target,false) end
    end
    battle.events.onRuneImpact=function(family,target)
        M.SkillEffects.Impact(R.skillEffects,{familyId=family},target)
    end
    battle.events.onSkillHeal=function(sk,player) M.SkillEffects.Heal(R.skillEffects,sk,player) end
    battle.events.onSkillCastSkipped = function(sk, reason)
        if reason == "target_dead" then appendBattleTestLog(sk.name .. "：原目标已死亡，跳过对空施法") end
    end
    battle.events.onUnitCastCancelled = function(who, sk, reason)
        -- 仅清理仍在预播的视觉；已取消施法不补命中特效。
        if R.skillEffects then
            for i=#R.skillEffects.active,1,-1 do
                local e=R.skillEffects.active[i]
                if e and e.cast and e.cast.sk==sk then M.SkillEffects.Cancel(R.skillEffects,e.cast) end
            end
        end
        if sk then appendBattleTestLog(sk.name .. (reason == "target_dead" and "：原目标已死亡，取消施法" or "：本波已结束，取消施法")) end
        if who and who.__isPlayer and battle.state == "dead" then return end
        local spine = unitSpine(who)
        if spine then spine:SetAnimation(locomotionAnimation(who), true) end
    end
    battle.events.onDrop = function(itemId)
        if not battleTestActive then
            applyConfiguredAutoBuild(battle.run)
            M.SaveCheck()
        end
        M.RefreshSkillRedDot()
        if pageShown == "skill" then M.RefreshBag() end
        local it = GD.cfg.items[itemId]
        local name = it and it.name or ("#" .. tostring(itemId))
        if battleTestActive then appendBattleTestLog("获得掉落：" .. name) end
        local skillId = it and it.type == GD.cfg.types.item.skill_book and GD.cfg.skills.byId[it.parameter]
        if skillId and GD.skillsById[skillId] then
            gameToast("获得技能书", { duration = 2.5, skillId = skillId })
        else
            gameToast(GD.TXT("drop_ok", name), { duration = 2.5 })
        end
    end
    local function flyDropToBag(monster, visual)
        local from=monster and monster._w and monster._w:GetAbsoluteLayoutForHitTest()
        local tab=R.tabBtns and R.tabBtns.camp and R.tabBtns.camp.btn
        local to=tab and tab:GetAbsoluteLayoutForHitTest()
        if from and to and from.w>0 and from.h>0 and to.w>0 and to.h>0 then
            return M.SkillPointFly.Play(R.equipmentFlights,UI,R.root,from.x+from.w/2,from.y+from.h/2,
                to.x+to.w/2,to.y+to.h/2,nil,visual)
        end
        return false
    end
    battle.events.onGemDrop = function(gemId, monster)
        if battleTestActive then return end
        M.RefreshSkillRedDot()
        if pageShown == "gem" then M.RefreshGemBag() end
        local gem = GD.gemsById[gemId]
        if gem then
            local quality=GD.qById[gem.quality] or GD.qById.q1
            flyDropToBag(monster,{frame=quality.frame,icon=gem.icon})
        end
    end
    battle.events.onGemDropFailed = function(reason)
        if not battleTestActive then gameToast(reason, { duration = 2, variant = 'warning' }) end
    end
    battle.events.onEquipmentDrop = function(result,monster,beforeEquipment,afterEquipment)
        if result.grants then
            result.autoClose=battle.heroGear and require("hero_auto").enabled(GD.main.heroResources.gear)
            showHeroRewards(true,result)
        end
        if result.autoEquipped then M.RefreshHeroHome() end
        if pageShown=='bag' and M.EquipmentUI then M.EquipmentUI.RefreshBag() end
        if pageShown=='equipment' and result.autoEquipped then M.EquipmentPage.Refresh() end
        if result.error then gameToast(result.error, {duration=2,variant='warning'}) end
        if result.items and #result.items > 0 then
            local from=monster and monster._w and monster._w:GetAbsoluteLayoutForHitTest()
            local tab=R.tabBtns and R.tabBtns.camp and R.tabBtns.camp.btn
            local to=tab and tab:GetAbsoluteLayoutForHitTest()
            local equipment=GD.main and GD.main.equipmentState
            if from and to and from.w>0 and from.h>0 and to.w>0 and to.h>0 then
                for _,item in ipairs(result.items) do
                    local x,y=from.x+from.w/2,from.y+from.h/2
                    local visual=M.EquipmentFlightVisual(item)
                    if equipment and equipment.equipped[item.slot]==item.id and not battleTestActive then
                        R.pendingEquipmentFlights=R.pendingEquipmentFlights or {}
                        R.pendingEquipmentFlights[#R.pendingEquipmentFlights+1]={x=x,y=y,slot=item.slot,visual=visual,frames=0,
                        }
                    else
                        flyDropToBag(monster,visual)
                    end
                end
            end
        end
        if not battleTestActive and M.EquipmentUI and result.items then
            M.EquipmentUI.QueueRecommendations(result.items)
        end
    end
    battle.events.onPetEssence = function()
        if not battleTestActive and pageShown=='pet' then M.PetUI.Refresh() end
    end
    battle.events.onActivePet = function(kind,pet,other,hit)
        if kind=='begin' then M.RefreshPetMascot(pet,true);return end
        if pet and R.petHpFill then R.petHpFill:SetStyle({width=110*math.max(0,pet.hp)/pet.maxHp}) end
        if pet and R.petHpLabel then R.petHpLabel:SetText(pet.alive and '' or '复活中') end
        if kind=='enemy_attack' and hit and R.petMascot then
            local bounds=R.petMascot:GetAbsoluteLayout()
            M.SpawnFloat(bounds.x+bounds.w/2,bounds.y,hit.dodged and '闪避' or ('-'..GD.fmtNum(hit.dmg)),
                hit.dodged and {210,230,255,255} or {255,90,90,255},false,false,nil,true)
        elseif kind=='skill' and pet and R.petMascot then
            local labels={turtle='玄甲护盾',deer='回春',falcon='疾风双击',fox='灵狐追击',
                beast='裂甲',rhino='巨角恢复',mouse='削弱'}
            local bounds=R.petMascot:GetAbsoluteLayout()
            if bounds and labels[pet.id] then
                M.SpawnFloat(bounds.x+bounds.w/2,bounds.y,labels[pet.id],{255,224,135,255},false,false,nil,true)
            end
        end
    end
    battle.events.onBossSkill = function(monster)
        if monster and monster._w then
            local bounds=monster._w:GetAbsoluteLayout()
            M.SpawnFloat(bounds.x+bounds.w/2,bounds.y,'猛击',{255,190,90,255},true,false,nil,true)
        end
    end
    battle.events.onLayerClear = function(newLayer)
        if battleTestActive then
            battle.state = "testFinished"
            R.battleTestStatus:SetText("已通过第" .. battleTestLayer .. "层")
            appendBattleTestLog("本场战斗胜利")
            return
        end
        GD.TryAutoSynthesize(battle.run, "skill", SynthRng)
        GD.TryAutoSynthesize(battle.run, "gem", SynthRng)
        M.FlushAutoSynthesis()
        if R.refreshSynthBox then R.refreshSynthBox() end
        if R.refreshGemSynthBox then R.refreshGemSynthBox() end
        M.SaveCheck()
        if GD.session.mode == "main" then GD.UploadCounterRank("kills"); GD.UploadCounterRank("deaths") end
        applyConfiguredAutoBuild(battle.run) -- 新解锁技能槽时，用已有技能立即补齐流派槽位。
        M.RefreshEquip()   -- bestLayer 提升后，新解锁的技能槽需从锁链图恢复为可用状态
        M.RefreshSkillGemAccess()
        M.RefreshSkillRedDot()
        M.RefreshTop()     -- 到达解锁层时立即显示图鉴入口。
        if newLayer==M.Pets.config.unlockLayer and GD.session.mode=='main' then M.RefreshEvolutionTabs() end
        M.RefreshPetMascot()
        M.RefreshPetRedDot()
        if pageShown=='pet' then M.PetUI.Refresh() end
        if GD.main.cloudSaveMode == "layer" then CloudSave.Push("auto") end
        if not M.rt then
            M.ShowTips(GD.TXT("clear_title") .. "  " .. GD.TXT("clear_body", newLayer))
        end
    end
    battle.events.onCrazyTimeChance = function(count)
        M.RefreshCrazyTimeEntry()
        if not battleTestActive then gameToast("获得1次转盘机会，剩余" .. count .. "次", {duration = 2}) end
    end
    battle.events.onTrialWheelChance = function(count)
        if not battleTestActive then gameToast("极限转盘机会已累积" .. count .. "次，失败时结算至主线。") end
    end
    battle.events.onPlayerDead = function(wave)
        -- 先结束碰撞停顿，播放完整死亡动作；监听器会记录动画完成。
        M.ResetImpactFeedback()
        local deathSpine, deathAnimation, deathDuration
        if R.heroSpine and R.heroSpine:IsLoaded() then
            local candidate = GD.cfg.monsters.spine.animPlayer.die or GD.cfg.monsters.spine.animMonster.die
            for _, name in ipairs(R.heroSpine:GetAnimationNames() or {}) do
                if name == candidate then deathAnimation = name; break end
            end
            if deathAnimation then
                deathSpine = R.heroSpine
                deathSpine._whiteFlashIndependent = false
                deathSpine._whiteFlashRemaining = nil
                deathSpine._hitFlashStrength = 0
                deathSpine:RestoreFlashColors()
                if deathSpine._currentAnimation then deathSpine:SetMix(deathSpine._currentAnimation, deathAnimation, 0) end
                deathSpine:SetAnimation(deathAnimation, false)
                deathDuration = deathSpine:GetAnimationDuration(0)
                print(string.format('[death-feedback] start animation=%s duration=%.3f', deathAnimation, deathDuration or 0))
            end
        end
        if not deathSpine then print('[death-feedback] missing player death animation; use retry delay') end
        if battleTestActive then
            R.battleTestStatus:SetText("战斗失败：第" .. wave .. "波")
            appendBattleTestLog("玩家倒下，本场战斗结束")
            return
        end
        local stats = GD.main.autoPushStats or { deaths = 0, kills = 0 }
        GD.main.autoPushStats = stats
        stats.deaths = (stats.deaths or 0) + 1
        GD.RecordMainRankEvent("deaths")
        local run = GD.session.run
        GD.SaveNow()
        if GD.session.mode == "main" then GD.UploadCounterRank("deaths"); GD.UploadCounterRank("kills") end
        refreshAutoStatsHud()
        local reward = run.mode == "trial" and run.trialWheelReward
        local message = string.format("第%d层第%d波战败，即将重新挑战", run.layer, wave)
        if battle.heroGear and battle.heroGear.automatic then
            M.RefreshHeroHome()
            message="首领挑战失败，本关请手动挑战"
            if not require("hero_auto").enabled(GD.main.heroResources.gear) then message=message.."，自动模式已停止" end
        end
        if reward then
            message = string.format("试炼战败 · 转盘%d次 · %s属性点%s", reward.spins,
                GD.fmtNum(reward.points or 0), reward.settled and "已存入主线" or "待保存")
        end
        M.ShowTips(message, nil, nil, true, 2, nil, nil, true)
        retryCountdown = { left = tonumber(GD.cfg.global.deathRetryDelaySec) or 3,
            battle = battle, run = run, deathSpine = deathSpine,
            deathAnimation = deathAnimation, deathDuration = deathDuration }
    end
    battle.events.onLog = function(s)
        if battleTestActive then
            if s:find("seed=", 1, true) then appendBattleTestLog(s) end
        elseif R.logLabel then R.logLabel:SetText(s) end
    end
    if R.activity then return end
    M.SkillPerf.Install(battle,function(skill)
        local key=skill and M.SkillEffects.families[skill.familyId]
        local clip=key and M.SkillEffects.clips[key]
        local image=clip and clip.src:gsub('%.sprite%.json$','.png')
        local images=require('urhox-libs/UI/Core/ImageCache')
        local w,h=images.GetSize(image)
        local stats=images.GetStats()
        local cached=image~=nil and images.IsLoaded(image)==true
        return string.format('cached=%s ready=%s size=%sx%s images=%d pool=%d created=%d active=%d',
            tostring(cached),tostring(cached and w>16 and h>16),tostring(w),tostring(h),stats.loaded,
            R.skillEffects and R.skillEffects.count or 0,R.skillEffects and R.skillEffects.seq or 0,
            R.skillEffects and #R.skillEffects.active or 0)
    end)
    M.SkillPerf.Wrap(M,'RefreshAttrImmediate','attr')
    M.SkillPerf.Wrap(M,'RefreshTopImmediate','top')
end

function M.SaveCheck() if GD.session.mode == "main" then GD.RequestCombatSave(GD.session.run) end end

function M.ShowModal(title, body, action)
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH,
        backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
    local card = UI.Panel { width = 640, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 32,
        alignItems = "center", gap = 18, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
    card:AddChild(UI.Label { text = title, fontSize = 36, fontColor = { 60, 45, 20, 255 }, fontWeight = "bold" })
    card:AddChild(UI.Label { text = body, fontSize = 22, fontColor = { 60, 50, 40, 255 }, textAlign = "center", whiteSpace = "normal", maxLines = 8, lineHeight = 1.5 })
    local label = GD.TXT("btn_confirm")
    local btn = UI.Panel { width = 320, height = 66, backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill", justifyContent = "center", alignItems = "center", marginTop = 6 }
    local btnLabel = UI.Label { text = label, fontSize = 26, fontColor = C.ink, fontWeight = "bold" }
    btn:AddChild(btnLabel)
    btn.props.onClick = function() overlay:Destroy() end
    bindPressFeedback(btn)
    card:AddChild(btn)
    overlay:AddChild(card)
    R.root:AddChild(overlay)
end

function M.ShowAttrDescription(attr, layout)
    if not R.root or not attr or not attr.desc or not layout then return end
    M.CloseSkillTip()
    local width, margin = math.min(900, SW - 24), 12
    local desc, lines = buildSkillDescFlow(attr.desc, width - 32)
    local height = 32 + lines * math.ceil(Theme.FontSize(22) * 1.4)
    local x = math.max(margin, math.min(layout.x, SW - width - margin))
    local y = layout.y - height - 8
    if y < margin then y = math.min(layout.y + layout.h + 8, SH - height - margin) end
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH, zIndex = 300 }
    local card = UI.Panel { position = "absolute", left = x, top = y, width = width, height = height,
        backgroundColor = { 0, 0, 0, 210 }, borderRadius = 12, padding = 16 }
    card:AddChild(desc)
    overlay.props.onClick = function() M.CloseSkillTip() end
    card.props.onClick = function() end
    overlay:AddChild(card)
    activeSkillTip = overlay
    R.root:AddChild(overlay)
end

function M.ShowBalanceReport(title, rows, summary)
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH,
        backgroundColor = { 0, 0, 0, 175 }, justifyContent = "center", alignItems = "center", zIndex = 210 }
    local card = UI.Panel { width = 960, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 24,
        alignItems = "center", gap = 10, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
    card:AddChild(UI.Label { text = title, fontSize = 29, fontColor = { 60, 45, 20, 255 }, fontWeight = "bold" })
    card:AddChild(UI.Label { text = summary, width = 900, fontSize = 17, fontColor = { 80, 65, 45, 255 },
        textAlign = "center", fontWeight = "bold" })
    local resultBox = UI.Panel { width = 900, flexDirection = "column", gap = 6, alignItems = "stretch" }
    for _, row in ipairs(rows) do
        local rowBox = UI.Panel { width = 900, flexDirection = "column", gap = 1, alignItems = "stretch" }
        rowBox:AddChild(UI.Label { text = row.summary, width = 900, fontSize = 16,
            fontColor = { 60, 50, 40, 255 }, whiteSpace = "nowrap" })
        rowBox:AddChild(UI.Label { text = row.points, width = 900, fontSize = 13,
            fontColor = { 105, 85, 60, 255 }, whiteSpace = "normal", maxLines = 1 })
        rowBox:AddChild(UI.Label { text = row.skills, width = 900, fontSize = 13,
            fontColor = { 105, 85, 60, 255 }, whiteSpace = "normal", maxLines = 2 })
        rowBox:AddChild(UI.Label { text = row.activeSkills, width = 900, fontSize = 13,
            fontColor = { 125, 95, 55, 255 }, whiteSpace = "normal", maxLines = 2 })
        resultBox:AddChild(rowBox)
    end
    card:AddChild(resultBox)
    card:AddChild(UI.Label { text = "按已清层数、波数、耗时排序；达标表示达到目标层", width = 900,
        fontSize = 14, fontColor = { 100, 85, 65, 255 }, textAlign = "center" })
    local btn = UI.Panel { width = 280, height = 58, backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill",
        justifyContent = "center", alignItems = "center" }
    btn:AddChild(UI.Label { text = "关闭", fontSize = 23, fontColor = C.ink, fontWeight = "bold" })
    btn.props.onClick = function() overlay:Destroy() end
    card:AddChild(btn)
    overlay:AddChild(card)
    R.root:AddChild(overlay)
end

-- 通用双按钮选择弹窗（极限玩法说明等场景；body 支持换行）
function M.ShowChoice(title, body, confirmLabel, onConfirm, options)
    options = options or {}
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH,
        backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
    local card = UI.Panel { width = 640, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 32,
        alignItems = "center", gap = 18, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
    card:AddChild(UI.Label { text = title, fontSize = 36, fontColor = { 60, 45, 20, 255 }, fontWeight = "bold" })
    card:AddChild(UI.Label { text = body, width = "100%", fontSize = 22, fontColor = { 60, 50, 40, 255 }, textAlign = "center", whiteSpace = "normal", maxLines = 10, lineHeight = 1.5 })
    local btnRow = UI.Row { gap = 20, marginTop = 6 }
    local function mkBtn(label, cb)
        local btn = UI.Panel { width = 270, height = 66, backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
        btn:AddChild(UI.Label { text = label, fontSize = 26, fontColor = C.ink, fontWeight = "bold" })
        btn.props.onClick = cb
        bindPressFeedback(btn)
        return btn
    end
    local resolved = false
    btnRow:AddChild(mkBtn(options.cancelLabel or "取消", function()
        if resolved then return end
        resolved = true; overlay:Destroy()
        if options.onCancel then options.onCancel() end
    end))
    btnRow:AddChild(mkBtn(confirmLabel or GD.TXT("btn_enter"), function()
        if resolved then return end
        resolved = true; overlay:Destroy(); onConfirm()
    end))
    card:AddChild(btnRow)
    overlay:AddChild(card)
    R.root:AddChild(overlay)
end

function M.ShowGameplayTips(parent, options)
    options = options or {}
    if options.trialIntro and R.trialIntroOverlay then return end
    local guideRoot = parent or R.root
    local unlock = assert(GD.cfg.modes.trial.unlockLayer, "trial 模式缺少 unlockLayer")
    local cardWidth = math.min(930, SW - 48)
    -- 沿用技能详情的数值流式排版；浅色纸底使用更深的强调色，保证可读。
    local tones = {
        body = {ink = {76, 64, 47, 255}, fill = {249, 243, 228, 255}, edge = {219, 208, 184, 255}},
        rule = {ink = {36, 82, 117, 255}, fill = {231, 237, 238, 255}, edge = {188, 205, 210, 255}},
        reward = {ink = {39, 102, 61, 255}, fill = {233, 241, 222, 255}, edge = {189, 208, 171, 255}},
        feature = {ink = {101, 65, 129, 255}, fill = {241, 232, 239, 255}, edge = {211, 192, 214, 255}},
        warning = {ink = {155, 52, 43, 255}, fill = {249, 231, 220, 255}, edge = {224, 184, 167, 255}},
    }
    local numberColor = {145, 82, 15, 255}
    local overlay = UI.Panel { id = options.trialIntro and "trial_intro_popup" or "gameplay_tips_popup", position = "absolute", left = 0, top = 0, width = SW, height = SH,
        backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
    local card = UI.Panel { width = cardWidth, height = math.min(options.trialIntro and 1500 or 1200, SH - 120),
        backgroundColor = { 243, 233, 210, 255 },
        borderRadius = 22, padding = 30, alignItems = "center", gap = 16,
        borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
    card:AddChild(UI.Label { text = options.trialIntro and "极限挑战规则" or "游戏指南", fontSize = 34, fontColor = C.ink, fontWeight = "bold" })
    local legend = UI.Row { width = "100%", height = 25, gap = 20, justifyContent = "center", flexShrink = 0 }
    for _, item in ipairs({{"规则", tones.rule.ink}, {"数值", numberColor}, {"收益", tones.reward.ink}, {"注意", tones.warning.ink}}) do
        legend:AddChild(UI.Label { text = item[1], fontSize = 18, fontColor = item[2], fontWeight = "bold" })
    end
    if not options.trialIntro then card:AddChild(legend) end
    local tabs = UI.Row { width = "100%", height = 58, gap = 6 }
    local tabButtons = {}
    local pages = options.trialIntro and {} or { { "gameplay", "玩法" }, { "builds", "流派" }, { "attributes", "属性" },
        { "skills", "技能" }, { "gems", "宝石" } }
    for _, page in ipairs(pages) do
        local id, title = page[1], page[2]
        local tab = UI.Panel { id = "guide_tab_" .. id, flexGrow = 1, flexBasis = 0, height = 58,
            backgroundImage = "image/ui_btn_common.png", backgroundFit = "fill",
            justifyContent = "center", alignItems = "center" }
        tab:AddChild(UI.Label { text = title, fontSize = 22, fontColor = C.ink, fontWeight = "bold" })
        tabButtons[id] = tab
        tabs:AddChild(tab)
    end
    if not options.trialIntro then card:AddChild(tabs) end
    local scroll = UI.ScrollView { id = "gameplay_tips_scroll", width = "100%", flexGrow = 1, flexBasis = 0,
        scrollY = true, showScrollbar = false, scrollbarInteractive = false }
    enableMousePanScroll(scroll)
    enableScrollInertia(scroll)
    local content
    local function showPage(id)
        if content then content:Destroy() end
        content = UI.Panel { id = "gameplay_tips_content", width = "100%", gap = 12, paddingBottom = 12 }
        scroll:AddChild(content)
        for tabId, button in pairs(tabButtons) do
            button:SetStyle({ backgroundImage = tabId == id and "image/ui_btn_xuanzhong.png" or "image/ui_btn_common.png" })
        end
        local function add(text, heading, tone)
            local prefix, body = nil, text
            local split = not heading and string.find(text, "：", 1, true)
            if split and utf8.len(string.sub(text, 1, split - 1)) <= 12 then
                prefix, body = string.sub(text, 1, split - 1), string.sub(text, split + #"：")
            end
            if not tone then
                if prefix == "退出游戏" or prefix == "失败与重开" then tone = "warning"
                elseif prefix == "转盘奖励" then tone = "reward"
                elseif prefix == "触发方式" or prefix == "适用条件" then tone = "feature"
                else tone = heading and "rule" or "body" end
            end
            local style = assert(tones[tone], "指南段落颜色不存在: " .. tostring(tone))
            if heading then
                local row = UI.Row { width = "100%", padding = 12, gap = 12, alignItems = "center",
                    borderRadius = 8, backgroundColor = style.fill, flexShrink = 0 }
                row:AddChild(UI.Panel { width = 5, height = 30, backgroundColor = style.ink, borderRadius = 2, flexShrink = 0 })
                row:AddChild(UI.Label { text = text, fontSize = 26, fontColor = style.ink, fontWeight = "bold",
                    flexGrow = 1, flexBasis = 0, whiteSpace = "normal" })
                content:AddChild(row)
                return
            end
            local paragraph = UI.Panel { width = "100%", padding = 12, gap = 7, flexShrink = 0,
                borderRadius = 8, borderWidth = 1, borderColor = style.edge, backgroundColor = style.fill }
            if prefix then
                local header = UI.Row { gap = 8, alignItems = "center", flexShrink = 0 }
                header:AddChild(UI.Panel { width = 4, height = 22, backgroundColor = style.ink, borderRadius = 2, flexShrink = 0 })
                header:AddChild(UI.Label { text = prefix, fontSize = 21, fontColor = style.ink, fontWeight = "bold" })
                paragraph:AddChild(header)
            end
            local flow = buildSkillDescFlow(body, math.max(120, cardWidth - 132), {
                fontSize = 22, fontColor = tone == "warning" and style.ink or tones.body.ink,
                numberColor = numberColor, segmentPadding = 3, breakOnSemicolon = false,
            })
            paragraph:AddChild(flow)
            content:AddChild(paragraph)
        end
        -- 首次挑战与游戏说明复用同一份规则、数值和段落样式。
        local function addTrialRules()
            if not options.trialIntro then add("极限挑战", true) end
            local trial = GD.cfg.modes.trial
            local balance = GD.cfg.trialBalance
            add(string.format("解锁与开局：主线达到第%d层后解锁。每轮新挑战从第1层开始，初始获得%d属性点，使用独立的属性、技能和宝石背包。", unlock, trial.trialBasePoints), false, "rule")
            add(string.format("战斗与倍速：每层%d波，默认免费%s倍速。极限倍速可独立切换，返回主线时恢复主线自己的倍速。",
                GD.cfg.layers.trial.base[1].waveCount, speedMultiplierText(GD.speedByCode[trial.defaultSpeedCode])), false, "rule")
            if not options.trialIntro then
                add(string.format("怪物强度：生命、攻击和防御以最新主线为基准，额外倍率从第%d层的%g倍逐层提高，到第%d层达到%g倍并封顶。之后主线基础成长仍继续生效。",
                    balance.firstLayer, balance.firstMultiplier, balance.capLayer, balance.maxMultiplier), false, "rule")
            end
            add("切换与后台：进入极限时，主线暂停推进。切回主线后，本轮极限继续后台战斗；再次进入可接回最新层数、波次和血量。后台死亡后停止，不自动开启新一轮。", false, "rule")
            add("失败与重开：死亡后，本轮属性、技能和宝石背包重置；新一轮从第1层重新开始。历史最佳纪录和已结算给主线的奖励保留。")
            add("榜单纪录：每通关一层刷新最佳纪录时保存并上传榜单，死亡时补记同层波次，无需等整轮结束才更新成绩。")
            add("退出游戏：关闭游戏不会继续战斗，也不按失败结算；本轮进度不保留。")
        end
        if id == "trial" then
            addTrialRules()
        elseif id == "gameplay" then
            add("主线成长", true)
            if M.EquipmentEnabled() and M.realtimeMode() then
                add('击杀怪物获得修为与装备材料；在装备页穿戴、强化和镶嵌，修为足够时突破。')
            else add("击杀怪物获得属性点，在属性页自由分配。") end
            add("挑战当前层的波次，失败后可重新挑战并继续成长。")
            add("技能与宝石", true, "feature")
            add("技能书可装备和合成；技能槽随主线层数逐步解锁。")
            add("主线达到第 " .. tostring(M.Evolution.config.unlockLayer) .. " 层后，将解锁「技能进化」功能。", false, "feature")
            add("宝石可镶嵌在技能槽，为对应技能提供额外效果。")
            add("自动合成", true)
            add("主线达到第 " .. tostring(GD.cfg.global.autoSynthUnlockLayer) .. " 层后，技能、宝石背包的「一键合成」改为「自动合成」，两个勾选开关独立生效并保存。", false, "rule")
            add("勾选后，每次获得对应资源都会检查合成，并连续合成至当前可达到的最高品质；开启时也会检查已有背包。材料数量和品质解锁条件沿用原合成规则。")
            add("自动合成只消耗背包中未锁定的物品，已装备技能和已镶嵌宝石不参与；取消勾选即可停止。30层前勾选只影响拖拽批量合成。", false, "warning")
            add("离线收益", true, "reward")
            if M.EquipmentEnabled() and M.realtimeMode() then
                add('即时制不产生离线属性点，之前未领取的回合制收益仍会保留。',false,'reward')
            else
                add(string.format("离线前 %d 分钟无收益，之后每分钟获得 1 点。", OfflineReward.graceSeconds / 60), false, "reward")
                add("离线收益最多累积 " .. tostring(OfflineReward.maxPoints) .. " 点属性点。", false, "reward")
            end
            add("排行榜", true)
            add("主线达到第 " .. tostring(RankCounters.unlockLayer) .. " 层后可查看排行榜。")
            add("主线榜包含层数榜、死亡榜和杀怪榜；死亡与击杀按主线累计次数从高到低排列。")
            addTrialRules()
        elseif id == "builds" then
            add("流派构建", true)
            add("不同流派各有所长，可根据喜欢的战斗风格选择。")
            add(M.EquipmentEnabled() and M.realtimeMode()
                and '即时制流派用于选择技能，不自动分配属性点；日常自动构筑只补齐空槽。'
                or '切换流派会重新分配全部属性点，可选择保留当前技能或按新流派替换；日常自动构筑只补齐空槽。')
            local descriptions = {
                starter_safe = "兼顾生存与输出，依靠护盾、回复和反伤稳步推进。",
                attack_cycle = "以快速普攻衔接连击和技能，持续压制敌人。",
                crit_burst = "以暴击带动高伤害技能，追求短时间内的爆发输出。",
                sustain_kill = "通过吸血、回复和击杀效果维持续航，擅长连续作战。",
                hp_tank = "以高生命和防御承受伤害，配合反伤与回复展开持久战。",
                speed_chain = "追求更快的行动节奏，以密集连击和闪避兼顾攻防。",
                boss_break = "通过破甲削弱敌人防御，配合暴击与重击攻坚首领。",
            }
            for _, build in ipairs(GD.autoBuilds) do
                add(build.name, true)
                add(descriptions[build.id] or "暂无说明。")
                if not (M.EquipmentEnabled() and M.realtimeMode()) then
                    add("自动加点：" .. GD.AutoBuildAllocationText(GD.session.run or {layer=1}, build.id))
                end
            end
        elseif id == "attributes" then
            add("属性", true)
            for _, attr in ipairs(GD.attrList) do
                add(attr.name, true)
                add(attr.desc or "暂无说明。")
            end
        elseif id == "skills" then
            add("技能", true)
            add("以下展示各技能最低品质的配置说明，不同品质的具体数值以游戏内技能详情为准。")
            local families, order = {}, {}
            for _, skill in ipairs(GD.cfg.skills.list) do
                local key = skill.familyId or skill.id
                local current = families[key]
                if not current then order[#order + 1] = key end
                if not current or (GD.qOrder[skill.quality] or 0) < (GD.qOrder[current.quality] or 0) then families[key] = skill end
            end
            for _, key in ipairs(order) do
                local skill = families[key]
                local quality = GD.qById[skill.quality]
                add(skill.name .. (quality and "（" .. quality.name .. "）" or ""), true)
                add("触发方式：" .. GD.skillTriggerText(skill))
                add(GD.skillDescription(skill))
                add(GD.skillGemAdvice(skill))
            end
        elseif id == "gems" then
            add("宝石", true)
            add("点击上阵技能的空孔，选择适用的宝石并确认镶嵌。同槽类型不可重复。换技能后宝石留在原槽，不适用时会提示。")
            local settings = GD.cfg.gems.settings
            if settings then
                add(string.format("第 2 孔第 %d 层解锁，第 3、4 孔分别在第 %d、%d 层解锁。",
                    settings.secondSocketLayer, settings.thirdSocketLayer, settings.fourthSocketLayer))
            end
            add("以下为各类型最低品质效果；实际数值以宝石详情为准。")
            local seen = {}
            for _, gem in ipairs(GD.cfg.gems.list) do
                if not seen[gem.kind] then
                    seen[gem.kind] = true
                    add(gem.name, true)
                    add(gemEffectText(gem))
                    add("适用条件：" .. GD.gemRequirementText(gem))
                    add(GD.gemCompatibleSkillText(gem))
                end
            end
        end
        scroll:ScrollToTop()
    end
    for id, button in pairs(tabButtons) do
        local pageId = id
        button.props.onClick = function() showPage(pageId) end
        bindPressFeedback(button)
    end
    showPage(options.trialIntro and "trial" or "gameplay")
    card:AddChild(scroll)
    local close = UI.Panel { id = options.trialIntro and "trial_intro_confirm" or nil,
        width = options.trialIntro and 360 or 260, height = 66, backgroundImage = "image/ui_btn_xuanzhong.png",
        backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
    close:AddChild(UI.Label { text = options.trialIntro and "知道了，开始挑战" or "知道了", fontSize = 26, fontColor = C.ink, fontWeight = "bold" })
    local resolved = false
    close.props.onClick = function()
        if resolved then return end
        resolved = true
        if options.trialIntro then R.trialIntroOverlay = nil end
        overlay:Destroy()
        if options.onConfirm then options.onConfirm() end
    end
    bindPressFeedback(close)
    card:AddChild(close); overlay:AddChild(card); guideRoot:AddChild(overlay)
    if options.trialIntro then R.trialIntroOverlay = overlay end
end

function M.ShowNewPlayerGuide()
    if not R.root or not GD.main or GD.main.newPlayerGuideDone then return false end
    if newPlayerGuideOverlay then return true end
    local guide = GD.NewPlayerGuideConfig()
    local overlay = UI.Panel { id = "new_player_guide", position = "absolute", left = 0, top = 0,
        width = SW, height = SH, backgroundColor = { 0, 0, 0, 185 },
        justifyContent = "center", alignItems = "center", zIndex = 2200 }
    newPlayerGuideOverlay = overlay
    local width = math.min(780, SW - 48)
    local card = UI.Panel { width = width, backgroundColor = { 243, 233, 210, 255 },
        borderRadius = 22, padding = 32, alignItems = "center", gap = 20,
        borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
    card:AddChild(UI.Label { text = guide.title, fontSize = 36, fontColor = C.ink, fontWeight = "bold" })
    local heroHeight = math.min(324, math.floor(SH * 0.2))
    if spineUsable(GD.cfg.monsters.spine.player) then
        card:AddChild(UI.Spine { src=GD.cfg.monsters.spine.player, animation=GD.cfg.monsters.spine.animPlayer.idle,
            loop=true, objectFit="contain", pma=false, width=math.floor(heroHeight * 2 / 3), height=heroHeight })
    end
    card:AddChild(UI.Label { text = guide.body, width = width - 88, fontSize = 27,
        fontColor = C.ink, textAlign = "center", whiteSpace = "normal", maxLines = 3, lineHeight = 1.4 })
    card:AddChild(UI.Label { text = guide.rewardNote, width = width - 88, fontSize = 20,
        fontColor = { 92, 76, 53, 255 }, textAlign = "center", whiteSpace = "normal", maxLines = 2 })
    local errorLabel = UI.Label { text = "", fontSize = 20,
        fontColor = { 180, 55, 45, 255 }, textAlign = "center" }
    local choosing = false
    local function choose(useRecommended)
        if choosing or newPlayerGuideOverlay ~= overlay then return end
        choosing = true
        if not GD.CompleteNewPlayerGuide(useRecommended) then
            choosing = false
            errorLabel:SetText("保存失败，请重试选择。")
            return
        end
        newPlayerGuideOverlay = nil
        overlay:Destroy()
        applyConfiguredAutoBuild(GD.session.run)
        M.RefreshAll()
        M.ShowTips(guide.battleTips, nil, nil, true, 6)
        CloudSave.Push("auto")
        M.ShowOfflineReward()
    end
    for _, option in ipairs({ { guide.manualText, false }, { guide.recommendedText, true } }) do
        local recommended = option[2]
        local button = UI.Panel { id = recommended and "new_player_recommended" or "new_player_manual",
            width = width - 88, height = 78, backgroundImage = "image/ui_btn_xuanzhong.png",
            -- RenderSlicedImage 按数组读取：上、右、下、左（命名字段不会生效）。
            backgroundFit = "sliced", backgroundSlice = { 20, 60, 20, 60 },
            justifyContent = "center", alignItems = "center" }
        button:AddChild(UI.Label { text = option[1], fontSize = 26, fontColor = C.ink, fontWeight = "bold" })
        button.props.onClick = function() choose(recommended) end
        bindPressFeedback(button)
        card:AddChild(button)
    end
    card:AddChild(errorLabel)
    overlay:AddChild(card)
    R.root:AddChild(overlay)
    return true
end

function M.ShowOfflineReward()
    if M.EquipmentEnabled() and M.realtimeMode() then return false end
    local points = GD.main and tonumber(GD.main.pendingOfflinePoints) or 0
    if points <= 0 or not R.root then return false end
    if offlineRewardOverlay then
        if offlineRewardAmountLabel then offlineRewardAmountLabel:SetText("离线期间获得 " .. tostring(points) .. " 点属性点") end
        return true
    end
    local overlay = UI.Panel { id = "offline_reward_popup", position = "absolute", left = 0, top = 0, width = SW, height = SH,
        backgroundColor = { 0, 0, 0, 180 }, justifyContent = "center", alignItems = "center", zIndex = 2000 }
    offlineRewardOverlay = overlay
    local card = UI.Panel { width = math.min(700, SW - 48), backgroundColor = { 243, 233, 210, 255 },
        borderRadius = 22, padding = 32, alignItems = "center", gap = 22,
        borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
    card:AddChild(UI.Label { text = "离线收益", fontSize = 36, fontColor = C.ink, fontWeight = "bold" })
    offlineRewardAmountLabel = UI.Label { text = "离线期间获得 " .. tostring(points) .. " 点属性点", fontSize = 25,
        fontColor = C.ink, whiteSpace = "normal", textAlign = "center" }
    card:AddChild(offlineRewardAmountLabel)
    card:AddChild(UI.Label { text = "离线超过 3 分钟后，每分钟 1 点，最多 600 点", fontSize = 20,
        fontColor = { 92, 76, 53, 255 }, textAlign = "center" })
    local button = UI.Panel { id = "offline_reward_claim", width = 280, height = 66, backgroundImage = "image/ui_btn_xuanzhong.png",
        backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
    button:AddChild(UI.Label { text = "领取", fontSize = 26, fontColor = C.ink, fontWeight = "bold" })
    local errorLabel = UI.Label { text = "", fontSize = 20, fontColor = { 180, 55, 45, 255 }, textAlign = "center" }
    local claiming = false
    button.props.onClick = function()
        if claiming then return end
        claiming = true
        local ok = GD.ClaimOfflineReward()
        if not ok then
            claiming = false
            errorLabel:SetText("保存失败，请重试领取。")
            return
        end
        offlineRewardOverlay = nil
        offlineRewardAmountLabel = nil
        overlay:Destroy()
        applyConfiguredAutoBuild(GD.session.run)
        GD.SaveNow()
        M.RefreshAttr(); M.RefreshTop()
        CloudSave.Push("auto")
        if battle and battle.state ~= "crazyTime" then battle:restoreCrazyTime() end
    end
    bindPressFeedback(button)
    card:AddChild(button); card:AddChild(errorLabel); overlay:AddChild(card); R.root:AddChild(overlay)
    return true
end

-- 两类物品使用同一品质兑换比例，仅处理主线背包中的未锁定实例。
function M.ShowExchange()
    if M.EquipmentEnabled() and M.realtimeMode() then M.ShowWarning('即时制不使用属性点兑换',nil,nil,true);return end
    if not R.root or not GD.main or not GD.main.exchangeUnlocked then return end
    if GD.session.mode ~= "main" then M.ShowWarning("请返回主线后兑换", nil, nil, true); return end
    local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = SW, height = SH,
        backgroundColor = { 0, 0, 0, 165 }, justifyContent = "center", alignItems = "center", zIndex = 200 }
    local card = UI.Panel { width = 820, backgroundColor = { 243, 233, 210, 255 }, borderRadius = 22, padding = 26,
        alignItems = "center", gap = 8, borderWidth = 6, borderColor = { 201, 183, 138, 255 } }
    card:AddChild(UI.Label { text = "兑换属性点", fontSize = 32, fontColor = C.ink, fontWeight = "bold" })
    card:AddChild(UI.Label { text = "仅消耗背包物品，已锁定技能不会被兑换", fontSize = 18, fontColor = C.ink })
    for _, kind in ipairs({ "skill", "gem" }) do
        card:AddChild(UI.Label { text = kind == "skill" and "技能" or "宝石", fontSize = 23,
            fontColor = C.ink, fontWeight = "bold", alignSelf = "flex-start" })
        for _, q in ipairs(GD.qList) do
            if GD.ExchangeQualityAllowed(q.id) then
                local available = GD.ExchangeAvailable(kind, q.id)
                local row = UI.Row { width = 750, height = 58, gap = 10, alignItems = "center" }
                row:AddChild(UI.Label { text = string.format("%s %d 个 = %d 个属性点", q.name,
                    q.exchangeCount, q.exchangePoints), width = 390, fontSize = 21, fontColor = q.rgba })
                local button = UI.Panel { width = 180, height = 52, backgroundImage = "image/ui_btn_xuanzhong.png",
                    backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
                button:AddChild(UI.Label { text = "兑换", fontSize = 22, fontColor = C.ink, fontWeight = "bold" })
                button.props.onClick = function()
                    if GD.ExchangeAvailable(kind, q.id) < q.exchangeCount then
                        M.ShowWarning("可兑换数量不足", nil, nil, true); return
                    end
                    M.ShowChoice("确认兑换", string.format("消耗 %d 个%s%s，获得 %d 属性点。",
                        q.exchangeCount, q.name, kind == "skill" and "技能" or "宝石", q.exchangePoints), "兑换", function()
                        local ok, result = GD.ExchangeReward(kind, q.id)
                        if not ok then M.ShowWarning(result, nil, nil, true); return end
                        overlay:Destroy()
                        M.RefreshAttr(); M.RefreshTop(); M.RefreshBag(); M.RefreshGemBag()
                        M.ShowTips("获得 " .. result .. " 属性点", nil, nil, true)
                        M.ShowExchange()
                    end)
                end
                bindPressFeedback(button)
                row:AddChild(button)
                row:AddChild(UI.Label { text = "可用 " .. available, width = 130, fontSize = 19, fontColor = C.ink })
                card:AddChild(row)
            end
        end
    end
    local close = UI.Panel { width = 220, height = 58, marginTop = 8, backgroundImage = "image/ui_btn_xuanzhong.png",
        backgroundFit = "fill", justifyContent = "center", alignItems = "center" }
    close:AddChild(UI.Label { text = "关闭", fontSize = 23, fontColor = C.ink, fontWeight = "bold" })
    close.props.onClick = function() overlay:Destroy() end
    bindPressFeedback(close)
    card:AddChild(close)
    overlay:AddChild(card)
    R.root:AddChild(overlay)
end

function M.NewBattle()
    if M.AutoUI then M.AutoUI.close() end
    R.autoClaimCode,R.autoClaimTime,R.autoEnergyPaused=nil,0,false
    if M.RealmUI then M.RealmUI.close() end
    require("hero_campaign_ui").clear()
    M.ClearMonsterWarmup()
    if M.EquipmentUI then M.EquipmentUI.ClearRecommendations() end
    M.SkillEffects.Clear(R.skillEffects)
    M.ResetImpactFeedback()
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    arenaTestActive = false
    arenaFinishDelay = nil
    arenaCountdown = nil
]====]
    CrazyTime.Close()
    if GD.session.mode == "main" and SPEED_RULES[speedSel].requiresAd and not gmSpeedOverride
        and (GD.main.speed3End or 0) <= os.time() then
        gameSetSpeed(gameNormalSpeedIndex())
    else
        M.ApplyModeSpeed()
    end
    GD.TryAutoSynthesize(GD.session.run, "skill", SynthRng)
    GD.TryAutoSynthesize(GD.session.run, "gem", SynthRng)
    applyConfiguredAutoBuild(GD.session.run)
    -- 单一共享结算内核 battle.lua；数值 provider 按表现模式注入：
    --   即时制 → M.Realtime.DATA（玩法表物理副本，回合制改平衡不污染它）；
    --   回合制 → nil（内核缺省回落 gamedata 原表）。
    -- BindBattleEvents / 渲染 / HUD 只认 battle 变量，两模式同一内核、行为同构。
    local useRt = M.realtimeMode() and GD.session.mode == "main" and not battleTestActive
    battle = Battle.new(GD.session.run, useRt and M.Realtime.DATA or nil)
    battle:applyPassives()
    M.BindBattleEvents()
    -- 战斗表现模式分叉：即时制下用 rt 引擎接管推进，回合制下 rt=nil、battle:Update 驱动。
    if useRt then
        M.rt = M.Realtime.new(battle)
        if M.EquipmentUI and M.UsesHeroGear() then
            local model=require("hero_gear_view").state()
            if model then M.EquipmentUI.QueueRecommendations(model.pending) end
            local campaignUI=require("hero_campaign_ui")
            -- 切换到独立首领房时，普通房的怪物已从逻辑列表移除。
            M.rt.events.onLayerBegin=function()
                if R.monWidgets and #R.monWidgets>0 then rebuildMonsters() end
            end
            M.rt.events.onBossReady=function(layer)
                if pageShown~="battle" or newPlayerGuideOverlay or offlineRewardOverlay
                    or HeroHome.menuActive() or M.EquipmentUI.World.active() or (M.ActivityUI and M.ActivityUI.active())
                    or require("hero_compare").pending() or require("hero_reward_ui").isOpen(R.root) then return end
                local section=GD.main.heroResources
                local auto=require("hero_auto")
                if campaignUI.opened() then return end
                if auto.mayChallenge(section.gear,layer) then
                    if auto.canPay(section) and M.rt:challengeBoss(true) then campaignUI.clear();return end
                elseif M.rt:farmBeforeBoss() then
                    R.autoEnergyPaused=false
                    return
                end
                if auto.enabled(section.gear) and not auto.canPay(section) and not R.autoEnergyPaused then
                    gameToast("混沌石不足，自动战斗已暂停")
                    R.autoEnergyPaused=true
                end
                if not campaignUI.mounted() then campaignUI.ready(M.HeroEquipmentOptions(),M.rt,layer) end
            end
        end
        M.rt.events.onStageClear = function(layer,target)
            gameToast("第" .. layer .. "关通关，前往第" .. (target or layer+1) .. "关…", { duration = 1.6 })
        end
        M.rt:Begin()
    else
        M.rt = nil
    end
    if not (GD.main and (GD.main.pendingOfflinePoints or 0) > 0 and GD.session.mode == "main"
        and not (M.EquipmentEnabled() and M.realtimeMode())) then
        battle:restoreCrazyTime()
    end
    return battle
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
end

-- GM 本地测试使用当前构筑的两份独立快照，不修改主线运行态。
function M.StartArenaTest()
    if not CloudSave.IsLocalPreview() or not CloudSave.IsGM() or not GD.session.run then return end
    if arenaTestActive and battle and battle.state == "fighting" then
        M.ShowWarning("还在竞技场挑战中", nil, nil, true)
        return
    end
    if battleTestActive then M.StopBattleTest() end
    local snapshot = ArenaSnapshot.capture(GD.session.run, GD)
    local left, leftError = ArenaSnapshot.toRun(snapshot, GD)
    local right, rightError = ArenaSnapshot.toRun(snapshot, GD)
    if not left or not right then
        M.ShowWarning(leftError or rightError or "竞技场构筑无效", nil, nil, true)
        return
    end
    left.layer, right.layer = GD.session.run.layer, GD.session.run.layer
    CrazyTime.Close()
    local ok, duel = pcall(ArenaDuel.new, left, right)
    if not ok then
        print("[arena] 初始化失败: " .. tostring(duel))
        M.ShowWarning("竞技场启动失败，请查看日志", nil, nil, true)
        return
    end
    arenaTestActive = true
    arenaFinishDelay = nil
    arenaCountdown = 3
    battle = duel
    refreshAutoStatsHud()
    local opponent = duel.monsters[1]
    opponent.__arenaPlayer = true
    duel.events.onAttack = function(index)
        playAct(index == 1 and duel.player or opponent, "attack")
    end
    duel.events.onCast = function(index)
        playAct(index == 1 and duel.player or opponent, "skill")
    end
    duel.events.onSkill = function(index, _, skill)
        local who = index == 1 and "我方" or "对手"
        if R.logLabel then R.logLabel:SetText(who .. "释放 " .. skill.name) end
    end
    duel.events.onHurt = function(index, damage)
        local unit = index == 1 and duel.player or opponent
        playAct(unit, "hurt")
        local x = index == 1 and HERO_X or (opponent._lay and opponent._lay.x or 800)
        local y = index == 1 and GEO.heroY or (opponent._lay and opponent._lay.y or 100)
        M.SpawnFloat(x, y - 30, "-" .. GD.fmtNum(damage), {255, 90, 90, 255}, false, false, nil, true)
        if index == 2 and opponent._w then
            local hp = math.max(0, opponent.hp / math.max(1, opponent.maxHp))
            opponent._w.props.hpFill:SetStyle({width = math.floor(hp * opponent._w.props.hpW)})
        end
    end
    duel.events.onHeal = function(index)
        if index == 2 and opponent._w then
            opponent._w.props.hpFill:SetStyle({width = math.floor(opponent.hp / math.max(1, opponent.maxHp) * opponent._w.props.hpW)})
        end
    end
    duel.events.onDodge = function(index)
        local x = index == 1 and HERO_X or (opponent._lay and opponent._lay.x or 800)
        local y = index == 1 and GEO.heroY or (opponent._lay and opponent._lay.y or 100)
        M.SpawnFloat(x, y - 30, "闪避", {210, 230, 255, 255}, false, false, nil, true)
    end
    duel.events.onFinish = function(winner)
        M.ShowTips(winner == 1 and "竞技场挑战胜利" or "竞技场挑战失败", nil, nil, true, 4)
        if R.logLabel then R.logLabel:SetText(winner == 1 and "竞技场：我方获胜" or "竞技场：对手获胜") end
        arenaFinishDelay = 1.5
    end
    M.InitScene(); rebuildMonsters(); M.RefreshAll(); M.RefreshSkillCd()
    R.arenaCountdownPanel = UI.Panel { position = "absolute", left = 300,
        top = math.max(8, math.floor(GEO.sceneH / 2 - 250)), width = 480, height = 96,
        zIndex = 50,
        justifyContent = "center", alignItems = "center", pointerEvents = "none" }
    R.arenaCountdownLabel = UI.Label { text = "竞技场挑战  3", fontSize = 40,
        fontColor = {255, 155, 32, 255}, textStroke = {width = 3, color = {0, 0, 0, 255}},
        fontWeight = "bold", pointerEvents = "none" }
    R.arenaCountdownPanel:AddChild(R.arenaCountdownLabel)
    R.scene:AddChild(R.arenaCountdownPanel)
    local userId = CloudSave.GetUserId()
    if userId and GetUserNickname then
        pcall(function()
            GetUserNickname({ userIds = {userId}, onSuccess = function(names)
                if battle ~= duel or not arenaTestActive then return end
                local name = names and names[1] and names[1].nickname
                if type(name) ~= "string" or name == "" then return end
                if R.arenaMyName then R.arenaMyName:SetText(name) end
                if opponent._nameLabel then opponent._nameLabel:SetText(name .. "（镜像）") end
            end, onError = function() end })
        end)
    end
end

function M.StartArenaChallenge(entry)
    M.ShowWarning("竞技场服务尚未接入，暂不能挑战。", nil, nil, true)
end

function M.StopArenaTest(silent)
    if not arenaTestActive then return end
    arenaTestActive = false
    arenaFinishDelay = nil
    arenaCountdown = nil
    if GD.session.mode ~= "main" then
        GD.session.mode = "main"
        GD.session.run = GD.BuildMainRun()
    end
    M.NewBattle(); M.InitScene(); rebuildMonsters(); M.RefreshAll()
    refreshAutoStatsHud()
    if not silent then M.ShowTips("已退出竞技场", nil, nil, true) end
]====]
end

copyTestRun = function(source)
    local alloc, equip, bag, locked, dex, gemBag, gemSlots = {}, {}, {}, {}, {}, {}, {}
    for key, value in pairs(source.alloc or {}) do alloc[key] = value end
    for i, value in ipairs(source.equip or {}) do equip[i] = value end
    for i, entry in ipairs(source.bag or {}) do
        local copy = {}
        for key, value in pairs(entry) do copy[key] = value end
        bag[i] = copy
    end
    for key, value in pairs(source.locked or {}) do locked[key] = value end
    for key, value in pairs(source.dex or {}) do dex[key] = value end
    for i, entry in ipairs(source.gemBag or {}) do
        gemBag[i] = {uid=entry.uid,gemId=entry.gemId,level=entry.level,locked=entry.locked}
    end
    for slot, sockets in pairs(source.gemSlots or {}) do
        gemSlots[slot] = {}
        for i, entry in ipairs(sockets) do
            gemSlots[slot][i] = type(entry)=='table'
                and {uid=entry.uid,gemId=entry.gemId,level=entry.level,locked=entry.locked} or entry
        end
    end
    return { mode = "main_sim", layer = battleTestLayer, bestLayer = battleTestLayer,
        bestWave = 0, startWave = 1, free = source.free or 0, alloc = alloc, bag = bag,
        equip = equip, locked = locked, dex = dex, gemBag = gemBag, gemSlots = gemSlots, kills = 0 }
end

appendBattleTestLog = function(message)
    if not battleTestActive or not R.battleTestLogLabel then return end
    battleTestLog[#battleTestLog + 1] = string.format("第%d回合·第%d波　%s",
        battle and battle.round or 0, battle and battle.wave or 0, message)
    if #battleTestLog > 600 then table.remove(battleTestLog, 1) end
    R.battleTestLogLabel:SetText(table.concat(battleTestLog, "\n"))
    if R.battleTestLogScroll then R.battleTestLogScroll:ScrollToBottom() end
    M.RefreshTop()
end

function M.RefreshBattleTest()
    if not R.battleTestLayerValue then return end
    battleTestLayer = math.max(1, battleTestLayer)
    R.battleTestLayerValue:SetValue(tostring(battleTestLayer))
    local source, label
    if battleTestScenario == "current" then
        source = GD.session.run
        label = "沿用当前配装"
    elseif battleTestScenario == "custom" then
        source = battleTestCustomRun or GD.session.run
        label = "自定义模式"
    else
        local index = tonumber(battleTestScenario:match("^preset:(%d+)$")) or 1
        source = BalanceSim.GetTestScenario(index)
        label = string.format("%02d　%s %s　·　%d点", index,
            SIM_BUILD_LABELS[source.buildName] or source.buildName,
            SIM_PROFILE_LABELS[source.profile] or source.profile, source.pointBudget)
    end
    R.battleTestScenarioLabel:SetText(label)
    for _, attr in ipairs(GD.attrList) do
        local value = R.battleTestAttrLabels and R.battleTestAttrLabels[attr.id]
        if value then value:SetText(attr.name .. " " .. GD.fmtNum(source.alloc[attr.id] or 0)) end
    end
end

function M.RefreshBattleTestCustom()
    if not battleTestCustomRun then battleTestCustomRun = copyTestRun(GD.session.run) end
    for _, attr in ipairs(GD.attrList) do
        local value = R.battleTestCustomAttrLabels and R.battleTestCustomAttrLabels[attr.id]
        if value then value:SetText(GD.fmtNum(battleTestCustomRun.alloc[attr.id] or 0)) end
    end
    for slot, value in ipairs(R.battleTestCustomSkillLabels or {}) do
        local skill = GD.skillsById[battleTestCustomRun.equip[slot]]
        value:SetText(skill and skill.name or "空槽")
    end
end

function M.ChangeBattleTestAttr(attrId, delta)
    if not battleTestCustomRun then return end
    battleTestCustomRun.alloc[attrId] = math.max(0, (battleTestCustomRun.alloc[attrId] or 0) + delta)
    M.RefreshBattleTestCustom()
end

function M.CycleBattleTestSkill(slot, delta)
    if not battleTestCustomRun then return end
    ---@type string[]
    local options, skills = { "" }, {}
    for _, skill in ipairs(GD.cfg.skills.list) do skills[#skills + 1] = skill end
    table.sort(skills, function(a, b) return a.id < b.id end)
    for _, skill in ipairs(skills) do options[#options + 1] = skill.id end
    local currentIndex = 1
    for i, skillId in ipairs(options) do if skillId == (battleTestCustomRun.equip[slot] or "") then currentIndex = i break end end
    for step = 1, #options do
        local nextIndex = ((currentIndex - 1 + delta * step) % #options) + 1
        local candidate, occupied = options[nextIndex], false
        if candidate ~= "" then
            for other = 1, GD.skillSlotCount() do
                if other ~= slot and battleTestCustomRun.equip[other] == candidate then occupied = true break end
            end
        end
        if not occupied then battleTestCustomRun.equip[slot] = candidate; break end
    end
    M.RefreshBattleTestCustom()
end

function M.StartBattleTest()
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    if arenaTestActive then M.ShowWarning("还在竞技场挑战中", nil, nil, true); return end
]====]
    if not GD.session.run then return end
    local source
    if battleTestScenario == "current" then source = GD.session.run
    elseif battleTestScenario == "custom" then source = battleTestCustomRun or GD.session.run
    else source = BalanceSim.GetTestScenario(tonumber(battleTestScenario:match("(%d+)$")) or 1) end
    if not battleTestActive then
        battleTestResumeBattle = battle
        battleTestNextUid = GD.nextUid
        battleTestNextGemUid = GD.nextGemUid
    end
    battleTestActive = true
    refreshAutoStatsHud()
    if R.battleTestLayerValue then R.battleTestLayerValue:SetDisabled(true) end
    battleTestLog = {}
    battle = Battle.new(copyTestRun(source))
    battle:applyPassives()
    M.BindBattleEvents()
    M.InitScene(); rebuildMonsters(); M.RefreshAll(); M.RefreshSkillCd()
    R.battleTestStatus:SetText("第" .. battleTestLayer .. "层战斗进行中")
    appendBattleTestLog("战斗开始，随机种子=" .. tostring(battle.seed))
end

function M.StartCriticalFeedbackTest()
    if not showGmSettings() then return end
    battleTestLayer = 100
    battleTestCustomRun = require("combat_feedback_test").Build(GD)
    battleTestScenario = "custom"
    M.RefreshBattleTest()
    M.StartBattleTest()
end

function M.StopBattleTest()
    if not battleTestActive then return end
    battleTestActive = false
    if R.battleTestLayerValue then R.battleTestLayerValue:SetDisabled(false) end
    if battleTestNextUid then GD.nextUid = battleTestNextUid end
    if battleTestNextGemUid then GD.nextGemUid = battleTestNextGemUid end
    battleTestNextUid = nil
    battleTestNextGemUid = nil
    battle = battleTestResumeBattle
    battleTestResumeBattle = nil
    M.BindBattleEvents(); M.InitScene(); rebuildMonsters(); M.RefreshAll()
    refreshAutoStatsHud()
end

local function formatBytes(b)
    if b >= 1024 * 1024 then return string.format("%.2f MB", b / (1024 * 1024)) end
    if b >= 1024 then return string.format("%.1f KB", b / 1024) end
    return string.format("%d B", math.floor(b))
end

refreshTelemetryLabels = function()
    if not R.trafficLabel or not R.updateRateLabel then return end
    R.trafficLabel:SetText("今日累计流量：" .. formatBytes(GD.TodayTrafficBytes())
        .. "（资源下载 + 云存档上行）")
    if telemetry.connected then
        R.updateRateLabel:SetText(string.format("数据更新频率：收 %.1f / 发 %.1f 包/秒；界面采样 1 次/秒",
            telemetry.inRate or 0, telemetry.outRate or 0))
    else
        R.updateRateLabel:SetText("数据更新频率：纯单机，无游戏服连接；界面采样 1 次/秒")
    end
    if R.adWatchLabel then
        R.adWatchLabel:SetText("激励视频观看（完成/请求）：" .. adWatchStatsText())
    end
end

local function updateTelemetry(dt)
    -- 连接速率：单机模式下 GetServerConnection() 返回 nil，这一整段都会跳过。
    local conn
    if network then pcall(function() conn = network:GetServerConnection() end) end
    telemetry.connected = conn ~= nil
    if conn then
        local inBytes, outBytes, inRate, outRate = 0, 0, 0, 0
        pcall(function() inBytes = math.max(0, conn:GetBytesInPerSec() or 0) end)
        pcall(function() outBytes = math.max(0, conn:GetBytesOutPerSec() or 0) end)
        pcall(function() inRate = math.max(0, conn:GetPacketsInPerSec() or 0) end)
        pcall(function() outRate = math.max(0, conn:GetPacketsOutPerSec() or 0) end)
        GD.AddTrafficBytes((inBytes + outBytes) * math.max(0, dt))
        telemetry.inRate, telemetry.outRate = inRate, outRate
    end
    telemetry.sampleTimer = telemetry.sampleTimer + math.max(0, dt)
    if telemetry.sampleTimer >= 1 then
        telemetry.sampleTimer = telemetry.sampleTimer % 1
        refreshTelemetryLabels()
        GD.FlushTraffic()
    end
end

-- ============================================================================
-- 每帧
-- ============================================================================
function M.UpdateImmediate(dt)
    M.SkillPointFly.Update(R.skillPointFlights,dt)
    M.SkillPointFly.Update(R.equipmentFlights,dt)
    for i=#(R.pendingSkillPointFlights or {}),1,-1 do
        local f=R.pendingSkillPointFlights[i]
        f.elapsed=f.elapsed+math.max(0,dt)
        f.layoutFrames=f.layoutFrames+1
        local icon=M.SkillTreeUI.PointIcon()
        -- 技能树刚显示时先等一帧渲染布局，避免读取到隐藏页面的旧坐标。
        local to=f.layoutFrames>1 and pageShown=='skill_tree' and icon and icon:GetAbsoluteLayoutForHitTest()
        if to and to.w>0 and to.h>0 and R.root then
            local started=M.SkillPointFly.Play(R.skillPointFlights,UI,R.root,f.x,f.y,
                to.x+to.w/2,to.y+to.h/2,function()
                    M.SkillTreeUI.EndPendingPoints(f.count)
                    if pageShown=='skill_tree' then
                        M.SkillTreeUI.Refresh()
                        M.SkillTreeUI.PulsePoints()
                    end
                end)
            if not started then M.SkillTreeUI.EndPendingPoints(f.count) end
            table.remove(R.pendingSkillPointFlights,i)
        elseif f.elapsed>=1 then
            M.SkillTreeUI.EndPendingPoints(f.count)
            table.remove(R.pendingSkillPointFlights,i)
        end
    end
    -- 技能树正在查看时，装备飞向页签，不抢走当前页面。
    if #(R.pendingEquipmentFlights or {})>0 and #(R.pendingSkillPointFlights or {})==0
        and #(R.skillPointFlights and R.skillPointFlights.items or {})==0 then
        local tab=R.tabBtns and R.tabBtns.battle and R.tabBtns.battle.btn
        for i=#R.pendingEquipmentFlights,1,-1 do
            local f=R.pendingEquipmentFlights[i]
            f.frames=f.frames+1
            local slot=(pageShown=='battle' and R.homeSlots[f.slot] and R.homeSlots[f.slot].btn)
                or (pageShown=='equipment' and M.EquipmentPage.SlotWidget(f.slot)) or tab
            local to=f.frames>1 and slot and slot:GetAbsoluteLayoutForHitTest()
            if to and to.w>0 and to.h>0 then
                local started=M.SkillPointFly.Play(R.equipmentFlights,UI,R.root,f.x,f.y,to.x+to.w/2,to.y+to.h/2,f.onArrive,f.visual)
                if not started and f.onArrive then f.onArrive() end
                table.remove(R.pendingEquipmentFlights,i)
            elseif f.frames>60 then
                if f.onArrive then f.onArrive() end
                table.remove(R.pendingEquipmentFlights,i)
            end
        end
    end
    M.SkillEffects.WarmTick(R.skillEffects) -- 分摊解码特效图集，放最前保证弹窗早退时也能推进
    M.SkillPerf.Frame(dt)
    -- TEMP 闪白探针汇总（诊断完删）：每秒一条，报告本秒渲染阶段白闪的分项耗时。
    do
        local probe = M.flashProbe
        local now = time:GetElapsedTime()
        if probe.spines > 0 and now - probe.reportAt >= 1 then
            print(string.format("[flash-probe] spines=%d build=%.0fms tint=%.0fms restore=%.0fms draw=%.0fms",
                probe.spines, probe.buildMs, probe.tintMs, probe.restoreMs, probe.drawMs))
            probe.reportAt = now
            probe.spines, probe.buildMs, probe.tintMs, probe.restoreMs, probe.drawMs = 0, 0, 0, 0, 0
        end
    end
    M.UpdateHitStops(dt)
    M.UpdateMonsterDeaths(dt)
    M.SkillEffects.Update(R.skillEffects,dt,M.skillEffectDemo and 1 or GameSpeed)
    if M.skillEffectDemo then
        local pose=M.SkillEffectPose(battle and battle.player)
        if pose then M.ShieldEffect.Update(R.shieldEffect,battle.player,battle.round,
            pose.x,pose.feet,pose.h,1,R.heroHpTop) end
        updateCombatFeedback(dt)
        M.UpdateCombatIcons(dt)
        return
    end
    M.CheckAdWatchdog(dt) -- 引导/离线弹窗提前返回时，广告等待也必须能结束。
    M.PetUI.Tick(dt,pageShown=='pet')
    if pageShown=='monster_atlas' then M.MonsterAtlasUI.UpdateScale() end
    -- 只检查起拖的那根手指；另一根手指仍按住时也不能保留已松开的拖拽。
    if dragCtx and dragCtx:IsDragging() and not dragIsMouse and dragPointerId ~= nil
        and not UIInput.GetPointer(dragPointerId) then
        cancelActiveDrag()
    end
    if M.ActivityUI then
        M.ActivityUI.tick(pageShown=="battle" and M.UsesHeroGear() and not newPlayerGuideOverlay and not offlineRewardOverlay)
    end
    if (M.RiftUI and M.RiftUI.active()) or (M.WarehouseUI and M.WarehouseUI.active()) or (M.SpiritUI and M.SpiritUI.active()) or newPlayerGuideOverlay or offlineRewardOverlay
        or (M.ActivityUI and M.ActivityUI.active()) or (M.EquipmentUI and M.EquipmentUI.ComparingDrop())
        or (M.AutoUI and M.AutoUI.active()) or require("hero_campaign_ui").opened()
        or (M.EquipmentUI and M.EquipmentUI.World.active()) or (M.RealmUI and M.RealmUI.active()) then
        M.updateRealtimeGround(dt)
        return
    end
    -- 即时制不再运行极限试炼后台；暂停而不丢弃已有挑战状态。
    if not battleTestActive and not M.rt then
        local ended = M.TrialBackground.Update(dt)
        if ended then
            local reward = ended.reward
            if reward and reward.spins > 0 then
                gameToast(string.format("后台极限挑战结束：转盘%d次，%s属性点%s。", reward.spins,
                    GD.fmtNum(reward.points or 0), reward.settled and "已存入主线" or "待保存"))
                if reward.settled then applyConfiguredAutoBuild(GD.session.run); M.RefreshAttr(); M.RefreshTop() end
            else
                gameToast(string.format("后台极限挑战已结束：第%d层第%d波，纪录已保存。", ended.layer, ended.wave))
            end
        end
    end
    local paidTrialPoints = M.TrialRewards.Retry(dt)
    if paidTrialPoints > 0 then
        if GD.session.mode == "main" then applyConfiguredAutoBuild(GD.session.run); M.RefreshAttr(); M.RefreshTop() end
        gameToast("极限转盘奖励已保存：主线属性点+" .. GD.fmtNum(paidTrialPoints))
    end
    M.EvolutionUI.Tick(dt)
    M.FlushAutoSynthesis()
    M.RefreshCrazyTimeEntry()
    taskRefreshTimer = taskRefreshTimer - dt
    if R.taskRows and taskRefreshTimer <= 0 then
        M.RefreshTasks(); taskRefreshTimer = 0.25
        local item = R.taskRows[1] and R.taskRows[1].item
        local g=M.UsesHeroGear() and GD.main.heroResources.gear
        if pageShown=="battle" and item and item.complete and item.task.autoTask and require("hero_auto").enabled(g)
            and require("hero_auto").selected(g,"task") and not HeroHome.menuActive() and not require("hero_campaign_ui").opened()
            and not require("hero_reward_ui").isOpen(R.root) then
            if R.autoClaimCode~=item.task.code then R.autoClaimCode,R.autoClaimTime=item.task.code,0 end
            R.autoClaimTime=R.autoClaimTime+.25
            if R.autoClaimTime>=1 then
                R.autoClaimTime=0
                R.taskRows[1].panel.props.onClick(true)
            end
        else R.autoClaimCode=nil end
        if GD.session.mode=='main' and GD.main and GD.main.petGuideState=='waiting'
            and (GD.HeroPetGuideReady() or (item and item.task.code=='MAIN_028' and item.complete)) then
            GD.main.petGuideState='pending'
            GD.SaveNow()
        end
    end
    if GD.session.mode=='main' and GD.main and GD.main.petGuideState=='pending'
        and GD.main.newPlayerGuideDone and not battleTestActive and not M.PetUI.testState
        and not M.PetUI.guide and not M.EvolutionUI.guide and M.PetUI.page then
        M.ShowPage('pet'); M.PetUI.OpenGuide(false)
    end
    if balanceJob then
        local job = balanceJob
        if not job.current then
            job.current = BalanceSim.StartCuratedOne(job.index, { trace = true, pointBudget = job.pointBudget })
        end
        local done, m = BalanceSim.StepCuratedOne(job.current)
        if done then
            job.results[#job.results + 1] = m
            job.current = nil
            job.index = job.index + 1
            if job.index > job.endIndex then
                balanceJob = nil
                M.showBalanceResults(job.results, job.batch, job.pointBudget)
            end
        end
    end
    -- 全局兜底：若拖拽中但左键已松开（在格子外松手，格子收不到 pointerUp），取消拖拽，
    -- 避免拖拽幻影方块残留在屏幕上跟随鼠标。仅对鼠标拖拽生效：
    -- 触摸端 GetMouseButtonDown 恒为 false；触摸另用上方起拖指针检查兜底。
    if dragCtx and dragCtx:IsDragging() and dragIsMouse and input and not input:GetMouseButtonDown(MOUSEB_LEFT) then
        synthPickup = false
        local data = dragCtx:GetDragData()
        local target = data and data.fromTree and findDropTarget(dragCtx.cursorX_, dragCtx.cursorY_)
            or (data and data.kind == "equip"
            and (pointInWidget(R.page_skill, dragCtx.cursorX_, dragCtx.cursorY_)
                or pointInWidget(R.page_skill_tree, dragCtx.cursorX_, dragCtx.cursorY_)) and R.bagDropTarget or nil)
        dragCtx:EndDrag(target)
    end
    if retryCountdown then
        local rc = retryCountdown
        if battle ~= rc.battle or GD.session.run ~= rc.run then
            retryCountdown = nil
        else
            rc.left = rc.left - dt
            local animationDone = not rc.deathSpine or rc.deathSpine._completedAnimation == rc.deathAnimation
            if not animationDone and rc.deathDuration and rc.deathDuration > 0
                and rc.deathSpine._currentAnimation == rc.deathAnimation then
                animationDone = rc.deathSpine:GetTrackTime(0) >= rc.deathDuration
            end
            if rc.left <= 0 and animationDone then
                print('[death-feedback] animation complete; retrying')
                retryCountdown = nil
                GD.RestartCurrentRun()
                M.NewBattle(); M.InitScene(); rebuildMonsters(); M.RefreshAll()
            end
        end
    end
    gameTickSpeed(dt)   -- X3 到期检查（与战斗存在与否无关）
    if M.EquipmentEnabled() and M.rt and GD.main and GD.main.equipmentState and GD.main.equipmentState.meditating
        and GD.session.mode == 'main' then
        M.equipmentMeditationElapsed = (M.equipmentMeditationElapsed or 0) + dt
        if M.equipmentMeditationElapsed >= GD.Equipment.rules.meditationSeconds then
            M.equipmentMeditationElapsed = 0
            local ok, reason = GD.ChangeEquipment('meditationReward')
            if not ok and reason then gameToast(reason, {duration=2,variant='warning'}) end
        end
    else M.equipmentMeditationElapsed = 0 end
    attrHoldTick(dt)    -- 属性 +/- 按钮长按连发
    updateFps(dt)
    updateTelemetry(dt)
    updateCombatFeedback(dt)
    if not battle then M.ShieldEffect.Update(R.shieldEffect, nil); return end
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    if arenaTestActive and arenaCountdown then
        arenaCountdown = math.max(0, arenaCountdown - dt)
        if arenaCountdown > 0 then
            if R.arenaCountdownLabel then
                R.arenaCountdownLabel:SetText("竞技场挑战  " .. tostring(math.ceil(arenaCountdown)))
            end
        else
            arenaCountdown = nil
            if R.arenaCountdownPanel then R.arenaCountdownPanel:Destroy() end
            R.arenaCountdownPanel, R.arenaCountdownLabel = nil, nil
        end
    else
        battle:Update(dt * GameSpeed)   -- 逻辑时钟按档位倍率推进
    end
    if arenaTestActive and arenaFinishDelay then
        arenaFinishDelay = arenaFinishDelay - dt
        if arenaFinishDelay <= 0 then M.StopArenaTest(true); return end
    end
]====]
    if GD.session.mode == "main" and GD.session.run == battle.run and battle.run.mode == "main"
        and GD.main and GD.main.monsterAtlas and M.MonsterAtlasUI.Unlocked(GD.main.bestLayer)
        and (battle.state == "fighting" or battle.state == "break" or battle.state == "layerClear") then
        require("monster_atlas").Tick(GD.main.monsterAtlas, dt) -- 实际运行时间，不受战斗倍速影响
    end
    if M.rt then
        local realtime = M.rt
        local previousDistance = realtime.distance or 0
        local st=M.UsesHeroGear() and GD.main.heroResources
        local auto=require("hero_auto")
        if pageShown=="battle" and battle.heroGear and battle.heroGear.farming and realtime:canEnterBoss()
            and #battle.heroGear.queue==0 and not require("hero_campaign_ui").mounted() then
            require("hero_campaign_ui").ready(M.HeroEquipmentOptions(),realtime,battle.layer)
        end
        local paused=st and battle.heroGear and auto.enabled(st.gear) and not auto.canPay(st)
            and realtime.state=="advance" and not battle.heroGear.plan.bossRoom and #battle.heroGear.queue==0
        if paused then
            if not R.autoEnergyPaused then gameToast("混沌石不足，自动战斗已暂停") end
        else
            realtime:Update(dt * GameSpeed)
        end
        if realtime.state~="bossReady" then R.autoEnergyPaused=paused end
        -- 交战追赶、波间推进和过关冲刺都按实际位移驱动跑步；施法停步时保持静止。
        if M.rt == realtime then
            realtime._playerMoving = (realtime.distance or 0) > previousDistance + 0.001
        end
    else
        battle:Update(dt * GameSpeed)   -- 回合制逻辑时钟按档位倍率推进
    end
    M.RenderBattleScene(dt)
    M.RefreshTop()
end

function M.RenderBattleScene(dt)
    local visualDt = dt * GameSpeed
    require('jinzha_sword_effect').Update(R.jinzhaEffect,visualDt)
    if M.rt then
        require('jinzha_sword_effect').SyncCombat(R.jinzhaEffect,M.rt,HERO_X+HERO_W/2,GEO.groundFront)
    end
    if not R.activity then M.RefreshSkillCd() end
    -- 白闪由受击动画自己的轨道时间驱动；停顿时冻结，恢复时与受击动作同步衰减。
    -- 出手位移：读取 battle.action（who/target）+ who.adv 插值，近战走到目标身前再回位
    -- （即时制无回合出手动作，battle.action 恒为 nil → 主角/怪均走即时制位置映射分支）
    local act = battle.action
    -- 闪避计时推进：0.25s 完成"后移-归位"（sin 半波，峰值 40px）
    local DODGE_T = 0.25
    if R.dodges then
        for u, t in pairs(R.dodges) do
            t = t + visualDt
            R.dodges[u] = (t < DODGE_T) and t or nil
        end
    end
    -- 即时制：推进出手前冲计时 + 重算车道（并行攻击不重叠的关键步）
    if M.rt then
        M.advanceRealtimeLunge(visualDt)
        M.layoutRealtimeLanes(visualDt)
        local function syncLocomotion(who, spine)
            if not who or not spine or not spine:IsLoaded() then return end
            if who.__isPlayer and battle.state == "dead" then return end
            local anim = locomotionAnimation(who)
            local config = who.__isPlayer and GD.cfg.monsters.spine.animPlayer or GD.cfg.monsters.spine.animMonster
            local current = spine._currentAnimation
            local actionFinished = current and spine._completedAnimation == current
            local movingPlayer = who.__isPlayer and M.rt._playerMoving
            -- 接敌最后一小段位移和起手可能同帧发生，已起手就先让攻击首帧出画。
            local movingCanInterrupt = movingPlayer and (GameSpeed <= 1 or current ~= config.attack or spine:GetTrackTime(0) > 0)
            if anim and current ~= anim and (not current or current == config.idle or current == config.move
                or (who.__isPlayer and (actionFinished or movingCanInterrupt))) then
                if movingPlayer and current then spine:SetMix(current, anim, 0) end
                spine:SetAnimation(anim, true)
            end
        end
        syncLocomotion(battle.player, R.heroSpine)
        for _, monster in ipairs(battle.monsters) do
            if monster.alive then syncLocomotion(monster, monster._spine) end
        end
    end
    local function dodgeOff(u)
        local t = R.dodges and R.dodges[u]
        if not t then return 0 end
        local dir = u.__isPlayer and -1 or 1   -- 怪物向右撤（远离主角），主角向左撤
        -- 后退距离 = 目标模型宽度的一半
        local dist = u.__isPlayer and (HERO_W / 2) or ((u._lay and u._lay.w or 150) / 2)
        return dir * math.sin(t / DODGE_T * math.pi) * dist
    end
    -- 护盾跟随位置：默认站桩位置，有 Spine 时下面按身体实际位置覆盖
    local shieldCx, shieldFeetY = HERO_X + HERO_W / 2, GEO.heroY + HERO_H
    if battle.player then
        R.playerHpFill:SetStyle({ width = math.max(0, math.floor((R.playerHpW or HERO_W) * (battle.player.hp / battle.player.maxHp))) })
        -- 主角 Spine 已按包围盒归一化，身体位于框中心 → 位移/血条都按"身体中心"计算
        local fit = R.heroFit --[[@as any]]
        if fit and R.heroSpine then
            local bodyCx, bottom = fit.restCx, fit.restBottom
            if act and act.who == battle.player and act.target and act.target._lay then
                local tl = act.target._lay
                local adv = battle.player.adv or 0
                bodyCx = fit.restCx + ((tl.x - 40) - fit.restCx) * adv            -- 目标身体左侧前方
                bottom = fit.restBottom + ((tl.y + tl.h) - fit.restBottom) * adv  -- 深度：走到目标所在行地线
            end
            bodyCx = bodyCx + dodgeOff(battle.player) + (M.rt and M.rtLungeOff(battle.player) or 0)
            -- 御剑时在活动区内上下左右漂移。
            if M.rt then
                bodyCx = bodyCx + M.rt:playerScreenOffset() + M.rt.rules.heroHoverOffsetX(M.rt.core.time)
                bottom = bottom + M.rt.rules.heroHoverOffset(M.rt.core.time)
            end
            local art=M.rt and M.rt.core.heroGear and M.rt.core.heroGear.art
            local scale=1
            if art then
                local t=M.rt.core.time
                if t<art.leap then
                    local arc=math.sin((art.leap-t)/.65*math.pi)
                    bottom=bottom-116*arc
                end
                if t<art.rage then scale=1.10+(art.rageRune==1142 and art.surge*(art.rageMax and .04 or .02) or 0) end
                if art.spirit then scale=scale*require("hero_spirit_proc").body(art,t) end
            end
            if (art and art.allies) or R.artAllies then
                R.artAllies=R.artAllies or {}
                for i=1,3 do
                    local unit=art and art.allies and art.allies[i]
                    local node=R.artAllies[i]
                    if unit and unit.alive and M.rt.core.time<unit.untilTime then
                        node=node or require("hero_skill_ui").parts.icon(R.scene,14,bodyCx,bottom,104)
                        R.artAllies[i]=node
                        node:SetVisible(true)
                        node:SetStyle{left=bodyCx+unit.wx-M.rt.distance-52,top=bottom-154-(i-1)*95+8*math.sin(M.rt.core.time*5)}
                    elseif node then node:SetVisible(false) end
                end
            end
            local pose={left=bodyCx-fit.boxW*fit.frac*scale,top=bottom-fit.targetH*scale}
            if scale~=(fit.artScale or 1) then
                pose.width,pose.height=fit.boxW*scale,fit.targetH*scale
                fit.artScale=scale
            end
            R.heroSpine:SetStyle(pose)
            shieldCx, shieldFeetY = bodyCx, bottom   -- 护盾跟随身体（含出手位移/闪避）
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
            if arenaTestActive and R.arenaMyName then
                R.arenaMyName:SetStyle({left = bodyCx - (HERO_W + 50) / 2,
                    top = math.min(GEO.sceneH - 36, bottom + 3)})
            end
]====]
            if R.heroHpTrack then
                local hpTop = math.max(2, fit.hpTop + (bottom - fit.restBottom))
                local hpLeft = bodyCx - M.HERO_HP_WIDTH / 2
                R.heroHpTrack:SetStyle({ left = hpLeft, top = hpTop })
                R.heroHpLeft, R.heroHpTop = hpLeft, hpTop
            end
        else
            R.heroNode:SetStyle({ left = HERO_X+HERO_W*0.25 })
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
            if arenaTestActive and R.arenaMyName then
                R.arenaMyName:SetStyle({left = HERO_X - 25, top = math.min(GEO.sceneH - 36, GEO.heroY + HERO_H + 3)})
            end
]====]
            local hpLeft = HERO_X + (HERO_W - M.HERO_HP_WIDTH) / 2
            R.heroHpTrack:SetStyle({ left = hpLeft })
            R.heroHpLeft, R.heroHpTop = hpLeft, (GEO.heroY or 0) + M.HERO_HP_Y_OFFSET
        end
    end
    if R.heroSword then M.SyncFlyingMount(R,shieldCx,shieldFeetY,visualDt) end
    if R.jinzhaFireReady then
        M.FireJinzhaSwords(R.jinzhaFireReady)
        R.jinzhaFireReady = nil
    end
    M.ShieldEffect.Update(R.shieldEffect, battle.player, battle.round,
        shieldCx, shieldFeetY, HERO_H, GameSpeed, R.heroHpTop)
    for _, m in ipairs(battle.monsters) do
        if m._w and m._lay then
            local left, top
            if M.rt and m.rt then
                -- 即时制：车道排布后的屏幕位（保证并行出手时各怪主体不重叠）；
                -- 死亡怪冻结在生前最后位置淡出。
                if m.alive then
                    left, top = m._rtLaneX, m._rtLaneY
                    -- 走动 bob：未交战（仍在逼近）时按步频相位上下起伏，脚底不脱地线。
                    if m._rtVisualMoving then
                        top = top - math.floor(3 + 4 * (0.5 + 0.5 * math.sin(m.rt.walkAcc * 9 + m.slot)))
                    end
                    -- 出手前冲：近战怪向左扑 30px、远程怪后坐 14px，与主角前冲同步可读
                    left = left + M.rtLungeOff(m)
                    m._rtShownX, m._rtShownY = left, top
                    -- 入场淡入：出生 0.45 秒内由 0 渐显到 1，避免新怪瞬间弹出。
                    if (m._rtOpacity ~= 1 or m.rt.spawnDt < 0.45) then
                        local op = math.min(1, m.rt.spawnDt / 0.45)
                        if op ~= m._rtOpacity then
                            m._rtOpacity = op
                            m._w:SetStyle({ opacity = op })
                        end
                    end
                else
                    left, top = m._rtShownX or m._lay.x, m._rtShownY or m._lay.y
                end
            else
                left, top = m._lay.x, m._lay.y
                if act and act.who == m and m._lay.x > 0 then
                    -- 靠近主角：水平站定其右侧前方 + 深度走到主角所在行（远程不移动：adv 恒为 0）
                    local adv = m.adv or 0
                    local stand = HERO_X + HERO_W + 8
                    if stand < m._lay.x then left = m._lay.x + (stand - m._lay.x) * adv end
                    local tTop = GEO.groundFront - m._lay.h
                    top = m._lay.y + (tTop - m._lay.y) * adv
                end
            end
            left = left + dodgeOff(m)
            -- 停在原位的怪物无需重复写 Yoga，避免 24 个单位每帧使布局变脏。
            if m._w.props.left ~= left or m._w.props.top ~= top then
                m._w:SetStyle({ left = left, top = top })
            end
            -- 用初始骨骼包围盒和脚底作基准，避免缩放漂移，血条只跟随高度。
            local fit=m._bodyFit
            local scale=m.rt and m.rt.bodyScale or 1
            if fit and fit.scale~=scale then
                fit.scale=scale
                local cx=m._lay.w/2
                m._visualH=fit.height*scale
                if m._spine then
                    m._spine:SetStyle{left=cx+(fit.left-cx)*scale,top=m._lay.h-m._visualH,
                        width=fit.width*scale,height=m._visualH}
                end
                m._hpBarTop=fit.hpTop+fit.height-m._visualH
                fit.hpTrack:SetStyle{top=m._hpBarTop}
            end
            -- 每只怪独立护盾特效（怪物当前无护盾来源时 Amount=0，不会创建 widget）
            M.ShieldEffect.Update(R.shieldEffect, m, battle.round,
                left + m._lay.w / 2, top + m._lay.h, m._visualH or m._lay.h, GameSpeed, nil)
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
            m._renderHpLeft, m._renderHpTop = left, top + (m._hpBarTop or 0)
]====]
            m._renderHpLeft, m._renderHpTop = left + (m._hpOffsetX or 0), top + m._hpBarTop
        end
    end
    M.UpdateCombatIcons(dt)
    M.SkillEffects.Follow(R.skillEffects)
    M.updateRealtimeGround(dt)
end

-- 玩法只提供同一即时制内核的对局数据。征战的场景构建、命中事件和逐帧绘制在此复用。
-- 只在同步调用内切换渲染上下文，禁止在这里推进对局、挂起协程或切换 GD.session。
function M.AttachRealtimeField(host,rt)
    local resources={activity=true,root=host,stage=host}
    local core=rt.core
    local field={speed=1}
    local function invoke(fn,...)
        local oldR,oldBattle,oldRt,oldSpeed=R,battle,M.rt,GameSpeed
        R,battle,M.rt,GameSpeed=resources,core,rt,field.speed
        local ok,err=pcall(fn,...)
        R,battle,M.rt,GameSpeed=oldR,oldBattle,oldRt,oldSpeed
        if not ok then error(err,0) end
    end
    invoke(M.BuildRealtimeField,host)
    invoke(M.InitScene)
    -- 只转发表现。关卡推进、任务、主线掉落、死亡重试均留在原对局。
    local events=core.events
    core.events={}
    invoke(M.BindBattleEvents)
    local visuals=core.events
    core.events=events
    for _,name in ipairs({"onAttackImpact","onMonsterHurt","onKill","onUnitAttackStart",
        "onComboAttackStart","onAttackAnimationEnd","onUnitDodge","onPlayerHurt","onPlayerHeal",
        "onShield","onSkillImpact","onRuneImpact","onSkillHeal"}) do
        local prior,visual=events[name],assert(visuals[name])
        events[name]=function(...)
            if prior then prior(...) end
            if field.wave==core.wave then invoke(visual,...) end
        end
    end
    function field:showUnits(visible)
        resources.scene:SetVisible(visible)
    end
    function field:setSpeed(speed)
        if speed==self.speed then return end
        self.speed=speed
        invoke(gameApplySpineSpeed)
    end
    local function render(dt)
        if field.wave~=core.wave then
            field.wave=core.wave
            rebuildMonsters()
        end
        M.SkillEffects.WarmTick(R.skillEffects)
        M.UpdateHitStops(dt)
        M.UpdateMonsterDeaths(dt)
        M.SkillEffects.Update(R.skillEffects,dt,GameSpeed)
        updateCombatFeedback(dt)
        M.RenderBattleScene(dt)
    end
    function field:sync(speed)
        self:setSpeed(speed)
        local elapsed=core.time-(self.time or core.time)
        self.time=core.time
        invoke(render,elapsed/math.max(1,speed))
    end
    return field
end

function M.Update(dt)
    M.WarmNextMonsters()
    local world=M.EquipmentUI and M.EquipmentUI.World
    if world and world.active() then world.tick() end
    if M.RealmUI and M.RealmUI.active() then M.RealmUI.tick() end
    -- 波间显示手动掉落，其他页面不抢焦点。逐件处理后才继续推进。
    if M.EquipmentUI and M.rt and GD.session.mode=='main' and not battleTestActive
        and pageShown=='battle' and (M.rt.state=='advance' or M.rt.state=='stageClear' or M.rt.state=='bossReady')
        and not (world and world.active())
        and not (M.ActivityUI and M.ActivityUI.active())
        and not (M.RealmUI and M.RealmUI.active())
        and not (M.AutoUI and M.AutoUI.active()) and not require("hero_campaign_ui").opened()
        and not newPlayerGuideOverlay and not offlineRewardOverlay and not HeroHome.menuActive()
        and not (M.RiftUI and M.RiftUI.active())
        and not require("hero_reward_ui").isOpen(R.root) then
        M.EquipmentUI.TickRecommendations({root=R.root,sw=SW,sh=SH,confirm=M.ShowChoice,onOpen=M.RefreshTasks,hero=M.UsesHeroGear(),
            getState=function() return GD.main and GD.main.equipmentState end,
            change=function(...) return GD.ChangeEquipment(...) end,
            renderSlices=M.RenderPageSlices,
            setupScroll=function(scroll) enableMousePanScroll(scroll);enableScrollInertia(scroll) end,
            notify=function(message,kind) gameToast(message,{duration=2,variant=kind or 'warning'}) end,
            changed=function(action,item)
                if action~='dismantle' and battle and battle.player then
                    battle.evolvedSkills={};battle:applyPassives()
                    M.RefreshHeroHome()
                    R.pendingEquipmentFlights=R.pendingEquipmentFlights or {}
                    R.pendingEquipmentFlights[#R.pendingEquipmentFlights+1]={
                        x=SW/2+(action=='replaceDrop' and 350 or 115),y=805,slot=item.slot,frames=0,
                        visual=M.EquipmentFlightVisual(item)}
                end
                M.RefreshTop()
            end})
    end
    local buffNow = os.time()
    if R.adBuffLastUpdate ~= buffNow then
        R.adBuffLastUpdate = buffNow
        M.RefreshAdBuffIcons()
    end
    if M.frameRefreshPending then return M.UpdateImmediate(dt) end
    M.frameRefreshPending = {}
    local ok, err = xpcall(M.UpdateImmediate, debug.traceback, dt)
    local pending = M.frameRefreshPending
    M.frameRefreshPending = nil
    -- 同帧只提交最终显示；奖励、配装、被动和技能状态已在原回调即时更新。
    if pending.equip then M.RefreshEquip() end
    if pending.bag then M.RefreshBag() end
    if pending.gemBag then M.RefreshGemBag() end
    if pending.autoStats then refreshAutoStatsHud() end
    if pending.attr then M.RefreshAttr() end
    if pending.top then M.RefreshTop() end
    if not ok then error(err, 0) end
    if R.roomProgress then R.roomProgress:sync(M.rt) end
    if R.compactHome and R.syncHome then R.syncHome() end
    M.TrackCombatPower()
    if M.powerBanner then M.CombatPowerBanner.Update(M.powerBanner,dt) end
end

-- 仅供本地专用入口调用：真实战斗画面、两侧待机、按钮单次播放，完全不推进战斗。
function M.PlaySkillEffectDemoHit(target,key)
    if not M.skillEffectDemo or not battle or not target or target.alive==false then return end
    playAct(target,"hurt") -- 复用受击动画/Spine双色白闪，播完自动回idle。
    Audio.PlaySfx("attack_basic")
    print("[SKILL_VFX_DEMO] hit "..tostring(key))
end

function M.ShowSkillEffectDemo()
    assert(showGmSettings(),"技能特效演示仅供本地预览")
    assert(battle and battle.monsters and battle.monsters[1],"演示需要已初始化的战斗")
    M.skillEffectDemo=true
    battle.monsters={battle.monsters[1]}
    battle.monsters[1].slot=1
    battle.action,battle.pendingCast,battle.castQueue=nil,nil,{}
    battle.player.adv=0
    rebuildMonsters()
    R.page_attr:SetVisible(false)
    if R.heroPage then R.heroPage:SetVisible(false) end
    local panel=UI.Panel{id="skill_effect_demo_panel",position="absolute",left=24,top=GEO.pageTop,
        width=W-48,height=SH-GEO.pageTop-48,zIndex=150,backgroundColor={20,31,45,248},borderRadius=20}
    R.stage:AddChild(panel)
    panel:AddChild(UI.Label{text="技能特效预览",position="absolute",left=24,top=22,width=W-96,height=56,
        fontSize=38,fontColor=C.gold,textAlign="center",pointerEvents="none"})
    panel:AddChild(UI.Label{text="两侧待机 · 点击单次播放 · 不产生伤害或存档",position="absolute",left=24,top=86,
        width=W-96,height=42,fontSize=24,fontColor=C.white,textAlign="center",pointerEvents="none"})
    local choices={{1,"烈阳斩"},{2,"焚天诀"},{3,"血爆"},{8,"陨星坠"},{12,"剑刃风暴"},
        {13,"巨力破"},{14,"神罚"},{16,"断魂斩"},{7,"回春咒"},{4,"玄冰盾"}}
    M.skillEffectDemoButtons={}
    for i,choice in ipairs(choices) do
        local family,name=choice[1],choice[2]
        local col,row=(i-1)%3,math.floor((i-1)/3)
        local button=UI.Button{id="skill_effect_demo_"..family,text=name,position="absolute",
            left=24+col*328,top=154+row*110,width=310,height=88,fontSize=30,
            backgroundColor={50,74,102,255},textColor=C.white,borderRadius=14,
            onClick=function()
                M.SkillEffects.Reset(R.skillEffects)
                if family==4 then
                    battle.player.shield=battle.player.maxHp
                else
                    M.SkillEffects.Demo(R.skillEffects,family,battle.player,battle.monsters[1],M.PlaySkillEffectDemoHit)
                end
                M.ShowSkillShout(name,{255,220,120,255})
                print("[SKILL_VFX_DEMO] play "..family.." "..name)
            end}
        bindPressFeedback(button,button)
        M.skillEffectDemoButtons[family]=button
        panel:AddChild(button)
    end
    panel:AddChild(UI.Button{id="skill_effect_demo_shield",text="护盾对位：开 / 关",position="absolute",left=24,top=614,
        width=476,height=76,fontSize=28,onClick=function()
            battle.player.shield=(battle.player.shield or 0)>0 and 0 or battle.player.maxHp
        end})
    panel:AddChild(UI.Button{id="skill_effect_demo_clear",text="清除特效",position="absolute",left=524,top=614,
        width=476,height=76,fontSize=28,onClick=function()M.SkillEffects.Clear(R.skillEffects);battle.player.shield=0 end})
    panel:AddChild(UI.Label{text="尺寸：陨星3倍 · 风暴2倍 · 其余攻击1.5倍\n播放1.5倍速 · 回春1.2倍 · 玄冰盾1倍",position="absolute",
        left=24,top=714,width=W-96,height=94,fontSize=25,fontColor={180,201,220,255},textAlign="center",pointerEvents="none"})
    return R.skillEffects
end

-- ============================================================================
-- 构建根
-- ============================================================================
function M.Build(rootPanel)
    -- UI.GetRoot() 同时由SDK宿主使用。所有游戏内层级只在此容器内排序，
    -- 容器整体低于宿主默认0层；进化、拖拽、提示等不能越过SDK全屏界面。
    local gameLayer = UI.Panel { id = "game_ui_layer", position = "absolute", left = 0, top = 0,
        width = "100%", height = "100%", zIndex = -1, pointerEvents = "box-none" }
    rootPanel:AddChild(gameLayer)
    rootPanel = gameLayer
    R.root = rootPanel
    M.powerBanner = M.CombatPowerBanner.New(UI,rootPanel,SW,SH,GD.fmtNum)
    M.powerBattle=nil; M.powerRun=nil
    R.skillPointFlights = M.SkillPointFly.New()
    R.equipmentFlights = M.SkillPointFly.New()
    R.pendingEquipmentFlights = {}
    localGmSpeed = nil
    speedSel = math.max(1, math.min(#SPEED_RULES,
        math.floor(tonumber(GD.main and GD.main.battleSpeedIndex) or 1)))
    gmSpeedOverride = CloudSave.IsGM() and GD.main and GD.main.gmSpeedOverride == true or false
    if SPEED_RULES[speedSel].requiresAd and not gmSpeedOverride
        and (GD.main.speed3End or 0) <= os.time() then
        speedSel = gameNormalSpeedIndex()
        GD.main.battleSpeedIndex = speedSel
        GD.SaveSettingsNow()
    end
    M.ApplyModeSpeed()
    M.SetupDrag()
    -- 持续观察后台资源下载并计入流量。不传 onComplete 就不会在空闲时自动注销，
    -- 因而能覆盖本次会话后续的每一次 DWP 下载（旧的 SetDownloadObserver 是单槽位
    -- 且会在下载结束时被清掉，启动期和之后的下载都统计不到）。
    -- 这里的观察者只负责累计；真正的早启动实例在 main.lua，用来覆盖 Build 之前的启动期下载。
    if cache and cache.ObserveDownloads then
        pcall(function()
            cache:ObserveDownloads(function(_, _, completedBytes)
                GD.AddTrafficBytes(completedBytes)
            end)
        end)
    end

    -- 自适应几何：先按实际屏高算出上/下UI预留与战斗区中心，再据此搭建
    M.ComputeGeometry()

    -- 全屏底图（最底层）：同时承担 battle_bg 战斗背景功能（铺满实际屏幕）
    local bg = UI.Panel {
        id = "battle_background",
        position = "absolute", left = 0, top = 0, width = SW, height = SH,
        zIndex = 0,
        backgroundImage = 'image/fengshen_ui/approved_background.png', backgroundFit = "cover",
        pointerEvents = "none",
    }
    R.bg = bg
    rootPanel:AddChild(bg)

    dragCtx:SetZIndex(20)
    rootPanel:AddChild(dragCtx)

    -- 内容舞台：宽度固定设计宽1080，水平居中（SW>1080 时两侧露出底图）
    local stage = UI.Panel { position = "absolute", left = OX, top = 0, width = W, height = SH, zIndex = 10, pointerEvents = "box-none" }
    R.stage = stage
    stage:AddChild(buildTopBattle())
    R.page_attr = buildAttrPage(); stage:AddChild(R.page_attr)
    R.page_skill = buildSkillPage(false); stage:AddChild(R.page_skill)
    R.page_gem = buildSkillPage(true)
    R.page_skill_tree = M.SkillTreeUI.Build { page=makePageFrame(), data=GD,renderSlices=M.RenderPageSlices,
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
        setupScroll=function(scroll) enableMousePanScroll(scroll,function() return synthPickup or bagPressOnCell end); enableScrollInertia(scroll) end,
        bindDrag=function(button,skill) M.BindTreeSkillDrag(button,skill) end,
        notify=function(message,kind) M.ShowTips(message,TipStyle.Color(kind or 'warning'),nil,true) end,
        showSkill=function(id, x, y, h) M.ShowSkillTip(id, x, y, h,nil,nil,true) end }
    R.page_skill_tree:AddChild(R.page_gem)
    local function skillTab(id,text,left,target)
        local tab=UI.Panel{id=id,position='absolute',left=left,top=16,width=210,height=52,
            backgroundColor={248,230,201,255},borderWidth=2,borderColor={169,127,84,255},
            borderRadius=11,boxShadow={{x=0,y=3,blur=4,color={88,52,29,100}}},
            justifyContent='center',alignItems='center',
            onClick=function() M.ShowPage(target) end}
        local caption=UI.Label{text=text,fontSize=23,fontWeight='bold',fontColor=C.ink,pointerEvents='none'}
        tab:AddChild(caption)
        bindPressFeedback(tab)
        R.page_skill_tree:AddChild(tab)
        return tab,caption
    end
    R.skillTreeTab,R.skillTreeTabLabel=skillTab('skill_tree_tab','技能树',316,'skill_tree')
    R.skillGemTab,R.skillGemTabLabel=skillTab('skill_tree_gem_bag','技能宝石',534,'gem')
    M.RefreshSkillGemAccess()
    R.skillGemBagRedDot=UI.Panel{position='absolute',right=3,top=2,width=20,height=20,
        backgroundImage=A.ui_red_dot,backgroundFit='contain',pointerEvents='none'}
    R.skillGemBagRedDot:SetVisible(false)
    R.skillGemTab:AddChild(R.skillGemBagRedDot)
    stage:AddChild(R.page_skill_tree)
    R.page_pet=M.PetUI.Build{page=makePageFrame(),pageTop=GEO.pageTop,root=rootPanel,sw=SW,sh=SH,
        isRealtime=function() return M.realtimeMode() and GD.session.mode=='main' end,
        showPage=function(id)M.ShowPage(id)end,bindPressFeedback=bindPressFeedback,
        setupScroll=function(scroll)enableMousePanScroll(scroll);enableScrollInertia(scroll)end,
        notify=function(message,kind)M.ShowTips(message,TipStyle.Color(kind or 'warning'),nil,true)end,
        confirm=function(title,body,fn)M.ShowChoice(title,body,'重生',fn)end,
        changed=function(isTest,repeated,kind)
            M.RefreshPetRedDot()
            if kind=='equip' or kind=='unequip' then M.RefreshPetMascot() end
            if not isTest and not repeated then M.ShowTips('本层结束后生效',nil,nil,true) end
        end}
    stage:AddChild(R.page_pet)
    R.page_evolution=M.EvolutionUI.Build{page=makePageFrame(),root=rootPanel,sw=SW,sh=SH,
        guideEnabled=false, -- 技能页改为技能树后，暂不引导玩家点击已隐藏的进化入口。
        bindPressFeedback=bindPressFeedback,
        setupScroll=function(scroll)enableMousePanScroll(scroll);enableScrollInertia(scroll)end,
        notify=function(text,kind)M.ShowTips(text,TipStyle.Color(kind or 'warning'),nil,true)end,showPage=function(id)M.ShowPage(id)end,
        refreshTabs=function()M.RefreshEvolutionTabs()end,
        refreshDot=function()M.RefreshEvolutionRedDot()end,
        changed=function()M.RefreshBag();M.RefreshSkillRedDot()end}
    stage:AddChild(R.page_evolution)
    R.page_monster_atlas=M.MonsterAtlasUI.Build{page=makePageFrame(),
        bindPressFeedback=bindPressFeedback,
        setupScroll=function(scroll)enableMousePanScroll(scroll);enableScrollInertia(scroll)end,
        close=function()M.ShowPage(R.atlasReturnPage or 'attr')end,
        notify=function(text,kind)M.ShowTips(text,TipStyle.Color(kind or 'warning'),nil,true)end,
        changed=function()M.RefreshTop();M.RefreshAttr()end}
    stage:AddChild(R.page_monster_atlas)
    R.bagDropTarget = { props = { slotData = { kind = "bag" } } }
    R.page_rank = buildRankPage(); stage:AddChild(R.page_rank)
--[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
    R.page_arena = M.BuildArenaPage(); R.page_arena:SetVisible(false); stage:AddChild(R.page_arena)
]====]
    GD.onSkillBookGranted = function(run, equippedSlot)
        if battleTestActive or run ~= GD.session.run then return end
        if equippedSlot and battle then
            battle:applyPassives()
            battle:syncUnlockedSkillStates()
            M.RefreshEquip()
            M.RefreshAttr()
        end
        M.RefreshSkillRedDot()
        if pageShown == "skill" then M.RefreshBag() end
        if pageShown == 'skill_tree' and not dragCtx:IsDragging() then M.SkillTreeUI.Refresh() end
    end
    GD.onPetMaterialGranted = function(run)
        if not battleTestActive and run == GD.session.run then M.RefreshPetRedDot() end
    end
    R.page_battle_test = buildBattleTestPage(); R.page_battle_test:SetVisible(false); stage:AddChild(R.page_battle_test)
    R.page_battle_test_scenarios = buildBattleTestScenarioPage(); R.page_battle_test_scenarios:SetVisible(false); stage:AddChild(R.page_battle_test_scenarios)
    R.page_battle_test_custom = buildBattleTestCustomPage(); R.page_battle_test_custom:SetVisible(false); stage:AddChild(R.page_battle_test_custom)
    -- 设置页勾选状态必须在创建控件前与实际帧率开关保持一致。
    fpsEnabled = GD.main and GD.main.showFps == true or false
    R.page_auto_push_settings = buildAutoPushSettingsPage(); R.page_auto_push_settings:SetVisible(false); stage:AddChild(R.page_auto_push_settings)
    R.page_battle=UI.Panel{position="absolute",left=0,top=GEO.pageTop,width=W,
        height=SH-GEO.pageTop,pointerEvents="box-none"}
    local legacy=makePageFrame()
    legacy:SetStyle{top=0}
    local summary=UI.Panel{id="home_summary",position="absolute",left=0,top=50,width=W,
        height=SH-GEO.pageTop-50,backgroundColor={255,245,221,255},pointerEvents="box-none"}
    summary:AddChild(UI.Panel{position="absolute",left=0,top=GEO.tabsTop-GEO.pageTop-50,width=W,
        height=TABS_H+GEO.bottomInset,backgroundColor={247,225,182,255},
        borderTopWidth=5,borderColor={110,69,33,255},pointerEvents="none"})
    R.homeProfile,R.syncHome=require("hero_home_hud").build(stage,summary,M.OpenHeroDestination)
    R.refreshHome,R.homeSlots,R.updateHomeTask=HeroHome.home(R.page_battle,M.OpenHeroDestination,bindPressFeedback,legacy,summary)
    stage:AddChild(R.page_battle)
    M.ActivityUI=require("hero_activity_ui")
    M.ActivityUI.bind(rootPanel,function()
        local opt=M.HeroEquipmentOptions()
        opt.goTask=function(route,title)
            if route=="skill" then M.ShowPage("skill","runeSummon")
            elseif route=="bag" then M.OpenHeroDestination("bag")
            else opt.notify(title.." · 在征战中施法斩妖即可推进功课") end
        end
        return opt
    end,GEO.menuBottomInset)
    R.page_shentong=UI.Panel{id="hero_shentong",position="absolute",top=0,left=0,width=W,height=SH,
        visible=false,backgroundImage="image/fengshen_ui/approved_background.png",backgroundFit="cover",
        onClick=function()end}
    R.page_shentong.skillBottom=GEO.tabsTop
    R.page_shentong.skillTop=math.max(GEO.sysTopInset,GEO.menuBottomInset-125,0)
    stage:AddChild(R.page_shentong)
    R.camp=nil
    R.page_camp=UI.Panel{id="camp_page",position="absolute",left=-OX,top=0,width=SW,height=SH,
        alignItems="center",backgroundColor="#B9EAF5",visible=false}
    stage:AddChild(R.page_camp)
    stage:AddChild(buildBottomTabs())
    rootPanel:AddChild(stage)
    M.NewBattle()
    M.InitScene(); rebuildMonsters()
    M.ShowPage("battle")
    M.RefreshAll()
    if M.UsesHeroGear() then require("hero_camp_ui").prefetch(campOpenState(),GEO.tabsTop) end
    if not M.ShowNewPlayerGuide() then M.ShowOfflineReward() end
    -- 恢复帧率悬浮开关（写回 GD.main 无变化，这里只同步 UI 可见性）
    fpsEnabled = GD.main and GD.main.showFps == true or false
    fpsTimer = 0
    if R.fpsLabel then R.fpsLabel:SetVisible(fpsEnabled) end
    return battle
end

function M.Battle() return battle end
return M
