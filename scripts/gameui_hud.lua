-- 战斗顶栏、冷却遮罩、任务与入口状态。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Widget = UI.Widget
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")
local TipStyle = require('tips_style')
local A = GD.cfg.assets
local GEO = require("gameui_layout")
local W = GEO.W

return function(M, ctx)
    local api = {}
    ctx.hud = api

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
    -- 顶部战斗区
    -- ============================================================================
    function M.BuildRealtimeField(top)
        local topH = GEO.slotsTop + GEO.SLOTS_H + 50

        local scenery = UI.Panel { position = "absolute", left = 0, top = 0, width = W,
            height = topH, zIndex = 0, backgroundColor = { 0, 0, 0, 0 }, pointerEvents = "none", overflow = "hidden" }
        top:AddChild(scenery)
        M.buildRealtimeFar(scenery)
        M.buildRealtimeGround(scenery)
        local scene = UI.Panel {
            id = ctx.view.activity and "activity_combat_scene" or nil,
            position = "absolute", left = 0, top = GEO.sceneTop, width = W, height = GEO.sceneH,
            zIndex = 1, backgroundColor = { 0, 0, 0, 0 }, overflow = "hidden", pointerEvents = "box-none",
        }
        ctx.view.scene = scene
        top:AddChild(scene)
    end

    local buttonSize, buttonStride = 84, 92
    function api.combatButtonStyle(index, bounds)
        return { left = (bounds and bounds.left or 903) + (index - 1) * buttonStride,
            top = bounds and bounds.top or GEO.pageTop - 48 }
    end

    -- 征战和副本共用外观与征战页位置。倍率与切换规则由各自战场管理。
    function M.CreateBattleSpeedButton(id, click)
        local button = UI.Panel { id = id, position = "absolute", width = buttonSize, height = buttonSize,
            backgroundImage = A.speed_x1, backgroundFit = "contain", pointerEvents = "auto", onClick = click }
        button:SetStyle(api.combatButtonStyle(1))
        ctx.common.bindPressFeedback(button)
        local value = UI.Label { position='absolute', left=0, bottom=-2, width=buttonSize, height=32,
            text='', fontSize=21, fontColor={255,255,255,255}, fontWeight='bold', textAlign='center',
            textStroke={width=2,color='#4b220e'}, pointerEvents='none' }
        button:AddChild(value)
        return button, value
    end

    function api.buildTopBattle()
        local topH = GEO.slotsTop + GEO.SLOTS_H + 50
        local top = UI.Panel { position = "absolute", left = 0, top = 0, width = W, height = topH, zIndex = -1, pointerEvents = "box-none" }
        M.BuildRealtimeField(top)
        local scene=ctx.view.scene

        -- 两端固定，中段横向伸缩；切线避开左侧剑饰和祥云。
        local waveBlock = UI.Panel { id = "wave_round_panel", position = "absolute", left = (W - 400) / 2, top = GEO.hudTop + GEO.HUD_PAD_TOP, width = 400, height = 72,
            alignItems = "center", justifyContent = "center", paddingLeft = 123, paddingRight = 50 }
        ctx.view.waveBlock = waveBlock
        local frame = UI.Panel { position='absolute', left=0, right=0, top=0, height=72, pointerEvents='none' }
        waveBlock:AddChild(frame)
        frame:AddChild(UI.Panel { position='absolute', left=122, right=87, top=0, height=72,
            backgroundImage='image/fengshen_ui/hud_stage_middle.png', backgroundFit='fill', pointerEvents='none' })
        frame:AddChild(UI.Panel { position='absolute', left=0, top=0, width=123, height=72,
            backgroundImage='image/fengshen_ui/hud_stage_left.png', backgroundFit='fill', pointerEvents='none' })
        frame:AddChild(UI.Panel { position='absolute', right=0, top=0, width=88, height=72,
            backgroundImage='image/fengshen_ui/hud_stage_right.png', backgroundFit='fill', pointerEvents='none' })
        ctx.view.waveLabel = UI.Label { text = "", width = "100%", fontSize = 27, fontColor = {255, 235, 196, 255}, fontWeight = "bold", textAlign = "center", whiteSpace = "nowrap" }
        waveBlock:AddChild(ctx.view.waveLabel)
        top:AddChild(waveBlock)
        ctx.view.roomProgress=require("hero_campaign_hud").create(waveBlock,function()
            if not M.rt or not M.CanShowDrops() then return end
            if require("hero_compare").pending() then
                ctx.common.gameToast("先处理掉落装备，再挑战首领",{duration=2,variant="warning"})
                return
            end
            M.rt:challengeBoss()
        end)

        -- 功能按钮与关卡牌顶部对齐。
        local btnY = GEO.hudTop + GEO.HUD_PAD_TOP
        local btnSpec = {
            { key = "speedBtn", fn = function() M.OnSpeedBtn() end },
            { img = A.ui_ad,     fn = function() M.OnAdBtn() end },
        }
        local buttonLeft = 12
        ctx.view.hudButtonBounds = { left = buttonLeft, top = btnY,
            width = buttonSize + (#btnSpec-1)*buttonStride, height = buttonSize }
        ctx.view.combatButtons={}
        for i,b in ipairs(btnSpec) do
            local btn
            if b.key == "speedBtn" then
                btn,ctx.view.speedValue = M.CreateBattleSpeedButton("battle_speed",b.fn)
                ctx.view.speedBtn = btn
            else
                btn = UI.Panel { position = "absolute", width = buttonSize, height = buttonSize,
                    backgroundImage = b.img, backgroundFit = "contain", pointerEvents = "auto" }
                btn.props.onClick = b.fn
            end
            btn:SetStyle(api.combatButtonStyle(i,ctx.view.hudButtonBounds))
            ctx.view.combatButtons[i]=btn
            top:AddChild(btn)
        end
        local gm=ctx.common.showGmSettings() and require("cloudsave").IsGM()
        ctx.view.autoStatsLabel,ctx.view.localGmSpeedLabel=nil,nil
        if gm then
            ctx.view.autoStatsLabel = UI.Label { position = "absolute", left = 420, top = btnY + 72 + 10 + 7, width = 638, height = 58,
                text = "", fontSize = 22, fontColor = ctx.common.colors.white, fontWeight = "bold", whiteSpace = "nowrap",
                textAlign = "right", textStroke = { width = 2, color = "#17232e" }, pointerEvents = "none" }
            top:AddChild(ctx.view.autoStatsLabel)
            ctx.settings.refreshAutoStatsHud()
        end
        -- X3 剩余时长倒计时（仅 X3 档显示，贴在加速图标下方）
        -- 留足文字与内边距宽度，禁止倒计时在窄屏布局中折行。
        local cdBox = UI.Panel { position = "absolute", left = 0, top = btnY + 84, width = 160,
            alignItems = "center", pointerEvents = "none" }
        ctx.view.speedCd = UI.Label { text = "00:00", fontSize = 25, fontColor = ctx.common.colors.white, fontWeight = "bold",
            width = 160, flexShrink = 0, whiteSpace = "nowrap",
            textAlign = "center", backgroundColor = { 0, 0, 0, 150 }, borderRadius = 10,
            paddingLeft = 12, paddingRight = 12, paddingTop = 3, paddingBottom = 3, pointerEvents = "none" }
        cdBox:AddChild(ctx.view.speedCd)
        if gm then
            ctx.view.localGmSpeedLabel = UI.Label { text = "", fontSize = 22, fontColor = ctx.common.colors.white, fontWeight = "bold",
                textAlign = "center", backgroundColor = { 0, 0, 0, 150 }, borderRadius = 10,
                paddingLeft = 12, paddingRight = 12, paddingTop = 3, paddingBottom = 3, pointerEvents = "none" }
            cdBox:AddChild(ctx.view.localGmSpeedLabel)
        end
        top:AddChild(cdBox)
        ctx.view.speedCdBox = cdBox
        ctx.speed.gameRefreshSpeedBtn()   -- 按存档/当前档位初始化加速按钮贴图
        M.BuildGmHitStopControls(top)

        -- 帧率固定在左侧，征战页与关卡进度行对齐，避开右侧活动入口。
        -- 默认隐藏，由 M.SetFpsVisible 按存档开关切换。
        local fpsW, fpsH = 158, 60
        ctx.view.fpsLabel = UI.Label { id = "fps_display", position = "absolute",
            left = 10,
            top = waveBlock.props.top + waveBlock.props.height + 32,
            width = fpsW, height = fpsH, text = "", fontSize = 26, fontColor = ctx.common.colors.white, fontWeight = "bold",
            textAlign = "center", backgroundColor = { 0, 0, 0, 150 }, borderRadius = 12,
            pointerEvents = "none" }
        ctx.view.fpsLabel:SetVisible(false)
        top:AddChild(ctx.view.fpsLabel)
        ctx.view.adBuffIcons = {}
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
            ctx.view.adBuffIcons[i] = { widget = icon, kind = spec.kind, sweep = sweep }
        end
        M.RefreshHudScreenLayout()

        -- 征战任务卡与二级页的小任务栏共用操作，只有二级页需要右上角控件。
        local task={baseTop=GEO.hudTop+GEO.HUD_PAD_TOP+4}
        ctx.view.taskRows={task}
        function task.build()
            local row = UI.Panel { id = "task_reward_1", position = "absolute", right = 10, top = task.baseTop,
                width = 40, height = 64, backgroundColor={0,0,0,128}, borderRadius=12,
                alignItems = "center", justifyContent = "center", pointerEvents = "auto" }
            local label = UI.Label { text = "", width = "100%", fontSize = 22, fontColor = {255,255,255,255},
                textAlign = "center", fontWeight = "bold", whiteSpace = "nowrap", overflow = "hidden",
                textStroke = { width = 2, color = "#000000" },
                pointerEvents = "none" }
            row:AddChild(label)
            row.props.onClick=task.activate
            task.panel,task.label=row,label
            top:AddChild(row)
        end
        function task.activate(automatic)
            local item=task.item
            if not item then return end
            -- 任务卡按间隔刷新。点击落在结算与下一次刷新之间时，先核对当前目标。
            if item.task.kind=="hero" and automatic~=true then
                local current=GD.TaskVisible()[1]
                if not current or current.task.code~=item.task.code then M.RefreshTasks();return end
                item=current
            end
            if item.complete then
                local ok,receipt=GD.ClaimTask(item.task.code,automatic==true)
                if ok then
                    M.RefreshAttr(); M.RefreshTasks()
                    if item.task.kind=="hero" then
                        M.RefreshTop()
                        if item.task.sourceId==require("hero_gem_config").task then
                            if ctx.view.camp then ctx.view.camp.setUnlocked("gem",true) end
                            M.RefreshPetRedDot()
                        end
                        require("hero_reward_ui").enqueue(ctx.view.root,true,receipt)
                        return
                    end
                    local suffix = M.EquipmentEnabled() and M.realtimeMode() and '（可在回合制使用）' or ''
                    M.ShowTips("获得属性点×" .. item.task.reward .. suffix, nil, nil, true, nil, nil, nil, true)
                elseif receipt then
                    M.ShowTips(tostring(receipt),TipStyle.Color("warning"),nil,true)
                end
            elseif item.task.kind=="hero" and require("hero_guide").task(item.task) then return
            elseif item.task.sourceId==1062 then M.OpenHeroDestination("pasture")
            elseif item.task.sourceId==1206 then M.OpenHeroDestination("rift")
            elseif item.task.sourceId==1207 then M.ShowPage("camp")
            elseif item.task.sourceId==1238 then M.OpenHeroDestination("equipmentGems","gloves")
            elseif item.task.kind == "skill" then M.ShowPage("skill")
            elseif item.task.kind == "gem" and M.UsesHeroGear() then M.OpenHeroDestination("equipmentGems") end
        end

        -- 战斗技能槽
        local slotsArea = UI.Panel { position = "absolute", left = 0, top = GEO.slotsTop, width = W, height = GEO.SLOTS_H,
            flexDirection = "row", justifyContent = "center", alignItems = "center", gap = GEO.SLOT_GAP,
            paddingTop = GEO.SLOT_GEM_SPACE }
        ctx.view.equipArea=slotsArea
        ctx.view.equipSlots = {}
        ctx.view.slotCd = {}   -- 每槽冷却遮罩引用 { overlay, mask, text }
        for i = 1, GD.skillSlotCount() do
            local slot = UI.Panel { id = "battle_skill_slot_"..i, width = GEO.SLOT_SIZE, height = GEO.SLOT_SIZE,
                borderRadius = 14, justifyContent = "center", alignItems = "center" }
            local slotFrame = UI.Panel {
                position = "absolute", left = (GEO.SLOT_SIZE - GEO.SLOT_FRAME_SIZE) / 2, top = (GEO.SLOT_SIZE - GEO.SLOT_FRAME_SIZE) / 2,
                width = GEO.SLOT_FRAME_SIZE, height = GEO.SLOT_FRAME_SIZE,
                backgroundImage = GD.qById["q1"].frame, backgroundFit = "fill", pointerEvents = "none",
            }
            slot:AddChild(slotFrame)
            -- 冷却遮罩：扇形逆时针扫描（CdSweep），仅动画表现；box-none 不挡拖拽
            local cdOverlay = UI.Panel {
                position = "absolute", left = (GEO.SLOT_SIZE - GEO.CD_MASK_SIZE) / 2, top = (GEO.SLOT_SIZE - GEO.CD_MASK_SIZE) / 2,
                width = GEO.CD_MASK_SIZE, height = GEO.CD_MASK_SIZE,
                pointerEvents = "box-none", justifyContent = "center", alignItems = "center",
                overflow = "hidden", borderRadius = 10 }
            local cdSweep = Sweep { position = "absolute", left = 0, top = 0,
                width = GEO.CD_MASK_SIZE, height = GEO.CD_MASK_SIZE, pointerEvents = "none" }
            cdOverlay:AddChild(cdSweep)
            -- 冷却剩余回合数（回合制 CD）
            local cdText = UI.Label { text = "", fontSize = 36, width="100%", textAlign="center", fontWeight = "bold",
                fontColor = { 255, 255, 255, 235 }, textStroke = { width = 3, color = "#000000" },
                pointerEvents = "none" }
            cdOverlay:AddChild(cdText)
            cdOverlay:SetVisible(false)
            slot:AddChild(cdOverlay)
            ctx.view.slotCd[i] = { overlay = cdOverlay, sweep = cdSweep, text = cdText }
            ctx.view.equipSlots[i] = slot
            slotsArea:AddChild(slot)
        end
        top:AddChild(slotsArea)
        return top
    end

    function M.BattleDisplayPower()
        if ctx.battle.heroGear and not ctx.battle.run.riftPanel then
            return require("hero_power").calculate(require("hero_gear_battle").panel())
        end
        local stats=ctx.battle.data.computeBattleFinals(ctx.battle.run,ctx.battle.playerBuff,true)
        if ctx.battle.data.FinalizeEquipmentRatings then ctx.battle.data.FinalizeEquipmentRatings(stats) end
        local skillPower=M.SkillCombatPower.Calculate(ctx.battle,stats,GD.cfg.global.powerWeights,M.rt~=nil,require('battle_realtime_rules'))
        if stats.equipmentRatings then
            for attr,value in pairs(stats.equipmentRatings) do stats[attr]=value end
        end
        return GD.AttributeCombatPower(stats)+skillPower
    end

    -- 以常驻养成面板为口径，排除关卡临时 Buff。
    function M.TrackCombatPower()
        if not ctx.view.root or not ctx.battle or not ctx.battle.run or not ctx.battle.player then
            M.powerBattle=nil; M.powerRun=nil
            return
        end
        local power=M.BattleDisplayPower()
        if M.powerBattle~=ctx.battle or M.powerRun~=ctx.battle.run or M.powerLayer~=ctx.battle.layer then
            M.powerBattle=ctx.battle; M.powerRun=ctx.battle.run; M.powerLayer=ctx.battle.layer
            M.powerBanner.target=nil
        end
        -- 征战战力变化放在战斗区下沿，给装备飞入与落格留出完整视野。
        local home=ctx.pageShown=="battle" and ctx.view.compactHome and M.UsesHeroGear()
        M.CombatPowerBanner.SetPower(M.powerBanner,power,nil,nil,home and GEO.pageTop-174 or nil)
    end

    -- ============================================================================
    -- 刷新
    -- ============================================================================
    function M.RefreshSkillRedDot()
        M.RefreshPetRedDot()
        if not M.DeferBattleView("skill",M.RefreshSkillDots) then M.RefreshSkillDots() end
    end

    function M.RefreshSkillDots()
        if not ctx.view.skillRedDot then return end
        local st=M.UsesHeroGear() and GD.main.heroResources
        local visible=st and tonumber(st.actor.profession)==require("hero_skill_config").job
            and require("hero_rune").dots(st,require("hero_gear_battle").day()).any==true
        ctx.view.skillRedDot:SetVisible(visible or false)
    end

    local function arrayReady()
        local g=M.UsesHeroGear() and GD.main.heroResources.gear
        if not (g and g.juling) then return false end
        local J=require("hero_juling")
        return J.unlocked(g) and J.ready(g.juling,require("hero_gear_battle").now()//1000)
    end

    -- 材料按时到账时不必等待战斗掉落或再次进洞府。
    function M.CheckJulingDot()
        local camp=ctx.view.camp
        if camp and ctx.pageShown=="camp" and not camp.open.juling and M.UsesHeroGear()
            and require("hero_juling").unlocked(GD.main.heroResources.gear) then
            camp.setUnlocked("juling",true)
        end
        if ctx.view.petRedDot and ctx.view.julingReady~=arrayReady() then
            if not M.DeferBattleView("juling",M.RefreshCampDot) then M.RefreshPetRedDot() end
        end
    end

    local function petReady(st)
        if not st or not GD.main.pets or not M.CampPetUnlocked() then return false end
        return require("hero_companions").canClaim(st,GD.main.pets)
            or require("hero_pet_roster").hasLevelUp(GD.main.pets,st)
    end

    local campChecks={
        mail=function(st) return require("hero_mail").unread(st) end,
        pet=petReady,juling=arrayReady,
        warehouse=function(st) return st and require("hero_warehouse").red(st) end,
        gem=function(st) return st and require("hero_gems").red(st) end,
        relic=function(st) return st and require("hero_relic").hasDot(st) end,
        mount=function(st) return st and require("hero_mount").red(st,require("hero_gear_battle").day()) end,
    }
    local campKeys={"pet","gem","juling","mount","relic","warehouse","mail"}
    local campState={}
    local function updateDot(key)
        local on=campChecks[key](M.UsesHeroGear() and GD.main.heroResources)==true
        campState[key]=on
        if key=="juling" then ctx.view.julingReady=on end
        if ctx.view.camp then
            ctx.view.camp.dots[key]:SetVisible(on and (key~="pet" or ctx.view.camp.open.pet))
        end
    end
    local function aggregate()
        for _,key in ipairs(campKeys) do
            if campState[key] then ctx.view.petRedDot:SetVisible(true); return end
        end
        ctx.view.petRedDot:SetVisible(false)
    end
    function M.RefreshCampDot(key)
        if not ctx.view.petRedDot then return end
        updateDot(key)
        aggregate()
    end
    function M.CheckMailDot()
        if ctx.view.petRedDot and campChecks.mail(M.UsesHeroGear() and GD.main.heroResources)~=campState.mail then
            M.RefreshCampDot("mail")
        end
    end
    function M.RefreshPetRedDot()
        if not ctx.view.petRedDot then return end
        if M.CollectingBattleView() then
            for _,key in ipairs(campKeys) do M.DeferBattleView(key,M.RefreshCampDot) end
            return
        end
        for _,key in ipairs(campKeys) do
            updateDot(key)
        end
        aggregate()
    end

    function M.RefreshTop()
        if M.frameRefreshPending then M.frameRefreshPending.top = true; return end
        return M.RefreshTopImmediate()
    end

    function M.RefreshTopImmediate(periodic)
        if not periodic and ctx.view.roomProgress then ctx.view.roomProgress:sync(M.rt) end
        local run = GD.session.run
        if not run or not ctx.battle then return end
        if not periodic then M.RefreshSkillRedDot() end
        if not periodic then M.RefreshFpsLayout() end
        local displayLayer = run.layer
        -- 本层总波数 = Layer.waveIds 数组长度（同一层内固定，不读全局常量）
        local waveCount = assert((ctx.battle.heroGear and ctx.battle:theme() or ctx.battle.data.resolveLayer(run.mode, displayLayer)).waveCount, "Layer 缺少 waveIds")
        local displayWave = ctx.battle.wave
        local displayWaveType = ctx.battle.waveType
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        R.waveLabel:SetText(arenaTestActive and string.format("竞技场　·　第%d回合", battle.waveRound or 0)
            or string.format("%s　·　第%d回合",
                GD.TXT("wave_fmt", displayWave, waveCount, waveTypeLabel(displayWaveType)), battle.waveRound or 0))
        R.waveFill:SetStyle({ width = arenaTestActive and 396 or math.max(6, math.floor(396 * displayWave / waveCount)) })
    ]====]
        local stage=require("hero_campaign").label(displayLayer,run.mode)
        local title = string.format("%s  %d/%d波", stage, displayWave, waveCount)
        local titleSize = M.IsCutoutScreenLayout() and 24 or 27
        if periodic and ctx.view.waveLabel.props.text==title and ctx.view.measuredTitleSize==titleSize then return end
        ctx.view.waveLabel:SetText(title)
        local textWidth = UI.MeasureTextWidth(title, Theme.FontSize(titleSize), Theme.FontFace(nil, "bold"))
        if textWidth > 0 then
            ctx.view.measuredTitleSize=titleSize
            local titleWidth = math.max(320, math.min(W - 40, math.ceil(textWidth) + 205))
            if ctx.view.waveBlock.props.width ~= titleWidth then
                ctx.view.waveBlock:SetStyle({width=titleWidth, left=math.floor((W-titleWidth)/2)})
                M.RefreshFpsLayout()
                if not periodic and ctx.view.taskRows then M.RefreshTasks() end
            end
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

    local function updateTask()
        local row=ctx.view.taskRows and ctx.view.taskRows[1]
        if ctx.view.updateHomeTask then
            ctx.view.displayedTask=row and row.item
            ctx.view.updateHomeTask(ctx.view.displayedTask)
        end
    end
    function M.RefreshTasks()
        if not ctx.view.taskRows then return end
        local visible = GD.session.mode == "main" and GD.TaskVisible() or {}
        -- 自动领奖仍按原时钟读取最新任务。战斗中跳过隐藏的旧任务栏布局。
        if ctx.view.updateHomeTask and M.CollectingBattleView() then
            for i,row in ipairs(ctx.view.taskRows) do row.item=visible[i] end
            local prev,item=ctx.view.displayedTask,visible[1]
            if prev~=item and (not prev or not item or prev.task.code~=item.task.code
                or prev.current~=item.current or prev.total~=item.total or prev.complete~=item.complete) then
                M.DeferBattleView("task",updateTask)
            end
            return
        end
        if ctx.pageShown=="battle" and ctx.view.updateHomeTask then
            ctx.view.displayedTask=visible[1]
            ctx.view.updateHomeTask(visible[1])
            if M.UsesHeroGear() and ctx.view.lastRealmSection~=GD.main.heroResources then
                ctx.view.lastRealmSection=GD.main.heroResources
                M.RefreshHeroHome()
            end
        end
        for i, row in ipairs(ctx.view.taskRows) do
            local item = visible[i]
            row.item = item
            local shown=item~=nil and ctx.pageShown~=nil and ctx.pageShown~="battle"
            if shown and not row.panel then row.build() end
            if row.panel then row.panel:SetVisible(shown) end
            if shown then
                local menuBottom=M.NativeMenuBottom()
                local top = math.max(row.baseTop, menuBottom + 16)
                local text
                if item.task.kind == "kill" then
                    text = string.format("击杀%d/%d只怪物", item.current, item.total)
                elseif item.task.kind=="layer" then
                    text=item.task.description
                else
                    text = string.format("%s %d/%d", item.task.description, item.current, item.total)
                end
                local wave = ctx.view.waveBlock and ctx.view.waveBlock.props
                local available = math.max(80, W - 10 - (wave and (wave.left + wave.width * 1.1 + 10) or 0))
                if row.lastText ~= text or row.lastAvailable ~= available then
                    local face = Theme.FontFace(nil, "bold")
                    local fontSize = require("ui_mobile_type").fit(text,25,available-24,face)
                    local width = UI.MeasureTextWidth(text, Theme.FontSize(fontSize), face)
                    if width > 0 then
                        row.panel:SetStyle({width = math.min(available, math.ceil(width) + 24)})
                        row.label:SetStyle({fontSize = fontSize})
                        row.lastText = text
                        row.lastAvailable = available
                    end
                    row.label:SetText(text)
                end
                local taskLeft = W - 10 - (row.panel.props.width or 40)
                local widget = ctx.view.autoStatsLabel
                if widget and widget:IsVisible() then
                    local b = widget.props
                    if b.left + b.width > taskLeft and b.left < W - 10
                        and b.top < top + 64 and b.top + b.height > top then
                        top = b.top + b.height + 8
                    end
                end
                -- Buff 图标有可能与右对齐的长任务文本相交；仅相交时将任务移到图标下方。
                local taskHeight = row.panel.props.height or 64
                for _, buff in ipairs(ctx.view.adBuffIcons or {}) do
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

    -- ============================================================================
    -- 帧率显示
    -- ============================================================================
    function M.IsCutoutScreenLayout()
        -- 仅由玩家手动开启，不根据设备安全区自动切换。
        return GD.main ~= nil and GD.main.cutoutScreenLayout == true
    end

    function M.RefreshFpsLayout()
        if not ctx.view.fpsLabel or not ctx.view.waveBlock then return end
        if M.UsesHeroGear() then
            local center = require("hero_campaign_hud").homeRowY * 1.5
            ctx.view.fpsLabel:SetStyle({top = center - ctx.view.fpsLabel.props.height / 2})
            return
        end
        local row=ctx.view.taskRows and ctx.view.taskRows[1]
        local task=row and row.panel and row.panel.props
        ctx.view.fpsLabel:SetStyle({
            top = task and task.top + task.height + 8 or ctx.view.hudButtonBounds.top + ctx.view.hudButtonBounds.height + 8,
            textAlign = "center" })
    end

    function M.RefreshAdBuffIcons()
        if not ctx.view.adBuffIcons or not ctx.view.waveBlock then return end
        local wave = ctx.view.waveBlock.props
        -- 征战首页的关卡进度条独立于旧波次牌，底部还要让出进度百分比和首领提示。
        local progress = ctx.view.roomProgress
        local top = wave.top + wave.height + 8
        if progress and progress:IsVisible() then
            top = progress.props.top + progress.props.height + 20
            local stats = ctx.view.autoStatsLabel
            if stats and stats:IsVisible() then top = math.max(top, stats.props.top + stats.props.height + 8) end
        end
        local n = 0
        local state = ""
        local size = ctx.view.hudButtonBounds.height
        local stride, groupWidth = size + 8, size * 3 + 16
        for _, entry in ipairs(ctx.view.adBuffIcons) do
            local sec = GD.AdBuffSeconds(entry.kind)
            local visible = GD.session.mode == "main" and sec > 0
            state = state .. (visible and "1" or "0")
            entry.widget:SetVisible(visible)
            if visible then
                entry.widget:SetStyle({ left = wave.left + (wave.width - groupWidth) / 2 + n * stride, top = top })
                entry.sweep.cdP = GD.AdBuffCoverProgress(entry.kind)
                n = n + 1
            end
        end
        M.RefreshAdBuffDetail()
        if ctx.view.adBuffState ~= state then
            ctx.view.adBuffState = state
            if ctx.view.attrRows then M.RefreshAttr() end
            if ctx.view.taskRows then M.RefreshTasks() end
        end
    end

    function M.RefreshHudScreenLayout()
        if not ctx.view.waveBlock or not ctx.view.fpsLabel or not ctx.view.hudButtonBounds then return end
        local cutout = M.IsCutoutScreenLayout()
        local buttons = ctx.view.hudButtonBounds
        local width = ctx.view.waveBlock.props.width or 400
        local left = math.floor((W - width) / 2)
        local top = cutout and math.max(buttons.top + buttons.height + 10, GEO.sysTopInset + 10)
            or GEO.hudTop + GEO.HUD_PAD_TOP
        ctx.view.waveBlock:SetStyle({ left = left, top = top, width = width })
        ctx.view.waveLabel:SetStyle({ fontSize = cutout and 24 or 27 })
        M.RefreshFpsLayout()
        M.RefreshAdBuffIcons()
        if ctx.view.taskRows then M.RefreshTasks() end
        if ctx.view.speedCdBox then
            -- X3/GM 速度提示挪到窄面板右侧，避免压住移下来的回合信息。
            local cdTop=buttons.top+buttons.height
            ctx.view.speedCdBox:SetStyle({ left = cutout and left + width + 12 or 0, top = cdTop })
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
end
