-- 神通与悟道。内容使用 1080 设计坐标，共用全屏组件使用 720 显示坐标。
local UI=require("urhox-libs/UI")
local page=require("hero_fullscreen")
local GD=require("gamedata")
local S=require("hero_skill")
local C=S.cfg
local Rune=require("hero_rune")
local dot=require("hero_auto_fx").diamond
local M={}
local ink,white,muted,red=0x502a14,0xfff3d1,0x947d66,0xa43f1a
local palette={0xffcb7b,0x91d3cf,0xb5cfe2,0xffb580,0xafdfdc,0xfad384,0x91cbe4,
    0xcab6e4,0xffcf82,0xfdc584,0xa4d9cc,0xefb2ac,0xa8d19c,0xf6be72,0xa5b6e7}
local function color(c) return {c>>16,(c>>8)&255,c&255,255} end
local function put(p,node,x,y,w,h)
    node:SetStyle{position="absolute",left=x-w/2,top=y-h/2,width=w,height=h}
    p:AddChild(node)
    return node
end
local function box(p,x,y,w,h,bg,r,edge,click,id)
    return put(p,UI.Panel{id=id,backgroundColor=bg and color(bg),borderRadius=r or 0,
        borderWidth=edge and 3 or 0,borderColor=edge and color(edge),onClick=click,
        pointerEvents=not click and "none" or nil},x,y,w,h)
end
local function word(p,text,x,y,w,h,n,c,align)
    return put(p,UI.Label{text=text,fontColor=color(c or ink),fontSize=n,fontWeight="bold",
        textAlign=align or "center",verticalAlign="middle",whiteSpace="nowrap",lineHeight=1.1,
        pointerEvents="none"},x,y,w,h)
