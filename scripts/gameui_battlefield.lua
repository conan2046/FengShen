-- 即时战场布局、滚动背景与场景绘制。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Widget = UI.Widget
local GD = require("gamedata")
local GEO = require("gameui_layout")
local Ride = require("ride_visual")
local Generals = require("hero_general_view")
local Motion = require("hero_motion_view")
local PetMotion = require("hero_pet_motion")
local W = GEO.W
local HERO_X, HERO_W, HERO_H = GEO.HERO_X, GEO.HERO_W, GEO.HERO_H

return function(M, ctx)
    -- Web 的同一次绘制中，角色、图集、标签会反复查询相同的父级坐标。
    -- 只缓存本次舞台遍历的普通父节点，不缓存子控件的返回表或点击区域。
    local web=GetPlatform and GetPlatform()=="Web"
    local pass,rendering=0,false
    local function offset(p)
        if not p then return 0,0 end
        if p.fixedOffset_ then return p.fixedOffset_[1],p.fixedOffset_[2],true end
        if p.renderOffsetX_ then return p.renderOffsetX_,p.renderOffsetY_ or 0,true end
        local pos=rawget(p,"_battleOffset")
        if pos and pos.pass==pass then return pos.x,pos.y end
        local x,y,dynamic=offset(p.parent)
        local l=p:GetLayout()
        x,y=x+l.x,y+l.y
        if not dynamic then
            -- 记录跟着控件释放。每次绘制只更新三个数，避免为每层父节点每帧新建表。
            if not pos then pos={};rawset(p,"_battleOffset",pos) end
            pos.pass,pos.x,pos.y=pass,x,y
        end
        return x,y,dynamic
    end
    -- Widget 首次查找方法后会在实例上缓存函数，需在创建控件前安装稳定的入口。
    if web and Widget and Widget.GetAbsoluteLayout then
        local original=Widget.GetAbsoluteLayout
        function Widget:GetAbsoluteLayout()
            if not rendering or self.absoluteLayout or self.fixedOffset_ or self.renderOffsetX_ then
                return original(self)
            end
            local x,y=offset(self.parent)
            local l=self:GetLayout()
            l.x,l.y=x+l.x,y+l.y
            return l
        end
    end
    function ctx.bindBattleStage(stage)
        if not web then return end
        local draw,check=stage.CustomRenderChildren,stage.CheckOverflow
        local function playing()
            return ctx.pageShown=="battle" and M.rt and GD.session.mode=="main"
        end
        if check then
            function stage:CheckOverflow(recursive)
                -- 布局溢出警告是开发诊断，正式交战时不逐帧扫描整个舞台。
                if not playing() then return check(self,recursive) end
            end
        end
        if not draw or not Widget or not Widget.GetAbsoluteLayout then return end
        function stage:CustomRenderChildren(nvg,render)
            if not playing() then return draw(self,nvg,render) end
            local previous=rendering
            pass,rendering=pass+1,true
            local ok,err=pcall(draw,self,nvg,render)
            rendering=previous
            if not ok then error(err,0) end
        end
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
    -- 即时制横版渲染：主角、怪物、飞剑与背景共用战斗镜头位移。
    -- 本区不新增文件级 local：常量全部内联到函数体，引擎实例与开关走 M.* 字段。
    -- ============================================================================

    -- 即时制怪物屏幕位置：rel = 怪在主角右前方的距离（可 <0 表示已贴身）。
    -- 横版推图是单条地平线：怪物统一站在主角同一地线，只按 rel 左右铺位（不做纵深排，
    -- 否则后排怪脚会悬在滚动地面上方）。尺寸沿用 widget 初算的 lay.w/lay.h。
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

    -- 按设计坐标的实际位移推进跑步骨骼。正常步频每秒前进一个普通怪身位。
    local MOVE_UNITS_PER_SECOND = 150

    --- 即时制并行攻击的车道排布：多只怪逼近/交战时，把横向重叠的怪依次推入更右的
    --- 车道并提高前排层级，保证双方各自出手动画完整可见、互不遮挡。
    --- 每帧重算写入 m._rtLaneX/_rtLaneY，渲染循环直接读取。
    function M.layoutRealtimeLanes(dt)
        if not (M.rt and ctx.battle) then return end
        -- 在 540 宽窗口过滤每秒不足 5 像素的微小漂移。
        local minAdvance = 10 * (dt or 0)
        for _, m in ipairs(ctx.battle.monsters) do
            if m.alive and m.rt and m._lay then
                local left, top = M.rtMonsterPos(m, m.rt.wx-M.rt:screenOrigin())
                top=top+(m.rt.laneGroundOffset or 0)
                if m.rt.laneRel then
                    left = HERO_X+HERO_W/2+m.rt.laneRel-m._lay.w/2
                end
                -- 每次绘制都重新判定。停更、击退和车道挪位都不算向前走。
                -- 用取整前的位置，避免慢速移动时每隔一帧切回待机。
                local advance = (m._rtLaneCurrentX or left) - left
                local walking = (m.rt.walkAcc or 0) > (m._rtLastWalkAcc or 0)
                m._rtVisualMoving = walking and not m.rt.engaged and advance > minAdvance
                -- 用实际显示坐标算步幅，尚未跨过一个坐标时不踏步。出手前冲和闪避不计入。
                local x = math.floor(left)
                local moved = m._rtVisualMoving and math.max(0,(m._rtLaneX or x)-x) or 0
                if m._spine then m._spine._rtMoveStep = moved / MOVE_UNITS_PER_SECOND end
                m._rtLaneCurrentX, m._rtLastWalkAcc = left, m.rt.walkAcc
                m._rtLaneX = x
                m._rtLaneY = top
            end
        end
    end

    --- 即时制出手前冲：推进所有计时（0.22s sin 半波），到期自动清除。
    function M.advanceRealtimeLunge(dt)
        local tbl = ctx.view.rtLunge
        if not tbl then return end
        for u, t in pairs(tbl) do
            local nt = t + math.max(0, dt)
            tbl[u] = nt < 0.22 and nt or nil
        end
    end

    --- 飞剑由主角站定释放，只有怪物出手时附加前冲或后坐位移。
    function M.rtLungeOff(u)
        if u.__isPlayer then return 0 end
        local tbl = ctx.view.rtLunge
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

    local WaterShadow=Widget:Extend("WaterShadow")
    function WaterShadow:Render(nvg)
        local l=self:GetAbsoluteLayout()
        Ride.drawShadow(nvg,self.ride,l.x,l.y+self.waterY)
    end

    function M.buildRealtimeGround(scene)
        local TILE = 1080
        -- 海面基线固定在角色最低点以下，避开技能图标；前景云只覆盖投影的薄雾边缘。
        local bottom=GEO.slotsTop+GEO.SLOTS_H+50
        local waterY=math.min(GEO.sceneTop+GEO.groundFront+130,GEO.slotsTop+16)
        local shadow=WaterShadow{position="absolute",left=0,top=0,width=W,height=bottom,
            pointerEvents="none",zIndex=0}
        shadow.waterY=waterY
        scene:AddChild(shadow)
        local top=waterY-22
        local height=bottom-top
        local band = UI.Panel { position = "absolute", left = 0, top = top, width = W, height = height,
            backgroundColor = { 0, 0, 0, 0 }, pointerEvents = "none", overflow = "hidden", zIndex = 0 }
        local a = CloudGround { position = "absolute", left = 0, top = 0, width = W, height = height, pointerEvents = "none" }
        a.scrollTileWidth = TILE
        band:AddChild(a)
        band:SetVisible(M.rt ~= nil)   -- 仅即时制可见，避免回合制首帧一闪
        scene:AddChild(band)
        ctx.view.rtGround = { band = band, a = a, tile = TILE, shadow = shadow }
    end

    -- 远山与前景同步循环，关卡之间保持同一场景。
    function M.buildRealtimeFar(scene)
        -- 同比缩小远山，将地平线抬高，让战斗发生在远山前上方的云海中。
        local farScale = 0.78
        local tile = 3240 * farScale
        local farHeight = (GEO.sceneTop + GEO.sceneH) * farScale
        local backdropHeight = GEO.slotsTop + GEO.SLOTS_H + 50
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
        ctx.view.rtFar = { band = band, a = a, tile = tile, seaA = seaA, seaTile = seaTile }
    end

    -- 每帧推进滚动：世界向右流动 → 贴图像左移；scroll ∈ [0, TILE)。
    function M.updateRealtimeGround(dt)
        local g = ctx.view.rtGround
        if not g then return end
        if not M.rt then
            g.shadow.ride=nil
            g.band:SetVisible(false)
            if ctx.view.rtFar then ctx.view.rtFar.band:SetVisible(false) end
            return
        end
        g.band:SetVisible(true)
        local travel=M.rt.cameraTravel
        if M.rt.state~="combat" or travel==nil then
            g.backgroundElapsed = (g.backgroundElapsed or 0) + math.max(0, dt or 0)
        end
        local scroll = M.rt.rules.backgroundOffset(g.backgroundElapsed, g.tile,travel)
        g.a.scrollX = -scroll
        local far = ctx.view.rtFar
        if far then
            far.band:SetVisible(true)
            local offset = M.rt.rules.backgroundOffset(g.backgroundElapsed, far.tile,travel)
            far.a.scrollX = -offset
            local seaOffset = M.rt.rules.backgroundOffset(g.backgroundElapsed, far.seaTile,travel)
            far.seaA.scrollX = -seaOffset
        end
    end

    function M.RenderBattleScene(dt)
        local visualDt = dt * ctx.gameSpeed
        local projectHero=ctx.view.petMascot and PetMotion.projectFormation(ctx.view.petMascot,M.rt)
        require('jinzha_sword_effect').Update(ctx.view.jinzhaEffect,visualDt)
        if M.rt then
            local tail=M.rt.waveEnd
            if tail then
                -- 致命一击当帧内核先进入 dead，即时战场下一帧才退出 combat。
                if (M.rt.state=="combat" and M.rt.core.state~="dead") or M.rt.core.wave~=tail.wave then
                    M.rt.waveEnd=nil
                else
                    -- 清场暂停和战败等待时，已出手的动作仍按画面时间收势。
                    tail.time=math.max(M.rt.core.time,tail.time+visualDt)
                    if #tail.swords>0 then require("realtime_swords").FinishFlights(tail.swords,visualDt) end
                end
            end
            require('jinzha_sword_effect').SyncCombat(ctx.view.jinzhaEffect,M.rt,HERO_X+HERO_W/2,GEO.groundFront,projectHero)
        end
        if not ctx.view.activity then M.RefreshSkillCd() end
        -- 白闪由受击动画自己的轨道时间驱动；停顿时冻结，恢复时与受击动作同步衰减。
        -- 出手位移：读取 battle.action（who/target）+ who.adv 插值，近战走到目标身前再回位
        -- （即时制无回合出手动作，battle.action 恒为 nil → 主角/怪均走即时制位置映射分支）
        local act = ctx.battle.action
        -- 闪避计时推进：0.25s 完成"后移-归位"（sin 半波，峰值 40px）
        local DODGE_T = 0.25
        if ctx.view.dodges then
            for u, t in pairs(ctx.view.dodges) do
                t = t + visualDt
                ctx.view.dodges[u] = (t < DODGE_T) and t or nil
            end
        end
        -- 即时制：推进出手前冲计时 + 重算车道（并行攻击不重叠的关键步）
        if M.rt then
            M.advanceRealtimeLunge(visualDt)
            M.layoutRealtimeLanes(visualDt)
            local function syncLocomotion(who, spine)
                if not who or not spine or not spine:IsLoaded() then return end
                if who.__isPlayer and ctx.battle.state == "dead" then return end
                local anim = ctx.feedback.locomotionAnimation(who)
                local config = who.__isPlayer and GD.cfg.monsters.spine.animPlayer or GD.cfg.monsters.spine.animMonster
                local current = spine._currentAnimation
                local actionFinished = current and spine._completedAnimation == current
                local monsterFinished = not who.__isPlayer and who.rt and actionFinished
                    and (current == config.attack or current == config.hurt)
                local movingPlayer = who.__isPlayer and M.rt._playerMoving
                -- 接敌最后一小段位移和起手可能同帧发生，已起手就先让攻击首帧出画。
                local movingCanInterrupt = movingPlayer and not spine._skillWindup
                    and (ctx.gameSpeed <= 1 or current ~= config.attack or spine:GetTrackTime(0) > 0)
                if anim and current ~= anim and (not current or current == config.idle or current == config.move or monsterFinished
                    or (who.__isPlayer and (actionFinished or movingCanInterrupt))) then
                    local stopping = not who.__isPlayer and current == config.move and anim == config.idle
                    if stopping or (movingPlayer and current) then spine:SetMix(current, anim, 0) end
                    spine:SetAnimation(anim, true)
                    if stopping then spine:Update(0) end
                end
            end
            syncLocomotion(ctx.battle.player, ctx.view.heroSpine)
            for _, monster in ipairs(ctx.battle.monsters) do
                if monster.alive then syncLocomotion(monster, monster._spine) end
            end
        end
        local function dodgeOff(u)
            local t = ctx.view.dodges and ctx.view.dodges[u]
            if not t then return 0 end
            local dir = u.__isPlayer and -1 or 1   -- 怪物向右撤（远离主角），主角向左撤
            -- 后退距离 = 目标模型宽度的一半
            local dist = u.__isPlayer and (HERO_W / 2) or ((u._lay and u._lay.w or 150) / 2)
            return dir * math.sin(t / DODGE_T * math.pi) * dist
        end
        -- 护盾跟随位置：默认站桩位置，有 Spine 时下面按身体实际位置覆盖
        local shieldCx, shieldFeetY = HERO_X + HERO_W / 2, GEO.heroY + HERO_H
        if ctx.battle.player then
            ctx.view.playerHpFill:SetStyle({ width = math.max(0, math.floor((ctx.view.playerHpW or HERO_W) * (ctx.battle.player.hp / ctx.battle.player.maxHp))) })
            -- 主角 Spine 已按包围盒归一化，身体位于框中心 → 位移/血条都按"身体中心"计算
            local fit = ctx.view.heroFit --[[@as any]]
            if fit and ctx.view.heroSpine then
                local bodyCx, bottom = fit.restCx, fit.restBottom
                if act and act.who == ctx.battle.player and act.target and act.target._lay then
                    local tl = act.target._lay
                    local adv = ctx.battle.player.adv or 0
                    bodyCx = fit.restCx + ((tl.x - 40) - fit.restCx) * adv            -- 目标身体左侧前方
                    bottom = fit.restBottom + ((tl.y + tl.h) - fit.restBottom) * adv  -- 深度：走到目标所在行地线
                end
                bodyCx = bodyCx + dodgeOff(ctx.battle.player) + (M.rt and M.rtLungeOff(ctx.battle.player) or 0)
                -- 御剑时在活动区内上下左右漂移。
                if M.rt then
                    bodyCx = bodyCx + M.rt:playerScreenOffset() + M.rt.rules.heroHoverOffsetX(M.rt.core.time)
                    bottom = bottom + M.rt.rules.heroHoverOffset(M.rt.core.time)
                end
                if projectHero then bodyCx=projectHero(bodyCx) end
                local art=M.rt and M.rt.core.heroGear and M.rt.core.heroGear.art
                local scale,moving=1,false
                if art then
                    local t=M.rt.core.time
                    local actionTime=M.rt.waveEnd and M.rt.waveEnd.time or t
                    moving=art.motion~=nil and actionTime<art.motion.start+art.motion.duration
                    if moving and actionTime<art.leap then
                        local arc=math.sin((art.leap-actionTime)/art.motion.duration*math.pi)
                        bottom=bottom-116*arc
                    end
                    if t<art.rage then scale=1.10+(art.rageRune==1142 and art.surge*(art.rageMax and .04 or .02) or 0) end
                    if art.spirit then scale=scale*require("hero_spirit_proc").body(art,t) end
                end
                Generals.sync(ctx.view,M.rt,art and art.allies,M.CreateCombatPreview)
                local pose={left=bodyCx-fit.boxW*fit.frac*scale,top=bottom-fit.targetH*scale}
                -- 穿过首领时让金吒位于受击白闪和剑星之上，收招后恢复站位层。
                if moving~=(fit.inMotion or false) then
                    pose.zIndex=moving and 3 or 0
                    fit.inMotion=moving
                end
                if scale~=(fit.artScale or 1) then
                    pose.width,pose.height=fit.boxW*scale,fit.targetH*scale
                    fit.artScale=scale
                end
                ctx.view.heroSpine:SetStyle(pose)
                Motion.sync(ctx.view,M.rt,bodyCx,bottom,fit.targetH*scale)
                shieldCx, shieldFeetY = bodyCx, bottom   -- 护盾跟随身体（含出手位移/闪避）
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
                if arenaTestActive and R.arenaMyName then
                    R.arenaMyName:SetStyle({left = bodyCx - (HERO_W + 50) / 2,
                        top = math.min(GEO.sceneH - 36, bottom + 3)})
                end
    ]====]
                if ctx.view.heroHpTrack then
                    local hpTop = math.max(2, fit.hpTop + (bottom - fit.restBottom))
                    local hpLeft = bodyCx - M.HERO_HP_WIDTH / 2
                    ctx.view.heroHpTrack:SetStyle({ left = hpLeft, top = hpTop })
                    ctx.view.heroHpLeft, ctx.view.heroHpTop = hpLeft, hpTop
                end
            else
                ctx.view.heroNode:SetStyle({ left = HERO_X+HERO_W*0.25 })
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
                if arenaTestActive and R.arenaMyName then
                    R.arenaMyName:SetStyle({left = HERO_X - 25, top = math.min(GEO.sceneH - 36, GEO.heroY + HERO_H + 3)})
                end
    ]====]
                local hpLeft = HERO_X + (HERO_W - M.HERO_HP_WIDTH) / 2
                ctx.view.heroHpTrack:SetStyle({ left = hpLeft })
                ctx.view.heroHpLeft, ctx.view.heroHpTop = hpLeft, (GEO.heroY or 0) + M.HERO_HP_Y_OFFSET
            end
        end
        if ctx.view.heroSword then M.SyncFlyingMount(ctx.view,shieldCx,shieldFeetY,visualDt) end
        if ctx.view.jinzhaFireReady then
            M.FireJinzhaSwords(ctx.view.jinzhaFireReady)
            ctx.view.jinzhaFireReady = nil
        end
        M.ShieldEffect.Update(ctx.view.shieldEffect, ctx.battle.player, ctx.battle.round,
            shieldCx, shieldFeetY, HERO_H, ctx.gameSpeed, ctx.view.heroHpTop)
        for _, m in ipairs(ctx.battle.monsters) do
            if m._w and m._lay then
                local left, top
                if M.rt and m.rt then
                    -- 即时制：车道排布后的屏幕位（保证并行出手时各怪主体不重叠）；
                    -- 死亡怪冻结在生前最后位置淡出。
                    if m.alive then
                        left, top = m._rtLaneX, m._rtLaneY
                        if m.ride then
                            top=top+M.rt.rules.heroHoverOffset(ctx.battle.time)
                            local pos=m.ride.config
                            Ride.sync(m.ride,m._lay.w/2+2*pos.x-pos.w,m._lay.h,m._lay.h,
                                M.heroSwordTune,visualDt)
                        end
                        -- 起伏只用骨骼自带动作，避免横向已停、外层仍按时间上下跳。
                        -- 出手前冲：近战怪向左扑 30px、远程怪后坐 14px，与主角前冲同步可读
                        left = left + M.rtLungeOff(m)
                        m._rtShownX, m._rtShownY = left, top
                        -- 分批怪物从屏幕外跑入，只有其他出场方式需要原地渐显。
                        if not m.rt.entryStart and (m._rtOpacity ~= 1 or m.rt.spawnDt < 0.45) then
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
                M.ShieldEffect.Update(ctx.view.shieldEffect, m, ctx.battle.round,
                    left + m._lay.w / 2, top + m._lay.h, m._visualH or m._lay.h, ctx.gameSpeed, nil)
    --[====[ 竞技场暂时停用（2026-10-31），保留原实现供恢复。
                m._renderHpLeft, m._renderHpTop = left, top + (m._hpBarTop or 0)
    ]====]
                m._renderHpLeft, m._renderHpTop = left + (m._hpOffsetX or 0), top + m._hpBarTop
            end
        end
        PetMotion.update(ctx.view,visualDt,M.rt and M.rt.activePet,M.SkillEffectPose)
        M.UpdateCombatIcons(dt)
        if M.rt then M.SkillEffects.SyncCombat(ctx.view.skillEffects,ctx.battle) end
        M.SkillEffects.Follow(ctx.view.skillEffects)
        M.updateRealtimeGround(dt)
    end

    -- 玩法只提供同一即时制内核的对局数据。征战的场景构建、命中事件和逐帧绘制在此复用。
    -- 只在同步调用内切换渲染上下文，禁止在这里推进对局、挂起协程或切换 GD.session。
    function M.AttachRealtimeField(host,rt)
        local resources={activity=true,root=host,stage=host}
        local core=rt.core
        local field={speed=1}
        local function invoke(fn,...)
            local oldR,oldBattle,oldRt,oldSpeed=ctx.view,ctx.battle,M.rt,ctx.gameSpeed
            ctx.view,ctx.battle,M.rt,ctx.gameSpeed=resources,core,rt,field.speed
            local ok,err=pcall(fn,...)
            ctx.view,ctx.battle,M.rt,ctx.gameSpeed=oldR,oldBattle,oldRt,oldSpeed
            if not ok then error(err,0) end
        end
        invoke(M.BuildRealtimeField,host)
        invoke(M.InitScene)
        if rt.activePet then invoke(M.RefreshPetMascot,rt.activePet,true) end
        -- 只转发表现。关卡推进、任务、主线掉落、死亡重试均留在原对局。
        local events=core.events
        core.events={}
        invoke(M.BindBattleEvents)
        local visuals=core.events
        core.events=events
        for _,name in ipairs({"onAttackImpact","onMonsterHurt","onKill","onUnitAttackStart",
            "onComboAttackStart","onAttackAnimationEnd","onUnitDodge","onPlayerHurt","onPlayerHeal",
            "onShield","onSkillImpact","onRuneImpact","onSkillHeal","onActivePet","onCombatEffect","onHeroMotion","onBossSkill"}) do
            local prior,visual=events[name],assert(visuals[name])
            events[name]=function(...)
                if prior then prior(...) end
                if field.wave==core.wave then invoke(visual,...) end
            end
        end
        function field:showUnits(visible)
            resources.scene:SetVisible(visible)
            resources.rtGround.shadow:SetVisible(visible)
        end
        function field:setSpeed(speed)
            if speed==self.speed then return end
            self.speed=speed
            invoke(ctx.speed.gameApplySpineSpeed)
        end
        local function render(dt)
            if field.wave~=core.wave then
                field.wave=core.wave
                ctx.actors.rebuildMonsters()
            elseif rt.riftFormation and #core.monsters>#ctx.view.monWidgets then
                ctx.actors.appendMonsters(#ctx.view.monWidgets+1)
            end
            M.SkillEffects.WarmTick(ctx.view.skillEffects,dt)
            M.UpdateHitStops(dt)
            M.UpdateMonsterDeaths(dt)
            M.SkillEffects.Update(ctx.view.skillEffects,dt,ctx.gameSpeed)
            ctx.feedback.updateCombatFeedback(dt)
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
end
