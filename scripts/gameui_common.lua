-- 通用控件、滚动手势、点击音效与奖励提示。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Widget = UI.Widget
local UIInput = require("urhox-libs/UI/Core/Input")
local GD = require("gamedata")
local Audio = require("audio")
local CloudSave = require("cloudsave")
local TipStyle = require('tips_style')
local GEO = require("gameui_layout")
local W = GEO.W

-- 让 Label 自己的测宽、SetText 和字体重载都使用同一份边距。
-- 不改 MeasureTextWidth，避免逐字换行、富文本拼接时每个字都多算 8 像素。
local Label=UI.Label
if type(Label)=="table" and not Label.safeWidthInstalled then
    local typeSize=require("ui_mobile_type").sizeFor
    local setText=Label.SetText
    Label.safeWidthInstalled=true
    local init,setStyle,setWidth,setAuto=Label.Init,Label.SetStyle,Label.SetWidth,Label.SetWidthAuto
    -- 八向偏移在 720 宽时最多一像素。20 号以下的角标、缩排文字按字号收细。
    -- 保留原始宽度，复用控件把字号调大时可以恢复；不修改共享的描边表。
    local function fitStroke(stroke,requested,size)
        if not stroke or not requested or requested<=0 then return stroke end
        local width=math.min(requested,1.5*math.min(1,(size or 20)/20))
        if width==stroke.width and type(stroke.color)~="string" then return stroke end
        return {width=width,color=stroke.color}
    end
    local function explicit(p)
        return p.padding~=nil or p.paddingHorizontal~=nil or p.paddingLeft~=nil or p.paddingRight~=nil
    end
    function Label:Init(p)
        p=p or {}
        self.sourceFontSize=p.fontSize
        p.fontSize=typeSize(p,p.fontSize,p.text,p.width,p.height)
        -- Widget:new 已持有 p，初始化必须在原表里替换描边。
        self.requestedStrokeWidth=p.textStroke and p.textStroke.width
        p.textStroke=fitStroke(p.textStroke,self.requestedStrokeWidth,p.fontSize)
        self.defaultTextInset=not explicit(p) and p.whiteSpace~="normal"
        if self.defaultTextInset and p.width==nil then
            p.paddingLeft,p.paddingRight=GEO.TEXT_SAFE,GEO.TEXT_SAFE
        end
        return init(self,p)
    end
    -- 绝对定位控件通常先创建 Label 再用 SetStyle 指定宽度。
    function Label:SetStyle(style)
        if self.defaultTextInset and (style.width~=nil or explicit(style)) then
            if explicit(style) then self.defaultTextInset=false end
            if self.autoWidth_ then
                setStyle(self,{paddingLeft=0,paddingRight=0})
            end
        end
        if style.fontSize then self.sourceFontSize=style.fontSize end
        if style.width or style.height or style.fontSize or style.text~=nil or style.fontWeight then
            local p=self.props
            local width=style.width or (self.userSetWidth_ and p.width)
            local height=style.height or (self.userSetHeight_ and p.height)
            local size=typeSize(p,self.sourceFontSize,style.text or p.text,width,height,style.fontWeight)
            if size and size~=(style.fontSize or p.fontSize) then
                local adjusted={}
                for k,v in pairs(style) do adjusted[k]=v end
                adjusted.fontSize=size
                style=adjusted
            end
        end
        local source=style.textStroke
        if source~=nil then
            self.requestedStrokeWidth=source and source.width
        elseif style.fontSize~=nil then
            source=self.props.textStroke
        end
        local stroke=fitStroke(source,self.requestedStrokeWidth,style.fontSize or self.props.fontSize)
        if stroke~=source then
            local copy={}
            for k,v in pairs(style) do copy[k]=v end
            copy.textStroke=stroke
            style=copy
        end
        return setStyle(self,style)
    end
    function Label:SetText(text)
        local p=self.props
        if text~=p.text and self.userSetWidth_ and self.userSetHeight_ then
            local size=typeSize(p,self.sourceFontSize,text,p.width,p.height)
            if size and size~=p.fontSize then setStyle(self,{fontSize=size}) end
        end
        return setText(self,text)
    end
    function Label:SetWidth(width)
        if self.defaultTextInset and self.autoWidth_ then setStyle(self,{paddingLeft=0,paddingRight=0}) end
        return setWidth(self,width)
    end
    function Label:SetWidthAuto()
        if self.defaultTextInset and not self.autoWidth_ then
            setStyle(self,{paddingLeft=GEO.TEXT_SAFE,paddingRight=GEO.TEXT_SAFE})
        end
        return setAuto(self)
    end
end