end
local function icon(p,i,x,y,size)
    if i==45 then return put(p,require("ui_atlas_images").checkmark(),x,y,size,size) end
    local v=box(p,x,y,size,size)
    v:SetStyle{overflow="hidden"}
    local frame=UI.Panel{position="absolute",top=-((i-1)//8)*size,left=-((i-1)%8)*size,
        width=size*8,height=size*8,backgroundFit="fill",pointerEvents="none",
        backgroundImage="image/ui_atlases/hero_skills.png"}
    v:AddChild(frame)
    return v
end
local skillRadius=17
local function tile(p,i,x,y,size,locked,selected)
    if selected then box(p,x,y,size+16,size+16,0xffb01d,24,0xa44917) end
    box(p,x,y,size,size,0xffefcf,skillRadius,locked and muted or ink)
    box(p,x,y,size-13,size-13,locked and 0xc9c1b7 or palette[(i-1)%15+1],12)
    local image=icon(p,i,x,y,size-20)
    if locked then
        image:SetStyle{opacity=.42}
        box(p,x,y+size/2-19,size-4,37,0x695f54,8)
        icon(p,35,x-35,y+size/2-19,32)
        word(p,locked.."级",x+15,y+size/2-19,79,37,19,white)
    end
    if selected then icon(p,45,x+size/2-5,y-size/2+7,49) end
end
local function buttonColors(selected,enabled)
    if selected then return 0xbd4926,0x813f1e,white end
    if enabled then return 0xf6deb2,0x813f1e,0x875531 end
    return 0xb1a498,muted,white
end
local function button(p,x,y,w,title,click,id)
    local bg,edge,fg=buttonColors(false,click)
    local b=box(p,x,y,w,74,bg,22,edge,click,id)
    b.caption=word(b,title,w/2,36,w-10,66,23,fg)
    return b
end
local function paper(p,x,y,w,h)
    return put(p,UI.Panel{backgroundFit="sliced",backgroundImage="image/fengshen_ui/panel_sliced.png",
        backgroundSlice={90,112,90,112},onClick=function()end},x,y,w,h)
end
local function scrollFrame(p,x,y,w,h)
    box(p,x,y,w,h,0xfff3de,8,0xdeb98f):SetStyle{borderWidth=1.5}
end
local function scrollArea(p,id,x,y,w,h,access)
    scrollFrame(p,x,y,w+22,h+18)
    local list=put(p,UI.ScrollView{id=id,scrollY=true,showScrollbar=false},x,y,w,h)
    if access and access.setupScroll then access.setupScroll(list) end
    return list
end
local function line(p,w,h)
    local row=UI.Panel{width=w,height=h,flexShrink=0}
    local hasPrevious=#p:GetChildren()>0
    p:AddChild(row)
    if hasPrevious then box(row,w/2,1,w-24,2,0xe5c9a8) end
    return row
end
local function closeModal(ctx)
    if ctx.modal then ctx.modal:Destroy();ctx.modal=nil end
end
local function popup(ctx,title,h,back,attributes)
    closeModal(ctx)
    -- 最后挂载遮罩。指定 zIndex 会使 UI 库对同层底板与内容做不稳定排序。
    local function dismiss()
        if ctx.entry and ctx.finish then ctx.finish() end
        if ctx.playing then return end
        closeModal(ctx)
        if back then back() end
    end
    local bottom=ctx.root.skillBottom or 1760
    local center=(bottom+(ctx.root.skillTop or 0))/2+4
    ctx.modal=put(ctx.root,UI.Panel{id="shentong_modal",
        backgroundColor={30,15,6,152},onClick=dismiss},540,bottom/2,1080,bottom)
    ctx.modal.cardCenter=center
    if attributes then
        local card=require("hero_dialog").card(ctx.modal,360,center/1.5,606,h/1.5,ctx.access or {})
        require("hero_realm_skin").heading(card,title,"shentong_close",dismiss,ctx.bindPressFeedback)
        return card
    end
    local card=paper(ctx.modal,540,center,940,h)
    card.heading=require("hero_realm_skin").titlePlate(card,title,470/1.5,80/1.5,
        math.max(266,math.min(440,70+32*utf8.len(title))),34,51)
    require("hero_realm_skin").closeButton(card,"shentong_close",dismiss,ctx.bindPressFeedback)
    return card
end
local function paragraph(p,text,x,y,w,h)
    return put(p,UI.Label{text=text,fontSize=22,fontColor=color(ink),lineHeight=1.35,
        whiteSpace="normal",maxLines=5,verticalAlign="middle",pointerEvents="none"},x,y,w,h)
end
local function commit(ctx,request)
    local seq=tonumber(GD.main.heroResources.sequence.skills or 0)+1
    local ok,result=GD.ChangeHeroResources("skills",seq,request)
    if not ok then ctx.tip(result);return end
    ctx.refresh()
    M.show(ctx.root,ctx,ctx.peak)
    ctx.tip(request.action=="points" and (next(request.points) and "悟道加点已保存" or "悟道点已重置")
        or "神通装配已更新")
end
local function runeHint(v)
    return "再完成 "..v.runeTasksRemaining.." 条主线任务即可解锁符文"
end
local function details(ctx,s)
    local v=ctx.view
    if Rune.unread(GD.main.heroResources,s) then
        local nextCtx=ctx.seen("readActive",s.id)
        if nextCtx then return details(nextCtx,s) end
    end
    if v.runeOpen and v.level>=s.level then return require("hero_rune_ui").details(ctx,s) end
    local card=popup(ctx,C.groups[s.slot].name.."神通",820)
    tile(card,s.icon,153,215,150)
    word(card,s.name,560,178,588,60,32,red,"left")
    local cost=s.fee>0 and "消耗 "..s.fee.." 点灵韵" or s.restore>0 and "恢复 "..s.restore.." 点灵韵" or ""
    word(card,"冷却 "..(s.cd//1000).." 秒　"..cost,568,247,604,56,22,ink,"left")
    local text=require("hero_skill_text")
    text.draw(word,card,text.layout(s.desc,796,21,true),72,367,796,21)
    box(card,470,534,796,144,0xf3e2cc,20)
    word(card,"神通符文",470,500,750,55,23)
    word(card,v.runeOpen and "可选符文 "..#s.variants.." 枚" or runeHint(v),470,561,750,54,21,muted)
    local equipped=v.active[tostring(s.slot)]==s.id
    local locked=v.level<s.level
    button(card,470,703,340,locked and s.level.."级解锁" or equipped and "已装配" or "装配",
        not (locked or equipped) and function()commit(ctx,{action="active",slot=s.slot,id=s.id})end or nil,"skill_equip")
end
local function slotHint(st,need,gate)
    if need then
        local _,_,open,left=S.artifact(st)
        if not open then return "主线还差"..left.."条" end
        return "神器需"..need.."级"
    end
    return gate.."级解锁"
end
-- hero_skills.png 每帧 144px。按轮廓中心和半径贴合圆框，给斜向尖角留出描边。
local passiveBounds={
    [16]={66.5,70.5,77.8}, [17]={72,65,65}, [18]={67,63,71.5},
    [19]={74,68,71}, [20]={72,62,65.5}, [21]={72.5,69,65},
    [22]={72.5,71,61}, [23]={72,70,65}, [24]={69,71,73.5},
}
local function passiveIcon(host,x,y,size,s,locked,selected,remind)
    if selected then
        box(host,x,y,size+15,size+15,0xffb431,(size+15)/2,0xa33914)
    end
    box(host,x,y,size,size,locked and 0xd6c1a4 or 0x99cfc1,size/2)
    if locked then icon(host,35,x,y,size*.6)
    elseif s then
        local bounds=passiveBounds[s.icon]
        if bounds then
            local scale=(size/2-1.5)/bounds[3]
            icon(host,s.icon,x+(72-bounds[1])*scale,y+(72-bounds[2])*scale,144*scale)
        else
            icon(host,s.icon,x,y,size*.87)
        end
    else require("hero_dialog").symbol(host,"slotPlus",x/1.5,y/1.5,math.min(38,size*.34)) end
    -- 描边压住图案尖端，青底与描边共用同一圆周。
    box(host,x,y,size,size,nil,size/2,0x775439)
    if remind then
        -- 取圆周右上 45°，从神通布局坐标换到 diamond 使用的 720 宽坐标。
        local offset=size/2/math.sqrt(2)
        dot(host,(x+offset)/1.5,(y-offset)/1.5)
    end
end
local function picker(ctx,slot,resume)
    local v,st=ctx.view,GD.main.heroResources
    local draft,visited,powers={},{},{}
    local editing=false
    local function artifact()
        require("hero_duobao_ui").open(ctx.access,function(changed)
            if not changed then return end
            ctx.refresh()
            local fresh=M.show(ctx.root,ctx,ctx.peak)
            if editing then
                picker(fresh,slot,{draft=draft,visited=visited,powers=powers})
            elseif S.slot(GD.main.heroResources,slot) then picker(fresh,slot) end
        end,true)
    end
    local function available(i)
        local open,_,need,gate=S.slot(st,i)
        if open then return true end
        if need then artifact() else ctx.tip(i==4 and "角色达到"..gate.."级解锁第四被动位" or gate.."级解锁") end
        return false
    end
    if not available(slot) then return end
    editing=true
    for key,id in pairs(v.passive) do draft[key]=id end
    for key,id in pairs(st.skills and st.skills.powerSlots or {}) do powers[key]=tonumber(id) end
    local panel=require("hero_gear_battle").panel()
    if resume then
        draft,visited,powers=resume.draft,resume.visited,resume.powers
        local preview=require("hero_resource_save").read(GD.main)
        preview.skills=preview.skills or {}
        preview.skills.powerSlots=powers
        panel=require("hero_gear").panel(preview)
    end
    local powerRows=S.powers(st)
    local seq=tonumber(st.sequence.skills or 0)
    local offset=0
    local text=require("hero_skill_text")
    local function paint()
        local key=tostring(slot)
        local a=popup(ctx,"被动神通",1410)
        local current=S.byId[draft[key]]
        if current then
            local desc,level=S.passiveText(current,st,slot,panel)
            passiveIcon(a,149,233,140,current)
            word(a,current.name..(level>1 and " "..level.."级" or ""),451,159,425,62,28,red,"left")
            if select(2,S.slot(st,slot)) then
                box(a,774,160,141,48,0xf7dfac,12)
                word(a,"已强化",774,160,140,48,19,0x884416)
            end
            box(a,548,197,623,2,0xe4bc91)
            local lines=text.layout(desc,627,21,true)
            text.draw(word,a,lines,238,209+#lines*text.lineHeight(21)/2,627,21)
        else
            passiveIcon(a,149,229,137)
            word(a,"请选择要装配的被动神通",548,232,628,75,24,muted,"left")
        end
        local list=scrollArea(a,"passive_list",470,655,818,582,ctx.access)
        local row
        for i,s in ipairs(C.passive) do
            if (i-1)%4==0 then
                row=UI.Panel{width=816,height=194,flexShrink=0}
                list:AddChild(row)
            end
            local active=draft[key]==s.id
            local taken=false
            for k,id in pairs(draft) do if k~=key and id==s.id then taken=true end end
            local locked=v.level<s.level
            local cell=box(row,102+204*((i-1)%4),97,199,193,nil,0,nil,function()
                if locked then ctx.tip(s.level.."级解锁");return end
                if taken then ctx.tip("已装配在其他槽位");return end
                visited[tostring(s.id)]=1
                if active then draft[key]=nil else draft[key]=s.id end
                offset=0
                paint()
            end,"passive_equip_"..s.id)
            local unread=not visited[tostring(s.id)] and Rune.unread(st,s)
            passiveIcon(cell,99,77,123,s,locked,active,unread)
            if taken then
                box(cell,99,126,94,32,0x396047,12)
                word(cell,"已装配",99,126,94,32,20,0xfff3d1)
            end
            word(cell,locked and s.level.."级解锁" or s.name,99,165,197,48,21,
                active and red or locked and muted or ink)
        end
        for _,power in ipairs(powerRows) do
            local on=powers[power.slot]==power.id
            local entry=line(list,816,125)
            word(entry,"器灵"..power.slot.." · "..power.name.." +"..power.bonus.."级",289,63,534,60,23)
            button(entry,698,62,190,on and "卸下" or "装配",function()
                local preview=require("hero_resource_save").read(GD.main)
                if on then powers[power.slot]=nil else powers[power.slot]=power.id end
                preview.skills=preview.skills or {}
                preview.skills.powerSlots=powers
                panel=require("hero_gear").panel(preview)
                offset=select(2,list:GetScroll())
                paint()
            end,"passive_power_"..power.id)
        end
        if offset>0 then list:SetScrollDirect(0,offset) end
        scrollFrame(a,470,1081,840,222)
        for i=1,4 do
            local open,_,need,gate=S.slot(st,i)
            local s=S.byId[draft[tostring(i)]]
            local cell=box(a,164+(i-1)*204,1081,202,214,nil,0,nil,function()
                if available(i) then slot=i;offset=0;paint() end
            end,"passive_slot_"..i)
            if slot==i then require("hero_rune_fx").pointer(cell,101,-3) end
            passiveIcon(cell,101,92,119,s,not open,slot==i)
            local name=open and (s and s.name or "待装配") or slotHint(st,need,gate)
            word(cell,name,101,182,202,49,19,slot==i and red or open and ink or muted)
        end
        button(a,259,1299,251,"取消",function()closeModal(ctx)end,"passive_cancel")
        local lv,nextRow,open=S.artifact(st)
        if open and nextRow and not select(3,S.slot(st,4)) then
            local upgrade=button(a,470,1299,145,"神器"..lv.."级",artifact,"passive_artifact")
            if ctx.dots.artifact then dot(upgrade,77,5) end
        end
        button(a,681,1299,251,"确认",function()
            commit(ctx,{action="passiveLoadout",slots=draft,powers=powers,read=visited,previous=seq})
        end,"passive_confirm")
    end
    paint()
end
local function tree(ctx)
    local p,v=ctx.root,ctx.view
    local st=GD.main.heroResources
    local dots=ctx.dots
    -- 从常驻底栏向上排，540×960 下五行各占 195 设计单位。
    local runeY=ctx.bottom-260
    local passiveTitleY=runeY-314
    local top=ctx.top+164
    local height=passiveTitleY-47-top
    local rowH=math.max(192,math.floor(height/#C.groups))
    local scroll=scrollArea(p,"shentong_tree",540,top+height/2,982,height,ctx.access)
    for idx,g in ipairs(C.groups) do
        local row=line(scroll,982,rowH)
        local cy=math.ceil(rowH/2)
        icon(row,40+g.quality,105,cy,162)
        word(row,g.name,105,cy,132,60,25,white):SetStyle{textStroke={width=2,color=color(ink)}}
        for j=1,3 do
            local s=C.active[(idx-1)*3+j]
            -- 三列整体右移 20 个显示像素，图标、名称、标记和热区随容器一起移动。
            local x=307+261*(j-1)
            local node=box(row,x,cy,218,192,nil,nil,nil,function()details(ctx,s)end,"shentong_"..s.id)
            local selected=v.active[tostring(idx)]==s.id
            local locked=v.level<s.level
            tile(node,s.icon,109,76,126,locked and s.level,selected)
            -- 佩戴跟随母技能。切换上阵招式时，原招式的符文标识仍保留。
            local worn=v.runeOpen and not locked and Rune.equipped(st,s.id)
            if worn then
                local q=Rune.info(st,worn)
                require("hero_rune_fx").badge(node,109,134,46,q,"shentong_badge_"..s.id)
                icon(node,Rune.cfg.runes[worn].icon,109,134,28)
            end
            word(node,s.name,109,169,210,46,21,locked and muted or selected and red or ink)
            if dots.nodes[s.id] then dot(node,selected and 28 or 103,15) end
        end
    end
    for _,x in ipairs({260,820}) do box(p,x,passiveTitleY,352,3,0xd9aa74) end
    word(p,"被动神通",540,passiveTitleY,205,50,24)
    for i=1,4 do
        local s=S.byId[v.passive[tostring(i)]]
        local unlocked,_,need,gate=S.slot(GD.main.heroResources,i)
        local b=box(p,194+(i-1)*230,passiveTitleY+112,221,178,nil,nil,nil,function()picker(ctx,i)end,"passive_"..i)
        passiveIcon(b,110,67,121,s,not unlocked,nil,dots.slots[i] or i==4 and dots.artifact)
        local caption=unlocked and (s and s.name or "待装配")
            or slotHint(GD.main.heroResources,need,gate)
        word(b,caption,110,151,215,49,19,unlocked and ink or muted)
    end
    page.plate(p,360,runeY/1.5,668,132,"#FFF7EA","#9C805F")
    box(p,635,runeY,2,154,0xd9bb91)
    word(p,"符文总加成",237,runeY-41,287,60,23,0x733512,"left")
    local bonuses=Rune.baseBonuses(GD.main.heroResources)
    if v.runeOpen and #bonuses>0 then
        local labels={[4]="攻击",[5]="防御",[6]="生命"}
        for i,attr in ipairs(bonuses) do
            local value=string.format(attr.scale%100==0 and "%.0f%%" or "%.1f%%",attr.scale/100)
            word(p,labels[attr.type].." "..value,349+(i-2)*182,runeY+23,180,66,#value>6 and 17 or 19,0x331700)
        end
    else
        word(p,v.runeOpen and "暂无加成" or runeHint(v),349,runeY+20,546,68,21,muted)
    end
    for i,name in ipairs({"符文召唤","符文共鸣"}) do
        local b=box(p,739+(i-1)*189,runeY-2,177,180,nil,0,nil,function()
            if not v.runeOpen then ctx.tip(runeHint(v));return end
            local r=require("hero_rune_ui")
            if i==1 then r.summon(ctx) else r.book(ctx) end
        end,"shentong_rune_"..i)
        icon(b,36+i,88,65,125)
        if not v.runeOpen then icon(b,35,129,96,52) end
        word(b,name,88,152,175,48,21)
        if i==1 and dots.summon or i==2 and dots.book then dot(b,96,15) end
    end
end
local function peak(ctx)
    local p,v=ctx.root,ctx.view
    local draft={}
    for k,n in pairs(v.points) do draft[k]=n end
    word(p,"悟道等级　"..v.level,280,ctx.top+226,440,77,26,0x82411b,"left")
    local remain=word(p,"",741,ctx.top+226,548,77,26,0x82411b,"right")
    local actionY=ctx.bottom-274
    local top=ctx.top+278
    local height=actionY-104-top
    -- 保留每行图标和触控间距，初始视口按整行展示。
    local visible=math.min(#C.points,math.max(1,math.floor(height/152)))
    local rowH=math.floor(height/visible)
    local scroll=scrollArea(p,"wudao_rows",540,top+rowH*visible/2,958,rowH*visible,ctx.access)
    local left=v.left
    local cells={}
    local save,refresh
    for i,r in ipairs(C.points) do
        local row=line(scroll,958,rowH)
        local cy=math.ceil(rowH/2)
        local key=tostring(r.id)
        tile(row,24+i,59,cy,116)
        local attr=word(row,"",353,cy,411,86,25,ink,"left")
        local setQuantity=require("hero_detail_ui").quantity(row,769/1.5,cy/1.5,86,44,24)
        local function adjust(delta)
            local n=(draft[key] or 0)+delta
            if n<0 or left<delta or r.limit>0 and n>r.limit then return end
            draft[key]=n
            left=left-delta
            refresh()
        end
        local function round(x,delta)
            local kind=delta==1 and "plus" or "minus"
            local b=box(row,x,cy,88,100,nil,0,nil,function()adjust(delta)end,"wudao_"..i.."_"..kind)
            local face=require("hero_dialog").symbol(b,kind,44/1.5,50/1.5,44)
            if ctx.bindPressFeedback then ctx.bindPressFeedback(b,face) end
            return face
        end
        local minus,plus=round(659,-1),round(879,1)
        cells[i]=function()
            local n=draft[key] or 0
            setQuantity(n..(r.limit>0 and "/"..r.limit or ""))
            attr:SetText(r.name.." +"..S.value(r,n))
            minus:SetStyle{opacity=n>0 and 1 or .4}
            plus:SetStyle{opacity=left>0 and (r.limit==0 or n<r.limit) and 1 or .4}
            return n~=(v.points[key] or 0)
        end
    end
    save=button(p,540,actionY,280,"确认加点",function()
        if ctx.dirty then commit(ctx,{action="points",points=draft}) end
    end,"wudao_confirm")
    refresh=function()
        ctx.dirty=false
        for _,f in ipairs(cells) do if f() then ctx.dirty=true end end
        remain:SetText("剩余悟道点　"..left.."/"..v.total)
        local bg,edge,fg=buttonColors(false,ctx.dirty)
        save:SetStyle{backgroundColor=color(bg),borderColor=color(edge)}
        save.caption:SetStyle{fontColor=color(fg)}
    end
    refresh()
    local reset=box(p,964,actionY-8,130,140,nil,0,nil,function()
        if not ctx.dirty and left==v.total then ctx.tip("尚未分配悟道点");return end
        ctx.confirm("重置悟道","重置后返还全部悟道点，是否继续？","重置",function()commit(ctx,{action="points",points={}})end)
    end,"wudao_reset")
    local foot,_,center=require("hero_home").actionBadge()
    put(reset,foot,65,49,102,105)
    icon(center,40,40,39,74)
    word(reset,"重置",65,124,125,45,20)
end

-- 按实际字宽组行，数字、百分号和句读跟随前一个词。
local function helpText(scroll,text)
    local theme=require("urhox-libs/UI/Core/Theme")
    local face=theme.FontFace(nil,"bold")
    local width=theme.FontSize(22)
    local tokens={}
    for _,cp in utf8.codes(text) do
        local char=utf8.char(cp)
        if #tokens>0 and (("。！、，；？：%"):find(char,1,true)
            or (char:match("%d") and tokens[#tokens]:match("%d$"))) then
            tokens[#tokens]=tokens[#tokens]..char
        else tokens[#tokens+1]=char end
    end
    local function emit(s,last)
        scroll:AddChild(UI.Label{width=782,height=58,flexShrink=0,fontSize=22,fontWeight="bold",
            fontColor=color(ink),verticalAlign="middle",whiteSpace="nowrap",text=s,marginBottom=last and 15 or 0,
            pointerEvents="none"})
    end
    local s=""
    for _,part in ipairs(tokens) do
        if UI.MeasureTextWidth(s..part,width,face)>770 then emit(s,false);s="" end
        s=s..part
    end
    emit(s,true)
end
local function help(ctx)
    local card=popup(ctx,ctx.peak and "悟道说明" or "神通说明",ctx.peak and 990 or 1360)
    local h=ctx.peak and 775 or 1145
    local scroll=scrollArea(card,"shentong_instructions",470,139+h/2,795,h,ctx.access)
    local values={level=C.level,task=C.runeTask,peak=C.peak,initial=C.initial,step=C.step}
    for _,item in ipairs(C.help) do
        if item.page==(ctx.peak and 2 or 1) then
            if item.title~="" then
                scroll:AddChild(UI.Label{width=782,height=73,flexShrink=0,fontSize=25,fontWeight="bold",
                    fontColor=color(red),text=item.title,verticalAlign="middle",pointerEvents="none"})
            end
            local text=item.text:gsub("{(%a+)}",values)
            helpText(scroll,text)
        end
    end
end

function M.show(root,opt,isPeak)
    root:ClearChildren()
    local ctx={root=root,tip=opt.tip,confirm=opt.confirm,refresh=opt.refresh,peak=isPeak,access=opt.access,
        back=opt.back,bindPressFeedback=opt.bindPressFeedback,
        planReady=opt.planReady,view=S.read(GD.main.heroResources)}
    local st=GD.main.heroResources
    ctx.dots=Rune.dots(st,require("hero_gear_battle").day())
    ctx.seen=function(op,id)
        local ok,why=GD.ChangeHeroResources("skills",tonumber(GD.main.heroResources.sequence.skills or 0)+1,{action=op,id=id})
        if ok then ctx.refresh();return M.show(root,ctx,isPeak) end
        ctx.tip(tostring(why))
    end
    ctx.top=root.skillTop or 0
    ctx.bottom=root.skillBottom or 1920
    ctx.extra=ctx.bottom-ctx.top-1920
    page.title(root,"shentong",ctx.top/1.5)
    page.action(root,659,ctx.top/1.5+42,"说明",39)
    if not isPeak then
        page.tab(root,507,ctx.top/1.5+50,"方案",false,false)
        box(root,760.5,ctx.top+75,226,100,nil,nil,nil,function()
            require("hero_skill_plans_ui").open(ctx)
        end,"skill_plan_open")
    end
    box(root,988,ctx.top+76,138,132,nil,nil,nil,function()help(ctx)end,"shentong_help")
    if isPeak then
        page.plate(root,360,(ctx.top+ctx.bottom-40)/3,668,(ctx.bottom-ctx.top-340)/1.5,"#FFF7EA","#9C805F")
        peak(ctx)
    else tree(ctx) end
    local function leave(fn)
        if ctx.dirty then ctx.confirm("离开悟道","放弃尚未确认的加点？","放弃",fn) else fn() end
    end
    root.leaveSkill=leave
    local y=ctx.bottom/1.5-46
    if ctx.back then page.back(root,ctx,"shentong_back",function()leave(ctx.back)end,y) end
    for i,label in ipairs({"神通","悟道"}) do
        local selected=(i==2)==(isPeak==true)
        local locked=i==2 and ctx.view.level<C.peak
        local x=369+(i-1.5)*162
        page.tab(root,x,y,label,selected,locked)
        local b=box(root,x*1.5,y*1.5,231,117,nil,nil,nil,function()
            if selected then return end
            if locked then ctx.tip(C.peak.."级解锁悟道");return end
            leave(function() M.show(root,ctx,i==2) end)
        end,"shentong_tab_"..i)
        if locked then icon(b,35,53,58,40) end
        if i==1 and ctx.dots.tree or i==2 and ctx.dots.peak then dot(b,137,13) end
    end
    return ctx
end

M.parts={passiveIcon=passiveIcon,box=box,word=word,icon=icon,tile=tile,popup=popup,button=button,paragraph=paragraph,
    put=put,scroll=scrollArea,scrollFrame=scrollFrame,row=line,dot=dot,color=color}

-- 只展示已装配神通的名称和效果，不进入养成页，也不修改已读状态。
function M.battleTip(root,slot,s,close)
    local text=require("hero_skill_text")
    local w,pad,size=600,24,23
    local lines=text.layout(s.desc,w-pad*2,size,true)
    local step=text.lineHeight(size)
    local h=86+#lines*step
    local overlay=UI.Panel{id="hero_skill_tip",position="absolute",left=0,top=0,
        width="100%",height="100%",zIndex=300,onClick=close}
    local card,cx,above=require("hero_item_access_ui").tipPanel(root,slot,"hero_skill_tip_panel",w,h,30)
    overlay:AddChild(card)
    local edge=card.props.top+(above and h or 0)
    require("hero_realm_skin").ornament(overlay,cx/1.5,edge/1.5+(above and 4 or -4),24,12,function(path)
        local base,tip=above and 1 or 11,above and 11 or 1
        local points={1,base,12,tip,23,base}
        path(points,0x342011)
        path(points,nil,0xba8a4f,2)
    end)
    word(card,s.name,w/2,38,w-pad*2,46,26,white,"left")
    for i,line in ipairs(lines) do
        local parts={}
        for j,span in ipairs(line) do parts[j]=span.text end
        word(card,table.concat(parts),w/2,65+(i-.5)*step,w-pad*2,step,size,0xffcf61,"left")
    end
    root:AddChild(overlay)
    return overlay
end

function M.battleSlots(slots,cd,side,st,open)
    local v=S.read(st)
    for i,slot in ipairs(slots) do
        slot:ClearChildren()
        local s=S.byId[v.active[tostring(i)]]
        slot:SetVisible(s~=nil)
        for _,key in ipairs({"onPointerDown","onPointerMove","onPointerUp","onPointerCancel","onLongPressStart",
            "finishPickup","iconWidget","slotData","onClick"}) do slot.props[key]=nil end
        if s then
            tile(slot,s.icon,side/2,side/2,side+10)
            cd[i].sweep.skillRadius=skillRadius
            slot.props.onClick=function()open(slot,s)end
            slot:AddChild(cd[i].overlay)
        else
            cd[i].overlay:SetVisible(false)
        end
    end
end
return M
