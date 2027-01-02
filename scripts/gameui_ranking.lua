-- 排行榜、榜单行和我的排名。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Theme = require("urhox-libs/UI/Core/Theme")
local fit = require("ui_mobile_type").fit
local GD = require("gamedata")
local RankCounters = require("rank_counters")
local A = GD.cfg.assets
local GEO = require("gameui_layout")
local Board = require("hero_rank_ui")
local Skin = require("hero_scroll_skin")

return function(M, ctx)
    local api = {}
    ctx.ranking = api

    local rankMode = "main"
    local rankMetric = "layer"

    -- ============================================================================
    -- 榜单页
    -- ============================================================================
    local function trialRankLocked()
        local need = assert(GD.cfg.modes.trial.unlockLayer, "trial 模式缺少 unlockLayer")
        return (GD.main.bestLayer or 0) < need, need
    end

    function api.buildRankPage()
        local page = ctx.common.makePageFrame()
        page.id = "rank_page"
        page:SetStyle{backgroundImage=false}
        Skin.art(page,"qc_bg_02",(GEO.W-2)/3,GEO.PAGE_H/3,(GEO.W-2)/1.5,GEO.PAGE_H/1.5)
        -- 整体下移 30px：scroll 为 flexGrow，下方榜单区随之等高缩小 30px
        local tabRow = UI.Row { height = 52, gap = 10, alignItems = "center", marginTop = 30 }
        ctx.view.rankTabs = {}
        for _, md in ipairs({ { "main", GD.TXT("mode_main") }, { "trial", GD.TXT("mode_trial") } }) do
            local btn = UI.Panel { id = "rank_mode_" .. md[1], width = 176, height = 60,
                justifyContent = "center", alignItems = "center" }
            local lbl = UI.Label { text = md[2], fontSize = 22, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
            btn:AddChild(lbl)
            btn.props.onClick = function()
                local locked, need = trialRankLocked()
                if md[1] == "trial" and locked then
                    M.ShowWarning("主线达到 "..require("hero_campaign").label(need).." 后即可挑战极限试炼。", nil, nil, true)
                    return
                end
                rankMode = md[1]; M.RefreshRank()
            end
            ctx.common.bindPressFeedback(btn)
            ctx.view.rankTabs[md[1]] = { btn = btn, lbl = lbl }
            tabRow:AddChild(btn)
        end
        tabRow:AddChild(UI.Spacer(1))
        ctx.view.rankSummary = UI.Label { text = GD.TXT("rank_loading"), fontSize = 25, fontColor = Board.ink }
        tabRow:AddChild(ctx.view.rankSummary)
        page:AddChild(tabRow)

        local metricRow = UI.Row { id = "rank_metric_row", height = 52, gap = 10, alignItems = "center" }
        ctx.view.rankMetricRow, ctx.view.rankMetricTabs = metricRow, {}
        for _, metric in ipairs({ { "layer", "关卡榜" }, { "deaths", "死亡榜" }, { "kills", "杀怪榜" } }) do
            local id, title = metric[1], metric[2]
            local button = UI.Panel { id = "rank_metric_" .. id, width = 150, height = 48,
                justifyContent = "center", alignItems = "center" }
            local label = UI.Label { text = title, fontSize = 25, fontColor = ctx.common.colors.ink, fontWeight = "bold" }
            button:AddChild(label)
            button.props.onClick = function() rankMetric = id; M.RefreshRank() end
            ctx.common.bindPressFeedback(button)
            ctx.view.rankMetricTabs[id] = { btn = button, lbl = label }
            metricRow:AddChild(button)
        end
        page:AddChild(metricRow)

        -- 关卡榜为 12/40/24/24，死亡、杀怪榜为 12/60/28，姓名列扩大 50%。
        local HDR_COL = Board.ink
        local hdr = UI.Row { height = 44, alignItems = "center", paddingHorizontal = Board.padding,
            backgroundColor = Board.header, borderRadius = 8 }
        hdr:AddChild(UI.Label { text = GD.TXT("rank_col_rank"),  width = "12%", textAlign = "center", fontSize = 25, fontColor = HDR_COL })
        ctx.view.rankHeaderName = UI.Label { text = GD.TXT("rank_col_name"), width = "40%", textAlign = "center", fontSize = 25, fontColor = HDR_COL }
        hdr:AddChild(ctx.view.rankHeaderName)
        ctx.view.rankHeaderValue = UI.Label { text = GD.TXT("rank_col_prog"), width = "24%", textAlign = "center", fontSize = 25, fontColor = HDR_COL }
        ctx.view.rankHeaderPower = UI.Label { text = GD.TXT("rank_col_attrs"), width = "24%", textAlign = "center", fontSize = 25, fontColor = HDR_COL }
        hdr:AddChild(ctx.view.rankHeaderValue); hdr:AddChild(ctx.view.rankHeaderPower)
        page:AddChild(hdr)

        local scroll = UI.ScrollView { flexGrow = 1, flexBasis = 0, scrollY = true, showScrollbar = false }
        ctx.common.enableMousePanScroll(scroll)
        ctx.common.enableScrollInertia(scroll)
        ctx.view.rankList = UI.Column { gap = 8 }
        scroll:AddChild(ctx.view.rankList)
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

    -- 榜单行渲染（rows: {name, avatar, layer, power, self}；myRank/myLayer/myPower 摘要行）
    local function renderRankRows(rows, myRank, myLayer, myPower, metric, localOnly, destination)
        local counterRule = destination or metric and RankCounters.metrics[metric]
        if destination then
            -- 秘境有独立的三列表头和本人固定栏，共用头像、奖牌、字宽适配和行配色。
        elseif counterRule then
            local rankText = localOnly and "离线" or (myRank and tostring(myRank) or "未上榜")
            ctx.view.rankSummary:SetText("我的排名：" .. rankText .. "  " .. counterRule.label .. "：" .. GD.fmtNum(myLayer or 0))
        elseif rankMode=="main" then
            ctx.view.rankSummary:SetText(("我的排名 %s  最高 %s  战力 %s"):format(myRank or 0,
                require("hero_campaign").label(myLayer),GD.fmtNum(myPower or 0)))
        else
            ctx.view.rankSummary:SetText(GD.TXT("my_rank_fmt", myRank or 0, myLayer or 0, GD.fmtNum(myPower or 0)))
        end
        if not destination then
            local summary = ctx.view.rankSummary
            -- 两个模式按钮和三处间隔之外，剩余宽度留给动态排名、关卡与战力。
            summary:SetStyle{fontSize=fit(summary.props.text,25,GEO.PAGE_CONTENT_W-2*176-3*10,Theme.FontFace())}
        end
        local list=destination or ctx.view.rankList
        list:ClearChildren()
        for i, r in ipairs(rows) do
            local bg = Board.rowColor(i,r.self)
            local txtCol = r.self and ctx.common.colors.white or Board.ink
            -- 计数榜不占用空战力列，把空间留给姓名与次数。
            local row = UI.Row { height = 68, alignItems = "center", backgroundColor = bg, borderRadius = 10, paddingHorizontal = Board.padding }
            local rankImages = { "image/ui_common_diyi.png", "image/ui_common_dier.png", "image/ui_common_disan.png" }
            if not localOnly and rankImages[i] then
                local rankCell = UI.Row { width = "12%", alignItems = "center", justifyContent = "center" }
                rankCell:AddChild(ctx.common.icon(rankImages[i], 56, 56))
                row:AddChild(rankCell)
            else
                row:AddChild(UI.Label { text = destination and localOnly and "—" or tostring(i), width = "12%", textAlign = "center", fontSize = 24, fontColor = txtCol, fontWeight = "bold" })
            end
            local nameRatio = counterRule and 0.6 or 0.4
            local nameBox = UI.Row { width = counterRule and "60%" or "40%", gap = 8, alignItems = "center", justifyContent = "center" }
            local avatar = r.avatar
            if not avatar or avatar == "" then avatar = A.rank_self_avatar end
            nameBox:AddChild(ctx.common.icon(avatar, 40, 40, avatar == A.rank_self_avatar and "contain" or "cover"))
            local name = r.name or GD.TXT("player_fallback", tostring(r.userId or ""))
            -- 按真实字宽缩小，显式限制 Label 宽度，避免自动宽度触发换行。
            local maxNameWidth = math.floor(((destination and Board.listWidth or GEO.PAGE_CONTENT_W) - 2*Board.padding) * nameRatio - 40 - 8 - 4)
            local fontSize, fontFace = 25, Theme.FontFace(nil, "bold")
            local function measureName(text)
                return UI.MeasureTextWidth(text, Theme.FontSize(fontSize), fontFace)
            end
            local nameWidth = measureName(name)
            while nameWidth > maxNameWidth and fontSize > 21 do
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
            local progress=counterRule and GD.fmtNum(r.value or 0)
                or rankMode=="main" and require("hero_campaign").label(r.layer) or GD.TXT("layer_fmt", r.layer or 0)
            row:AddChild(UI.Label { text = progress, width = counterRule and "28%" or "24%", textAlign = "center", fontSize = 24, fontColor = txtCol })
            if not counterRule then
                local power=GD.TXT("rank_power_fmt", GD.fmtNum(r.power or 0))
                local size=fit(power,24,(GEO.PAGE_CONTENT_W-2*Board.padding)*.24,fontFace)
                row:AddChild(UI.Label { text = power, width = "24%", textAlign = "center", fontSize = size, fontColor = txtCol, fontWeight = "bold" })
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
        local trialLocked = trialRankLocked()
        if trialLocked and rankMode == "trial" then rankMode = "main" end
        for id, t in pairs(ctx.view.rankTabs or {}) do
            local sel = id == rankMode
            local locked = id == "trial" and trialLocked
            Skin.paint(t.btn,not sel,locked,t.lbl)
        end
        ctx.view.rankMetricRow:SetVisible(rankMode == "main")
        for id, tab in pairs(ctx.view.rankMetricTabs or {}) do
            Skin.paint(tab.btn,id~=rankMetric,false,tab.lbl)
        end
        local mode = rankMode
        local metric = mode == "main" and rankMetric or "layer"
        local counterRule = RankCounters.metrics[metric]
        ctx.view.rankHeaderName:SetStyle({ width = counterRule and "60%" or "40%" })
        ctx.view.rankHeaderValue:SetStyle({ width = counterRule and "28%" or "24%" })
        ctx.view.rankHeaderPower:SetVisible(not counterRule)
        ctx.view.rankHeaderValue:SetText(counterRule and counterRule.label or mode=="main" and "最高关卡" or GD.TXT("rank_col_prog"))
        ctx.view.rankHeaderPower:SetText(counterRule and "" or GD.TXT("rank_col_attrs"))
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
end
