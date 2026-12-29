-- 战斗提示、属性说明与奖励图标共用组件。
local UI = require("urhox-libs/UI")
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")

return function(M, ctx)
    local api = {}
    ctx.skill_tips = api

    -- 技能说明中的数值统一用强调色显示；文案由 gamedata 按运行时配置生成。
    -- desc 含中文长句 + 数字混排，需支持自动换行：UI.Row 内多个 nowrap Label 无法折行，
    -- 故按 UTF-8 逐字累加宽度做流式排版——中文逐字断行，数字/百分号作为整体单元（放不下
    -- 才整体挪到下一行，不在数字中间断裂）。返回竖向容器与行数，供卡片高度钳制使用。
    function api.buildSkillDescFlow(desc, maxW, options)
        options = options or {}
        local FS = options.fontSize or 22
        local LINE_H = math.ceil(Theme.FontSize(FS) * 1.4)
        local COL_TEXT, COL_NUM = options.fontColor or ctx.common.colors.white, options.numberColor or { 255, 196, 86, 255 }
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

    function api.qualityDetailIcon(image, quality, size, imageSize)
        local frame = UI.Panel { width = size, height = size, flexShrink = 0,
            backgroundImage = quality.frame, backgroundFit = "fill", pointerEvents = "none",
            justifyContent = "center", alignItems = "center" }
        frame:AddChild(ctx.common.icon(image, imageSize, imageSize))
        return frame
    end

    function M.CloseSkillTip()
        if api.activeSkillTip then api.activeSkillTip:Destroy(); api.activeSkillTip = nil end
        ctx.view.adBuffDetail = nil
    end

    function M.ShowAdBuffTip(kind, title, image, bounds)
        M.CloseSkillTip()
        if not ctx.view.root or not bounds then return end
        local width, margin = math.min(440, ctx.width - 24), 12
        local height = GD.AdBuffRemainingToday(kind) > 0 and 280 or 200
        local x = math.max(margin, math.min(bounds.x + bounds.w / 2, ctx.width - width - margin))
        local below = bounds.y + bounds.h + 12
        local y = below + height <= ctx.height - margin and below or math.max(margin, bounds.y - height - 12)
        local overlay = UI.Panel { id = "ad_buff_detail_overlay", position = "absolute", left = 0, top = 0,
            width = ctx.width, height = ctx.height, zIndex = 300 }
        local card = UI.Panel { id = "ad_buff_detail", position = "absolute", left = x, top = y, width = width, height = height,
            backgroundColor = ctx.common.rgba(ctx.common.colors.navy, 248), borderRadius = 16, borderWidth = 3,
            borderColor = {255,196,86,255}, padding = 20, gap = 8 }
        local head = UI.Row { height = 64, gap = 12, alignItems = "center", flexShrink = 0 }
        head:AddChild(UI.Panel { width = 64, height = 64, backgroundImage = image, backgroundFit = "contain", pointerEvents = "none" })
        head:AddChild(UI.Label { text = title .. "增益", fontSize = 28, fontColor = {255,196,86,255}, fontWeight = "bold" })
        card:AddChild(head)
        local effect = (kind == "health" and "气血上限" or title) .. "：150%"
        card:AddChild(UI.Label { id = "ad_buff_detail_effect", text = effect, fontSize = 23, fontColor = ctx.common.colors.white })
        local timer = UI.Label { id = "ad_buff_detail_remaining", text = "", fontSize = 23, fontColor = ctx.common.colors.white }
        card:AddChild(timer)
        local button = UI.Row { id = "ad_buff_detail_watch", width = 304, height = 66, gap = 8, alignSelf = "center",
            justifyContent = "center", alignItems = "center" }
        local countLabel = UI.Label { id = "ad_buff_detail_watch_count", text = "", fontSize = 21, whiteSpace = "nowrap",
            fontColor = ctx.common.colors.ink, fontWeight = "bold", pointerEvents = "none" }
        button:AddChild(require("hero_entry_icons").videoIcon(28))
        button:AddChild(countLabel)
        require("hero_scroll_skin").paint(button, false, false, countLabel)
        button.props.onClick = function()
            if ctx.speed.adInFlight or not ctx.view.adBuffDetail or ctx.view.adBuffDetail.button ~= button then return end
            if GD.session.mode ~= "main" then M.ShowWarning("请在主线使用增益", nil, nil, true); return end
            if GD.AdBuffRemainingToday(kind) <= 0 then
                M.ShowTips(GD.TXT("ad_limit_reached"), nil, nil, true)
                M.RefreshAdBuffDetail()
                return
            end
            ctx.speed.pendingSpeedIndex, ctx.speed.pendingAdAction = nil, "buff_" .. kind
            M.CloseSkillTip()
            M.gameShowAd()
        end
        ctx.common.bindPressFeedback(button)
        card:AddChild(button)
        overlay.props.onClick = function() M.CloseSkillTip() end
        card.props.onClick = function() end
        overlay:AddChild(card)
        api.activeSkillTip = overlay
        ctx.view.adBuffDetail = { kind = kind, timer = timer, button = button, countLabel = countLabel, card = card, bounds = bounds }
        ctx.view.root:AddChild(overlay)
        M.RefreshAdBuffDetail()
    end

    function M.RefreshAdBuffDetail()
        local detail = ctx.view.adBuffDetail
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
            local y = below + height <= ctx.height - margin and below or math.max(margin, detail.bounds.y - height - 12)
            detail.card:SetStyle({height = height, top = y})
        end
    end
end
