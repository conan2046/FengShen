-- 神通与悟道。内容使用 1080 设计坐标，共用全屏组件使用 720 显示坐标。
local UI=require("urhox-libs/UI")
local page=require("hero_fullscreen")
local GD=require("gamedata")
local S=require("hero_skill")
local C=S.cfg
local Rune=require("hero_rune")
local dot=require("hero_auto_fx").diamond
local M={}
local skin=require("hero_scroll_skin")
local ink,white,muted,red=0x224467,0xfff3d1,0x496e90,0x964915
-- 共用说明排版仍为其他模块输出原色，仅在神通页映射为蓝金色。
local textColors={[0x331700]=ink,[0x5f523d]=muted,[0x7b5a44]=muted,[0x840707]=0xbc5415,[0x8f3605]=0xbc5415}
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
    return put(p,UI.Label{text=text,fontColor=color(textColors[c] or c or ink),fontSize=n,fontWeight="bold",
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
local function tile(p,i,x,y,size,locked,selected,battle)
    local fill=locked and 0xbfcdd6 or palette[(i-1)%15+1]
    if battle or i>15 then
        -- 战斗快捷栏和悟道属性格保留各自的内衬。
        box(p,x,y,size,size,battle and 0xffefcf or 0xf6fcff,skillRadius,battle and 0x502a14 or 0x345676)
        box(p,x,y,size-13,size-13,fill,12)
    else
        -- 主动神通的色底和描边共用一个圆角矩形。
        box(p,x,y,size,size,fill,skillRadius,locked and muted or 0x345676)
    end
    local image=icon(p,i,x,y,size-20)
    if locked then
        image:SetStyle{opacity=.42}
        box(p,x,y+size/2-19,size-4,37,0x405979,8)
        icon(p,35,x-35,y+size/2-19,32)
        word(p,locked.."级",x+15,y+size/2-19,79,37,19,white)
    end
    if selected then
        put(p,require("ui_atlas_images").selectionFrame(),x,y,size,size)
        icon(p,45,x+size/2-5,y-size/2+7,49)
    end
end
local function button(p,x,y,w,title,click,id,h)
    h=h or 74
    local b=box(p,x,y,w,h,nil,0,nil,click,id)
    b.caption=word(b,title,w/2,h/2-1,w-10,h-8,23)
    local secondary=id=="passive_cancel" or id=="rune_buy_cancel" or id=="rune_remove" or title=="卸下"
    require("hero_scroll_skin").paint(b,secondary,not click,b.caption)
    return b
end
local function art(p,key,x,y,w,h)
    return skin.art(p,key,x/1.5,y/1.5,w/1.5,h/1.5)
end
local function band(p,title,x,y,w)
    art(p,"df_ys_16",x,y,w or 407,61)
    word(p,title,x,y,(w or 407)-42,60,25,0xffffff):SetStyle{textStroke={width=2,color="#365E87"}}
end
-- 直接由带圆角的面板绘制封面，避免子图的矩形裁切盖住四角和描边。
local function scene(p,path,x,y,w,h)
    return put(p,UI.Panel{backgroundImage=path,backgroundFit="cover",backgroundColor="#253958",
        borderRadius=18,borderWidth=3,borderColor="#7099C4",pointerEvents="none"},x,y,w,h)
end
local function scrollFrame(p,x,y,w,h)
    art(p,"jb_bg_01",x,y,w,h)
end
local function scrollArea(p,id,x,y,w,h,access)
    if id~="shentong_tree" then scrollFrame(p,x,y,w+22,h+18) end
    local list=put(p,UI.ScrollView{id=id,scrollY=true,showScrollbar=false},x,y,w,h)
    if access and access.setupScroll then access.setupScroll(list) end
    return list
end
local function line(p,w,h)
    local row=UI.Panel{width=w,height=h,flexShrink=0}
    local hasPrevious=#p:GetChildren()>0
    p:AddChild(row)
    if hasPrevious then box(row,w/2,1,w-24,2,0xa4cde1) end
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
        backgroundColor={13,32,57,161},onClick=dismiss},540,bottom/2,1080,bottom)
    ctx.modal.cardCenter=center
    -- 正文保留原坐标系，蓝色标题和关闭按钮独立于滚动区，召唤结果仍绑定 heading。
    local w=attributes and 909 or 940
    local card=put(ctx.modal,UI.Panel{onClick=function()end},540,center,w,h)
    local frame=art(card,"hz_bg_01",w/2,h/2,975,h)
    frame:SetStyle{pointerEvents="auto",onClick=function() return card.props.onClick() end}
    card.heading=word(card,title,w/2,51,w-220,90,34,0xffffff)
    card.heading:SetStyle{textStroke={width=2,color="#305786"}}
    skin.closeButton(card,"shentong_close",dismiss,ctx.bindPressFeedback,58,0,5)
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
    box(card,470,534,796,144,0xcbe4ef,20)
    word(card,"神通符文",470,500,750,55,23)
    word(card,v.runeOpen and "可选符文 "..#s.variants.." 枚" or runeHint(v),470,561,750,54,21,muted)
    local equipped=v.active[tostring(s.slot)]==s.id
    local locked=v.level<s.level
    button(card,470,703,340,locked and s.level.."级解锁" or equipped and "已装配" or "装配",
        not (locked or equipped) and function()commit(ctx,{action="active",slot=s.slot,id=s.id})end or nil,"skill_equip").skillId=s.id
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
    box(host,x,y,size,size,locked and 0xbfcdd6 or 0xa2ddd3,size/2)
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
    box(host,x,y,size,size,nil,size/2,0x375873)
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
                box(a,774,160,141,48,0xbce9d8,12)
                word(a,"已强化",774,160,140,48,19,0x0d806e)
            end
            box(a,548,197,623,2,0xa4cde1)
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
                box(cell,99,126,94,32,0x267566,12)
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
        button(a,259,1299,251,"取消",function()closeModal(ctx)end,"passive_cancel",90)
        local lv,nextRow,open=S.artifact(st)
        if open and nextRow and not select(3,S.slot(st,4)) then
            local upgrade=button(a,470,1299,145,"神器"..lv.."级",artifact,"passive_artifact")
            if ctx.dots.artifact then dot(upgrade,77,5) end
        end
        button(a,681,1299,251,"确认",function()
            commit(ctx,{action="passiveLoadout",slots=draft,powers=powers,read=visited,previous=seq})
        end,"passive_confirm",90)
    end
    paint()
end
local function tree(ctx)
    local p,v=ctx.root,ctx.view
    local st=GD.main.heroResources
    local dots=ctx.dots
    -- 以底栏为锚，五组主动神通独立滚动，保留完整的被动和符文操作区。
    local runeY=ctx.bottom-285
    local passiveTitleY=runeY-358
    local top=ctx.top+142
    local height=passiveTitleY-24-top
    local rowH=math.max(186,math.floor(height/#C.groups))
    local scroll=scrollArea(p,"shentong_tree",540,top+height/2,982,height,ctx.access)
    for idx,g in ipairs(C.groups) do
        local row=line(scroll,982,rowH)
        local cy=math.ceil(rowH/2)
        icon(row,40+g.quality,105,cy,137)
        word(row,g.name,105,cy,132,60,24,white):SetStyle{textStroke={width=3,color="#54311A"}}
        for j=1,3 do
            local s=C.active[(idx-1)*3+j]
            -- 三列整体右移 20 个显示像素，图标、名称、标记和热区随容器一起移动。
            local x=307+261*(j-1)
            local node=box(row,x,cy,218,rowH,nil,nil,nil,function()details(ctx,s)end,"shentong_"..s.id)
            local selected=v.active[tostring(idx)]==s.id
            local locked=v.level<s.level
            local iconY=cy-21
            tile(node,s.icon,109,iconY,117,locked and s.level,selected)
            -- 佩戴跟随母技能。切换上阵招式时，原招式的符文标识仍保留。
            local worn=v.runeOpen and not locked and Rune.equipped(st,s.id)
            if worn then
                local q=Rune.info(st,worn)
                require("hero_rune_fx").badge(node,109,iconY+47,46,q,"shentong_badge_"..s.id)
                icon(node,Rune.cfg.runes[worn].icon,109,iconY+47,28)
            end
            word(node,s.name,109,cy+64,210,44,21,locked and muted or selected and red or ink)
            if dots.nodes[s.id] then dot(node,selected and 28 or 103,(iconY-49)/1.5) end
        end
    end
    band(p,"被动神通",540,passiveTitleY)
    for i=1,4 do
        local s=S.byId[v.passive[tostring(i)]]
        local unlocked,_,need,gate=S.slot(GD.main.heroResources,i)
        local b=box(p,194+(i-1)*230,passiveTitleY+140,221,178,nil,nil,nil,function()picker(ctx,i)end,"passive_"..i)
        passiveIcon(b,110,67,121,s,not unlocked,nil,dots.slots[i] or i==4 and dots.artifact)
        local caption=unlocked and (s and s.name or "待装配")
            or slotHint(GD.main.heroResources,need,gate)
        word(b,caption,110,162,215,49,21,unlocked and ink or muted)
    end
    scrollFrame(p,540,runeY,942,192)
    box(p,620,runeY,2,134,0x95bfd8)
    word(p,"符文总加成",340,runeY-45,470,60,25)
    local bonuses=Rune.baseBonuses(GD.main.heroResources)
    if v.runeOpen and #bonuses>0 then
        local labels={[4]="攻击",[5]="防御",[6]="生命"}
        for i,attr in ipairs(bonuses) do
            local value=string.format(attr.scale%100==0 and "%.0f%%" or "%.1f%%",attr.scale/100)
            local x=340+(i-2)*171
            if #value<=5 then
                word(p,labels[attr.type],x-42,runeY+36,78,62,21)
                word(p,value,x+39,runeY+36,94,62,21,0x0d806e)
            else
                word(p,labels[attr.type].." "..value,x,runeY+36,170,62,16,0x0d806e)
            end
        end
    else
        word(p,v.runeOpen and "暂无加成" or runeHint(v),340,runeY+32,530,68,21,muted)
    end
    for i,name in ipairs({"符文召唤","符文共鸣"}) do
        local b=box(p,728+(i-1)*184,runeY-2,177,180,nil,0,nil,function()
            if not v.runeOpen then ctx.tip(runeHint(v));return end
            local r=require("hero_rune_ui")
            if i==1 then r.summon(ctx) else r.book(ctx) end
        end,"shentong_rune_"..i)
        icon(b,36+i,88,68,109)
        if not v.runeOpen then icon(b,35,129,96,52) end
        word(b,name,88,152,175,48,21)
        if i==1 and dots.summon or i==2 and dots.book then dot(b,96,15) end
    end
end
local function peak(ctx)
    local p,v=ctx.root,ctx.view
    local draft={}
    for k,n in pairs(v.points) do draft[k]=n end
    band(p,"悟道等级   "..v.level,540,ctx.top+214,622)
    word(p,"剩余悟道点",407,ctx.top+303,225,66,24,muted,"right")
    local remain=word(p,"",720,ctx.top+303,360,66,26,0x0d806e,"left")
    local actionY=ctx.bottom-233
    local top=ctx.top+359
    local height=actionY-84-top
    local visible=math.min(#C.points,math.max(1,math.floor(height/152)))
    local rowH=math.floor(height/visible)
    local scroll=scrollArea(p,"wudao_rows",540,top+rowH*visible/2,914,rowH*visible,ctx.access)
    local left=v.left
    local cells={}
    local save,refresh
    for i,r in ipairs(C.points) do
        local row=line(scroll,914,rowH)
        local cy=math.ceil(rowH/2)
        local key=tostring(r.id)
        tile(row,24+i,76,cy,110)
        word(row,r.name,265,cy,194,86,25,ink,"left")
        local attr=word(row,"",407,cy,190,86,24,0x0d806e,"right")
        local detail=require("hero_detail_ui")
        local minusX,plusX=580,848
        local setQuantity,minus,plus=detail.stepper(row,minusX/1.5,plusX/1.5,cy/1.5,24)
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
            if ctx.bindPressFeedback then ctx.bindPressFeedback(b,delta<0 and minus or plus) end
        end
        round(minusX,-1)
        round(plusX,1)
        cells[i]=function()
            local n=draft[key] or 0
            setQuantity(n..(r.limit>0 and "/"..r.limit or ""))
            attr:SetText("+"..S.value(r,n))
            detail.stepEnabled(minus,n>0)
            detail.stepEnabled(plus,left>0 and (r.limit==0 or n<r.limit))
            return n~=(v.points[key] or 0)
        end
    end
    save=button(p,540,actionY,320,"确认加点",function()
        if ctx.dirty then commit(ctx,{action="points",points=draft}) end
    end,"wudao_confirm",96)
    refresh=function()
        ctx.dirty=false
        for _,f in ipairs(cells) do if f() then ctx.dirty=true end end
        remain:SetText(left.." / "..v.total)
        require("hero_scroll_skin").paint(save,false,not ctx.dirty,save.caption)
    end
    refresh()
    local reset=box(p,902,actionY-8,130,140,nil,0,nil,function()
        if not ctx.dirty and left==v.total then ctx.tip("尚未分配悟道点");return end
        ctx.confirm("重置悟道","重置后返还全部悟道点，是否继续？","重置",function()commit(ctx,{action="points",points={}})end)
    end,"wudao_reset")
    art(reset,"image__Btn_Reset",65,59,69,69)
    word(reset,"重置",65,113,125,40,20)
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
    page.mount(root,"js_bg_01")
    put(root,UI.Panel{pointerEvents="none",backgroundGradient={type="linear",direction="to-bottom",
        from={225,242,255,0},to={225,242,255,255}}},540,482,1080,652)
    art(root,"bb_bg_01",540,(ctx.top+ctx.bottom-18)/2,1014,ctx.bottom-ctx.top-276)
    page.title(root,"shentong",ctx.top/1.5)
    art(root,"phb_btn_01",994,ctx.top+72,66,66)
    if not isPeak then
        skin.actionFace(root,549,ctx.top/1.5+50,150,56,true)
        skin.actionLabel(root,"方案",549,ctx.top/1.5+49,138,48,29,true)
        box(root,823.5,ctx.top+75,226,100,nil,nil,nil,function()
            require("hero_skill_plans_ui").open(ctx)
        end,"skill_plan_open")
    end
    box(root,988,ctx.top+76,138,132,nil,nil,nil,function()help(ctx)end,"shentong_help")
    if isPeak then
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
        local x=page.tabX(i,2)
        page.bottomTab(root,x,y,label,selected,locked)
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

M.parts={scene=scene,band=band,art=art,passiveIcon=passiveIcon,box=box,word=word,icon=icon,tile=tile,popup=popup,button=button,paragraph=paragraph,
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
            tile(slot,s.icon,side/2,side/2,side+10,nil,nil,true)
            cd[i].sweep.skillRadius=skillRadius
            slot.props.onClick=function()open(slot,s)end
            slot:AddChild(cd[i].overlay)
        else
            cd[i].overlay:SetVisible(false)
        end
    end
end
return M