return function(M, ctx)
    local api = {}
    ctx.common = api

    -- 仅本地预览显示 GM 设置页。
    function api.showGmSettings() return CloudSave.IsLocalPreview() end
    -- 项目消息统一使用游戏 Tips，保留原消息的显示时长。

    function api.gameToast(text, options)
        M.ShowTips(text, TipStyle.Color(options and options.variant), nil, true, options and options.duration, options and options.skillId, options and options.gemId)
    end

    api.colors = {
        navy = { 24, 39, 53 }, navyDeep = { 16, 26, 36 }, panel = { 40, 55, 70 },
        row = { 55, 72, 88 }, gold = { 232, 184, 75 }, blue = { 62, 143, 216 },
        ink = { 42, 35, 24 }, white = { 245, 245, 245 },
    }
    function api.rgba(c, a) return { c[1], c[2], c[3], a or 255 } end

    -- 仅为显式接入的控件添加按压反馈，不改变点击或长按逻辑。
    function api.bindPressFeedback(widget, visual, pressScale)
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

    function api.enableMousePanScroll(scroll, shouldBlockPan)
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
    function api.enableScrollInertia(scroll)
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

    function api.icon(path, w, h, fit)
        return UI.Panel {
            width = w, height = h or w, backgroundImage = path,
            backgroundFit = fit or "contain", pointerEvents = "none",
        }
    end

    -- ============================================================================
    -- 页面主框（属性 / 技能 / 榜单 三页共用）
    -- ============================================================================
    -- 单图与图集共用同一套九宫切口规则。
    M.RenderPageSlices=require("evolution_image_slices").Render

    -- 共用浅色底框；四角外侧透明，内容文字使用深色。
    function api.makePageFrame()
        local page = UI.Panel { position = "absolute", left = 1, top = GEO.pageTop, width = W - 2, height = GEO.PAGE_H,
            backgroundColor = { 0, 0, 0, 0 },
            backgroundImage = GEO.PAGE_FRAME_IMG, backgroundFit = 'sliced',
            backgroundSlice = { 90, 112, 90, 112 },
            paddingVertical = 24, paddingHorizontal = GEO.PAGE_PAD_H, gap = 8 }   -- 左右 = 主框边框带 64，内容不压四角装饰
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
        api.enableScrollInertia(scroll)
        return scroll
    end

    function api.showHeroRewards(ok,receipt,preview)
        if not ctx.view.root or not ok or receipt.duplicate or not receipt.grants then return end
        require("hero_reward_ui").enqueue(ctx.view.root,ok,receipt,preview)
    end

    -- 由已验证领取资格的业务入口调用。显示异常也不能把已写盘的事务当成失败重试。
    function M.SettleHeroRewards(kind,sequence,request)
        assert(kind=="reward" or kind=="progress","奖励频道无效")
        local ok,receipt=GD.ChangeHeroResources(kind,sequence,request)
        local shown,err=pcall(api.showHeroRewards,ok,receipt)
        if not shown then print("[hero] 奖励显示失败",err) end
        return ok,receipt
    end

    -- 非模态消息最多同时显示三条，其余按到达顺序等待。
    do
    local activeTips, pendingTips, recentTips = {}, {}, {}
    local showNextTip
    local function layoutTips()
        local offset = 0
        for i = #activeTips, 1, -1 do
            local item = activeTips[i] --[[@as table<string, any>]]
            if i < #activeTips then offset = offset + item.height + 16 end
            item.widget:SetStyle({ top = ctx.height * 0.43 - 70 - offset })
        end
    end
    showNextTip = function()
        while ctx.view.root and #activeTips < 3 and #pendingTips > 0 do
            local item = table.remove(pendingTips, 1)
            -- 洞府和多宝殿都能打开器灵页，提示需高于当前页面。
            local spirit = ctx.view.root:FindById("spirit_main")
            local tip = UI.Panel {
                position = "absolute", left = 0, top = ctx.height * 0.43 - 70, width = W,
                alignItems = "center", pointerEvents = "none",
                zIndex = spirit and (spirit.props.zIndex + 1) or (M.RiftUI and M.RiftUI.active() and 660 or 500),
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
            if quality then content:AddChild(ctx.skill_tips.qualityDetailIcon(reward.icon, quality, 92, 78)) end
            item.height = item.lines and (#item.lines*56+(#item.lines-1)*8) or quality and 124 or 56
            tip:AddChild(content)
            item.widget = tip
            activeTips[#activeTips + 1] = item
            ctx.view.root:AddChild(tip)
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
        if not ctx.view.root then return end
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
    end

    function M.ShowWarning(text, color, top, center, duration, skillId, gemId, allowRepeat, style)
        M.ShowTips(text, TipStyle.Color('warning'), top, center, duration, skillId, gemId, allowRepeat, style)
    end
end
