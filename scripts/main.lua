-- ============================================================================
-- main.lua  《只要杀怪就变强》入口
-- 极简构筑爬塔 / 无限成长 RPG（竖屏 1080x1920 设计分辨率）
-- ============================================================================
local UI = require("urhox-libs/UI")
local GD = require("gamedata")
local GameUI = require("gameui")
local AtlasBatch = require("ui_atlas_batch")
local Audio = require("audio")
local CloudSave = require("cloudsave")
local OnlineSession = require("hero_online_session")
local MailOnline = require("hero_mail_online")
local Notifications = require("urhox-libs.System.SystemNotification")
local quietConnection={DisconnectChecking=true,Reconnecting=true,ConnectFailedRetry=true,
    ConnectInitiateFailed=true,MiddleGameJoinFailed=true}
local backgroundSince = nil
local gameReady = false
local pendingLayer

-- 统计后台资源下载流量。不传 onComplete，观察者就不会在空闲时自动注销，
-- 因而整个会话的每一次 DWP 下载都能覆盖到。下载扩展由 urhox-libs/Engine 自动加载，
-- 这里仍做能力探测，缺失时静默降级（统计归零好过启动报错）。
local trafficObserver
local function startTrafficTracking()
    if trafficObserver then return end
    if not (cache and cache.ObserveDownloads) then
        print("[main] cache:ObserveDownloads 不可用，资源下载流量将不计入统计")
        return
    end
    local ok, err = pcall(function()
        -- 每个观察者收到的是从注册起的累计值，重复通知不应再入账。
        local previous = 0
        trafficObserver = cache:ObserveDownloads(function(_, _, completedBytes)
            if type(completedBytes) ~= "number" or completedBytes < 0 then return end
            local delta = completedBytes < previous and completedBytes or completedBytes - previous
            previous = completedBytes
            if delta > 0 then GD.AddTrafficBytes(delta) end
        end)
        if trafficObserver == 0 then trafficObserver = nil end
    end)
    if not ok then print("[main] 注册下载流量观察者失败: " .. tostring(err)) end
end

local function checkStartupSave(callback)
    local checkWait
    UI.SetRoot(require("page_loading").checkingSave(function(elapsed)
        if checkWait then checkWait(elapsed) end
    end))
    checkWait=CloudSave.Reconcile(callback)
end

local function startGameAfterSaveCheck(source,syncAfterStart)
--[====[ 入口测试暂时停用（2026-10-31），保留原预览设置供恢复。
    -- 本地测试默认攻速连击；明确保存过的其他流派或关闭设置优先。
    if CloudSave.IsLocalPreview() then
        local build = GD.main.autoBuildSettings
        if build and not build.userSelected and build.selectedBuildId == "" then
            build.selectedBuildId = "attack_cycle"
        end
    end
]====]
    local st=GD.main
    local called,started,reason=pcall(function()
        if source=="unverified" then return false,"云存档尚未确认" end
        return GD.StartMainline(CloudSave.GetUserId() or os.time(),source=="cloud" or source=="local")
    end)
    if not called or not started then
        print("[mainline] 启动失败",tostring(called and reason or started))
        local root = UI.Panel { width = "100%", height = "100%", flexDirection = "column", gap=24, justifyContent = "center", alignItems = "center" }
        local msg=source=="unverified" and "云存档检查未完成，请联网后重新进入。" or "主线存档未能加载，请检查存储后重新进入。"
        root:AddChild(UI.Label { text = msg, fontSize = 24,
            fontColor = { 245, 245, 245, 255 }, whiteSpace = "normal" })
        if source=="unverified" then
            local pending=false
            root:AddChild(UI.Button { text="重试", width=240, height=78, fontSize=24, onClick=function()
                if pending then return end
                pending=true
                checkStartupSave(startGameAfterSaveCheck)
            end })
        end
        UI.SetRoot(root)
        return
    end
    if syncAfterStart then CloudSave.Push("auto") end
    GD.SyncPendingCounterResets()
    if CloudSave.IsLocalPreview() and not GD.main.audioSettings.volumeConfigured then
        GD.main.audioSettings.musicEnabled = false
        GD.main.audioSettings.sfxEnabled = false
    end
    -- 音频：BGM 循环 + 音效通道
    Audio.Init()

    -- 构建 UI 根（顶部战斗区 + 三页 + 底部页签 + 拖拽）
    local root = UI.Panel {
        width = "100%", height = "100%",
        backgroundColor = { 16, 26, 36, 255 },
        pointerEvents = "box-none",
    }
    UI.SetRoot(root)
