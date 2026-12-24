-- 技能、宝石、增益与灵宠详情浮层。由 gameui 统一装配。
local UI = require("urhox-libs/UI")
local Theme = require("urhox-libs/UI/Core/Theme")
local GD = require("gamedata")

return function(M, ctx)
    local api = {}
    ctx.skill_tips = api

    -- ============================================================================
    -- 技能详情悬浮卡（点击技能槽/背包格弹出，点击任意处关闭）
    -- ============================================================================
    api.activeSkillTip = nil

    local SKILL_ROLE_COLORS = {
        damage = { 255, 174, 150, 255 }, passive = { 173, 197, 255, 255 },
        heal = { 144, 225, 176, 255 }, shield = { 132, 215, 238, 255 },
        reactive = { 220, 175, 255, 255 },
    }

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

    function api.gemEffectText(gem, skill)
        local text=GD.gemEffectText(gem, skill)
        if M.rt and GD.session.mode=='main' and GD.Equipment.enabled then
            text=text..'；镶嵌在适用的上阵技能时，按品质与境界提供技能模块常驻属性。'
        end
        return text
    end

    function api.qualityDetailIcon(image, quality, size, imageSize)
        local frame = UI.Panel { width = size, height = size, flexShrink = 0,
            backgroundImage = quality.frame, backgroundFit = "fill", pointerEvents = "none",
            justifyContent = "center", alignItems = "center" }
        frame:AddChild(ctx.common.icon(image, imageSize, imageSize))
        return frame
    end

    function M.SkillGemSockets(run, slot, skill)
        local sockets=(run.gemSlots or {})[tostring(slot)] or {}
        local count=GD.gemSocketCount(run,slot)
        local settings=GD.cfg.gems.settings
        local unlockLayers={0,settings.secondSocketLayer,settings.thirdSocketLayer,settings.fourthSocketLayer}
        local row=UI.Row{id='skill_gem_sockets',height=96,gap=12,alignItems='center',flexShrink=0}
        row:AddChild(UI.Label{text='宝石孔',fontSize=22,fontColor=ctx.common.colors.white,flexShrink=0})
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
        return {root=ctx.view.root,sw=ctx.width,sh=ctx.height,modalTop=M.EquipmentModalTop,renderSlices=M.RenderPageSlices,
            setupScroll=function(scroll) ctx.common.enableMousePanScroll(scroll);ctx.common.enableScrollInertia(scroll) end}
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
        local bounds=ctx.view.equipSlots[slot]:GetAbsoluteLayout()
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
        if not baseSkill or not ctx.view.root then return end
        local run = GD.session.run
        local sourceSkill=(M.rt and ctx.battle and ctx.battle.data and ctx.battle.data.skillsById[sid]) or baseSkill
        local sk = M.Evolution.Effective(run, sourceSkill)
        sk = GD.SkillTree.ApplyMechanics(sk, GD.SkillTree.Snapshot(run.skillTree))
        local evolutionLevel = M.Evolution.Unlocked(run) and M.Evolution.Progress(run.skillEvolution, baseSkill).level or 1
        local treeSlots=run.treeEquipSlots --[[@as table<string, boolean>|nil]]
        local isTreeSkill=fromTree or (slotIndex and treeSlots and treeSlots[tostring(slotIndex)])
        local level=isTreeSkill and GD.SkillTree.Level(GD.main.skillTree,sid) or evolutionLevel
        ---@type any
        local q = GD.qById[sk.quality]
        if not q then return end
        local CARD_W = math.min(1000, ctx.width - 24)
        -- 20内边距+3边框各占两侧；再给滚动条留12宽度，避免长句压到滚动条。
        local CONTENT_W = CARD_W - 46 - 12
        local description = M.SkillDetailText.Description(GD,sk,ctx.battle and ctx.battle:skillDescriptionContext(sk),M.rt~=nil)
        if M.rt and run.mode=='main' and GD.Equipment.enabled then
            description=description..'；上阵技能与适用的已镶嵌技能宝石，按品质与境界提供常驻生命、攻击、防御、命中、闪避和吸血点数。'
            if sk.familyId==4 then
                description=description..'；再次释放玄冰盾时，保留现有盾量与新盾量中的较高值并刷新持续时间。'
            end
        end
        if ctx.battle and ctx.battle.run == run and ctx.battle.skillTreeSnapshot
            and GD.SkillTree.Level(run.skillTree or {levels={}}, sid) > GD.SkillTree.Level(ctx.battle.skillTreeSnapshot, sid) then
            description = "技能树本次升级将在下一波生效。；" .. description
        end
        if ctx.battle and ctx.battle.run == run and evolutionLevel > M.Evolution.Progress(ctx.battle.evolutionSnapshot, baseSkill).level then
            description = "本次进化将在下一波生效。；" .. description
        end
        local descBox, lineCount = api.buildSkillDescFlow(description, CONTENT_W)
        local adviceBox, adviceLines = api.buildSkillDescFlow(GD.skillGemAdvice(sk), CONTENT_W)
        local triggerBox, triggerLines = api.buildSkillDescFlow("触发方式：" .. M.SkillDetailText.Trigger(GD,sk,M.rt~=nil), CONTENT_W)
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
        local CARD_H = math.min(contentHeight + 46, ctx.height - 24)
        local halfIcon, margin, gap = (iconHeight or 0) / 2, 12, 12
        local x = math.max(margin, math.min(cx - CARD_W / 2, ctx.width - CARD_W - margin))
        local above = cy - halfIcon - gap - CARD_H
        local below = cy + halfIcon + gap
        local y
        if above >= margin then y = above
        elseif below + CARD_H <= ctx.height - margin then y = below
        else y = math.max(margin, math.min(above, ctx.height - CARD_H - margin)) end
        local frame = UI.Panel { position = "absolute", left = x, top = y, width = CARD_W, height = CARD_H,
            backgroundColor = ctx.common.rgba(ctx.common.colors.navy, 248), borderRadius = 16, borderWidth = 3, borderColor = q.rgba,
            padding = 20 }
        local scroll = UI.ScrollView { width = CARD_W - 46, height = CARD_H - 46, padding = 0, borderWidth = 0,
            scrollY = true, showScrollbar = contentHeight > CARD_H - 46, flexShrink = 0 }
        local card = UI.Panel { width = CONTENT_W, height = contentHeight, padding = 0, borderWidth = 0, gap = 10, flexShrink = 0 }
        local headRow = UI.Row { gap = 12, alignItems = "center", height = 64, flexShrink = 0 }
        headRow:AddChild(api.qualityDetailIcon(sk.icon, q, 64, 54))
        headRow:AddChild(UI.Label { text = sk.name --[[@as string]], fontSize = 28, fontColor = q.rgba, fontWeight = "bold" })
        local typeColor = SKILL_ROLE_COLORS[GD.skillGemRole(sk)] or ctx.common.colors.white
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
        elseif socketHint then card:AddChild(UI.Label{text=socketHint,fontSize=20,fontColor=ctx.common.colors.white,height=32}) end
        -- 全屏透明拦截层：点击卡片外任意处关闭（OnClick 冒泡：卡片空 onClick 阻止点穿）
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height, zIndex = 300 }
        overlay.props.onClick = function() M.CloseSkillTip() end
        card.props.onClick = function() end
        frame.props.onClick = function() end
        scroll:AddChild(card); frame:AddChild(scroll); overlay:AddChild(frame)
        api.activeSkillTip = overlay
        ctx.view.root:AddChild(overlay)
    end

    function M.ShowGemTip(id, cx, cy, iconHeight, entry)
        M.CloseSkillTip()
        local gem = GD.gemsById[id]
        if not gem or not ctx.view.root then return end
        ---@type any
        local quality = GD.qById[gem.quality]
        if not quality then return end
        local width = math.min(1000, ctx.width - 24)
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
                fontWeight = "bold", fontColor = color or ctx.common.colors.white, whiteSpace = "nowrap", flexShrink = 0 }, 32)
            space(4)
        end
        local function flow(text, color, size, availableWidth)
            local body, lines = api.buildSkillDescFlow(text, availableWidth or contentWidth, {
                fontColor = color, fontSize = size or 20, breakOnSemicolon = false, segmentPadding = 2,
            })
            return body, lines * math.ceil(Theme.FontSize(size or 20) * 1.4)
        end
        local function paragraph(text, color, size)
            local body, height = flow(text, color, size)
            add(body, height)
        end
        local head = UI.Row { height = 64, gap = 12, alignItems = "center", flexShrink = 0 }
        head:AddChild(api.qualityDetailIcon(gem.icon, quality, 64, 54))
        head:AddChild(UI.Label { text = gem.name, fontSize = 28, fontColor = quality.rgba })
        if entry then
            head:AddChild(UI.Label { text = "Lv." .. (entry.level or 1), fontSize = 20, fontColor = quality.rgba })
            head:AddChild(M.MakeBagLockButton("gem", entry))
        end
        add(head, 64); space(8)
        paragraph("镶入技能槽后，仅按槽内技能类型对应的规则生效。", { 178, 196, 209, 255 }, 18)
        for _, section in ipairs(GD.gemEffectSections(gem)) do
            divider()
            local color = SKILL_ROLE_COLORS[section.role] or ctx.common.colors.white
            paragraph("镶入" .. section.label .. "时：" .. section.text, color)
        end
        divider()
        heading("适用技能 · 按类型分类")
        for _, group in ipairs(GD.gemCompatibleSkillGroups(gem)) do
            local color = SKILL_ROLE_COLORS[group.role] or ctx.common.colors.white
            paragraph(group.label .. "：" .. table.concat(group.names, "、"), color, 19)
            space(6)
        end
        local height = math.min(contentHeight + 46, ctx.height - 24)
        local x = math.max(12, math.min(cx - width / 2, ctx.width - width - 12))
        local y = math.max(12, math.min(cy - (iconHeight or 0) / 2 - height - 12, ctx.height - height - 12))
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height, zIndex = 300 }
        local frame = UI.Panel { id = "gem_detail_frame", position = "absolute", left = x, top = y, width = width, height = height,
            backgroundColor = ctx.common.rgba(ctx.common.colors.navy, 248), borderRadius = 16, borderWidth = 3, borderColor = quality.rgba,
            padding = 20 }
        local scroll = UI.ScrollView { width = width - 46, height = height - 46, padding = 0, borderWidth = 0,
            scrollY = true, showScrollbar = contentHeight > height - 46, flexShrink = 0 }
        card:SetStyle({ height = contentHeight })
        overlay.props.onClick = function() M.CloseSkillTip() end
        card.props.onClick = function() end
        frame.props.onClick = function() end
        scroll:AddChild(card); frame:AddChild(scroll); overlay:AddChild(frame)
        api.activeSkillTip = overlay; ctx.view.root:AddChild(overlay)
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
        ctx.common.bindPressFeedback(button)
        return button
    end

    function M.ShowEmptyGemSlotTip(slotIndex, cx, cy)
        M.CloseSkillTip()
        local run = GD.session.run
        if not run or not ctx.view.root then return end
        local width, height = math.min(820, ctx.width - 24), 172
        local x = math.max(12, math.min(cx - width / 2, ctx.width - width - 12))
        local y = math.max(12, math.min(cy - height - 30, ctx.height - height - 12))
        local overlay = UI.Panel { position = "absolute", left = 0, top = 0, width = ctx.width, height = ctx.height, zIndex = 300 }
        local card = UI.Panel { position = "absolute", left = x, top = y, width = width, height = height,
            backgroundColor = ctx.common.rgba(ctx.common.colors.navy, 248), borderRadius = 16, padding = 16, gap = 8 }
        card:AddChild(UI.Label{text='上阵技能后可镶嵌',fontSize=20,fontColor=ctx.common.colors.white,height=28})
        if M.EquipmentUI then card:AddChild(M.SkillGemSockets(run,slotIndex)) end
        overlay.props.onClick = function() M.CloseSkillTip() end
        card.props.onClick = function() end
        overlay:AddChild(card); api.activeSkillTip = overlay; ctx.view.root:AddChild(overlay)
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
            backgroundImage = "image/ui_btn_xuanzhong.png", backgroundFit = "fill",
            justifyContent = "center", alignItems = "center" }
        local countLabel = UI.Label { id = "ad_buff_detail_watch_count", text = "", fontSize = 21, whiteSpace = "nowrap",
            fontColor = ctx.common.colors.ink, fontWeight = "bold", pointerEvents = "none" }
        button:AddChild(require("hero_entry_icons").videoIcon(28))
        button:AddChild(countLabel)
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

    function M.ShowPetTip(id, effect, level, cx, cy, iconHeight)
        M.CloseSkillTip()
        local def = M.Pets.byId[id]
        if not def or not ctx.view.root or not effect then return end
        local width = math.min(1000, ctx.width - 24)
        local contentWidth = width - 70
        local effectText = M.PetUI.Description(id, level, effect):gsub('\n', '')
        local fontSize = 22
        while fontSize > 1 and UI.MeasureTextWidth(effectText, Theme.FontSize(fontSize), Theme.FontFace(nil, 'bold')) + 64 > contentWidth do
            fontSize = fontSize - 1
        end
        local description, lines = api.buildSkillDescFlow(effectText, contentWidth, {fontSize=fontSize})
        local activeText = M.PetUI.ActiveDescription(id, level)
        local activeDescription, activeLines
        if activeText ~= '' then
            activeDescription, activeLines = api.buildSkillDescFlow(activeText, contentWidth, {fontSize=22})
        end
        local warning, warningLines = api.buildSkillDescFlow('本层战斗中更换宠物，效果将在本层结束后生效。',
            contentWidth, {fontColor={255,196,86,255}})
        local lineHeight = math.ceil(Theme.FontSize(fontSize) * 1.4)
        local warningLineHeight = math.ceil(Theme.FontSize(22) * 1.4)
        local height = 46 + 64 + 30 + lines * lineHeight + (activeLines or 0) * warningLineHeight + 1 + warningLines * warningLineHeight + 12
        local x = math.max(12, math.min(cx - width / 2, ctx.width - width - 12))
        local below = cy + iconHeight / 2 + 12
        local y = below + height <= ctx.height - 12 and below or math.max(12, cy - iconHeight / 2 - height - 12)
        local overlay = UI.Panel {position='absolute',left=0,top=0,width=ctx.width,height=ctx.height,zIndex=300}
        overlay.props.onClick = function() M.CloseSkillTip() end
        local frame = UI.Panel {position='absolute',left=x,top=y,width=width,height=height,
            backgroundColor=ctx.common.rgba(ctx.common.colors.navy,248),borderRadius=16,borderWidth=3,borderColor={255,196,86,255},padding=20,gap=10}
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
        api.activeSkillTip=overlay
        ctx.view.root:AddChild(overlay)
    end
end
