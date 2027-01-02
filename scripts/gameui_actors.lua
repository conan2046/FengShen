-- 角色和怪物资源预热、创建及挂点位置。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local GD = require("gamedata")
local A = GD.cfg.assets
local GEO = require("gameui_layout")
local Ride = require("ride_visual")
local Mount = require("hero_mount")
local Generals = require("hero_general_view")
local PetMotion = require("hero_pet_motion")
local W = GEO.W
local HERO_X, HERO_W, HERO_H = GEO.HERO_X, GEO.HERO_W, GEO.HERO_H

return function(M, ctx)
    local api = {}
    ctx.actors = api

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
    function api.spineUsable(path)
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

    -- 双色骨骼与普通展示共用原路径，预热、皮肤与包围盒沿用同一资源键。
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
            local hitX, hitY, recoil = M.RealtimeHitFeedback.Sample(self._realtimeHit, self == ctx.view.heroSpine and -1 or 1)
            local anchorX, anchorY = l.x + l.w * 0.5, l.y + l.h
            local x = cx + (flipX and (width + dataX) or -dataX) * scale
            local y = cy + (height + dataY) * scale
            inst:SetScale((flipX and -scale or scale) * hitX, -scale * hitY)
            inst:SetPosition(anchorX + (x - anchorX) * hitX + recoil,
                anchorY + (y - anchorY) * hitY)
            if not self._boundsPoseReady then inst:Update(0); self._boundsPoseReady = true end
            renderBattleBackground(self,nvg)
            -- 活动战场绘制时 ctx.view 可能已切回主线，跟随骨架实例判断。
            local slot = self._riding and inst:FindSlot("yingying")
            if slot and slot:IsValid() then
                local r,g,b,a=slot:GetColor()
                slot:SetColor(r,g,b,0)
                nvgSpineRender(nvg,inst)
                slot:SetColor(r,g,b,a)
            else
                nvgSpineRender(nvg,inst)
            end
        end
        M.PrepareSpineFeedback(spine)
    end

    -- 战斗外的首领预览与战斗实体共用骨架包围盒、朝向与皮肤。
    -- 敌方应朝左。金光仙的原骨骼已经朝左，预览、预热和正式战斗共用朝向。
    local function enemyFlip(src)
        return src~="sprites/045_45/hero_9207.json"
    end

    function M.CreateCombatPreview(tier,slot,wave,layer,override)
        local sp=GD.cfg.monsters.spine
        local hero=tier=="player"
        local src=override or (hero and sp.player or pickSpineSrc(tier,slot,wave,layer))
        local idle=(hero and sp.animPlayer or sp.animMonster).idle
        local model=UI.Spine{src=src,animation=idle,loop=true,objectFit="contain",
            flipX=not hero and enemyFlip(src),pma=false,pointerEvents="none"}
        guardSpineUntilSized(model)
        if not hero then applySpineSkin(model,idle) end
        return model,src
    end

    function M.SyncFlyingMount(state,shieldCx,shieldFeetY,visualDt)
        local id=Mount.riding(GD.main and GD.main.heroResources)
        if state.ride.id~=id then
            state.heroSword:Destroy()
            state.ride=Ride.new(id)
            state.heroSword=state.ride.sprite
            state.scene:AddChild(state.heroSword)
        end
        Ride.sync(state.ride,shieldCx,shieldFeetY,GEO.groundFront,M.heroSwordTune,visualDt)
        local riding = M.rt ~= nil and state.rtGround ~= nil
        if state.heroSpine then state.heroSpine._riding=riding end
        if state.rtGround then state.rtGround.shadow.ride=riding and state.ride or nil end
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

    local HERO_FLIP = false

    -- 提前分帧创建下一波的骨骼，避免 24 个 Spine 在刷波同一帧集中加载。
    -- 只缓存未挂入场景的控件；波次或战斗切换时销毁未使用的实例。
    function M.ClearMonsterWarmup()
        local warm = ctx.view.monsterWarmup
        if warm then
            for _, list in pairs(warm.ready) do
                for _, spine in ipairs(list) do spine:Destroy() end
            end
        end
        ctx.view.monsterWarmup = nil
    end

    function M.WarmNextMonsters(scheduled)
        if not M.rt or not ctx.battle or not ctx.view.scene or not ctx.battle.run or ctx.battle.run.mode ~= 'main' then
            if ctx.view.monsterWarmup then M.ClearMonsterWarmup() end
            return
        end
        local session = ctx.battle.heroGear
        local group = session and session.crowd
        local more = group and group.index < group.rules.batches
        local nextWave = (ctx.battle.wave or 0) + (more and 0 or 1)
        local offset = more and #ctx.battle.monsters or 0
        local def = ctx.battle:waveDef(nextWave)
        if not def then
            if ctx.view.monsterWarmup then M.ClearMonsterWarmup() end
            return
        end
        local warm = ctx.view.monsterWarmup
        -- 只在还有骨骼要建时占用队列。执行时重读波次，过期请求不会创建上一波的实例。
        if warm and warm.battle==ctx.battle and warm.layer==ctx.battle.layer and warm.wave==nextWave and warm.offset==offset
            and not warm.pending[warm.index] then return end
        if not scheduled and M.DeferBattleView("warm",M.WarmNextMonsters) then return end
        if not warm or warm.battle ~= ctx.battle or warm.layer ~= ctx.battle.layer or warm.wave ~= nextWave or warm.offset ~= offset then
            M.ClearMonsterWarmup()
            warm = {battle=ctx.battle, layer=ctx.battle.layer, wave=nextWave, offset=offset, ready={}, pending={}, index=1}
            ctx.view.monsterWarmup = warm
            local original = 0
            for _, group in ipairs(def.mons or {}) do
                original = original + group.count
            end
            local target = ctx.battle.heroGear and ctx.battle.heroGear.plan.bossRoom and original
                or ctx.battle.data.WaveTargetCount and ctx.battle.data.WaveTargetCount(ctx.battle.layer,session,def.type) or original
            local total = original == 0 and 0 or (def.type == 'normal' and target or math.max(original,target))
            local data=ctx.battle.data
            local source=data.UsesRoomFormation and data.UsesRoomFormation(ctx.battle.layer,session,def.type)
            if source then
                local roles=require("hero_campaign_combat").formation(ctx.battle,nextWave,def.type)
                total=#roles
            end
            for slot = offset+1, offset+total do
                local tier = (source or slot <= original) and def.type or 'normal'
                local src = pickSpineSrc(tier, slot, nextWave, ctx.battle.layer)
                if api.spineUsable(src) then warm.pending[#warm.pending+1] = src end
            end
        end
        local src = warm.pending[warm.index]
        if not src then return end
        warm.index = warm.index + 1
        local spine = UI.Spine {
            src=M.whiteSpineSources[src] or src, animation=GD.cfg.monsters.spine.animMonster.idle, loop=true,
            objectFit='contain', flipX=enemyFlip(src), pma=false, position='absolute',
            left=0, top=0, width=1, height=1, pointerEvents='none', speed=ctx.gameSpeed,
        }
        spine._boundsSrc = src
        guardSpineUntilSized(spine)
        applySpineSkin(spine, GD.cfg.monsters.spine.animMonster.idle)
        -- 沿用下一波每帧预热一只的节奏，避免群体首击集中查找槽位。
        M.RealtimeHitFeedback.PrepareSlots(spine)
        local list = warm.ready[src] or {}
        warm.ready[src] = list
        list[#list+1] = spine
    end

    function M.TakeWarmMonster(src)
        local warm = ctx.view.monsterWarmup
        if not warm or warm.battle ~= ctx.battle or warm.layer ~= ctx.battle.layer or warm.wave ~= ctx.battle.wave then return nil end
        local list = warm.ready[src]
        return list and table.remove(list) or nil
    end

    function M.makeMonsterWidget(m)
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        local lay = M.monsterLayout(m.slot, m.__arenaPlayer and 6 or #battle.monsters, m.tier)
    ]====]
        local lay = M.monsterLayout(m.slot, #ctx.battle.monsters, m.tier)
        m._lay = lay
        local w = UI.Panel { position = "absolute", left = lay.x, top = lay.y, width = lay.w, height = lay.h, pointerEvents = "none" }
        w.Render = renderBattleBackground
        -- 怪物本体：Spine 骨骼动画（idle/attack/get_hurt/die）；版本不支持则回退静态图
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        local src = m.__arenaPlayer and GD.cfg.monsters.spine.player or pickSpineSrc(m.tier, m.slot)
    ]====]
        local src = m.__arenaPlayer and GD.cfg.monsters.spine.player
            or m.activitySpine or pickSpineSrc(m.tier, m.slot, ctx.battle.wave, ctx.battle.layer)
        -- 普通小怪在 720 宽下显示 70 像素，保留原站位框和脚底锚点。
        local visualH = lay.h * (m.tier == "normal" and 0.7 or 0.5)
        if api.spineUsable(src) then
            local spine = M.TakeWarmMonster(src)
            if spine then
                spine:SetStyle({left=0, top=0, width=lay.w, height=lay.h})
                spine:SetSpeed(ctx.gameSpeed)
            else
            spine = UI.Spine {
                src = M.whiteSpineSources[src] or src, animation = GD.cfg.monsters.spine.animMonster.idle, loop = true,
                objectFit = "contain", flipX = enemyFlip(src), pma = false,
                position = "absolute", left = 0, top = 0, width = lay.w, height = lay.h,
                pointerEvents = "none",
                speed = ctx.gameSpeed,   -- 按当前战斗档位初始化动画播放速度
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
            visualH = m.__arenaPlayer and ctx.view.heroFit.targetH or visualH * sizeScale
            local boxW = fitSpineSize(spine, visualH, lay.w / 2, lay.h)
            local bounds = require("spine_bounds")[src]
            local bf = bounds and (enemyFlip(src) and (1 - bounds.rootFrac) or bounds.rootFrac)
                or (GD.cfg.monsters.spine.bodyFracs and GD.cfg.monsters.spine.bodyFracs[src])
            if m.__arenaPlayer then
                bf=1-ctx.view.heroFit.frac
                spine._riding=true
                m.ride=Ride.new(Ride.defaultId,"arena_rival_sword")
                m.ride.sprite:SetFlipX(true)
                w:AddChild(m.ride.sprite)
            end
            if bf then spine:SetStyle({ left = lay.w / 2 - boxW * bf }) end
            w:AddChild(spine)
            m._spine = spine
        end
        -- 底框：一张源图按左右端固定、中段横向伸缩，并共享同宽度的渲染结果；
        -- 填充条纯色胶囊圆角（绝对定位锁左端，掉血从右端消耗，不走图像九宫）；
        -- boss 等高个子怪 y 钳在 8，血条随 y 内收，避免越过场景顶边被 overflow=hidden 裁切
        local hpWidth = m.__arenaPlayer and M.HERO_HP_WIDTH or m.tier == 'boss' and lay.w * 0.5 or lay.w
        local hpOffsetX = (lay.w - hpWidth) * 0.5
        local hpInnerW = hpWidth - 16
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        local hpBarTop = m.__arenaPlayer and (GEO.heroY + M.HERO_HP_Y_OFFSET - lay.y)
            or -math.min(14, math.max(0, lay.y - 2))
        m._hpBarTop = hpBarTop
    ]====]
        m._visualH = visualH
        local hpBarTop = m.__arenaPlayer and (lay.h-visualH-30) or math.max(2 - lay.y,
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

    api.appendMonsters = function(first)
        if not ctx.view.scene or not ctx.battle or not ctx.battle.monsters then return end
        for i=first,#ctx.battle.monsters do
            local m=ctx.battle.monsters[i]
            -- 续战复演时已阵亡的怪不会再触发死亡动画。保留序号，后续增援仍按原下标追加。
            if m.alive == false then
                ctx.view.monWidgets[i] = false
            else
                local w = M.makeMonsterWidget(m)
                ctx.view.monWidgets[i] = w
                ctx.view.scene:AddChild(w)
            end
        end
    end

    api.rebuildMonsters = function()
        if not ctx.view.scene or not ctx.battle then return end
        M.SkillEffects.Reset(ctx.view.skillEffects)
        for _, w in ipairs(ctx.view.monWidgets or {}) do
            if w then w:Destroy() end
        end
        M.ShieldEffect.RemoveWhere(ctx.view.shieldEffect, function(entity) return entity.__isMonster end)   -- 旧怪的护盾特效随怪一起清掉
        ctx.view.monWidgets = {}
        api.appendMonsters(1)
    end

    function M.RefreshPetMascot(activePet, fromBattle)
        if ctx.view.petMascot then ctx.view.petMascot:Destroy(); ctx.view.petMascot=nil end
        ctx.view.petHpFill,ctx.view.petHpLabel=nil,nil
        local state=GD.main and GD.main.pets
        if not fromBattle then activePet=M.rt and M.rt.activePet end
        local petId=(fromBattle or M.rt) and ctx.battle and ctx.battle.petId or (state and state.equipped)
        if activePet then petId=activePet.id end
        if not activePet and ctx.battle and ctx.battle.heroGear and (fromBattle or M.rt) then return end
        local def = require("hero_pet_roster").byId[petId]
        if not ctx.view.scene or not def or GD.session.mode~='main' then return end
        local mascot=UI.Panel{id='pet_mascot',position='absolute',left=HERO_X-125,top=GEO.heroY-67.5,width=150,height=135,
            justifyContent='center',alignItems='center',pointerEvents='auto'}
        if def.art then
            mascot:SetStyle{zIndex=3}
            PetMotion.attach(mascot,def,activePet)
        else mascot:AddChild(UI.Label{text=def.name,fontSize=25,fontColor={255,255,255,255},fontWeight='bold'}) end
        ctx.view.petMascot=mascot;ctx.view.scene:AddChild(mascot)
        if activePet then
            -- 立绘居中等比缩放，血条跟随浮动，离画面上缘留 4 个运行像素。
            local artH=math.min(135,150*def.h/def.w)
            local hpTop=(135-artH)/2-18
            local track=UI.Panel{id='pet_active_hp_track',position='absolute',left=19,top=hpTop,width=112,height=12,
                backgroundColor={55,37,31,230},borderRadius=6,pointerEvents='none'}
            ctx.view.petHpFill=UI.Panel{id='pet_active_hp_fill',position='absolute',left=1,top=1,width=110*activePet.hp/activePet.maxHp,height=10,
                backgroundColor={80,222,34,255},borderRadius=5,pointerEvents='none'}
            track:AddChild(ctx.view.petHpFill);mascot:AddChild(track)
            ctx.view.petHpLabel=UI.Label{id='pet_active_state',position='absolute',left=15,top=hpTop-38,width=120,height=36,
                text=activePet.alive and '' or '复活中',fontSize=25,textAlign='center',verticalAlign='middle',fontColor={255,224,190,255},pointerEvents='none'}
            mascot:AddChild(ctx.view.petHpLabel)
        end
        mascot.props.onClick=function()
            local current=M.rt and M.rt.activePet
            if current and activePet and current.uid==activePet.uid and current.id==activePet.id then activePet=current end
            if activePet and activePet.panel then
                M.ShowTips(string.format("%s · 攻击 %d   防御 %d   生命 %d/%d",def.name,activePet.atk,
                    activePet.reference.def,activePet.hp,activePet.maxHp),nil,nil,true)
                return
            end
            M.ShowTips(def.name,nil,nil,true)
        end
    end

    function M.SkillEffectPose(unit)
        if not unit then return end
        if unit.generalSlot then
            return Generals.effectPose(M.rt,unit)
        elseif unit.__isPlayer then
            local fit=ctx.view.heroFit
            local cx,feet=HERO_X+HERO_W/2,GEO.heroY+HERO_H
            if fit and ctx.view.heroSpine then
                local props=ctx.view.heroSpine.props
                cx=(props.left or 0)+fit.boxW*fit.frac
                feet=(props.top or 0)+fit.targetH
            end
            return {x=cx,feet=feet,h=(fit and fit.targetH or HERO_H*0.5),hpTop=ctx.view.heroHpTop,
                shield=M.ShieldEffect.Bounds(cx,feet,HERO_H,ctx.view.heroHpTop),
                heal=M.ShieldEffect.Bounds(cx,feet,HERO_H,ctx.view.heroHpTop,M.SkillEffects.healScale)}
        elseif unit._lay and unit._w then
            local lay,props=unit._lay,unit._w.props
            return {x=(props.left or lay.x)+lay.w/2,feet=(props.top or lay.y)+lay.h,
                h=unit._visualH or lay.h,hpTop=unit._renderHpTop}
        end
    end

    function M.FireJinzhaSwords(target)
        if not ctx.view.jinzhaEffect or not ctx.battle then return end
        local from = M.SkillEffectPose(ctx.battle.player)
        if not from then return end
        target = target or (M.rt and M.rt:frontMonster())
        local to = target and M.SkillEffectPose(target)
        require('jinzha_sword_effect').Fire(ctx.view.jinzhaEffect,
            {x=from.x+25,y=from.feet-from.h*0.5},
            to and {x=to.x,y=to.feet-to.h*0.5} or {x=from.x+400,y=from.feet-from.h*0.5},
            {left=math.max(from.x+140,W*0.48),right=W-20,top=20,bottom=GEO.sceneH-20})
    end

    function M.InitScene()
        if not ctx.view.scene then return end
        require('jinzha_sword_effect').Destroy(ctx.view.jinzhaEffect)
        ctx.view.jinzhaEffect = nil
        M.SkillEffects.Clear(ctx.view.skillEffects)
        local oldSword=ctx.view.heroSword
        ctx.view.scene:ClearChildren()
        ctx.view.petMascot,ctx.view.petHpFill,ctx.view.petHpLabel=nil,nil,nil
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
        R.arenaMyName, R.arenaCountdownPanel, R.arenaCountdownLabel = nil, nil, nil
    ]====]
        ctx.view.combatIcons = {}
        ctx.view.floaters = {}
        ctx.view.skillShout = nil
        M.CombatFloaters.Destroy(ctx.view.combatFloaters)   -- 连池中控件一并销毁，避免旧场景节点泄漏
        ctx.view.combatFloaters = M.CombatFloaters.New()
        ctx.view.hitStops = {}
        -- 凤凰装饰（暂时隐藏）
        M.ShieldEffect.RemoveWhere(ctx.view.shieldEffect, function() return true end)   -- 场景重建，全部特效随旧 scene 作废
        ctx.view.shieldEffect = M.ShieldEffect.New(UI, ctx.view.scene)
        ctx.view.skillEffects = M.SkillEffects.New(UI,ctx.view.scene,M.SkillEffectPose)
        -- 远山和草地位于独立背景层，不随角色场景重建而清除。
        -- 主角：使用当前 Spine 骨骼动画。
        local psrc = GD.cfg.monsters.spine.player
        if api.spineUsable(psrc) then
            -- 先给一个占位大框（Load 后由 fitSpineSize 按包围盒归一化真实尺寸）
            ctx.view.heroSpine = UI.Spine {
                src = M.whiteSpineSources[psrc] or psrc, animation = GD.cfg.monsters.spine.animPlayer.idle, loop = true,
                objectFit = "contain", flipX = HERO_FLIP, pma = false,
                position = "absolute", left = HERO_X, top = GEO.heroY, width = HERO_W, height = HERO_H,
                pointerEvents = "none",
                speed = ctx.gameSpeed,   -- 按当前战斗档位初始化动画播放速度
            }
            ctx.view.heroSpine._boundsSrc = psrc
            guardSpineUntilSized(ctx.view.heroSpine)
            applySpineSkin(ctx.view.heroSpine, GD.cfg.monsters.spine.animPlayer.idle)
            local sp = GD.cfg.monsters.spine
            local targetH = (sp.playerSize or HERO_H) * 0.5
            -- 主角包围盒被武器撑大：身体贴包围盒左缘（playerBodyFrac 红框截图标定=0.025）；
            -- 阵营常量 HERO_FLIP=false 即主角不镜像，直接用标定值
            local boxW = fitSpineSize(ctx.view.heroSpine, targetH, 0, 0)
            local fracBody = assert(sp.playerBodyFrac, "Config.spine 缺少 playerBodyFrac")
            if HERO_FLIP then fracBody = 1 - fracBody end
            local restCx = HERO_X + HERO_W / 2
            local left0 = restCx - boxW * fracBody
            ctx.view.heroSpine:SetStyle({ left = left0, top = GEO.heroY + HERO_H - targetH })
            ctx.view.heroFit = { boxW = boxW, frac = fracBody, restCx = restCx,
                restBottom = GEO.heroY + HERO_H, targetH = targetH, hpTop = GEO.heroY + HERO_H - targetH - 30 }
            ctx.view.heroNode = ctx.view.heroSpine
        else
            ctx.view.heroNode = UI.Panel { position = "absolute", left = HERO_X+HERO_W*0.25, top = GEO.heroY+HERO_H*0.5, width = HERO_W*0.5, height = HERO_H*0.5 }
        end
        -- 御剑仅作为主角表现，不参与战斗判定；帧画布已按原 ANI 偏移对齐。
        local swordDebug = require('flying_sword_debug')
        M.heroSwordTune = M.heroSwordTune or swordDebug.Reset({})
        local swordTune = M.heroSwordTune
        ctx.view.ride = Ride.new(Mount.riding(GD.main and GD.main.heroResources))
        ctx.view.heroSword = ctx.view.ride.sprite
        if oldSword then oldSword:Destroy() end
        M.SyncFlyingMount(ctx.view,HERO_X+HERO_W/2,GEO.groundFront,0)
        ctx.view.scene:AddChild(ctx.view.heroSword)
        ctx.view.scene:AddChild(ctx.view.heroNode)
        if ctx.view.activity then
            ctx.view.jinzhaEffect=require('jinzha_sword_effect').NewCombat(UI,ctx.view.scene)
        else
        ctx.view.swordDebug = swordDebug.Build(UI, ctx.view.scene, swordTune)
        ctx.view.jinzhaPendingTarget, ctx.view.jinzhaFireReady = nil, nil
        local hiddenForSwordEditor
        local function showSwordEditor()
            hiddenForSwordEditor = {}
            for key, widget in pairs(ctx.view) do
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
        ctx.view.jinzhaEffect = require('jinzha_sword_effect').New(UI, ctx.view.scene, ctx.view.stage,
            {top=GEO.slotsTop,width=W,height=ctx.height-GEO.slotsTop},
            function() M.FireJinzhaSwords() end, showSwordEditor, closeSwordEditor)
        M.SetGmSwordDebugVisible(M.gmSwordDebugVisible)
        end
        ctx.view.artAllies=nil
        if not ctx.view.activity then M.RefreshPetMascot() end
        -- 主角血条复用同一张底框图，填充条锁左端。
        local phpInnerW = M.HERO_HP_WIDTH - 16
        local heroHpLeft = HERO_X + (HERO_W - M.HERO_HP_WIDTH) / 2
        local hpTrack = UI.Panel { id = "player_hp_track", position = "absolute", left = heroHpLeft, top = GEO.heroY + M.HERO_HP_Y_OFFSET, width = M.HERO_HP_WIDTH, height = 26, zIndex = 5,
            backgroundImage = A.ui_hpbar_160, backgroundFit = "fill" }
        M.HpFrame.Attach(hpTrack,M.HERO_HP_WIDTH)
        ctx.view.playerHpFill = UI.Panel { position = "absolute", left = 8, top = 3, width = phpInnerW, height = 20,
            backgroundColor = { 80, 222, 34, 255 }, borderRadius = 10 }
        hpTrack:AddChild(ctx.view.playerHpFill); ctx.view.scene:AddChild(hpTrack)
        ctx.view.heroHpTrack = hpTrack   -- 主角攻击位移时血条需跟随（见 Update）
        ctx.view.heroHpLeft, ctx.view.heroHpTop = heroHpLeft, GEO.heroY + M.HERO_HP_Y_OFFSET
        ctx.view.playerHpW = phpInnerW
        ctx.view.monWidgets = {}
        M.ShieldEffect.Update(ctx.view.shieldEffect, ctx.battle and ctx.battle.player, ctx.battle and ctx.battle.round,
            HERO_X + HERO_W / 2, GEO.heroY + HERO_H, HERO_H, ctx.gameSpeed, ctx.view.heroHpTop)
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
end