--[====[ 入口测试暂时停用（2026-10-31），保留原预览设置供恢复。
    -- 本地预览复用 GM 速度设置，仅在构建时覆盖，避免把默认值写进玩家存档。
    local savedSpeed, savedGmSpeed = GD.main.battleSpeedIndex, GD.main.gmSpeedOverride
    if CloudSave.IsLocalPreview() then
        for index, rule in ipairs(GD.cfg.speedRules) do
            if rule.multiplier == 3 then
                GD.main.battleSpeedIndex, GD.main.gmSpeedOverride = index, true
                break
            end
        end
    end
    local ok, err = pcall(GameUI.Build, root)
    GD.main.battleSpeedIndex, GD.main.gmSpeedOverride = savedSpeed, savedGmSpeed
    if not ok then error(err) end
]====]
    -- 下载与创建控件重叠。未就绪的页面不挂到 UI 树，也不推进战斗或引导。
    local function enter()
        root:AddChild(pendingLayer)
        pendingLayer=nil
        GameUI.StartBattlePage()
        if GD.previewProfile then
            local h=st.heroResources
            print("[preview-profile]",st.localSaveExists and "resume" or "created",h.actor.level,st.curLayer,h.sequence.skills,h.items["100"])
            GameUI.ShowPage(require("preview_profile").page)
        end
        gameReady = true
        SubscribeToEvent("Update", "HandleUpdate")
        print("[main] 游戏启动完成")
    end
    local player=GD.cfg.monsters.spine.player:gsub("%.json$",".png")
    local groups={"common","landscape","hero_rewards","hero_equipment"}
    local gear=GD.main.heroResources and GD.main.heroResources.gear
    -- 第一世界掉落和空槽已在首页。老号进入更高世界时，穿戴和待选装备可能在扩展页。
    if gear and (tonumber(gear.world) or 1)>1 then groups[#groups+1]="hero_equipment_extra" end
    local loading=require("page_loading")
    local waiting=loading.waitStartup(root,
        groups,enter,
        {"Fonts/yuyang-W04.ttf",player})
    local function prepare() pendingLayer=GameUI.PrepareLayer() end
    if waiting then
        -- 云档回调也可能在 UI 帧内触发，下一帧再创建主线控件。
        loading.beforeEnter(root,{prepare})
    else
        prepare()
        enter()
    end
end

function Start()
    -- 临时断线交由平台自动重连。选择、账号异常及终止类通知仍由宿主处理。
    Notifications.RegisterHandler(function(info)
        if not quietConnection[info.id] then return false end
        local view=Notifications.Resolve(info)
        return view.kind=="error" and not view.exitOnClose and not view.primaryAction
    end)
    math.randomseed(os.time and os.time() or 1)

    -- 必须在 UI.Init 之前注册：字体等资源就在 UI.Init 里发起下载，
    -- 晚一步注册这段流量就永远统计不到（此时 M.main 尚未建立，
    -- AddTrafficBytes 会先把字节攒起来，等 LoadSaves 后并入当日累计）。
    startTrafficTracking()

    UI.Init({
        scale = UI.Scale.DESIGN_RESOLUTION(1080, 1920),
        fonts = {
            { family = "sans", weights = {
                normal = "Fonts/yuyang-W04.ttf",
                bold = "Fonts/yuyang-W04.ttf",
            } },
        },
    })
    require("ui_atlas_images").WarmCommon()
    SubscribeToEvent("AppWillEnterBackground", "HandleAppWillEnterBackground")
    SubscribeToEvent("AppWillEnterForeground", "HandleAppWillEnterForeground")

    -- 先加载本地数据，再异步检查登录账号的云档版本，较新的一方生效。
    GD.LoadAll()
    CloudSave.InitializeUser()
    if require("preview_profile").interactive(CloudSave.IsLocalPreview()) then
        GD.UsePreviewProfile()
    end
    GD.LoadSaves(CloudSave.IsGM())
    if not GD.previewProfile and not pcall(MailOnline.start) then print("[mail-pilot] unavailable") end
    checkStartupSave(startGameAfterSaveCheck)
end

function HandleAppWillEnterBackground()
    if not gameReady or not GD.main or backgroundSince then return end
    OnlineSession.pause()
    backgroundSince = os.time()
    local previousExit = GD.main.lastExitAt
    GD.main.lastExitAt = backgroundSince
    if not GD.SaveNow() then
        GD.main.lastExitAt = previousExit
        print("[offline] 进入后台时保存失败")
    else
        CloudSave.FlushSavedCombat()
    end
    GD.offlineSessionActive = false
end

function HandleAppWillEnterForeground()
    if gameReady then GameUI.CheckAdWatchdog() end
    if not gameReady or not GD.main or not backgroundSince then return end
    GD.main.offlineSeconds = math.max(0, os.time() - backgroundSince)
    if not GD.MarkSessionStarted() then
        print("[offline] 恢复前台时保存失败，请重新进入游戏")
        GameUI.ShowModal("存档保存失败", "请检查设备存储后重新进入游戏。", "continue")
        return
    end
    backgroundSince = nil
    GameUI.ShowOfflineReward()
end

---@param eventType string
---@param eventData UpdateEventData
function HandleUpdate(eventType, eventData)
    AtlasBatch.CollectRetired()
    if backgroundSince then return end
    if gameReady then
        GD.TickFarm()
        OnlineSession.tick()
        MailOnline.tick()
    end
    local dt = eventData["TimeStep"]:GetFloat()
    if dt > 0.1 then dt = 0.1 end   -- 切后台钳制，避免逻辑跳帧
    GameUI.Update(dt)
end

function Stop()
    Notifications.UnregisterHandler()
    MailOnline.stop()
    require("page_loading").cancel()
    if pendingLayer then pendingLayer:Destroy();pendingLayer=nil end
    if gameReady and GD.main then
        if not backgroundSince then OnlineSession.pause() end
        GD.main.lastExitAt = backgroundSince or os.time()
        if GD.SaveNow() then CloudSave.FlushSavedCombat() end
    end
    require("ui_grayscale").shutdown()
    UI.Shutdown()
    AtlasBatch.CollectRetired()
end
